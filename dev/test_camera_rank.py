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
def seen(show): return [dict(character="Ann", show=show)]
one = c.scenes(seen("fishing"), None, 100)                          # on before this program began: no second turn for it
assert c.rare(by, {"Ann": 50, "Bob": 50}, one) == []
assert c.scenes([], one, 104) == one                                # no answer for once: still the same scene
two = c.scenes(seen("fishing"), c.scenes(seen(None), one, 108), 112)
assert two == {"Ann": ("fishing", 112)} and c.scenes(seen("fishing"), two, 116) == two
assert c.rare(by, {"Ann": 50, "Bob": 50}, two) == ["Ann"]           # a new trip is a new scene
assert c.rare(by, {"Ann": 120, "Bob": 50}, two) == []               # and that one is shown once too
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

# What a person announces: in its time only, the policy's own word first, an odd file changes nothing.
import json, tempfile
with tempfile.TemporaryDirectory() as d:
    f = os.path.join(d, "events.json")
    json.dump({"Ann": {"show": "journey", "from": 10, "until": 20}, "Bob": {"show": "journey", "until": 20}, "Cid": {"show": "nonsense", "until": 99}, "Dan": 3}, open(f, "w"))
    def told(at, path=f):
        rows = [dict(character="Ann"), dict(character="Bob", show="fishing"), dict(character="Cid"), dict(character="Dan")]
        c.announce(rows, path, at)
        return [r.get("show") for r in rows]
    assert told(15) == ["journey", "fishing", None, None]
    assert told(5) == told(20) == told(15, "") == told(15, f + "x") == [None, "fishing", None, None]
assert c.rare({"Ann": row("journey"), "Bob": row("fishing")}, {}) == ["Bob"] and c.rare({"Ann": row("journey")}, {}) == ["Ann"]
