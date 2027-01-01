#!/usr/bin/env python3
"""dev/birth.py: what it lets through and what it stops at. Needs a C compiler, or RUNNER."""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import birth

tmp = tempfile.mkdtemp()
kept, births = tmp + "/kept", tmp + "/births"
os.mkdir(kept)
configs = tmp + "/accounts"
os.makedirs(configs), os.makedirs(tmp + "/nav/mmaps"), os.makedirs(tmp + "/nav/dbc"), os.makedirs(tmp + "/bare/mmaps")
def config(*lines):
    with open(configs + "/cid.conf", "w") as f: f.write("".join(l + "\n" for l in ("password = hush",) + lines))
def life(name, guid, side="horde"):
    with open("%s/%s.lua" % (kept, name.lower()), "w") as f:
        f.write('return {["lineage"]={["population"]="lifecycle",["life"]={["guid"]="%s",["name"]="%s",["faction"]="%s",["generation"]=0},["record"]={["minutes"]=600}}}' % (guid, name, side))
life("Ann", "00000000000000a1"); life("Bob", "00000000000000b2")
wb = tmp + "/wb"
def online(*names, rc=0, presses="no presses yet"):
    with open(wb, "w") as f:
        f.write("#!/bin/sh\nif [ \"$1\" = ctl ]; then cat <<'E'\n" + presses + "\nE\nexit 0; fi\necho 'CHARACTER STATE'\n" + "".join("echo '%s in_world'\n" % n for n in names) + "exit %d\n" % rc)
    os.chmod(wb, 0o755)
online("Ann")
env = dict(os.environ, KEPT=kept, BIRTHS=births, CONFIGS=configs, WB=wb)
def run(*a): r = subprocess.run([sys.executable, HERE + "/birth.py", *a], capture_output=True, text=True, env=env); return r.returncode, r.stdout + r.stderr
def answer(text):
    with open(tmp + "/answer", "w") as f: f.write(text)
    return tmp + "/answer"
def stops(why, *a):
    rc, out = run(*a)
    assert rc == 1 and "STOP: " in out and why in out, (why, rc, out)

for text, why in (("", "0 lines"), ("rejected by the server (0x32)\n", "0 lines"), ("Cid already exists on this account (guid 2251); nothing was sent\n", "0 lines"),
                  ("created Cid, guid 08CB\n", "0 lines"), ("created Cid, guid 1\ncreated Cid, guid 2\n", "2 lines"), ("created Cid, guid 2251\nUNKNOWN: x\n", "more than that"),
                  ("created Cid, guid 0\n", "no guid"), ("created Cid, guid 161\n", "")):
    stops(why, "prepare", answer(text), "horde")                     # 161 is Ann's own guid, a1
stops("no draft", "place", "Cid")
stops("", "prepare", answer("created Cid, guid 2251\n"), "alliance")  # nobody there to be its parents
rc, out = run("prepare", answer("created Cid, guid 2251\n"), "horde")
assert rc == 0 and "Cid, guid 2251 (00000000000008cb), horde: child of " in out and "Ann" in out and "Bob" in out and "nerve" in out, out
assert not os.path.exists(kept + "/cid.lua")                         # drawn, not born
stops("not drawn twice", "prepare", answer("created Cid, guid 2251\n"), "horde")

draft = births + "/cid.lua"
good = open(draft).read()
def spoiled(text):
    with open(draft, "w") as f: f.write(text)
spoiled(good.replace("00000000000008cb", "00000000000008cc")); stops("the realm said", "place", "Cid")
spoiled(good.replace("00000000000008cb", "00000000000008CB")); stops("the realm said", "place", "Cid")
spoiled(good.replace("-- Cid", "-- Dan")); stops("not Cid's", "place", "Cid")
spoiled(good)
stops("no config", "place", "Cid")
for lines, why in (((), "has no nav_dir"), (("# nav_dir = %s/nav/mmaps" % tmp,), "has no nav_dir"), (("nav_dir =", "x = y"), "has no nav_dir"),
                   (("nav_dir = %s/none" % tmp,), "no maps there"), (("nav_dir = %s/bare/mmaps" % tmp,), "no dbc")):
    config(*lines); stops(why, "place", "Cid")
    assert "hush" not in run("place", "Cid")[1] and not os.path.exists(kept + "/cid.lua")
