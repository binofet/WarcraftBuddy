#!/usr/bin/env python3
"""tools/stream_director.py: who is in one fight, and which layout that asks for. Made-up people, no world needed."""
import os, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import stream_director as sd, camera_rank as cr

cr.MAPS.update({0: 0, 36: 1, 489: 3})
sd.read_settings(os.path.join(ROOT, "tools", "stream-director.json"))
W = sd.SETTINGS["weights"]


def one(name, guid, map=0, x=0, target=0, fight=True, **more):
    r = dict(character=name, guid=guid, session="s%d" % guid, level=60, race="Orc", map=map, position=[x, 0, 0], scene="solo-%d" % guid, scene_kind="solo",
             health=900, max_health=1000, dead="no", ghost="no", in_combat="yes" if fight else "no", target=target, damage_done=0, healing_done=0,
             damage_taken=0, seen_combat_events=0, combat_ago_ms=0 if fight else -1, players_in_view=6, units_in_view=9, still_ms=0, boss=0, show="", fishing="no")
    r["class"] = "Warrior"
    r.update(more)
    return r


MOB = lambda entry, n: 0xF130 << 48 | entry << 24 | n
names = lambda fights: sorted(sorted(f.rows) for f in fights)

# Who is in the same fight: the same foe, each other, or one mends the other. Elsewhere on another map is another fight.
a, b, c = one("Ann", 1, target=MOB(7, 1)), one("Bob", 2, target=MOB(7, 1)), one("Cid", 3, target=2)
far, idle = one("Dan", 4, map=36, target=MOB(7, 1)), one("Eve", 5, target=MOB(7, 1), fight=False)
assert names(sd.fights([a, b, c, far, idle])) == [["Ann", "Bob", "Cid"], ["Dan"]]
grp = [one("Fay", 6, map=36, target=MOB(8, 1), group="g"), one("Gil", 7, map=36, target=MOB(9, 2), group="g")]
assert names(sd.fights(grp)) == [["Fay", "Gil"]]                    # one dungeon group, two foes: one fight
assert names(sd.fights([dict(r, map=0) for r in grp])) == [["Fay"], ["Gil"]]    # in the open world a group may be far apart

# A boss is one that is fought, not a dummy or a king who stands in sight.
assert sd.on_boss(one("Ann", 1, target=MOB(11946, 1), boss=11946)) == 11946
assert sd.on_boss(one("Ann", 1, target=MOB(7, 1), boss=31146)) == 0 and sd.on_boss(one("Ann", 1, target=5, boss=5)) == 0


def run(rows, looks=8, d=None, at=1000.0):
    """The same scene looked at so often, everybody dealing blows; every cut on the way."""
    d, cuts = d or sd.Director(sd.Places("/nowhere")), []
    for i in range(looks):
        for r in rows:
            if r["in_combat"] == "yes":
                r["seen_combat_events"] += 40
                r["damage_done"] += r.get("hits", 100)
                r["damage_taken"] += r.get("takes", 10)
                r["healing_done"] += r.get("mends", 0)
        d.learn(rows, at + 4 * i)
        does = d.step() if i >= 4 else None
        if does and does[0] == "cut":
            d.cut(does[1])
            cuts.append(does[1])
    return d, cuts


# Two who go for each other, one from each side: split, one place each.
d, cuts = run([one("Ann", 1, target=2, race="Orc"), one("Bob", 2, target=1, race="Human")])
assert cuts[0].layout == "split" and set(cuts[0].names) == {"Ann", "Bob"} and cuts[0].kind == "sides", cuts

# A shot from far off is no duel to look at.
d, cuts = run([one("Ann", 1, target=2, race="Orc"), one("Bob", 2, x=60, target=1, race="Human")])
assert cuts[0].layout == "one", cuts

# A dungeon group at a boss: four, who holds first, then who mends, then the worst hurt. At anything less, one picture.
g = [one(n, i, map=36, target=MOB(7, 1), boss=7, group="g", scene="group-g", scene_kind="group", **k) for i, (n, k) in enumerate(
    dict(Tom=dict(takes=900), Ida=dict(mends=800, hits=0), Low=dict(health=200), Max=dict(hits=700), Kit={}).items(), 1)]
d, cuts = run(g)
assert cuts[0].layout == "four" and cuts[0].names[:3] == ("Tom", "Ida", "Low") and "Max" in cuts[0].names, cuts
assert cuts[0].roles["Ida"].startswith("mends")
assert run([dict(r, boss=0) for r in g])[1][0].layout == "one"

