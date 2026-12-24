#!/usr/bin/env python3
"""Line of sight from us to every unit in view, for each tick of a recording, labelled offline with `wb sights`.

    sightlabels.py <recording.wbrec> ... [--out folder] [--yards 45]

Writes <name>.sight.npy beside each recording (or into --out): uint8 [ticks, unit slots], 1 in sight, 0 not,
2 unknown or no unit there. Units further than --yards are left unknown. Both bodies are taken as a player's
default height. Then compares the labels with what the server said at the presses: of the presses it refused
for line of sight (47), how many the label calls blocked; of those that landed, how many it calls clear.
"""
import argparse
import os
import subprocess
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "record"))
import wbrec  # noqa: E402

WB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "build", "wb")
SIGHT_REFUSED = 47
LAUNCHED = wbrec.STAGES.index("launched")
FAILED = wbrec.STAGES.index("failed")


def label(rec, yards=45.0, wb=WB):
    o = rec.obs
    u = o["units"]
    have = (u["guid"] != 0) & (u["distance"] <= yards) & (np.arange(u.shape[1]) < o["unit_count"][:, None])
    t, k = np.nonzero(have)
    out = np.full(u.shape, 2, np.uint8)
    if not len(t):
        return out
    lines = np.column_stack([o["x"][t], o["y"][t], o["z"][t], u["x"][t, k], u["y"][t, k], u["z"][t, k]])
    answers = np.empty(len(t), "U1")
    for m in np.unique(o["map"][t]):
        at = np.flatnonzero(o["map"][t] == m)
        text = "\n".join("%.2f %.2f %.2f %.2f %.2f %.2f" % tuple(row) for row in lines[at].tolist()) + "\n"
        got = subprocess.run([wb, "sights", str(int(m))], input=text, capture_output=True, text=True, check=True).stdout.split()
        answers[at] = got
    out[t, k] = np.where(answers == "1", 1, np.where(answers == "0", 0, 2))
    return out


def against_refusals(rec, sight):
    """(refused for sight and labelled blocked, refused for sight), (landed and labelled clear, landed), at the press tick."""
    p = rec.final_presses()
    slot_of = {}
    refused = [0, 0]
    landed = [0, 0]
    for row in p:
        tick = int(np.searchsorted(rec.time_ms, row["pressed_ms"], "right")) - 1
        if tick < 0 or not row["target"]:
            continue
        guids = rec.obs["units"]["guid"][tick]
        at = np.flatnonzero(guids == row["target"])
        if not len(at) or sight[tick, at[0]] == 2:
            continue
        seen = sight[tick, at[0]] == 1
        if row["stage"] == FAILED and row["fail_reason"] == SIGHT_REFUSED:
            refused[0] += not seen
            refused[1] += 1
        elif row["stage"] == LAUNCHED:
            landed[0] += seen
            landed[1] += 1
    return refused, landed


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("recordings", nargs="+")
    ap.add_argument("--out")
    ap.add_argument("--yards", type=float, default=45.0)
    args = ap.parse_args()
    if not os.environ.get("WB_NAV_DIR"):
        raise SystemExit("set WB_NAV_DIR to the mmaps directory")
    total_r, total_l = [0, 0], [0, 0]
    for path in args.recordings:
        rec = wbrec.load(path)
        sight = label(rec, args.yards)
        name = os.path.basename(path)[:-len(".wbrec")]
        np.save(os.path.join(args.out or os.path.dirname(path), name + ".sight.npy"), sight)
        r, l = against_refusals(rec, sight)
        total_r = [a + b for a, b in zip(total_r, r)]
        total_l = [a + b for a, b in zip(total_l, l)]
        known = sight != 2
        print(f"{name}: units labelled {known.sum()}, blocked {(sight == 0).sum() / max(known.sum(), 1):.1%}; "
              f"sight refusals called blocked {r[0]}/{r[1]}, landed called clear {l[0]}/{l[1]}", flush=True)
    print(f"all: sight refusals called blocked {total_r[0]}/{total_r[1]} ({total_r[0] / max(total_r[1], 1):.1%}), "
          f"landed called clear {total_l[0]}/{total_l[1]} ({total_l[0] / max(total_l[1], 1):.1%})")


if __name__ == "__main__":
    main()
