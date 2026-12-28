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
crew = {"Dungeons": ["Dan", "Dot"], "At work": ["Mae", "Moe", "Max"]}                  # a segment: nobody new but its people
assert c.segment(crew, 1200 * 5 + 10) == "At work" and c.segment(crew, 1200 * 5 + 300) is None
assert c.segment({"At work": ["Mae"]}, 1200 * 5 + 10) is None                          # too few to make one of
assert names(c.show(crew, held=["Dan"], only="At work"))["Dungeons"] == ["Dan"] and names(c.show(crew, held=["Dan"], only="At work"))["At work"] == ["Mae", "Moe", "Max"]
assert names(c.show(crew, ["Ann"], by=by, only="At work"))["Rare moments"] == ["Ann"]   # what is rare comes first
assert plain["soon"] == [] and c.show(lists, soon=["Eve"])["soon"] == ["Eve"]
assert all(0 < r["weight"] <= 100 for r in first["shares"])         # the stream refuses the whole list otherwise
print("all checks pass")

# What a person announces: in its time only, the stronger of it and the policy's own word, an odd file changes nothing.
import json, tempfile
with tempfile.TemporaryDirectory() as d:
    f = os.path.join(d, "events.json")
    json.dump({"Ann": {"show": "journey", "from": 10, "until": 20}, "Bob": {"show": "journey", "until": 20}, "Cid": {"show": "nonsense", "until": 99}, "Dan": 3}, open(f, "w"))
    def told(at, path=f):
        rows = [dict(character="Ann"), dict(character="Bob", show="fishing"), dict(character="Cid"), dict(character="Dan")]
        c.announce(rows, path, at)
        return [r.get("show") for r in rows]
    assert told(15) == ["journey", "journey", "nonsense", None]      # a kind nobody named before is worth a look too (SHOWN_OTHER)
    assert told(5) == [None, "journey", "nonsense", None] and told(20) == [None, "fishing", "nonsense", None]
    farewell = [dict(character="Bob", show="farewell")]
    c.announce(farewell, f, 15)
    assert farewell[0]["show"] == "farewell"                          # nothing a person announces hides a farewell
    assert told(15, "") == told(15, f + "x") == [None, "fishing", None, None]
assert c.rare({"Ann": row("journey"), "Bob": row("fishing")}, {}) == ["Bob"] and c.rare({"Ann": row("journey")}, {}) == ["Ann"]

# An announced event: a place, people or both, in its time. It is due again after a while, and does not fill the shares.
with tempfile.TemporaryDirectory() as d:
    f = os.path.join(d, "events.json")
    def guest(i, x, **more):
        return dict({"character": "G" + "abcdefghijklmnopqrstuvwxyz"[i], "guid": i + 1, "session": "s", "map": 0, "position": [x, 0.0, 5.0], "scene": "solo-%d" % i,
                     "scene_kind": "solo", "health": 100, "in_combat": "no"}, **more)
    def there(entry, at=15):
        json.dump({"Odd": {"until": 99, "place": 3}, "Fair": dict({"from": 10, "until": 20}, **entry)}, open(f, "w"))
        rows = [guest(i, 10.0 * i) for i in range(20)]
        c.announce(rows, f, at)
        assert all((r.get("show") == "event") == (r.get("event") == "Fair") for r in rows)
        return [r["character"] for r in rows if r.get("event")]
    square = {"map": 0, "x": 0, "y": 0, "yards": 25}
    assert there({"place": square}) == ["Ga", "Gb", "Gc"] and there({"place": square}, 25) == []
    assert there({"who": ["Gb", "Gt", "Nobody"]}) == ["Gb", "Gt"]
    assert there({"place": square, "who": ["Gb", "Gt"]}) == ["Gb"]
    assert there({"place": dict(square, map=1)}) == there({"place": {"map": 0}}) == there({"who": "Gb"}) == []

    json.dump({"Fair": {"until": 9999, "place": dict(square, yards=500), "again": 100}}, open(f, "w"))
    r = c.Rank()
    def look(now, air=(), **more):
        rows = [guest(i, 10.0 * i, **(more if i == 7 else {})) for i in range(20)]
        c.announce(rows, f, now)
        r.learn(rows, now)
        r.on_program([str(x["guid"]) for x in rows if x["character"] in air], rows, now)
        lists, by = r.choose(rows, now, air)
        return c.rare(by, r.shown, {}, r.events, now), lists, r.soon
    first, lists, soon = look(1000)
    assert len(first) == c.EVENT_NAMES and sum(map(len, lists.values())) == 1 and len(soon) == c.EVENT_NAMES - 1
    one = first[0]
    first, lists, _ = look(1004, [one])
    assert first == [] and one in lists["Out in the world"]           # it has its camera: the others are offered again
    assert look(1050)[0] == [] and one not in look(1104)[0] and len(look(1104)[0]) == c.EVENT_NAMES   # another turn, other people
    for now in range(1108, 1200, 4):
        first = look(now, in_combat="yes")[0]
    assert "Gh" in first and "Gh" in look(1200, ["Gh"], in_combat="yes")[1]["Out in the world"]       # who fights leads