config("nav_dir = %s/nav/mmaps" % tmp)
online("Ann", "Cid"); stops("logged in already", "place", "Cid")
online("Ann", rc=1); stops("cannot tell", "place", "Cid")
online("Ann")
rc, out = run("place", "Cid")
assert rc == 0 and "placed" in out, out
placed = open(kept + "/cid.lua").read()
assert birth.re.sub(r'\["at"\]=\d+', "", placed) == birth.re.sub(r'\["at"\]=\d+', "", good)
stops("kept file already", "place", "Cid")
assert open(kept + "/cid.lua").read() == placed and sorted(os.listdir(kept)) == ["ann.lua", "bob.lua", "cid.lua"]

P = [("a1", "Ann"), ("b2", "Bob")]
L = lambda *said: ["07:05:18.3 INF Cid: " + s + "\n" for s in said]
load, begins, born = "brain: lua:/x/horde.lua", "lua: lineage: a record begins, level 1.00, money 0", "lua: lineage: born to Ann and Bob, generation 1"
v = lambda *said: birth.verdict(L(*said), "Cid", P)
assert v() is None and v(load) is None and v(load, begins) is None and v(born) is None
assert v(load, begins, born)[0] is True
assert v(load, begins, "lua: errand: train")[0] is False              # nobody's child
assert v(load, "lua: lineage: the birth in our kept file is another's (x, we are y): set aside, a life without parents", begins)[0] is False
assert v(load, begins, "lua: lineage: born to Eve and Bob, generation 1")[0] is False
assert v(load, begins, born, load, begins, "lua: rest")[0] is False    # only the last login counts
assert birth.verdict(["07:05:18.3 INF Dan: lua: could not be written\n"] + L(load, begins, born), "Cid", P)[0] is True
def log(*first):
    with open(tmp + "/log", "w") as f: f.writelines(list(first) + L(load, begins, born.replace("Ann and Bob", " and ".join(n for _, n in birth.re.findall(r'\["guid"\]="([^"]*)",\["name"\]="([^"]*)"', good)))))
log(); stops("no spells", "watch", "Cid", tmp + "/log")                # the four of 26 Dec
log("07:05:17.1 INF data: 0 spells from /x/dbc\n"); stops("no spells", "watch", "Cid", tmp + "/log")
log("07:05:17.1 INF data: 49839 spells from /x/dbc\n")
bolt = "press 7 686 Shadow Bolt (Rank 1) on f13000004508f06a: %s"
online("Ann", presses="press 6 430 Drink on 0: launched (hit 1, missed 0) after 5 ms\n" + bolt % "launched (hit 1, missed 0) after 2218 ms")
rc, out = run("watch", "Cid", tmp + "/log")
assert rc == 0 and out.startswith("born: ") and "casts: Shadow Bolt (Rank 1), seen 0 s" in out, out
seal = "press 1 21084 Seal of Righteousness on 8e2: %s after 27 ms"         # all that Maerwyn, a paladin of level 1, had cast (29 Dec)
online("Ann", presses=seal % "launched (hit 1, missed 0)")
rc, out = run("watch", "Cid", tmp + "/log")
assert rc == 0 and "casts: Seal of Righteousness, seen 0 s" in out, out
birth.WB = wb
for said in ("no presses yet", "press 1 8690 on 0: launched (hit 1, missed 0) after 9975 ms", "press 6 430 Drink on 0: launched (hit 1, missed 0) after 5 ms",
             "press 3 8690 Hearthstone on 0: launched (hit 1, missed 0) after 9978 ms", bolt % "failed (server reason 12 bad target) after 5 ms", bolt % "started (1700 ms cast)",
             seal % "failed (server reason 12 bad target)"):
    online("Ann", presses=said)                                       # the four of 26 Dec had pressed only their hearthstones
    try: birth.casts("Cid", 0)
    except SystemExit as e: assert e.code == 1
    else: raise AssertionError(said)
print("birth.py: all right")
