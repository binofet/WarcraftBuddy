#!/usr/bin/env python3
"""The rule for rare scenes in tools/camera_rank.py."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
import camera_rank as c

def row(show=None): return ({"show": show} if show else {}, c.SHOWN.get(show, 50), "Out in the world")
by = {"Ann": row("fishing"), "Bob": row("fishing"), "Cid": row()}
assert c.rare(by, {}, 5000) == ["Ann", "Bob"]                       # on, and never shown
assert c.rare(by, {"Ann": 4900}, 5000) == []                        # one angler had a camera just now: no other jumps
assert c.rare(by, {"Ann": 4300}, 5000) == ["Bob"]                   # after ten minutes the next one may
assert c.rare(dict(by, Eve=row("birth")), {"Ann": 4900}, 5000) == ["Eve"]
assert c.rare({"Ann": ({"show": "fishing"}, 0, "Dungeons")}, {}, 5000) == []     # worth nothing now: dead, or no camera opens
lists = {"Dungeons": ["Dan", "Dot"], "Out in the world": ["Cid", "Ann"]}
plain, first = c.show(lists), c.show(lists, ["Ann"], ["Dan"])
names = lambda d: {r["name"]: r["names"] for r in d["shares"]}
assert names(plain)["Dungeons"] == ["Dan", "Dot"] and names(plain)["Out in the world"] == ["Cid", "Ann"]
assert names(first)["Dungeons"] == ["Dan"] and names(first)["Out in the world"] == ["Ann"]
assert all(0 < r["weight"] <= 100 for r in first["shares"])         # the stream refuses the whole list otherwise
print("all checks pass")
