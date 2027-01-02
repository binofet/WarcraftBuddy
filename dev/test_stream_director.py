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
sd.BOSSES.add(11946)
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
sd.SETTINGS["weights"]["party"], was = -1000, sd.SETTINGS["weights"]["party"]    # without a boss a party's pictures come by their own weight only
assert run([dict(r, boss=0) for r in g])[1][0].layout == "one"
sd.SETTINGS["weights"]["party"] = was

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

# A focus: the picture goes to a named thing, leaves for the rest of the world, and is back at once when a boss is pulled.
sd.SETTINGS["segments"]["every"] = 1e9
F = sd.SETTINGS["focus"]
F.update({"every": 200, "soon": 20, "for": [30, 80]})
raid = [one(n, 50 + i, map=249, x=i, fight=False, group="r", scene="raid", scene_kind="raid", still_ms=0) for i, n in enumerate(["Tank", "Mend", "Hit", "Hot", "Cut", "Low"])]
world = [one(n, 70 + i, x=9000 * i, target=MOB(3, i)) for i, n in enumerate(["Ola", "Pia", "Quy", "Rex", "Sol", "Tyr", "Una"])]
notes = {"The Lair": {"who": [r["character"] for r in raid], "from": 0}, "Old one": {"who": ["Ola"], "until": 5}, "again": 3}
d, log = sd.Director(sd.Places("/nowhere")), []
for i in range(150):
    t = 10000 + 4 * i
    boss = 70 <= i < 100                                        # he is pulled 280 s after the start and falls 120 s later
    for k, r in enumerate(raid):
        r.update(in_combat="yes" if boss else "no", target=MOB(99, 1) if boss else 0, boss=99 if boss else 0, combat_ago_ms=0 if boss else -1)
        r.pop("boss_left", None)
        if boss:
            r.update(boss_left=1 - (i - 69) / 31, boss_name="Old Drake")
            r["damage_taken"] += 900 if k == 0 else 0
            r["healing_done"] += 800 if k == 1 else 0
            r["damage_done"] += 100 * k if k > 1 else 0
    d.announce(notes, t)
    d.learn(raid + world, t)
    does = d.step() if i >= 4 else None
    if does and does[0] == "cut":
        d.cut(does[1])
        log.append((4 * i, d.visit is not None, does[1], does[2], d.sentence(does[1])))
there = lambda n: n in notes["The Lair"]["who"]
assert set(d.focuses) == {"The Lair"}
assert any(there(v.names[0]) for t, _, v, *_ in log if t < 100), log                                   # it goes there,
assert any(not there(v.names[0]) for t, _, v, *_ in log if 100 < t < 280), log                         # leaves,
pulled = [x for x in log if 280 <= x[0] <= 320 and there(x[2].names[0])]
assert pulled and any("Old Drake is pulled" in x[4] for x in pulled), log                              # and is back for the pull
many = next(x[2] for x in log if x[0] >= 280 and there(x[2].names[0]) and len(x[2].names) > 1)
assert many.names[0] == "Tank" and "Mend" in many.names, many                                          # who holds him in the large place
at = lambda t: [x for x in log if x[0] <= t][-1]
assert at(400)[2].layout == "one" and there(at(400)[2].names[0]), log                                  # the fall in full
assert any(not there(v.names[0]) for t, _, v, *_ in log if t > 430), log                               # then the world again
assert max(b[0] - a[0] for a, b in zip(log, log[1:])) <= 90, log                                       # five on air use every client: it still goes on

# He is only out of sight for a while: nobody says that he has fallen. What the raid's own log says is believed.
import json, tempfile
f = sd.Focus("The Lair", notes["The Lair"])
for k, r in enumerate(raid):
    r.update(in_combat="yes", target=MOB(99, 1), boss=99, boss_left=0.9)
f.learn(raid, "Tank", 100)
for r in raid:
    r.update(target=0, in_combat="no")
for t in (110, 114, 118):
    f.learn(raid, "Tank", t)
