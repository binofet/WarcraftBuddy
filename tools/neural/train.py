#!/usr/bin/env python3
"""Behaviour cloning of the Lua policies' ability choice in a fight.

    train.py <folder of recordings> <dbc folder> <output folder> [--classes 8,9] [--hold-out N] [--epochs 12]

One row is one brain tick in a fight (features.in_fight). The label is what
the policy pressed on that tick: a spell slot and a target, or nothing. Whole
matches are held out, all characters of both sides together; the matches are
told apart by their scoreboards (see matches), several at once if need be. What
was played after a recording's last ended match is not learned from: the rest
of that match may be in another recording.
"""
import argparse
import glob
import json
import os
import time
from concurrent.futures import ProcessPoolExecutor

import numpy as np
import torch
import torch.nn.functional as F

import features
import wbrec
from model import Policy, sizes

ALLIANCE = (1, 3, 4, 7, 11)


def leave_out(path):
    """A list of what not to learn from, one per line: a recording's path, or the end of it, and optionally
    the ticks to leave out, from (and up to, not including). Without ticks the whole recording is left out.
    # starts a comment. For example:  ab-b/wblorian.wbrec 3716   (out of ammunition from tick 3716)"""
    out = []
    for line in open(path):
        words = line.split("#")[0].split()
        if words:
            out.append((words[0], int(words[1]) if len(words) > 1 else 0, int(words[2]) if len(words) > 2 else None))
    return out


def ticks_left_out(path, rules):
    """The tick ranges of a recording that rules leave out; None when all of it is."""
    spans = []
    for end, first, last in rules:
        if path == end or path.endswith("/" + end):
            if first == 0 and last is None:
                return None
            spans.append((first, last))
    return spans


def sight_file(folder, path):
    """Where the sight labels of a recording are: <folder>/<the recording's folder>/<name>.sight.npy."""
    return os.path.join(folder, os.path.basename(os.path.dirname(path)), os.path.basename(path)[:-len(".wbrec")] + ".sight.npy")


def played(rec):
    """The matches one recording saw the end of, in order: (first scoreboard's time, last one's, the last one's rows by player)."""
    out, start = [], None
    for x in rec.scores:
        start = x["time_ms"] if start is None else start
        if x["ended"]:
            out.append((int(start), int(x["time_ms"]), {p["guid"]: {k: v for k, v in p.items() if k != "guid"} for p in x["players"]}))
            start = None
    return out


def matches(recs):
    """Numbers the matches of several recordings by when they ended: for each recording the number of each of its own.
    Everybody still there when a match ends is told the same last scoreboard, so two endings are one match when more
    of the players on both have the same row than another one. (Not all: a last tick of damage can fall between.)
    Time and players do not tell: who leaves one match for another that is running was in both while they overlapped."""
    all_of = sorted(((end, start, i, k, board) for i, r in enumerate(recs) for k, (start, end, board) in enumerate(r)), key=lambda q: q[:4])
    boards, number = [], {}
    for _, _, i, k, board in all_of:
        for n, other in enumerate(boards):
            both = board.keys() & other.keys()
            if 2 * sum(board[g] == other[g] for g in both) > len(both):
                break
        else:
            n = len(boards)
            boards.append(board)
        number[i, k] = n
    return [[number[i, k] for k in range(len(r))] for i, r in enumerate(recs)], len(boards)


