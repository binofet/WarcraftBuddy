#!/usr/bin/env python3
"""Leans a policy's odds towards the choices that paid, from a run in which its choices were drawn (serve.py --arms --draw).

    lean.py <recordings> <log folder> <policy.pt> <dbc> <out.json> [--refusal head.pt] [--lean served.json]

The odds of every draw are known, so where the same character might have been told something else, what differs
afterwards is the choice's doing. For each class and ability this fits how much more, or less, than usual was
yielded (own damage and effective healing, but not the healing of an own pet or totem) in the 6 s after a press, and turns it into a push on the net's odds.
Give --refusal and --lean as they were served; what is written holds the served push as well.

Every number is judged on matches it was not fitted on: the push is as strong as the strength whose gain is
surest there (the gain less two standard errors, matches as the unit). If none is above zero, nothing is written.
The gain is an estimate over logged odds against the net's own draws, not against the Lua: that is for verdict.py.
"""
import argparse
import glob
import json
from concurrent.futures import ProcessPoolExecutor

import numpy as np
import torch

import arms
import features
import serve
import train
import wbrec

HEAL, OURS, PET = 2, 3, 2
LAUNCHED, FAILED = wbrec.STAGES.index("launched"), wbrec.STAGES.index("failed")
# Measured on 8,079 drawn choices of 28 Dec 2026: on matches held out, what was chosen told apart the yield of the
# first 1.5 s, of 1.5 to 3 s and of 3 to 6 s after the press, and none of 6 to 12, 12 to 24, 24 to 48 or 48 to 96 s.
HORIZON_MS = 6000
STRENGTHS = 2.0 ** np.arange(8)       # Only where it is looked: the matches held out say which.
FOLDS = 7


def yielded(combat):
    """The rows that count as yield: what we or ours did, less the healing of our own pets and totems. Counted, it made
    Mend Pet the hunter's second choice: advised 164 times in three matches (30 Dec 2026)."""
    m = combat[(combat["who"] & OURS) != 0]
    theirs = np.unique(m["source"][(m["who"] & OURS) == PET])              # Ours, and not ourselves.
    return m[(m["kind"] != HEAL) | ~np.isin(m["target"], theirs)]


