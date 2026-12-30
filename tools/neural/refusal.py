#!/usr/bin/env python3
"""Trains the head that predicts whether the server will refuse a press (model.Refusal), for serve.py --refusal.

    refusal.py <recordings> <dbc folder> <policy.pt> <out.pt> --hold-out N [N ...] [--also <recordings>]...

Every press the server answered is an example: the frame before it, the spell, the target, and whether it was
refused (a cast that began and was cut short was not). The body starts from the policy's. The matches N of
<recordings>, counted as train.py counts them, are held out and scored; every tenth 30 s block of the others chooses
the epoch. --also adds older recordings to learn from, whole; none of their matches is scored.
What is withheld: of the advised presses in those blocks, the likeliest refusals, until the rest was refused no more
often than the characters' own presses there, class by class (a class without advised presses there: the same over all). An ability that no own press of a class ever launched is not offered
to it at all (a spellbook also holds what switches talents or starts a duel). Without advised presses to learn from: what is likelier refused than not.
"""
import argparse
import glob
import json
import os
from concurrent.futures import ProcessPoolExecutor

import numpy as np
import torch
import torch.nn.functional as F

import features
import train
import wbrec
from model import Refusal, sizes

LAUNCHED, FAILED = wbrec.STAGES.index("launched"), wbrec.STAGES.index("failed")
LIKELIER_THAN_NOT = 0.5
LOST = ("no_answer", "no_frame", "not_in_book", "target_unseen")


def presses(path):
    """One recording's answered presses: the frames they were pressed on and, per press, what was pressed and what came of it."""
    rec = wbrec.load(path)
    o, s, lost = rec.obs, rec.senses, dict.fromkeys(LOST, 0)
    at, slot, target, refused, advised, time = [], [], [], [], [], []
    for q in rec.final_presses():
        if q["stage"] not in (LAUNCHED, FAILED):
            lost["no_answer"] += 1
            continue
        i = int(np.searchsorted(rec.time_ms, q["pressed_ms"], "right")) - 1
        while i >= 0 and (o["presses"]["id"][i] == q["id"]).any():      # A frame that shows the press already knows its fate.
            i -= 1
        if i < 0:
            lost["no_frame"] += 1
            continue
        own = np.flatnonzero(s["spells"]["spell"][i] == q["spell"])
        guid = 0 if q["target"] == o["guid"][i] else q["target"]
        seen = np.flatnonzero(o["units"]["guid"][i, :o["unit_count"][i]] == guid) if guid else [-1]
        if not len(own) or not len(seen):
            lost["target_unseen" if len(own) else "not_in_book"] += 1
            continue
        at.append(i), slot.append(own[0]), target.append(seen[0] + 1), time.append(q["pressed_ms"])
        refused.append(q["stage"] == FAILED and not q["interrupted"]), advised.append(q["tag"] == 1)
    at = np.array(at, "i8")
    return dict(o=o[at], s=s[at], slot=np.array(slot, "i8"), target=np.array(target, "i8"), refused=np.array(refused, bool),
                advised=np.array(advised, bool), time=np.array(time, "u8"), played=train.played(rec), lost=lost)


def gather(folder):
    """All of a folder's presses inside matches that were recorded to their end, with each one's match; and what was lost."""
    paths = sorted(glob.glob(folder + "/**/*.wbrec", recursive=True))
    with ProcessPoolExecutor(4) as pool:
        recs = list(pool.map(presses, paths))
    numbers, whole = train.matches([r["played"] for r in recs])
    lost = {k: sum(r["lost"][k] for r in recs) for k in LOST}
    lost["open_match"] = 0
    for r, own in zip(recs, numbers):
        at = np.searchsorted(np.array([end for _, end, _ in r.pop("played")], "u8"), r["time"])
        done = at < len(own)
        lost["open_match"] += int((~done).sum())
        r.pop("lost")
        r["match"] = np.array(own, "i8")[at[done]]
        for k in r:
            if k != "match":
                r[k] = r[k][done]
    if not whole:
        raise SystemExit(f"no match was recorded to its end in {folder}")
    return {k: np.concatenate([r[k] for r in recs]) for k in recs[0]}, lost


def threshold(p, refused, advised):
    """The highest odds of a refusal at which the advised presses up to it were refused no more often than own ones."""
    if not advised.any() or advised.all():
        return LIKELIER_THAN_NOT
    own = refused[~advised].mean()
    order = np.argsort(p[advised], kind="stable")
    share = np.cumsum(refused[advised][order]) / np.arange(1, len(order) + 1)
    fine = np.flatnonzero(share <= own)
    return float(p[advised][order][fine[-1]]) if len(fine) else 0.0


def thresholds(p, refused, advised, cls):
    """The same per class: one class refused far more often than the others would slip under a threshold for all."""
    return {int(c): threshold(p[cls == c], refused[cls == c], advised[cls == c]) for c in np.unique(cls)}