def read(path, spans=(), sight=None):
    """One recording: the fight rows, their labels, and what it was not possible to label.
    Ticks in spans, (from, up to) pairs, are not learned from. sight: a file of sightlabels.py's labels for it,
    put where a client's sight bit goes (features.sight_of: 0 unknown, 1 in sight, 2 blocked)."""
    rec = wbrec.load(path)
    o, s = rec.obs, rec.senses
    if sight:
        labels = np.load(sight)
        if labels.shape != o["units"]["guid"].shape:
            raise SystemExit(f"{sight} does not fit {path}")
        o = o.copy()
        if "in_sight" in o["units"].dtype.names:
            o["units"]["in_sight"] = np.array([2, 1, 0], "u1")[labels]
        else:
            o["units"]["_"][..., 0] = np.array([2, 1, 0], "u1")[labels]
    n = len(o)
    button, target = np.zeros(n, "i8"), np.full(n, -1, "i8")
    last_target, previous = np.zeros(n + 1, "u8"), np.zeros(n + 1, "u4")
    at_self = {}     # Spell: how often it was pressed at ourselves by guid, and at nobody.
    lost = dict(casts=0, not_in_book=0, target_unseen=0, second_press=0)
    casts = rec.actions[(rec.actions["kind"] == wbrec.CAST) & (rec.actions["origin"] == wbrec.IN_TICK) & (rec.actions["tick"] >= 0)]
    for a in casts:
        i = a["tick"]
        lost["casts"] += 1
        previous[i + 1:] = a["spell"]
        guid = 0 if a["guid"] == o["guid"][i] else a["guid"]
        if not guid:
            at_self.setdefault(int(a["spell"]), [0, 0])[0 if a["guid"] else 1] += 1
        if guid:
            last_target[i + 1:] = guid
        slot = np.flatnonzero(s["spells"]["spell"][i] == a["spell"])
        if button[i]:
            lost["second_press"] += 1
        elif not len(slot):
            lost["not_in_book"] += 1
            button[i] = -1
        else:
            at = np.flatnonzero(o["units"]["guid"][i, :o["unit_count"][i]] == guid) if guid else []
            if guid and not len(at):
                lost["target_unseen"] += 1
                button[i] = -1
            else:
                button[i], target[i] = slot[0] + 1, at[0] + 1 if guid else 0
    wanted = features.in_fight(o, s) & (button >= 0)
    for first, last in spans:
        wanted[first:last] = False
    keep = np.flatnonzero(wanted)
    side = "alliance" if rec.header["race"] in ALLIANCE else "horde"
    info = dict(name=rec.header["character"], cls=rec.header["class"], side=side, ticks=n, fight=len(keep),
                left_out=int(sum(len(range(n)[a:b]) for a, b in spans)), **lost)
    return dict(o=o[keep], s=s[keep], button=button[keep], target=target[keep], last_target=last_target[:-1][keep],
                previous=previous[:-1][keep], time=rec.time_ms[keep], start=rec.time_ms[0], played=played(rec), info=info, at_self=at_self)