def presses(job):
    """One recording's answered advised presses that were given a choice of the log: the frame it was made on, and what followed."""
    path, chosen = job
    r = wbrec.load(path)
    c = chosen[chosen["guid"] == int(r.header["guid"])]
    q = r.final_presses()
    q = q[np.isin(q["stage"], (LAUNCHED, FAILED)) & (q["tag"] == 1)]
    hit, at = [], []
    for k, p in enumerate(q):
        j = int(np.searchsorted(c["time_ms"], p["pressed_ms"], "right")) - 1
        j -= j > 0 and c["spell"][j] != p["spell"]                         # Pressed on the answer before the newest one.
        i = int(np.searchsorted(r.obs["tick"], c["tick"][j])) if j >= 0 else len(r.obs)
        if j >= 0 and c["spell"][j] == p["spell"] and i < len(r.obs) and r.obs["tick"][i] == c["tick"][j]:
            hit.append(k), at.append(i)
    at, t = np.array(at, "i8"), q["pressed_ms"][hit].astype("i8")
    m = yielded(r.combat)
    m = m[np.argsort(m["time_ms"], kind="stable")]
    total = np.r_[0, np.cumsum(m["amount"].astype("f8") - np.where(m["kind"] == HEAL, m["over"], 0))]
    upto = lambda ms: total[np.searchsorted(m["time_ms"].astype("i8"), ms)]
    return dict(o=r.obs[at], s=r.senses[at], spell=q["spell"][hit], time=t, done=upto(t + HORIZON_MS) - upto(t),
                before=np.stack([upto(t) - upto(t - w) for w in (HORIZON_MS // 2, 2 * HORIZON_MS)], 1),
                refused=(q["stage"][hit] == FAILED) & (q["interrupted"][hit] == 0), played=train.played(r))


def gather(folder, log):
    """The presses of all recordings whose six seconds lie in a match that was recorded to its end."""
    _, chosen = arms.read(log)
    chosen = chosen[(chosen["on"] == 1) & (chosen["withheld"] == 0)]
    with ProcessPoolExecutor(4) as pool:
        recs = list(pool.map(presses, [(p, chosen) for p in sorted(glob.glob(folder + "/**/*.wbrec", recursive=True))]))
    numbers, _ = train.matches([r["played"] for r in recs])
    for r, own in zip(recs, numbers):
        ends = np.array([end for _, end, _ in r.pop("played")], "i8")
        k = np.searchsorted(ends, r["time"] + HORIZON_MS)
        whole = k < len(own)
        r["match"] = np.array(own, "i8")[k[whole]]
        for key in r:
            if key != "match":
                r[key] = r[key][whole]
    return {k: np.concatenate([r[k] for r in recs]) for k in recs[0]}


def state(o, before):
    """What the yield is expected from without knowing the choice: per class, a plain line through a few numbers of the fight."""
    u = o["units"]
    there = np.arange(wbrec.UNITS)[None] < o["unit_count"][:, None]
    enemy = there & (u["hostile"] != 0) & (u["health"] > 1) & (u["distance"] <= 40)
    friend = there & (u["hostile"] == 0) & (u["is_player"] != 0) & (u["distance"] <= 40)
    part = lambda a, b: a / np.maximum(b, 1)
    x = np.stack([np.ones(len(o)), part(o["health"], o["max_health"]), part(o["power"], o["max_power"]), *np.log1p(np.maximum(before, 0)).T,
                  enemy.sum(1) / 5, friend.sum(1) / 5, (enemy & (u["targeting_me"] != 0)).sum(1) / 5, np.where(enemy, u["distance"], 40).min(1) / 40,
                  np.where(enemy, part(u["health"], u["max_health"]), 1).min(1), o["moving"]], 1)
    return (np.eye(12)[o["unit_class"]][:, :, None] * x[:, None, :]).reshape(len(o), -1)


def ridge(a, b, much):
    return np.linalg.solve(a.T @ a + much * np.eye(a.shape[1]), a.T @ b)


def leaned(odds, push):
    """The odds with `push` added to their logarithms."""
    e = np.where(odds > 0, np.log(np.maximum(odds, 1e-30)) + push, -np.inf)
    e = np.exp(e - e.max(1, keepdims=True))
    return e / e.sum(1, keepdims=True)


def gain(ratio, left, match):
    """The mean of `left` with each row weighed by ratio, less the plain mean; and its standard error with matches as units."""
    g = np.array([[(ratio * left)[match == m].sum(), ratio[match == m].sum(), left[match == m].sum(), (match == m).sum()] for m in np.unique(match)])
    s, n = g.sum(0), len(g)
    z = (g[:, 0] - s[0] / s[1] * g[:, 1]) / s[1] - (g[:, 2] - s[2] / s[3] * g[:, 3]) / s[3]
    return s[0] / s[1] - s[2] / s[3], float(np.sqrt((z ** 2).sum() * n / (n - 1)))


def fit(odds, kind, slot, x, done, match):
    """odds, kind: (presses, slots), the odds served and which (class, ability) each slot is, -1 for one never pressed.
    The advantage of each kind, fitted on all; and what each strength gained on matches not fitted on."""
    row, kinds = np.arange(len(slot)), kind.max() + 1
    z = np.zeros((len(slot), kinds + 1))
    np.add.at(z, (row[:, None], kind), -odds)                              # Column -1 is the last: kinds never pressed.
    z[row, kind[row, slot]] += 1
    z, spread = z[:, :kinds], done.std()
    learn = lambda rows: ridge(z[rows], done[rows] - x[rows] @ ridge(x[rows], done[rows], 10.0), 30.0)
    left, push, fold = np.zeros(len(slot)), np.zeros(odds.shape), np.unique(match, return_inverse=True)[1] % FOLDS
    for f in range(FOLDS):
        out = fold == f
        if out.any() and not out.all():
            left[out] = done[out] - x[out] @ ridge(x[~out], done[~out], 10.0)
            push[out] = np.r_[learn(~out), 0][kind[out]] / spread
    found = []
    for c in STRENGTHS:
        ratio = leaned(odds, c * push)[row, slot] / odds[row, slot]
        more, error = gain(ratio, left, match)
        found.append(dict(strength=float(c), gain=more / done.mean(), two_se=2 * error / done.mean(), counts_as=float(ratio.sum() ** 2 / (ratio ** 2).sum()), ratio=ratio))
    return learn(np.ones(len(slot), bool)) / spread, found


def added(served, more):
    """The push that was served with the new one on top: serve.py takes one file. more: (class, ability, push)."""
    push = {c: dict(of) for c, of in served.items()}
    for c, name, w in more:
        of = push.setdefault(c, {})
        of[name] = of.get(name, 0.0) + w
    return push


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for a in ("recordings", "log", "policy", "dbc", "out"):
        ap.add_argument(a)
    ap.add_argument("--refusal"), ap.add_argument("--lean")
    args = ap.parse_args()
    d = gather(args.recordings, args.log)
    adviser = serve.Adviser(args.policy, args.dbc, device="cpu", refusal=args.refusal, lean=args.lean)
    odds = []
    for i in np.array_split(np.arange(len(d["spell"])), max(len(d["spell"]) // 256, 1)):
        p, _, veto = adviser.odds(d["o"][i], d["s"][i], every=True)
        odds.append(np.where(veto, 0, p))
    odds, row = np.concatenate(odds), np.arange(len(d["spell"]))
    slot = (d["s"]["spells"]["spell"] == d["spell"][:, None]).argmax(1)
    keep = odds[row, slot] > 0                                             # One the head withholds on a second look was never on offer.
    d, odds, slot, row = {k: v[keep] for k, v in d.items()}, odds[keep], slot[keep], row[:keep.sum()]
    odds /= odds.sum(1, keepdims=True)
    cls, name = d["o"]["unit_class"].astype(int), adviser.names.index(d["s"]["spells"]["spell"])
    pairs = np.unique(np.stack([cls, name[row, slot]], 1), axis=0)
    number = np.full((16, len(adviser.names.names)), -1)
    number[pairs[:, 0], pairs[:, 1]] = np.arange(len(pairs))
    worth, found = fit(odds, number[cls[:, None], name], slot, state(d["o"], d["before"]), d["done"], d["match"])
    best = max(found, key=lambda f: f["gain"] - f["two_se"])
    for f in found:
        ratio = f.pop("ratio")
        f["refused"] = float((ratio * d["refused"]).sum() / ratio.sum())
        print(f"strength {f['strength']:g}: {100 * f['gain']:+.1f}% +/- {100 * f['two_se']:.1f}, counts as {f['counts_as']:.0f} of {len(row)} presses, refused {100 * f['refused']:.1f}%")
    if best["gain"] <= best["two_se"]:
        raise SystemExit("no strength gains anything that is sure on matches held out: nothing written")
    push = added(json.load(open(args.lean))["push"] if args.lean else {},
                 [(str(c), adviser.names.names[n], float(best["strength"] * w)) for (c, n), w in zip(pairs, worth)])
    with open(args.out, "w") as f:
        json.dump(dict(policy=args.policy, recordings=args.recordings, on_top_of=args.lean, presses=len(row), matches=len(np.unique(d["match"])),
                       chosen=best, looked_at=found, push=push), f, indent=1)


if __name__ == "__main__":
    main()