assert "fallen" not in f.why and not f.finale(118)
with tempfile.NamedTemporaryFile("w", suffix=".log") as g:
    g.write("RAID 1.0 boss down Yesterday\n"); g.flush()
    f.entry = dict(notes["The Lair"], log=g.name)
    f.read(200)
    assert "Yesterday" not in f.why                             # what was said before we came is not news
    g.write("x: RAID 2.0 pulling Old Drake from his door: 0 dead\n"); g.flush()
    f.read(204)
    assert f.why == "Old Drake is waited for" and f.hot > 204 and f.urgent <= 204    # that is no fight yet
    g.write("x: FIGHT BEGINS on Old Drake at 2 yards: healers a 54\n"); g.flush()
    f.read(206)
    assert f.why == "Old Drake is pulled" and f.urgent > 206
    g.write("x: RAID 9.0 boss do"); g.flush()
    f.read(207)
    g.write("wn Old Drake\n"); g.flush()
    f.read(208)
    assert f.why == "Old Drake has fallen" and f.finale(210)
    g.write("x: RAID 9.5 run 7 end The Lair: wipe seconds=398\n"); g.flush()
    f.hot = 0
    f.read(300)
    assert f.news(301) == "the whole raid has fallen" and f.news(331) == ""
    for line, says in (("DG 5.0 wipe: all five down", "the whole party has fallen"), ("DG 6.0 boss down Pyroguard Emberseer", "Pyroguard Emberseer has fallen"),
                       ("DG 7.0 boss down Cannon Master Willey (seen by ann)", "Cannon Master Willey has fallen")):    # a party of five says it in its own words
        g.write("x: " + line + "\n"); g.flush()
        f.hot = f.fell = 0
        f.read(300)
        assert f.why == says, f.why
    f.fell, f.hot, f.why = 0, 330, "the whole raid has fallen"
f.heat(12, "9 of them have fallen", 211)
assert f.why == "the whole raid has fallen"                      # it ended later
f.fell, f.hot = 400, 0
f.heat(30, "Old Drake has fallen", 400, True)
f.heat(60, "9 of them have fallen", 402)
assert f.why == "Old Drake has fallen"
f.fell, f.hot = 0, 0
# Two bosses in sight, and the other one is named: he who is fought counts all the same, once anybody has named him.
two = [dict(raid[0], in_combat="yes", dead="no", health=100, target=MOB(98, 1), boss=97), dict(raid[1], boss=98)]
sd.BOSSES.clear()
assert not sd.on_boss(two[0])
sd.bosses_seen(two)
assert sd.on_boss(two[0]) == 98 and not sd.on_boss(dict(two[0], target=MOB(96, 1)))
assert not sd.on_boss(dict(two[0], boss=0))                       # no living boss in sight: a target kept after his death
sd.BOSSES.add(99)
# After a lost try some keep him as their target while they fight others: that is no pull. After his fall he is no boss any more.
sd.FALLEN.clear()
g = sd.Focus("The Lair", dict(who=["R%d" % i for i in range(5)]))
kept = [one("R%d" % i, 20 + i, target=MOB(99, 1) if i < 2 else MOB(5, 1), boss=99) for i in range(5)]
g.learn(kept, None, 500)
assert not g.boss
g.open = True                                                     # but the log says that he is fought
g.learn(kept, None, 501)
assert g.boss == 99
g.boss, g.open = 0, False
for r in kept:
    r["target"] = MOB(99, 1)
