#!/usr/bin/env python3
"""A reward for each brain tick of a recording, from what the recording already holds.

    reward.py <folder of recordings>     the check against the scoreboard, per character and match

Damage, healing, killing blows, honorable kills and objectives come from the
battleground scoreboard: what it adds for us between two snapshots (about 5 s
apart in a match) is credited at the tick the later one arrived. The recorder's
own combat events miss damage and healing over time (the check prints how much,
per character), so they are not used. Deaths come from the death records, a
press the server refused from the presses, and the match's end from the
scoreboard that ended it. Objectives count for the character that took them;
sharing them with the side needs every recording of the match, and is left
to whoever assembles the matches.
"""
import glob
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "record"))
import wbrec  # noqa: E402

WEIGHTS = dict(damage=1 / 100, healing=1 / 100, death=-5.0, killing_blow=2.0, honorable_kill=0.5, objective=5.0,
               refused=-0.2, won=10.0, lost=-10.0)
BOARD = ("damage", "healing", "killing_blows", "honorable_kills")
ALLIANCE = (1, 3, 4, 7, 11)   # Races.
FAILED = wbrec.STAGES.index("failed")


def side_of(header):
    return "alliance" if header["race"] in ALLIANCE else "horde"


def board_steps(rec):
    """(time_ms, what the scoreboard added for us since its last snapshot, ended, winner), one per snapshot that
    names us. A count that goes down starts another match, and nothing is credited across it."""
    me, last, out = int(rec.header["guid"]), None, []
    for s in rec.scores:
        row = next((p for p in s["players"] if int(p["guid"]) == me), None)
        if row is None:
            continue
        now = {k: int(row[k]) for k in BOARD}
        now["objectives"] = int(sum(row["objectives"]))
        if last is None or any(now[k] < last[k] for k in now):
            add = dict.fromkeys(now, 0)
        else:
            add = {k: now[k] - last[k] for k in now}
        out.append((int(s["time_ms"]), add, s["ended"], s["winner"]))
        last = None if s["ended"] else now
    return out


def per_tick(rec, weights=WEIGHTS):
    """The reward of each tick, and its parts by name (each already weighted), as arrays as long as the ticks."""
    n = len(rec.time_ms)
    parts = {k: np.zeros(n) for k in ("damage", "healing", "killing_blow", "honorable_kill", "objective", "death",
                                       "refused", "end")}

    def tick_of(ms):
        return min(max(int(np.searchsorted(rec.time_ms, ms, "right")) - 1, 0), n - 1)

    side = side_of(rec.header)
    for ms, add, ended, winner in board_steps(rec):
        i = tick_of(ms)
        parts["damage"][i] += weights["damage"] * add["damage"]
        parts["healing"][i] += weights["healing"] * add["healing"]
        parts["killing_blow"][i] += weights["killing_blow"] * add["killing_blows"]
        parts["honorable_kill"][i] += weights["honorable_kill"] * add["honorable_kills"]
        parts["objective"][i] += weights["objective"] * add["objectives"]
        if ended and winner in ("horde", "alliance"):   # a match with no winner pays neither side
            parts["end"][i] += weights["won"] if winner == side else weights["lost"]
    for d in rec.deaths[rec.deaths["ourselves"] != 0]:
        parts["death"][tick_of(d["time_ms"])] += weights["death"]
    p = rec.final_presses()
    for row in p[(p["stage"] == FAILED) & (p["interrupted"] == 0)]:
        parts["refused"][tick_of(row["resolved_ms"] or row["pressed_ms"])] += weights["refused"]
    return sum(parts.values()), parts


def returns(reward, gamma=0.99):
    """The discounted sum of what follows each tick, the tick's own reward included."""
    out, run = np.zeros(len(reward)), 0.0
    for i in range(len(reward) - 1, -1, -1):
        run = reward[i] + gamma * run
        out[i] = run
    return out


def rank_corr(x, y):
    rx, ry = np.argsort(np.argsort(x)), np.argsort(np.argsort(y))
    return float(np.corrcoef(rx, ry)[0, 1])


def check(folder):
    """Per character and match: does the reward order them as the server's own honor does, and how much of the
    scoreboard's damage and healing did the recorder's combat events see."""
    rows, seen = [], {}
    for path in sorted(glob.glob(folder + "/**/*.wbrec", recursive=True)):
        rec = wbrec.load(path)
        if not len(rec.time_ms):
            continue
        total, parts = per_tick(rec)
        me, start = int(rec.header["guid"]), None
        c = rec.combat
        did, heal = (c["who"] & 3) != 0, c["kind"] == 2
        for s in rec.scores:
            row = next((p for p in s["players"] if int(p["guid"]) == me), None)
            if row is None:
                continue
            if start is None:
                start = (int(s["time_ms"]), row)
            if s["ended"]:
                a, b = start[0], int(s["time_ms"])
                w = (rec.time_ms > a) & (rec.time_ms <= b)
                cw = (c["time_ms"] > a) & (c["time_ms"] <= b)
                honor = int(row["honor"]) - int(start[1]["honor"])
                board = [int(row[k]) - int(start[1][k]) for k in ("damage", "healing")]
                logged = [int(c["amount"][cw & did & ~heal].sum()), int((c["amount"] - c["over"])[cw & did & heal].sum())]
                fight = float(total[w].sum() - parts["end"][w].sum())
                rows.append((rec.header["character"], (b - a) / 6e4, honor, fight, board, logged, (b // 60000, side_of(rec.header))))
                k = seen.setdefault(rec.header["character"], [0, 0, 0, 0])
                for j in range(2):
                    k[j] += board[j]
                    k[2 + j] += logged[j]
                start = None
    long = [r for r in rows if r[1] >= 10]
    print(f"{len(rows)} character-matches, {len(long)} of 10 minutes or more")
    if long:
        honor, fight = np.array([r[2] for r in long], float), np.array([r[3] for r in long])
        print(f"reward (the match's end left out) against honor gained: rank correlation {rank_corr(fight, honor):.3f}")
        per_min = np.array([r[3] / r[1] for r in long]), np.array([r[2] / r[1] for r in long])
        print(f"  per minute: rank correlation {rank_corr(*per_min):.3f}")
        # Honor is mostly the side's bonus: within one side of one match, what is left is the character's own.
        groups = {}
        for r in long:
            key = next((k for k in groups if k[1] == r[6][1] and abs(k[0] - r[6][0]) <= 2), r[6])
            groups.setdefault(key, []).append(r)
        within = [rank_corr(np.array([r[3] for r in g]), np.array([r[2] for r in g], float))
                  for g in groups.values() if len(g) >= 5 and len({r[2] for r in g}) > 1]
        if within:
            print(f"  within one side of one match ({len(within)} of them): mean rank correlation {np.mean(within):.3f}, "
                  f"lowest {min(within):.3f}")
    print("scoreboard damage and healing that the combat events saw, per character:")
    for name, (bd, bh, ld, lh) in sorted(seen.items(), key=lambda kv: kv[1][2] / max(kv[1][0], 1)):
        print(f"  {name:10s} damage {ld / max(bd, 1):.2f} of {bd}   healing {lh / max(bh, 1):.2f} of {bh}")
    return rows


if __name__ == "__main__":
    check(sys.argv[1])