def verdict(p, refused, limit):
    """What withholding every press of odds over limit would have done."""
    veto = p > limit
    kept = ~veto
    return dict(presses=len(p), refused=int(refused.sum()), caught=int((veto & refused).sum()), good_withheld=int((veto & ~refused).sum()),
                refused_share=float(refused.mean()) if len(p) else None, expected_share=float(p.mean()) if len(p) else None,
                refused_share_of_kept=float(refused[kept].mean()) if kept.any() else None)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("recordings"), ap.add_argument("dbc"), ap.add_argument("policy"), ap.add_argument("out")
    ap.add_argument("--hold-out", type=int, nargs="+", required=True, help="which matches of <recordings> to hold out, as train.py counts them")
    ap.add_argument("--also", action="append", default=[], help="older recordings to learn from as well")
    ap.add_argument("--epochs", type=int, default=6)
    ap.add_argument("--batch", type=int, default=512)
    ap.add_argument("--seed", type=int, default=1)
    args = ap.parse_args()
    torch.manual_seed(args.seed), np.random.seed(args.seed)
    d, lost = gather(args.recordings)
    test = np.isin(d["match"], args.hold_out)
    if test.all() or not test.any():
        raise SystemExit(f"cannot hold out matches {args.hold_out}: presses per match {np.bincount(d['match']).tolist()}")
    parts, losses = [d], {args.recordings: lost}
    for folder in args.also:
        more, losses[folder] = gather(folder)
        parts.append(more)
    test = np.concatenate([test] + [np.zeros(len(p["match"]), bool) for p in parts[1:]])
    d = {k: np.concatenate([p[k] for p in parts]) for k in d}
    tune = ~test & (d["time"] // 30000 % 10 == 0)
    fit = np.flatnonzero(~test & ~tune)
    if not d["refused"][fit].any() or not tune.any():
        raise SystemExit("too little recorded to train and to choose the epoch on")

    saved = torch.load(args.policy, map_location="cpu", weights_only=True)
    names = features.SpellNames(args.dbc, saved["names"])
    cls, name = d["o"]["unit_class"].astype(int), names.index(d["s"]["spells"]["spell"][np.arange(len(test)), d["slot"]])
    launched = ~test & ~d["advised"] & ~d["refused"] & (name > 1)                 # 1 is any name the policy does not know.
    pressed = {int(c): sorted({saved["names"][n] for n in name[launched & (cls == c)]}) for c in np.unique(cls)}
    offered = np.array([saved["names"][n] in pressed[c] for c, n in zip(cls, name)])

    device = "cuda:0" if torch.cuda.is_available() else "cpu"
    sight = bool(saved.get("sight", False))
    net = Refusal(len(saved["names"]), sizes=sizes(sight)).to(device)
    new, unknown = net.load_state_dict(saved["model"], strict=False)
    if unknown or any(not k.startswith("head.") for k in new):
        raise SystemExit("this policy's body does not fit the head's")
    x = features.build(d["o"], d["s"], names, sight=sight)
    x = {k: torch.as_tensor(v) for k, v in x.items()}
    slot, target, y = (torch.as_tensor(v) for v in (d["slot"], d["target"], d["refused"].astype("f4")))
    body = [p for n, p in net.named_parameters() if not n.startswith("head.")]
    opt = torch.optim.AdamW([dict(params=net.head.parameters(), lr=1e-3), dict(params=body, lr=1e-4)], weight_decay=0.01)

    def logits(i):
        b = {k: (v[i].long() if v.dtype == torch.int32 else v[i]).to(device) for k, v in x.items()}
        return net.refuse(b, slot[i].to(device), target[i].to(device))

    @torch.no_grad()
    def odds(rows):
        net.eval()
        out = torch.cat([logits(i).sigmoid().cpu() for i in torch.as_tensor(rows).split(2048)]).numpy()
        net.train()
        return out

    best, course = (1e9, None, 0, 0.0, {}), []
    judged = (offered | ~d["advised"])[tune]
    seen = [v[tune][judged] for v in (d["refused"], d["advised"], cls)]
    for epoch in range(args.epochs):
        net.train()
        for i in torch.as_tensor(np.random.permutation(fit)).split(args.batch):
            opt.zero_grad()
            F.binary_cross_entropy_with_logits(logits(i), y[i].to(device)).backward()
            opt.step()
        p = torch.as_tensor(odds(np.flatnonzero(tune)))
        course.append(float(F.binary_cross_entropy(p, y[tune])))
        if course[-1] < best[0]:
            best = (course[-1], {k: v.detach().clone() for k, v in net.state_dict().items()}, epoch,
                    threshold(p.numpy()[judged], *seen[:2]), thresholds(p.numpy()[judged], *seen))
    net.load_state_dict(best[1])
    limit, each = best[3], best[4]
    p, refused, advised, offered, cls = odds(np.flatnonzero(test)), d["refused"][test], d["advised"][test], offered[test], cls[test]
    never, advised = advised & ~offered, advised & offered
    own, limits = ~advised & ~never, np.array([each.get(int(c), limit) for c in cls])
    part = lambda rows: verdict(p[rows], refused[rows], limits[rows])
    report = dict(recordings=args.recordings, also=args.also, policy=args.policy, held_out=args.hold_out, fit_presses=len(fit),
                  fit_refused=int(d["refused"][fit].sum()), fit_advised=int(d["advised"][fit].sum()), lost=losses, tune_loss=course,
                  best_epoch=best[2], threshold=limit, thresholds=each, held_out_own=part(own), not_offered=verdict(p[never], refused[never], 1.0),
                  held_out_advised=part(advised), one_threshold=verdict(p[advised], refused[advised], limit), likelier_than_not=verdict(p[advised], refused[advised], LIKELIER_THAN_NOT),
                  by_class={int(c): dict(threshold=each.get(int(c), limit), own=part(own & (cls == c)), advised=part(advised & (cls == c))) for c in np.unique(cls)})
    # One file, last: whoever waits for it finds a whole one.
    with open(os.path.splitext(args.out)[0] + ".json", "w") as f:
        json.dump(report, f, indent=1)
    torch.save(dict(model=net.state_dict(), names=list(saved["names"]), sight=sight, threshold=limit, thresholds=each, pressed=pressed), args.out)
    print(json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