kept[0]["boss_name"] = "Old Drake"
g.learn(kept, None, 502)
del kept[0]["boss_name"]                                          # one look without an answer: his name is known
g.learn(kept, None, 504)
assert g.boss == 99 and g.name == "Old Drake" and g.why == "Old Drake is pulled"
g.fall(506)
assert not sd.on_boss(kept[1])
sd.FALLEN.clear()
# A boss of no rank: our routes name him. He counts while the party goes for him together, not as a target one of them has kept.
routes = sd.route_bosses(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "examples", "brains", "dungeon", "instances.lua"))
assert routes[9816] == "Pyroguard Emberseer" and routes[10429] == "Warchief Rend Blackhand" and sd.route_bosses("/nowhere") == {}
sd.NAMED.update(routes)
five = [one("R%d" % i, 20 + i, target=MOB(9816, 1) if i < 4 else MOB(5, 1), boss=0, group="g") for i in range(5)]
sd.bosses_seen(five)
assert [sd.on_boss(x) for x in five] == [9816] * 4 + [0]
g = sd.Focus("The Spire", dict(who=[x["character"] for x in five]))
g.learn(five, None, 600)
assert g.why == "Pyroguard Emberseer is pulled"
lost = sd.Focus("The Spire", dict(who=[x["character"] for x in five]))
lost.learn([dict(x, dead="yes") if i > 1 else x for i, x in enumerate(five)], None, 600)
assert not lost.boss                                            # two of five still stand: that is the end of a try
# A wipe: it is said, for as long as a picture stands at least, and then the picture goes elsewhere and does not come back to the dead.
dead = [dict(x, dead="yes", health=0) for x in five]
lost.began, lost.members = 590, {x["character"] for x in five}
lost.learn(dead, None, 610)
assert lost.lost == 610 and not lost.over(612) and lost.over(610 + sd.SETTINGS["see"]) and not lost.due(9999)
lost.learn([dict(x, target=0, in_combat="no") for x in five], None, 700)
assert lost.lost is None and lost.due(9999)                     # up again: there is something to see
d = sd.Director(sd.Places("/nowhere"))
d.visit = d.focuses["The Spire"] = lost
lost.entry, others, went = dict(who=[x["character"] for x in five]), [one("Ola%s" % c, 80 + i, x=9000 * (i + 1), target=MOB(3, i)) for i, c in enumerate("abcd")], []
for i in range(12):
    d.learn((five if i < 5 else dead) + others, 2000 + 4 * i)
    if i == 4:
        d.cut(d.view("one", ["R0"], "one", "")); lost.began = 2000
    does = d.step() if i > 4 else None
    if does and does[0] == "cut":
        went.append(does[1].names)
        d.cut(does[1])
assert went and not any(n in lost.members for v in went for n in v), went
# Two matches of one battleground look like one: the title says that they are two.
for kind, layout, rows, says in (
        ("around", "four", [(489, 1), (489, 2), (0, 0), (1, 0)], "ROUND-UP: FOUR SCENES, TWO MATCHES OF X489"),
        ("around", "four", [(489, 1), (30, 2), (0, 0), (1, 0)], "ROUND-UP: FOUR DIFFERENT PLACES"),
        ("around", "four", [(1, 0), (30, 2), (0, 0), (1, 0)], "ROUND-UP: FOUR DIFFERENT SCENES"),
        ("aside", "pip", [(489, 1), (489, 2)], "X489, AND MEANWHILE ANOTHER MATCH"),
        ("aside", "pip", [(1, 0), (1, 0)], "X1, AND MEANWHILE ELSEWHERE THERE"),
        ("aside", "pip", [(489, 1), (1, 0)], "X489, AND MEANWHILE X1")):
    d.visit, d.rows = None, {"P%d" % i: one("P%d" % i, i, map=m, bg_instance=b) for i, (m, b) in enumerate(rows)}
    d.places.name = lambda r: "x%d" % r["map"]
    assert d.title(sd.View(layout, list(d.rows), 0, "", {}, [], "", kind, 0)) == says, d.title(sd.View(layout, list(d.rows), 0, "", {}, [], "", kind, 0))
g.left, g.stayed = 599, 90                                       # we have only just gone: back at once
assert g.due(600)
for x in five[1:]:
    x["target"] = MOB(5, 2)
sd.bosses_seen(five)
assert not any(map(sd.on_boss, five))
sd.NAMED.clear()
f.boss, f.name = 7, "Old Drake"
for low, says in ((None, "against Old Drake"), (0.9, "against Old Drake"), (0.6, "Old Drake is below three quarters"), (0.4, "Old Drake is below half"), (0.22, "Old Drake is below a quarter")):
    f.low = low
    assert f.news(400) == says
# The title follows while the picture stands, once for each change, and not when the other one is back.
class Told(sd.Stage):
    def data(self, **what):
        self.sent.append(what)
f.members = {"R1"}
d = sd.Director(sd.Places("/nowhere"))
d.fights, d.now, d.rows, d.visit = {}, 400, {"R1": dict(one("R1", 9), character="R1")}, f
d.on = sd.View("one", ["R1"], 0, "", {}, [], "Raids", "one", 0)
stage = Told(None, "", None)
stage.sent = []
stage.renew(d); stage.renew(d)
f.low = 0.1
f.heat(30, "Old Drake has fallen", 400, True)
stage.renew(d)
assert [x["mode"] for x in stage.sent] == ["THE LAIR: OLD DRAKE IS BELOW A QUARTER", "THE LAIR: OLD DRAKE HAS FALLEN"], stage.sent
print("focus passes")