# Somebody on air falls: seen for a moment, then the picture changes, though its least time is not over.
rows = g + [one("Zoe", 9, x=9000, target=MOB(3, 3))]
d, cuts = run(rows, 6)
since, on = d.since, d.on
g[0].update(dead="yes", health=0, in_combat="no")
assert on.names[0] == "Tom"
d.now += 4; d.learn(rows, since + 4)
assert not d.step() or d.step()[0] != "cut"
d.learn(rows, since + sd.SETTINGS["see"])
assert d.step()[0] == "cut" and "fallen" in d.step()[2]

# Beside a main thing that goes on, something that has just begun elsewhere: a small picture, and only news.
main, new = one("Ann", 1, target=MOB(7, 1)), one("Bob", 2, x=9000, fight=False, still_ms=60000)
d, cuts = run([main, new], 9)
assert cuts[0].names == ("Ann",)
assert not [v for v in d.views() if v.layout == "pip"]
new.update(in_combat="yes", combat_ago_ms=0, target=MOB(3, 3), still_ms=0)
d, _ = run([main, new], 4, d, d.now + 4)
assert [v.names for v in d.views() if v.layout == "pip"] == [("Ann", "Bob")], d.views()

# The two change places once, not to and fro.
d.cut(next(v for v in d.views() if v.layout == "pip"))
new["show"] = "fishing"; new["in_combat"] = "no"
for _ in range(8):
    d.learn([main, new], d.now + 4)
    swaps = [v for v in d.views() if v.kind == "swap"]
    if swaps:
        break
    main.update(in_combat="no", combat_ago_ms=-1)
assert swaps and swaps[0].names == ("Bob", "Ann")
d.cut(swaps[0])
main.update(show="birth")
for _ in range(3):
    d.learn([main, new], d.now + 4)
    assert not [v for v in d.views() if v.kind == "swap"]

# A match in which nobody fights any more: the scoreboard is before every picture.
bg = dict(map=489, scene="bg-1", scene_kind="battleground", bg_instance=1)
two = [one("Ann", 1, target=2, bg_team="horde", **bg), one("Bob", 2, target=1, bg_team="alliance", **bg)]
d2, cuts = run(two, 6)
assert not d2.spoiled()
for r in two:
    r["in_combat"] = "no"
d2.learn(two, d2.now + 4)
assert "match is over" in d2.spoiled() and not d2.views()

# Nobody comes on for whom no client is free, and a settings file that is broken changes nothing.
assert all(len(set(v.names) - set(d.on.names)) <= sd.SETTINGS["clients"] - len(d.on.names) for v in d.views())
before = dict(sd.SETTINGS)
sd.read_settings("/nowhere.json")
assert sd.SETTINGS == before
print("all checks pass")

# A segment: once its time has come, several at one subject under its title, one of each kind; then the one who is about to
# arrive, alone; and afterwards the ordinary picture again.
sd.SETTINGS["segments"].update(every=100, first=20, together=[8, 16], alone=[4, 12], subjects=[
    dict(title="Nobody does this", show=["dancing"]), dict(title="At work", show=["mining", "herbs", "skinning", "fishing"], layouts=["four", "split"])])
sd.SETTINGS["segments"]["for"] = 40
work = [one(n, 20 + i, x=5000 * i, fight=False, show=k) for i, (n, k) in enumerate(dict(Mia="mining", Moe="mining", Hal="herbs", Sky="skinning", Fin="fishing").items())]
work[-1].update(still_ms=90000, casts_started=0)
d, cuts = sd.Director(sd.Places("/nowhere")), []
for i in range(60):
    for r in work[:-1]:
        r["position"] = [r["position"][0] + 28, 0, 0]
        r["yards_left"] = 5000
        r["still_ms"], r["casts_started"] = 900, i                                         # what walking looks like from outside
    work[2]["yards_left"] = 14 if i % 3 == 2 else 5000              # Hal is two seconds from a flower now and then
    d.learn(work, 5000 + 4 * i)
    does = d.step() if i >= 4 else None
    if does and does[0] == "cut":
        d.cut(does[1])
        cuts.append((4 * i, does[1]))
seg = [(t, v) for t, v in cuts if v.kind == "segment"]
assert seg[0][1].layout == "four" and len({d.rows[n]["show"] for n in seg[0][1].names}) == 4, cuts
assert d.subject == 1 and seg[0][1].why == "At work"
assert seg[1][1].names == ("Hal",) and "in 2 s" in seg[1][1].why, seg
assert any(v.kind != "segment" for t, v in cuts if t > seg[1][0]), cuts
assert [t for t, v in seg if v.layout == "four" and t > seg[0][0] + 100], cuts     # and again after its time
print("segments pass")
