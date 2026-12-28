#!/usr/bin/env python3
"""What advice did, from a run of serve.py --arms and the recordings made beside it.

    verdict.py <recordings> <log folder> [--matches N] [--json out.json] [--deal SEED]

Every character is its own control: lives with advice against lives without, over the first N matches that began
after the dealing did and were recorded to their end (all of them without --matches).

  level 1  the share of advised presses the server refused, less the share of the same characters' own presses in
           a fight in lives without advice
  level 2  own damage and effective healing per second of a life and the death after it, with advice over without

Each comes with two standard errors, matches as the unit. --deal ignores the log's arms and deals others by coin
to the same lives: a comparison in which nothing differs, to see what the noise alone does.
"""
import argparse
import glob
import json
import os
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import arms
import features
import train
import wbrec

HEAL, BY_US = 2, 3            # combat rows: `kind` of a heal, and the `who` bits of ourselves and what is ours.
LAUNCHED, FAILED = wbrec.STAGES.index("launched"), wbrec.STAGES.index("failed")


def read(path):
    """One recording: its matches, its yield (time, amount) in time order, and its answered presses."""
    r = wbrec.load(path)
    c = r.combat[(r.combat["who"] & BY_US) != 0]
    amount = c["amount"].astype("f8") - np.where(c["kind"] == HEAL, c["over"], 0)
    p = r.final_presses()
    p = p[np.isin(p["stage"], (LAUNCHED, FAILED))]
    at = np.maximum(np.searchsorted(r.time_ms, p["pressed_ms"], "right") - 1, 0)
    fight = features.in_fight(r.obs[at], r.senses[at]) if len(p) else np.zeros(0, bool)
    order = np.argsort(c["time_ms"], kind="stable")
    return dict(guid=int(r.header["guid"]), played=train.played(r), time=c["time_ms"][order], amount=amount[order], pressed=p["pressed_ms"],
                refused=(p["stage"] == FAILED) & (p["interrupted"] == 0), advised=p["tag"] == 1, fight=fight)


def ratio_gap(num, den):
    """num, den: (matches, 2) sums of arm 0 and 1. Each arm's ratio, their gap, and its standard error with matches as units."""
    total = den.sum(0)
    rate = num.sum(0) / total
    z = (num[:, 1] - rate[1] * den[:, 1]) / total[1] - (num[:, 0] - rate[0] * den[:, 0]) / total[0]
    n = len(num)
    return rate, rate[1] - rate[0], float(np.sqrt((z ** 2).sum() * n / (n - 1))) if n > 1 else float("nan")


def judge(recs, lives, limit=None, deal=None):
    own = {}
    for x in lives:
        own.setdefault(x["guid"], []).append(x)
    numbers, _ = train.matches([r["played"] for r in recs])
    ended, torn = {}, set()
    for r, mine in zip(recs, numbers):
        dealt = own.get(r["guid"], [])
        # Entering a battleground begins a life. A match one of us spent in the first life dealt was running already.
        first = dealt[1]["time_ms"] if len(dealt) > 1 else float("inf")
        for (start, end, _), m in zip(r["played"], mine):
            ended[m] = max(ended.get(m, end), end)
            if start < first:
                torn.add(m)
    chosen = sorted(set(ended) - torn, key=ended.get)[:limit]
    row = {m: i for i, m in enumerate(chosen)}
    done, seconds, deaths, presses, refused, usual = (np.zeros((len(chosen), 2)) for _ in range(6))
    count = [0, 0]
    for r, mine in zip(recs, numbers):
        dealt = own.get(r["guid"], [])
        starts = np.array([x["time_ms"] for x in dealt], "f8")
        total = np.r_[0, np.cumsum(r["amount"])]
        mine_done, mine_seconds = np.zeros_like(done), np.zeros_like(done)
        for (start, end, _), m in zip(r["played"], mine):
            if m not in row:
                continue
            for k in range(len(dealt)):
                a, b = max(starts[k], start), min(starts[k + 1] if k + 1 < len(starts) else end, end)
                if b <= a:
                    continue
                on = dealt[k]["on"] if deal is None else arms.coin(deal, r["guid"], dealt[k]["life"])
                i = row[m], on
                count[on] += 1
                mine_done[i] += total[np.searchsorted(r["time"], b, "right")] - total[np.searchsorted(r["time"], a, "right")]
                mine_seconds[i] += (b - a) / 1000
                deaths[i] += b < end                         # A life that another followed ended in a death.
                here = (r["pressed"] >= a) & (r["pressed"] < b) & (r["advised"] if on else r["fight"] & ~r["advised"])
                presses[i] += here.sum()
                refused[i] += (here & r["refused"]).sum()
        done += mine_done
        seconds += mine_seconds
        if mine_seconds.any():
            usual += mine_seconds * mine_done.sum() / mine_seconds.sum()
    out = dict(matches=len(chosen), lives=count)
    if len(chosen) and (seconds.sum(0) > 0).all():
        rate, _, _ = ratio_gap(done, seconds)
        # What each life did beyond its character's usual: who happened to be advised more is no part of the gain.
        _, gap, se = ratio_gap(done - usual, seconds)
        out["yield"] = dict(without=rate[0], advised=rate[1], gain=gap / rate[0], two_se=2 * se / rate[0])
        rate, gap, se = ratio_gap(deaths, seconds / 3600)
        out["deaths_an_hour"] = dict(without=rate[0], advised=rate[1], more=gap, two_se=2 * se)
    if len(chosen) and (presses.sum(0) > 0).all():
        rate, gap, se = ratio_gap(refused, presses)
        out["refused"] = dict(presses=presses.sum(0).tolist(), without=rate[0], advised=rate[1], more=gap, two_se=2 * se)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("recordings"), ap.add_argument("log")
    ap.add_argument("--matches", type=int), ap.add_argument("--json"), ap.add_argument("--deal")
    args = ap.parse_args()
    lives, _ = arms.read(args.log)
    with ProcessPoolExecutor(4) as pool:
        recs = list(pool.map(read, sorted(glob.glob(args.recordings + "/**/*.wbrec", recursive=True))))
    out = judge(recs, lives, args.matches, args.deal)
    text = json.dumps(out, indent=1, default=float)
    print(text)
    if args.json:
        with open(args.json + ".new", "w") as f:
            f.write(text)
        os.replace(args.json + ".new", args.json)


if __name__ == "__main__":
    main()