# The stage: the switcher's own layouts, words and frames for the page, a roll call in one order; against made-up sockets.
import socket, threading
heard = {"line": [], "page": []}
def serve(path, which, answer):
    s = socket.socket(socket.AF_UNIX); s.bind(path); s.listen()
    def talk():
        c, _ = s.accept()
        for l in c.makefile():
            heard[which].append(l.strip())
            c.sendall((json.dumps(answer(l.split())) + "\n").encode())
    threading.Thread(target=talk, daemon=True).start()
air = {}
def switch(w):
    if w[0] == "layout":
        air["places"] = [{"name": n, "next": None} for n in w[2:]]
    return dict(layouts={"duel": [[0, 0, .5, 1], [.5, 0, .5, 1]], "one": [[0, 0, 1, 1]], "mypip": [[0, 0, 1, 1], [.6, .5, .3, .3]]}, auto=w != ["held"], by="agent", scene=None, places=air.get("places", []))
with tempfile.TemporaryDirectory() as t:
    serve(t + "/line", "line", switch); serve(t + "/page", "page", lambda w: {})
    sw = sd.Switcher(t + "/line"); stage = sd.Stage(sw, t + "/page")
    assert not sw.held()                                        # automatic is on: the picture is ours, whoever had it last
    sd.SETTINGS["stage"]["frames"] = True
    orc, man = one("Orc", 90, race="Orc", target=91), one("Man", 91, race="Human", target=90, x=9)
    d, cuts = run([man, orc])
    v = next(v for v in [d.on, *d.views()] if v.kind == "sides")
    assert v.names == ("Orc", "Man")                            # the Horde on the left
    stage.show(v, d, False)
    assert "layout duel Orc Man" in heard["line"] and heard["line"][0] == "as director", heard
    page = json.loads(heard["page"][-1])["json"]
    assert page["vs"] and page["frames"] == [] and page["mode"].startswith("HORDE AGAINST ALLIANCE"), page
    stage.show(v._replace(layout="pip", kind="aside"), d, False)
    page = json.loads(heard["page"][-1])["json"]
    assert "layout mypip Orc Man" in heard["line"] and page["frames"] == [[.6, .5, .3, .3]] and not page["vs"], page
    sd.SETTINGS["stage"]["great_cut"] = "burn.glsl 900"
    stage.show(v, d, True)
    cuts = [l.split()[0] if l.startswith("layout") else l for l in heard["line"] if l.startswith(("transition", "layout"))][-3:]
    assert cuts == ["transition burn.glsl 900", "layout", "transition cut 0"], cuts    # the switcher keeps a transition: the next order, whoever gives it, is a plain cut again
    many = [one("P%d" % i, 200 + i, x=9000 * i, target=MOB(3, i)) for i in range(9)]
    sd.SETTINGS["segments"].update(every=60, first=30, subjects=[dict(title="Roll call", roll=2, many=6)])
    d = sd.Director(sd.Places("/nowhere"))
    rolled = []
    for i in range(60):
        d.learn(many, 9000 + 4 * i)
        does = d.step() if i >= 4 else None
        if does and does[0] == "cut":
            if does[1].kind == "roll":
                stage.show(does[1], d, False)
                rolled.append(4 * i)
            d.cut(does[1])
    said = [l for l in heard["line"] if l.startswith("roll 2 ")]
    assert said and len(set(said[0].split()[2:])) == 6 and len(rolled) >= 2, (rolled, said)
    d.lost = {"P1", "P2"}
    d.learn(many, 9000 + 4 * 60)
    assert not [v for v in d.views() if set(v.names) & d.lost - set(d.on.names)]    # whom the switcher could not load: the next one is taken
print("stage passes")

# One of four falls: the other three go on. When half of them have, the picture ends.
d = sd.Director(sd.Places("/nowhere"))
four = [one("Q%d" % i, 300 + i, x=9000 * i, target=MOB(3, i)) for i in range(4)]
for i in range(4):
    d.learn(four, 500 + 4 * i)
d.cut(d.view("four", [r["character"] for r in four], "around", ""))
four[2].update(dead="yes")
d.learn(four, 520)
assert not d.spoiled()
four[1].update(dead="yes")
d.learn(four, 524)
assert "has fallen" in d.spoiled()
print("falls pass")

