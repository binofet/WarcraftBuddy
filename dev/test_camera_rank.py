#!/usr/bin/env python3
"""The rule for rare scenes in tools/camera_rank.py."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
import camera_rank as c

def row(show=None): return ({"show": show} if show else {}, c.SHOWN.get(show, 50), "Out in the world")
by = {"Ann": row("fishing"), "Bob": row("fishing"), "Cid": row()}
assert c.rare(by, {}) == ["Ann", "Bob"]                             # on, and never shown
assert c.rare(by, {"Ann": 1}) == ["Bob"]                            # each jumps the queue once
assert c.rare(by, {"Ann": 1, "Bob": 1}) == []
assert c.rare(dict(by, Eve=row("birth")), {}) == ["Eve"]            # the more pressing kind alone
assert c.rare({"Ann": ({"show": "fishing"}, 0, "Dungeons")}, {}) == []           # worth nothing now: dead, or no camera opens
lists = {"Dungeons": ["Dan", "Dot"], "Out in the world": ["Cid", "Ann"]}
plain, first = c.show(lists), c.show(lists, ["Ann"], ["Dan"], by)
names = lambda d: {r["name"]: r["names"] for r in d["shares"]}
assert names(plain)["Dungeons"] == ["Dan", "Dot"] and names(plain)["Out in the world"] == ["Cid", "Ann"]
assert "Rare moments" not in names(plain)
assert names(first)["Rare moments"] == ["Ann"] and names(first)["Dungeons"] == ["Dan"] and names(first)["Out in the world"] == []
ready = c.show(lists, [], ["Ann", "Dan"], by)                       # it has a camera, not yet the air: the others are offered again
assert names(ready)["Rare moments"] == ["Ann"] and names(ready)["Dungeons"] == ["Dan", "Dot"] and names(ready)["Out in the world"] == ["Cid"]
assert all(0 < r["weight"] <= 100 for r in first["shares"])         # the stream refuses the whole list otherwise
print("all checks pass")
