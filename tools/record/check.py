#!/usr/bin/env python3
"""Holds wbrec.py to the C++ writer: wb_selftest writes a recording of known
values, and every one of them must come back.

    check.py <path of wb_selftest>
"""
import os
import subprocess
import sys
import tempfile

import wbrec

ME, WOLF, PET = 7, 0xF130000123000001, 0xF140000123000009

with tempfile.TemporaryDirectory() as folder:
    path = os.path.join(folder, "sample.wbrec")
    subprocess.run([sys.argv[1]], env={**os.environ, "WB_RECORD_SAMPLE": path}, check=True)
    rec = wbrec.load(path)
    with open(path, "rb") as f:
        whole = f.read()
    # Cut short, it still loads; what is lost is the last chunk. Other bytes are refused.
    with open(path, "wb") as f:
        f.write(whole[:-1])
    assert len(wbrec.load(path).obs) == 0
    with open(path, "wb") as f:
        f.write(b"x" + whole[1:])
    try:
        wbrec.load(path)
        raise SystemExit("a file that is no recording was accepted")
    except ValueError:
        pass

assert rec.header["class"] == 1 and rec.header["character"] == "Test"
assert rec.obs["tick"].tolist() == [1, 2, 3] and rec.obs["health"].tolist() == [60, 59, 58]
assert rec.time_ms.tolist() == [1250, 1500, 1750]
assert rec.obs["guid"].tolist() == [ME] * 3 and rec.obs["unit_count"].tolist() == [1] * 3
assert rec.obs["units"]["guid"][:, 0].tolist() == [WOLF] * 3 and rec.obs["units"]["distance"][0, 0] == 12.5
s = rec.senses
assert s["combo_points"].tolist() == [4] * 3 and s["combo_target"][0] == WOLF and s["pet"][0] == PET
assert s["channel_spell"][0] == 740
assert s["states"]["id"][0, :3].tolist() == [1581, 2338, 0] and s["states"]["value"][:, 1].tolist() == [0, 1, 2]
cast, move = rec.actions
assert (cast["kind"], cast["spell"], cast["guid"], cast["tag"], cast["tick"]) == (wbrec.CAST, 78, WOLF, 5, 0)
assert cast["origin"] == wbrec.IN_TICK and move["origin"] == wbrec.BETWEEN_TICKS
assert move["kind"] == wbrec.MOVE_TO and move["x"] == 1.5 and move["result"] == 0 and rec.why == ["", "no path"]
press, = rec.final_presses()
assert press["id"] == cast["result"] and press["fail_reason"] == 97 and wbrec.STAGES[press["stage"]] == "failed"
assert press["resolved_ms"] - press["pressed_ms"] == 40
hit, = rec.combat
assert hit["amount"] == 17 and hit["source"] == PET and hit["who"] == 2
death, = rec.deaths
assert death["guid"] == PET and not death["player"]
assert [x["ended"] for x in rec.scores] == [False, True] and rec.scores[1]["winner"] == "alliance"
assert len(rec.scores[1]["players"]) == 2 and rec.scores[0]["players"][0]["objectives"] == (1, 2)
assert rec.policies[0][1] == "brain=lua:test.lua" and rec.end == "test over"
print("wbrec.py reads back what wb wrote")