# The backup's seat: hands off while the other one gives orders, its turn after the silence, an empty picture filled at once,
# a click is respected, and what is put back after a restart is no order.
class Air:                                                      # a switcher made up of its status
    def __init__(self):
        self.state, self.lines = dict(layout="one", places=[{"name": "Ann"}], by="agent", auto=False), []
    def status(self):
        return self.state
    held = sd.Switcher.held
    names = sd.Switcher.names
    def say(self, line):
        self.lines.append(line)
        if line == "auto on":
            self.state["auto"] = True
        return self.state
with tempfile.TemporaryDirectory() as t:
    pause, a = t + "/pause", Air()
    ago = lambda s: (open(pause, "a").close(), os.utime(pause, (sd.time.time() - s,) * 2))
    seat = sd.Seat(a, pause)
    ago(5)
    assert seat.look() == "taken" and not a.lines
    ago(599)
    assert seat.look() == "taken" and not a.lines
    ago(601)
    assert seat.look() == "mine" and a.lines == ["auto on"] and seat.mine
    ago(1)                                                      # it is back
    a.state.update(auto=False)
    assert seat.look() == "taken"
    stage = sd.Stage(a, "", seat)
    before = list(a.lines)
    assert stage.show(None, None, False) is False and a.lines == before    # back between our look and our order: not a word
    a.state.update(places=[{"name": None}])
    assert seat.look() == "taken" and seat.look() == "empty"    # after a restart nobody is in the picture
    a.state.update(places=[{"name": "Ann"}], auto=False)        # put back
    assert seat.look() == "taken"
    ago(700)
    assert seat.look() == "mine"
    a.state.update(places=[{"name": "Bob"}], by="click", auto=False)
    assert seat.look() == "taken" and seat.look() == "taken"    # a click on the page while nobody else directs
    seat.since -= 700
    assert seat.look() == "mine"
    os.unlink(pause)
    a.state.update(auto=False)
    assert sd.Seat(a, pause).look() == "mine"                   # started anew while a picture stands and nobody has given an order for long
    a.state.update(auto=False)
    assert sd.Seat(a).look() == "taken"                         # without a file: as before, until "auto on"
# Meanwhile it counts what the other one shows, and says what it would do.
people = [one("R%d" % i, 400 + i, x=9000 * i, target=MOB(3, i)) for i in range(8)]
d = sd.Director(sd.Places("/nowhere"))
for i in range(6):
    d.learn(people, 700 + 4 * i)
    d.look_on(["R3"])
h = json.loads(json.dumps(d.hints()))
assert h["on"] == ["R3"] and h["over"] == "" and h["next"] and all("R3" not in x["names"] or len(x["names"]) > 1 for x in h["next"]) and h["next"][0]["header"], h
people[3].update(dead="yes")
d.learn(people, 724)
assert d.hints()["over"] == "R3 has fallen"
assert d.hints()["first"] is None
# The studio has no character in it and is not over for that: this sent the director away from it after 15 seconds (30 December).
d.look_on(["studio"], {"studio": {"here": True}})
assert d.hints()["over"] == "" and d.hints()["on"] == [] and d.hints()["next"]
d.look_on([], {"studio": {"here": True}})
assert d.hints()["over"] == "nobody is in the picture"
d.look_on(["R3", "studio"], {"studio": {"here": True}})
assert d.hints()["over"] == "R3 has fallen"
# Five of one party are on air, on every client there is: the hints name the best elsewhere, and which of the five to take alone first.
walk = [one("W%s" % c, 450 + i, map=36, x=i, target=MOB(77, 1), group="w", scene="w", scene_kind="dungeon") for i, c in enumerate("abcde")]
d = sd.Director(sd.Places("/nowhere"))
for i in range(6):
    d.learn(people[:3] + people[4:] + walk, 800 + 4 * i)
    d.look_on([r["character"] for r in walk])
h = d.hints()
assert len(h["on"]) == sd.SETTINGS["clients"] and h["first"]["names"][0] in h["on"] and h["next"] and all(n[0] == "R" for x in h["next"] for n in x["names"]), h
assert all(set(v.names) <= set(h["on"]) for v in d.views())     # its own next picture stays one it can load
print("seat passes")