print("events ok")

# Kinds of maps from the game's own table, and what it does not know from the character's word.
import struct
with tempfile.TemporaryDirectory() as d:
    f = os.path.join(d, "Map.dbc")
    rows = [(566, 0, 3), (409, 0, 2), (189, 0, 1), (571, 0, 0)]
    open(f, "wb").write(b"WDBC" + struct.pack("<4I", len(rows), 3, 12, 1) + b"".join(struct.pack("<3I", *r) for r in rows) + b"\0")
    maps, c.MAPS = c.MAPS, c.read_maps(f)
    share = lambda m, kind="": c.share_of({"map": m, "scene_kind": kind})
    assert [share(566), share(409), share(189), share(571)] == ["Battlegrounds", "Raids", "Dungeons", "Fights in the world"]
    assert share(9999, "battleground") == "Battlegrounds" and share(9999) == "Fights in the world"
    assert c.read_maps(os.path.join(d, "none")) == {}
    c.MAPS = maps
    # Priorities change while it runs; what does not fit is left as it was.
    t = os.path.join(d, "tuning.json")
    before = c.SHARES, c.HALF, c.SHOWN
    json.dump({"SHARES": {"Battlegrounds": [30, 6, 3], "Nowhere": [1, 1, 1]}, "HALF": "long", "SHOWN": {"wedding": 110}}, open(t, "w"))
    at = c.tune(t, None)
    assert c.SHARES["Battlegrounds"] == (30, 6, 3) and "Nowhere" not in c.SHARES and c.HALF == before[1]
    assert c.announced("wedding") == 110 and c.announced("something new") == c.SHOWN_OTHER and c.announced(None) == 0
    assert c.tune(t, at) == at and c.tune(os.path.join(d, "none"), None) is None
    c.SHARES, c.HALF, c.SHOWN = before
print("maps and tuning ok")

# Who comes next: the best that are not on offer, never one who is, and no more than SOON.
r = c.Rank()
r.worth = lambda row, now: (row["score"], "Raids")
rows = [dict(character="N%02d" % i, scene="s%d" % i, map=1, guid=i, score=40 + 3 * i) for i in range(60)]
lists, _ = r.choose(rows, 1000)
offered = {n for names in lists.values() for n in names}
assert len(offered) == c.SHARES["Raids"][1] and len(r.soon) == c.SOON and not offered & set(r.soon)
c.SOON = 0
r.choose(rows, 1000)
assert r.soon == []
print("next ones pass")

# A shot that somebody asked for has a length of its own; other rare ones get the stream's.
by = {n: (dict(character=n, show=kind), c.SHOWN[kind], "Dungeons") for n, kind in (("Ann", "feature"), ("Bob", "fishing"))}
top = lambda **k: c.show({}, by=by, **k)["shares"][0]
assert top(first=["Ann"])["hold"] == {"Ann": 45} and top(held=["Ann", "Bob"])["hold"] == {"Ann": 45}
assert "hold" not in top(first=["Bob"])
print("lengths pass")

# Quiet work has a share of its own: it never won against those on the road. What is rare stays where it was.
def soul(name, guid, **more):
    return dict(dict(character=name, guid=guid, map=0, position=[guid * 900.0, 0, 0], session="s", scene="x%d" % guid, scene_kind="", health=9, max_health=9,
                     in_combat="no", units_in_view=30, players_in_view=6), **more)
crowd = [soul("Walker%d" % i, 100 + i) for i in range(20)]
work = [soul("Herb", 1, show="herbs"), soul("Skin", 2, show="skinning"), soul("Cook", 3, show="crafting"), soul("Ale", 4, show="tavern"), soul("Angler", 5, show="fishing")]
r = c.Rank()
for t in range(0, 90, 3):
    for w in crowd:
        w["position"] = [w["position"][0] + 20, 0, 0]
    r.learn(crowd + work, 1000.0 + t)
lists, by = r.choose(crowd + work, 1090.0)
assert set(lists["At work"]) == {"Herb", "Skin", "Cook", "Ale"} and by["Angler"][2] == "Out in the world", lists
assert len(lists["Out in the world"]) == c.SHARES["Out in the world"][1]      # and nobody on the road lost a place
print("quiet work passes")


# Whoever turns to and fro is not shown; one that says nothing, or little, is.
said = []
rows = [{"character": "Spinner", "about_turns_10s": 40}, {"character": "Fighter", "about_turns_10s": 8}, {"character": "Old"},
        {"character": "Odd", "about_turns_10s": "many"}]
kept = [r["character"] for r in c.steady(rows, told=lambda *a, **k: said.append(a))]
assert kept == ["Fighter", "Old", "Odd"], kept
assert len(said) == 1 and "Spinner" in said[0], said
print("ok   a spinning character is left out and named")