def scores(buttons, targets, d, names, gate, train_modes):
    """Against Lua's choice, each number beside the baselines that see no fight at all."""
    y, t = d["button"], d["target"]
    pressed = y > 0
    ids = d["s"]["spells"]["spell"]
    rows = np.arange(len(y))
    p_none = buttons[:, 0]
    press = 1 - p_none > gate
    best = buttons[:, 1:].argmax(1) + 1
    choice = np.where(press, best, 0)
    chosen_target = targets.argmax(1)
    truth = ids[rows, np.maximum(y - 1, 0)]
    true_name = names.index(truth)
    out = dict(rows=len(y), presses=int(pressed.sum()))
    out["tick_accuracy"] = float((choice == y).mean())
    out["tick_accuracy_never_press"] = float((y == 0).mean())
    tp = (press & pressed).sum()
    out["press_precision"], out["press_recall"] = float(tp / max(press.sum(), 1)), float(tp / max(pressed.sum(), 1))
    if pressed.any():
        at = np.flatnonzero(pressed)
        out["spell_given_press"] = float((best[at] == y[at]).mean())
        mode = np.array([train_modes.get(int(c), -1) for c in d["o"]["unit_class"][at]])
        out["spell_most_frequent"] = float((mode == true_name[at]).mean())
        out["spell_previous"] = float((names.index(d["previous"][at]) == true_name[at]).mean())
        order = np.argsort(-buttons[at, 1:], 1)[:, :3]
        out["spell_top3"] = float((order == y[at, None] - 1).any(1).mean())
        aimed = at[t[at] > 0]
        u = d["o"]["units"]
        if len(aimed):
            out["aimed_presses"] = len(aimed)
            out["target_given_spell"] = float((chosen_target[aimed] == t[aimed]).mean())
            far = np.where((u["hostile"][aimed] != 0) & (u["health"][aimed] > 1), u["distance"][aimed], 1e9)
            out["target_nearest_enemy"] = float((far.argmin(1) + 1 == t[aimed]).mean())
            same = u["guid"][aimed, t[aimed] - 1] == d["last_target"][aimed]
            out["target_previous"] = float(same.mean())
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("recordings"), ap.add_argument("dbc"), ap.add_argument("out")
    ap.add_argument("--classes", default="", help="class numbers, comma-separated; all when left out")
    ap.add_argument("--hold-out", type=int, default=-1, help="which match to hold out, in order; the last by default")
    ap.add_argument("--epochs", type=int, default=12)
    ap.add_argument("--last-target", action="store_true", help="also show whom we last cast at; such a model cannot be served")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--sight", help="a folder of sightlabels.py's labels, as <recording's folder>/<name>.sight.npy")
    ap.add_argument("--leave-out", help="a file naming recordings, or ticks of them, not to learn from; see leave_out()")
    args = ap.parse_args()
    torch.manual_seed(args.seed), np.random.seed(args.seed)
    os.makedirs(args.out, exist_ok=True)
    wanted = {int(c) for c in args.classes.split(",") if c}
    rules = leave_out(args.leave_out) if args.leave_out else []
    paths, spans = [], []
    for p in sorted(glob.glob(args.recordings + "/**/*.wbrec", recursive=True)):
        cut = ticks_left_out(p, rules)
        if cut is not None:
            paths.append(p), spans.append(cut)
    print(f"recordings {len(paths)}, left out whole {len(glob.glob(args.recordings + '/**/*.wbrec', recursive=True)) - len(paths)}, "
          f"cut {sum(1 for c in spans if c)}", flush=True)
    with ProcessPoolExecutor(6) as pool:
        sights = [sight_file(args.sight, p) if args.sight else None for p in paths]
        recs = [r for r in pool.map(read, paths, spans, sights) if not wanted or r["info"]["cls"] in wanted]
    numbers, whole = matches([r["played"] for r in recs])
    open_rows = 0
    for r, own in zip(recs, numbers):
        # A row belongs to the match its character saw the end of next; after the last, to one not seen to its end.
        at = np.searchsorted(np.array([end for _, end, _ in r["played"]], "u8"), r["time"])
        done = at < len(own)
        open_rows += int((~done).sum())
        r["match"] = np.array(own, "i8")[at[done]]
        for k in ("o", "s", "button", "target", "last_target", "previous", "time"):
            r[k] = r[k][done]
    if not whole:
        raise SystemExit("no match was recorded to its end")
    held = args.hold_out if args.hold_out >= 0 else max(int(r["match"].max()) for r in recs if len(r["match"]))
    clock = np.concatenate([r["time"] for r in recs]) // 30000
    d = {k: np.concatenate([r.pop(k) for r in recs]) for k in ("o", "s", "button", "target", "last_target", "previous")}
    m = np.concatenate([r["match"] for r in recs])
    test = m == held
    if test.all() or not test.any():
        raise SystemExit(f"cannot hold out match {held}: rows per match {np.bincount(m).tolist()}")
    # Every tenth 30 s block of the training matches chooses the epoch and the press gate.
    tune = ~test & (clock % 10 == 0)
    fit = ~test & ~tune
    if not (d["button"][tune] > 0).any() or not (d["button"][fit] > 0).any():
        raise SystemExit("too little recorded to train and to choose the epoch on")

    names = features.SpellNames(args.dbc)
    seen = [d["s"]["spells"]["spell"][fit], d["o"]["auras"]["spell"][fit], d["s"]["unit_auras"]["spell"][fit]]
    names.learn(np.unique(np.concatenate([np.unique(x) for x in seen])))
    device = "cuda:0" if torch.cuda.is_available() else "cpu"
    # The inputs stay in main memory, as many as there are, and go to the GPU a batch at a time: a day of twenty
    # characters is 2.5 million rows of about 14 kB. Built a part at a time, so that the working copies stay small.
    x, part_rows = {}, 65536
    for i in range(0, len(m), part_rows):
        at = slice(i, i + part_rows)
        some = features.build(d["o"][at], d["s"][at], names, d["last_target"][at] if args.last_target else None, sight=bool(args.sight))
        for k, v in some.items():
            if not i:
                x[k] = torch.empty((len(m), *v.shape[1:]), dtype=torch.as_tensor(v[:0]).dtype)
            x[k][at] = torch.as_tensor(v)
    y, t = torch.as_tensor(d["button"]).to(device), torch.as_tensor(d["target"]).to(device)
    net = Policy(len(names.names), sizes=sizes(bool(args.sight))).to(device)
    opt = torch.optim.AdamW(net.parameters(), 3e-4, weight_decay=0.05)
    rows = np.flatnonzero(fit)
    steps = args.epochs * (len(rows) // 512 + 1)
    plan = torch.optim.lr_scheduler.OneCycleLR(opt, 1e-3, total_steps=steps)

    def batch(i):
        i = i.cpu()
        return {k: (v[i].long() if v.dtype == torch.int32 else v[i]).to(device) for k, v in x.items()}

    def loss_of(i):
        buttons, targets = net(batch(i))
        loss = F.cross_entropy(buttons, y[i])
        hit = torch.nonzero(y[i] > 0).squeeze(1)
        if len(hit):
            loss = loss + 0.2 * F.cross_entropy(targets[hit, y[i][hit] - 1], t[i][hit])
        return loss

    @torch.no_grad()
    def predict(rows):
        net.eval()
        buttons, targets = [], []
        for i in torch.as_tensor(rows, device=device).split(2048):
            b, g = net(batch(i))
            spell = torch.where(y[i] > 0, y[i] - 1, b[:, 1:].argmax(1))   # The target is judged for the spell Lua chose.
            buttons.append(b.softmax(1).cpu()), targets.append(g[torch.arange(len(i)), spell].cpu())
        net.train()
        return torch.cat(buttons).numpy(), torch.cat(targets).numpy()

    def part(rows):
        return {k: d[k][rows] for k in d}

    tune_rows, test_rows = np.flatnonzero(tune), np.flatnonzero(test)
    best, began = (1e9, None, 0), time.time()
    for epoch in range(args.epochs):
        net.train()
        for i in torch.as_tensor(np.random.permutation(rows), device=device).split(512):
            opt.zero_grad()
            loss_of(i).backward()
            torch.nn.utils.clip_grad_norm_(net.parameters(), 1.0)
            opt.step(), plan.step()
        net.eval()
        with torch.no_grad():
            got = float(np.average([loss_of(i).item() for i in torch.as_tensor(tune_rows, device=device).split(2048)]))
        if got < best[0]:
            best = (got, {k: v.detach().clone() for k, v in net.state_dict().items()}, epoch)
    seconds = time.time() - began
    net.load_state_dict(best[1])
    # The gate under which the net presses about as often as Lua does.
    b, _ = predict(tune_rows)
    share = (d["button"][tune_rows] > 0).mean()
    gate = float(np.quantile(1 - b[:, 0], 1 - share))
    modes = {}
    for c in np.unique(d["o"]["unit_class"]):
        at = np.flatnonzero(fit & (d["button"] > 0) & (d["o"]["unit_class"] == c))
        if len(at):
            pressed = names.index(d["s"]["spells"]["spell"][at, d["button"][at] - 1])
            modes[int(c)] = int(np.bincount(pressed).argmax())
    report = dict(recordings=args.recordings, classes=sorted(wanted), matches_ended=whole, held_out=held, rows_of_open_matches=open_rows,
                  rows_per_match=np.bincount(m).tolist(), fit_rows=len(rows), best_epoch=best[2], train_seconds=round(seconds),
                  parameters=sum(p.numel() for p in net.parameters()), gate=gate, seed=args.seed,
                  fit_presses=int((d["button"][rows] > 0).sum()), most_frequent={c: names.names[v] for c, v in modes.items()},
                  characters=[r["info"] for r in recs])
    b, g = predict(test_rows)
    report["held_out_scores"] = scores(b, g, part(test_rows), names, gate, modes)
    report["by_class"] = {}
    for c in np.unique(d["o"]["unit_class"][test_rows]):
        at = d["o"]["unit_class"][test_rows] == c
        report["by_class"][int(c)] = scores(b[at], g[at], part(test_rows[at]), names, gate, modes)
    aimed_at_self = {}
    for r in recs:
        for spell, (own, nobody) in r["at_self"].items():
            count = aimed_at_self.setdefault(names.of.get(spell, "?"), [0, 0])
            count[0] += own
            count[1] += nobody
    torch.save(dict(model=net.state_dict(), names=names.names, gate=gate, contract=wbrec.CONTRACT, senses=wbrec.SENSES,
                    last_target=args.last_target, at_self=sorted(k for k, (own, nobody) in aimed_at_self.items() if own > nobody),
                    classes=sorted(wanted), sight=bool(args.sight)), os.path.join(args.out, "policy.pt"))
    with open(os.path.join(args.out, "report.json"), "w") as f:
        json.dump(report, f, indent=1)
    print(json.dumps({k: v for k, v in report.items() if k != "characters"}, indent=1))


if __name__ == "__main__":
    main()
