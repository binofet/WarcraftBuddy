#!/usr/bin/env python3
"""Holds serve.py to the C++ contract and to what it promises, with an untrained net on the CPU.

    check.py <dbc folder>
"""
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import threading

import numpy as np
import torch

import features
import wbrec
import serve
import train
import reward
from model import Policy

HERE = os.path.dirname(os.path.abspath(__file__))
ME, WOLF = 7, 0xF130000123000001
FROSTBOLT, FIREBALL = 116, 133


def constant(header, name):
    text = open(os.path.join(HERE, "../../src", header)).read()
    return int(re.search(rf"\b{name} = (0x[0-9a-fA-F]+|\d+)", text)[1], 0)


for ours, header, name in ((serve.ADVICE_MAGIC, "brain/contract.h", "kAdviceMagic"),
                           (serve.ADVICE_VERSION, "brain/contract.h", "kAdviceVersion"),
                           (serve.OBS_MAGIC, "brain/contract.h", "kObservationMagic"),
                           (serve.SENSES_MAGIC, "brain/contract.h", "kSensesMagic"),
                           (serve.K_OBSERVATION, "bus/bus.h", "kObservation"), (serve.K_ADVICE, "bus/bus.h", "kAdvice")):
    assert ours == constant(header, name), name
assert serve.ADVICE.size == 32


def frame(tick, fighting=True):
    f = np.zeros(1, wbrec.FRAME)
    o, s = f["obs"][0], f["senses"][0]
    o["magic"], o["version"], o["tick"], o["guid"], o["unit_class"] = serve.OBS_MAGIC, wbrec.CONTRACT, tick, ME, 8
    o["health"] = o["max_health"] = o["power"] = o["max_power"] = 100
    o["unit_count"] = 1
    u = o["units"][0]
    u["guid"], u["hostile"], u["health"], u["max_health"], u["distance"] = WOLF, fighting, 50, 100, 10
    s["magic"], s["version"], s["spell_count"] = serve.SENSES_MAGIC, wbrec.SENSES, 2
    s["spells"]["spell"][:2] = FROSTBOLT, FIREBALL
    return f


with tempfile.TemporaryDirectory() as folder:
    names = features.SpellNames(sys.argv[1], [])
    vocabulary = [names.of[FROSTBOLT], names.of[FIREBALL]]
    torch.manual_seed(0)
    saved = dict(model=Policy(len(vocabulary)).state_dict(), names=vocabulary, classes=[8], contract=wbrec.CONTRACT,
                 senses=wbrec.SENSES, last_target=False, at_self=vocabulary)
    policy, service = os.path.join(folder, "policy.pt"), os.path.join(folder, "service")
    torch.save(saved, policy)
    run = subprocess.Popen([sys.executable, "-B", os.path.join(HERE, "serve.py"), policy, sys.argv[1], service, "--idle", "2"],
                           stdout=subprocess.PIPE, text=True, env={**os.environ, "CUDA_VISIBLE_DEVICES": ""})
    guard = threading.Timer(60, run.kill)
    guard.start()
    try:
        assert run.stdout.readline() == "ready\n"
        body = [socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) for _ in range(3)]
        for i, s in enumerate(body):
            s.bind(os.path.join(folder, f"body{i}"))
            s.settimeout(10)

        def ask(s, f, magic=serve.BUS_MAGIC):
            s.sendto(serve.BUS.pack(magic, serve.K_OBSERVATION, 0, 0, ME) + f.tobytes(), service)

        def answer(s):
            data = s.recv(4096)
            assert serve.BUS.unpack_from(data)[:2] == (serve.BUS_MAGIC, serve.K_ADVICE)
            magic, version, _, spell, sure, target, tick = serve.ADVICE.unpack(data[serve.BUS.size:])
            assert (magic, version) == (serve.ADVICE_MAGIC, serve.ADVICE_VERSION)
            return spell, sure, target, tick

        old = frame(3)
        old["obs"]["version"] -= 1
        ask(body[2], old)                       # Another contract, then another protocol: no answer to either.
        ask(body[2], frame(4), magic=1)
        ask(body[0], frame(10))
        ask(body[1], frame(20, fighting=False))
        spell, sure, target, tick = answer(body[0])
        assert tick == 10 and spell in (FROSTBOLT, FIREBALL) and target in (ME, WOLF) and 0.5 <= sure <= 1
        assert answer(body[1]) == (0, 0.0, 0, 20)          # Nobody to fight: press nothing.
        body[2].settimeout(0.2)
        try:
            body[2].recv(4096)
            raise SystemExit("a datagram of another version was answered")
        except TimeoutError:
            pass
        last = run.communicate(timeout=30)[0]              # Left alone, it stops and takes its socket with it.
        assert run.returncode == 0 and "characters 2 " in last and " bad 2 " in last and not os.path.exists(service), last
    finally:
        guard.cancel()
        run.kill()
print("serve.py answers as the contract says")

# What the leave-out list names is not learned from: a whole recording, or ticks of one.
with tempfile.TemporaryDirectory() as tmp:
    rules_file = os.path.join(tmp, "out.txt")
    with open(rules_file, "w") as f:
        f.write("# out of ammunition\nab-b/wblorian.wbrec 3716   # from here\nab-a/wbhaskel.wbrec\nab-c/wbtazjin.wbrec 0 192\n\n")
    rules = train.leave_out(rules_file)
    assert rules == [("ab-b/wblorian.wbrec", 3716, None), ("ab-a/wbhaskel.wbrec", 0, None), ("ab-c/wbtazjin.wbrec", 0, 192)], rules
    assert train.ticks_left_out("/r/ab-a/wbhaskel.wbrec", rules) is None
    assert train.ticks_left_out("/r/ab-b/wblorian.wbrec", rules) == [(3716, None)]
    assert train.ticks_left_out("/r/ab-c/wbtazjin.wbrec", rules) == [(0, 192)]
    assert train.ticks_left_out("/r/ab-b/xwblorian.wbrec", rules) == []     # A path's end, at a folder boundary.
    assert train.ticks_left_out("/r/ab-a/wblorian.wbrec", rules) == []
print("train.py leaves out what the list names")

# The reward credits what the scoreboard adds for us at the snapshot's tick, a death, a refused press and the end.
from types import SimpleNamespace
def player(dmg, heal=0, kb=0, hk=0, obj=(0, 0), guid=ME):
    return dict(guid=guid, killing_blows=kb, honorable_kills=hk, deaths=0, honor=0, damage=dmg, healing=heal, objectives=obj)
snaps = [dict(time_ms=0, ended=False, winner=None, players=[player(0), player(9, guid=99)]),
         dict(time_ms=1000, ended=False, winner=None, players=[player(500, 100, 1, 2, (1, 0)), player(900, guid=99)]),
         dict(time_ms=2000, ended=True, winner="horde", players=[player(700, 100, 1, 2, (1, 0))]),
         dict(time_ms=2250, ended=False, winner=None, players=[player(50)])]       # Another match: nothing carried over.
deaths = np.zeros(1, wbrec._with(wbrec.DEATH, ("tick", "<i8"), ("time_ms", "<u8")))
deaths["ourselves"], deaths["time_ms"] = 1, 1500
press = np.zeros(2, wbrec._with(wbrec.PRESS, ("tick", "<i8"), ("time_ms", "<u8")))
press["stage"], press["resolved_ms"], press["interrupted"] = reward.FAILED, 1750, (0, 1)    # Refused, then cut short.
rec = SimpleNamespace(time_ms=np.arange(10, dtype="u8") * 250, header=dict(guid=ME, race=2), scores=snaps, deaths=deaths,
                      final_presses=lambda: press)
total, parts = reward.per_tick(rec)
w = reward.WEIGHTS
want = np.zeros(10)
want[4] = 500 * w["damage"] + 100 * w["healing"] + w["killing_blow"] + 2 * w["honorable_kill"] + w["objective"]
want[6] = w["death"]
want[7] = w["refused"]
want[8] = 200 * w["damage"] + w["won"]
assert np.allclose(total, want), (total, want)
assert np.allclose(reward.returns(np.array([1.0, 0, 2]), 0.5), [1.5, 1, 2])
rec.header = dict(guid=ME, race=1)                                                   # Alliance lost the same match.
assert np.isclose(reward.per_tick(rec)[1]["end"][8], w["lost"])
print("reward.py credits what the scoreboard, deaths and presses say")

# The paired driver: whole matches only, the first twin advised, then the second after the swap, nobody between
# matches, and advice off on every twin at the end; a Lua error stops it.
import paired
assert paired.match_state("battleground type 2: in progress, map 489, alliance, 114 s elapsed\n") == (True, 114)
assert paired.match_state("battleground type 2: queued\n") == (False, 0)
lines = ("press 1 Smite on 1d0: launched (hit 1, missed 0)\npress 2 Smite on 1d0: failed (server reason 47 line of sight)\n"
         "press 3 Smite on 1d0: failed (server reason 40 interrupted, after it started)\npress 4 Smite on 0: started (1500 ms cast)\n")
assert paired.refused_share(lines) == 1 / 3


def drive(bg, errors_at=None, level_at=None, level=62):
    calls, state = [], dict(i=0)

    def fake(name, *words):
        if words == ("bg",):
            state["i"] += name == "a1"
            return bg[min(state["i"] - 1, len(bg) - 1)]
        if words == ("brain",):
            on = [c for c in calls if c[0] == name and c[1][:2] == ("brain", "input")]
            advice = "" if not on or on[-1][1][3] == "off" else f"advice={on[-1][1][3]}\n"
            bad = errors_at is not None and state["i"] >= errors_at
            return f"brain=lua:x\nlua_errors={1 if bad else 0}\n" + advice
        if words == ("status",):
            return f"level={level if level_at is not None and state['i'] >= level_at else 60}\n"
        if words[0] == "presses":
            return lines.replace("failed (server reason 47 line of sight)", "launched (hit 1, missed 0)")
        calls.append((name, words))
        return ""
    with tempfile.NamedTemporaryFile() as sock:
        w = paired.Window([("a1", "a2"), ("b1", "b2")], sock.name, matches=2, swap=1, ctl=fake, sleep=lambda s: None)
        why = w.run()
    switches = [(n, c[3]) for n, c in calls if c[:3] == ("brain", "input", "advice")]
    return why, switches, w

progress = lambda s: f"battleground type 2: in progress, map 489, horde, {s} s elapsed\n"
why, switches, w = drive([progress(500), progress(600), progress(5), progress(400), progress(3), progress(200),
                          progress(2), progress(100)])
assert why == "matches" and w.count == 2, (why, w.count)
on = [n for n, s in switches if s != "off"]
assert on == ["a1", "b1", "a2", "b2"], on                       # Not in the match under way when it began.
assert all(s == "off" for _, s in switches[-4:]) and {n for n, _ in switches[-4:]} == {"a1", "a2", "b1", "b2"}
why, switches, w = drive([progress(500), progress(5), progress(30), progress(60)], errors_at=3)
assert why == "a1: lua_errors 1" and switches[-4:] == [(n, "off") for n in ("a1", "a2", "b1", "b2")], (why, switches)
why, _, w = drive([progress(500), progress(5), progress(30), progress(3), progress(60), progress(2)], level_at=3, level=61)
assert why == "matches" and w.count == 2, why                    # One level up is drift, logged, not a stop.
why, switches, w = drive([progress(500), progress(5), progress(30), progress(60)], level_at=3, level=62)
assert why == "a1: level 62" and switches[-4:] == [(n, "off") for n in ("a1", "a2", "b1", "b2")], (why, switches)
print("paired.py advises one twin per pair in whole matches, swaps, and switches every twin off at the end")

# Sight labels: each unit in reach is asked of `wb sights`, one line each, and the answers land in their slots;
# a press refused for sight (47) counts as called right when its target is labelled blocked.
import sightlabels
with tempfile.TemporaryDirectory() as folder:
    fake = os.path.join(folder, "wb")
    with open(fake, "w") as f:
        f.write("#!/bin/sh\nawk '{ print ($1 == $4) ? 1 : 0 }'\n")      # Clear only straight along y.
    os.chmod(fake, 0o755)
    obs = np.zeros(2, wbrec.OBSERVATION)
    obs["map"], obs["unit_count"] = 489, 2
    u = obs["units"]
    u["guid"][:, :2] = WOLF, WOLF + 1
    u["distance"][:, :2] = 10, 60                       # The second is beyond 45 yards: not asked.
    u["x"][0, 0], u["x"][1, 0] = 0, 5
    press = np.zeros(2, wbrec._with(wbrec.PRESS, ("tick", "<i8"), ("time_ms", "<u8")))
    press["target"], press["pressed_ms"] = WOLF, (0, 250)
    press["stage"] = (sightlabels.LAUNCHED, sightlabels.FAILED)
    press["fail_reason"][1] = sightlabels.SIGHT_REFUSED
    rec = SimpleNamespace(obs=obs, time_ms=np.array([0, 250], "u8"), final_presses=lambda: press)
    s = sightlabels.label(rec, wb=fake)
    assert s[:, 0].tolist() == [1, 0] and s[:, 1].tolist() == [2, 2] and (s[:, 2:] == 2).all(), s[:, :3]
    assert sightlabels.against_refusals(rec, s) == ([1, 1], [1, 1])
print("sightlabels.py asks wb sights for units in reach and scores its labels against the server's refusals")

# Sight as an input: the spare byte of each unit (0 unknown, 1 in sight, 2 blocked) becomes two inputs, and
# train.py puts sightlabels.py's labels (1 in sight, 0 blocked, 2 unknown) there.
f = frame(1)
plain = features.build(f["obs"], f["senses"], names)["unit_x"]
f["obs"]["units"]["in_sight"][0, 0] = 2
seen = features.build(f["obs"], f["senses"], names, sight=True)["unit_x"]
assert seen.shape[-1] == plain.shape[-1] + 2 == __import__("model").sizes(True)["unit_x"]
assert seen[0, 0, -2:].tolist() == [0, 1] and seen[0, 1, -2:].tolist() == [0, 0]
with tempfile.TemporaryDirectory() as folder:
    assert train.sight_file(folder, "/r/vps/kornus.wbrec") == os.path.join(folder, "vps", "kornus.sight.npy")
print("features give each unit its line of sight when asked, from where the client's sight bit goes")

# A match that ends with no winner (the server's 2) reads as "none", not an error.
import struct
assert wbrec._scores(struct.pack("<BBH", 1, 2, 0), 5)["winner"] == "none"
assert wbrec._scores(struct.pack("<BBH", 1, 1, 0), 5)["winner"] == "alliance"
assert wbrec._scores(struct.pack("<BBH", 0, 0, 0), 5)["winner"] is None
print("wbrec reads a scoreboard that ended without a winner")

# A refusal head beside the policy: advice it expects the server to refuse is withheld (spell 0), the rest is
# untouched, and a head trained on other inputs is turned away.
from model import Refusal
with tempfile.TemporaryDirectory() as folder:
    names = features.SpellNames(sys.argv[1], [])
    vocabulary = [names.of[FROSTBOLT], names.of[FIREBALL]]
    torch.manual_seed(0)
    policy, head = os.path.join(folder, "policy.pt"), os.path.join(folder, "head.pt")
    torch.save(dict(model=Policy(len(vocabulary)).state_dict(), names=vocabulary, classes=[8], contract=wbrec.CONTRACT,
                    senses=wbrec.SENSES, last_target=False, at_self=vocabulary), policy)
    net = Refusal(len(vocabulary))
    f = np.concatenate([frame(1), frame(2)])
    plain = serve.Adviser(policy, sys.argv[1], device="cpu").advise(f)
    assert all(spell for spell, _, _ in plain), plain
    # With quiet, the net's own answer "nothing is pressed now" counts: likelier than its choice, and no advice goes out.
    hushed = serve.Adviser(policy, sys.argv[1], device="cpu", quiet=True)
    inner = hushed.net
    for shift, want in ((-50.0, plain), (50.0, [(0, 0, 0.0)] * 2)):
        hushed.net = lambda x, shift=shift: (lambda b, t: (b + shift * torch.nn.functional.one_hot(torch.tensor(0), b.shape[1]), t))(*inner(x))
        assert hushed.advise(f) == want, (shift, hushed.advise(f))
    assert hushed.silent == 2 and hushed.withheld == 0
    # A service that leads says "wait" where it names no spell in a fight, and only to those it leads; one that does not never says it.
    led = serve.Adviser(policy, sys.argv[1], device="cpu", quiet=True, lead=True)
    led.net = lambda x: (lambda b, t: (b + 50.0 * torch.nn.functional.one_hot(torch.tensor(0), b.shape[1]), t))(*inner(x))
    picks = led.choose(f)
    assert led.answers(picks) == [(0, 0, 1.0)] * 2 and led.answers(picks, np.array([True, False])) == [(0, 0, 1.0), (0, 0, 0.0)]
    assert hushed.answers(hushed.choose(f)) == [(0, 0, 0.0)] * 2
    led.net = lambda x: (lambda b, t: (b - 50.0 * torch.nn.functional.one_hot(torch.tensor(0), b.shape[1]), t))(*inner(x))
    assert led.answers(led.choose(f)) == plain
    torch.save(dict(model=net.state_dict(), names=vocabulary, sight=False, threshold=2.0), head)    # Never sure enough.
    lenient = serve.Adviser(policy, sys.argv[1], device="cpu", refusal=head)
    assert lenient.advise(f) == plain and lenient.withheld == 0
    torch.save(dict(model=net.state_dict(), names=vocabulary, sight=False, threshold=-1.0), head)   # Always.
    strict = serve.Adviser(policy, sys.argv[1], device="cpu", refusal=head)
    assert strict.advise(f) == [(0, 0, 0.0)] * 2 and strict.withheld == 2
    # Only what a class presses itself is offered, however likely the net thinks the rest; to who presses nothing, nothing.
    for offer, want in (([names.of[FROSTBOLT]], FROSTBOLT), ([names.of[FIREBALL]], FIREBALL), ([], 0)):
        torch.save(dict(model=net.state_dict(), names=vocabulary, sight=False, threshold=1.0, pressed={8: offer}), head)
        picky = serve.Adviser(policy, sys.argv[1], device="cpu", refusal=head)
        assert [a[0] for a in picky.advise(f)] == [want] * 2, (offer, picky.advise(f))
    # A push moves the odds by just so much; a second look at all slots at once says what the one look says.
    torch.save(dict(model=net.state_dict(), names=vocabulary, sight=False, threshold=0.5), head)
    lean = os.path.join(folder, "lean.json")
    with open(lean, "w") as out:
        json.dump(dict(push={"8": {names.of[FIREBALL]: 1.5}}), out)
    plain, pushed = (serve.Adviser(policy, sys.argv[1], device="cpu", refusal=head, lean=x) for x in (None, lean))
    (p, at, veto), (q, _, _) = (a.odds(f["obs"], f["senses"], every=True) for a in (plain, pushed))
    book = f["senses"]["spells"]["spell"][0]
    ice, fire = (int(np.flatnonzero(book == x)[0]) for x in (FROSTBOLT, FIREBALL))
    assert np.allclose(np.log(q[:, fire] / q[:, ice]) - np.log(p[:, fire] / p[:, ice]), 1.5, atol=1e-4)
    odds, at, x = plain.odds(f["obs"], f["senses"])
    with torch.inference_mode():
        one = plain.refusal.refuse(x, torch.tensor([fire, ice]), at[[0, 1], [fire, ice]]).sigmoid() > 0.5
    assert one.tolist() == [bool(veto[0, fire]), bool(veto[1, ice])]
    # What the head withholds makes room for the next choice: of two on offer, the one it lets through is advised, and is sure.
    torch.save(dict(model=net.state_dict(), names=vocabulary, sight=False, threshold=0.5, pressed={8: vocabulary}), head)
    two = serve.Adviser(policy, sys.argv[1], device="cpu", refusal=head)
    odds, at, x = two.odds(f["obs"], f["senses"])
    with torch.inference_mode():
        fear = two.refusal.refuse_each(x, at).sigmoid()[0, [ice, fire]].tolist()
    assert fear[0] != fear[1], fear
    two.threshold = sum(fear) / 2
    pick = two.choose(f[:1], draw=np.ones(1))[0]
    assert pick["spell"] == (FROSTBOLT if fear[0] < fear[1] else FIREBALL) and not pick["withheld"] and abs(pick["prob"] - 1) < 1e-6, pick
    two.threshold = min(fear) / 2
    assert two.choose(f[:1])[0]["withheld"] and two.advise(f[:1]) == [(0, 0, 0.0)]
    # A threshold of its class goes before the one for all; another class's is none of its business.
    two.thresholds = {1: -1.0}
    assert two.choose(f[:1])[0]["withheld"]
    two.thresholds = {8: 2.0}
    assert not two.choose(f[:1])[0]["withheld"]
    torch.save(dict(model=net.state_dict(), names=vocabulary[::-1], sight=False, threshold=0.5), head)
    try:
        serve.Adviser(policy, sys.argv[1], device="cpu", refusal=head)
        raise AssertionError("a head with another vocabulary was taken")
    except SystemExit:
        pass
    b = features.build(f["obs"], f["senses"], features.SpellNames(sys.argv[1], vocabulary))
    b = {k: torch.as_tensor(v if v.dtype != np.int32 else v.astype("i8")) for k, v in b.items()}
    net.eval()
    with torch.no_grad():
        both = net.refuse(b, torch.tensor([0, 1]), torch.tensor([1, 0]))
    assert both.shape == (2,) and torch.isfinite(both).all()
print("serve.py offers the next choice for one a refusal head expects refused, only what a class presses itself, and leans as told")

# The verdict of a run by coin: whole matches only, each life's yield in its own arm, matches as the unit.
import verdict


def board(damage, *who):
    """A last scoreboard, as train.played gives it."""
    return {g: dict(damage=damage + g) for g in who}


def lived(guid, rates, starts, played, refuse=()):
    """A character who yields rates[on] a second, in one amount a second, and presses once a second."""
    lives = [dict(guid=guid, life=k + 1, on=on, tick=t, time_ms=1000 * t, map=489) for k, (t, on) in enumerate(starts)]
    t = np.arange(starts[0][0], played[-1][1] // 1000)
    on = np.array([[o for a, o in starts if a <= x][-1] for x in t])
    return lives, dict(guid=guid, played=played, time=1000 * t + 500, amount=np.array(rates, "f8")[on], pressed=1000 * t + 500,
                       refused=np.isin(t, refuse), advised=on == 1, fight=np.ones(len(t), bool))


# The first match runs already when the dealing begins (life 1), the last never ends for the second character.
one = lived(1, (100, 110), [(50, 1), (120, 0), (200, 1), (320, 0), (400, 1)], [(40000, 100000, board(1, 1, 2)), (121000, 300000, board(2, 1, 2)), (321000, 500000, board(3, 1, 2))], refuse=(130, 131, 210))
two = lived(2, (50, 55), [(50, 0), (120, 1), (210, 0), (320, 1), (430, 0)], [(40000, 100000, board(1, 1, 2)), (121000, 300000, board(2, 1, 2)), (321000, 500000, board(3, 1, 2))])
got = verdict.judge([one[1], two[1]], one[0] + two[0])
assert got["matches"] == 2 and got["lives"] == [4, 4], got
# Match 2: without 79 s at 100 and 90 s at 50; with 100 s at 110 and 89 s at 55. Match 3: 79, 70 s without; 100, 109 s with.
without, advised = (79 * 100 + 90 * 50 + 79 * 100 + 70 * 50) / 318, (100 * 110 + 89 * 55 + 100 * 110 + 109 * 55) / 398
assert abs(got["yield"]["without"] - without) < 1e-9 and abs(got["yield"]["advised"] - advised) < 1e-9, (got, without, advised)
assert got["refused"]["presses"] == [318, 398] and got["refused"]["without"] == 2 / 318 and got["refused"]["advised"] == 1 / 398, got
assert verdict.judge([one[1], two[1]], one[0] + two[0], limit=1)["matches"] == 1
rate, gap, se = verdict.ratio_gap(np.array([[10., 12], [20, 24], [30, 36]]), np.array([[1., 1], [2, 2], [3, 3]]))
assert rate.tolist() == [10, 12] and gap == 2 and se < 1e-9                  # Every match says the same.
# Two standard errors hold what they say: no difference, and beyond them about once in twenty.
rng, beyond = np.random.default_rng(1), 0
for _ in range(1000):
    den = rng.uniform(1, 3, (30, 2))
    _, gap, se = verdict.ratio_gap(den * 5 + rng.normal(0, 1, (30, 2)), den)
    beyond += abs(gap) > 2 * se
assert 0.03 < beyond / 1000 < 0.09, beyond
print("verdict.py compares lives with and without advice over whole matches, with matches as the unit")

# A run by coin, start to end, with stand-in characters: recorded and advised from the start, judged after each
# match, ended at the number set beforehand and never sooner for a good result; whatever ends it, all is switched off.
import arms_run


class Group:
    """Two characters in one endless row of matches of 600 s; a recording ends by itself after 1,000 s."""

    def __init__(self, errors_at=None, gone_at=None):
        self.now, self.sent, self.advice, self.recorded, self.errors_at, self.gone_at = 0.0, [], {}, {}, errors_at, gone_at

    def sleep(self, s):
        self.now += s

    def ctl(self, name, *words):
        self.sent.append((name, *words))
        if self.gone_at is not None and self.now > self.gone_at and words[0] in ("bg", "status", "brain", "record") and len(words) == 1:
            return ""
        if words == ("bg",):
            return f"battleground type 2: in progress, map 489, alliance, {int(self.now % 600)} s elapsed"
        if words == ("brain",):
            return f"lua_errors={int(self.errors_at is not None and self.now > self.errors_at)}\nadvice={self.advice.get(name, 'off')}\n"
        if words == ("record",):
            return f"recording={'yes' if self.now - self.recorded.get(name, -9999) < 1000 else 'no'}\n"
        if words[:3] == ("brain", "input", "advice"):
            self.advice[name] = words[3]
        elif words[0] == "record" and words[1] != "stop":
            assert not os.path.exists(words[1]) and os.path.isdir(os.path.dirname(words[1]))
            self.recorded[name] = self.now
        return "level=60\n"


def arms_go(more=0.0, matches=3, alive=lambda: True, **how):
    group = Group(**how)
    with tempfile.TemporaryDirectory() as folder:
        judge = lambda: dict(matches=int(group.now // 600), refused=dict(presses=[1000, 1000], without=0.04, advised=0.04 + more, more=more, two_se=1))
        run = arms_run.Run(["a", "b"], folder, os.path.join(folder, "rec"), matches, judge, alive, hours=5, ctl=group.ctl, clock=lambda: group.now, sleep=group.sleep)
        why = run.run()
        events = [json.loads(line) for line in open(os.path.join(folder, "run.jsonl"))]
    assert group.advice == dict(a="off", b="off") and group.sent.count(("a", "record", "stop")) == group.sent.count(("b", "record", "stop")) == 1
    assert events[-1]["event"] == "end" and events[-1]["why"] == why and set(events[-1]["advice"].values()) == {"off"}
    return why, events, group


why, events, group = arms_go(more=-0.03)
assert why == "matches" and events[-1]["matches"] == 3 and 1800 < group.now < 2000 and [e["event"] for e in events].count("next recording") == 2
assert arms_go(more=0.03)[:1] == ("advised presses are refused more often",) and arms_go(more=0.03)[1][-1]["matches"] == 2
assert arms_go(more=0.01)[0] == "matches"                                    # Within the noise of a thousand presses.
assert arms_go(errors_at=700)[0].endswith("lua_errors 1") and arms_go(alive=lambda: False)[0] == "the service is gone"
assert arms_go(matches=99)[0] == "hours"
why, _, group = arms_go(gone_at=700)                                         # Their process ended: no waiting for the hours.
assert why == "nobody answers" and group.now < 730, (why, group.now)
print("arms_run.py runs advice by coin to a number of matches set beforehand, stops for harm, and switches all off")

# Matches are told apart by the last scoreboard, which everybody still there is told: two at once are two, also when
# somebody left the one for the other; one row that a last tick of damage changed does not make another match; the
# same players again later do.
assert train.matches([[(0, 100, board(10, 1, 2, 9)), (150, 300, board(20, 1, 2, 9))],                # Two, one after the other.
                      [(5, 100, {**board(10, 1, 2), 9: dict(damage=77)}), (260, 300, board(20, 1, 2, 9))],   # The same two.
                      [(40, 90, board(30, 3, 4, 8)), (91, 300, board(20, 1, 2, 9))],                 # Left one that ran beside the first.
                      []]) == ([[1, 2], [1, 2], [0, 2], []], 3)
rec = SimpleNamespace(scores=[dict(time_ms=t, ended=e, players=[dict(guid=g, damage=t) for g in who])
                              for t, e, who in ((10, False, (1, 2)), (20, True, (2, 3)), (30, False, (4,)))])
assert train.played(rec) == [(10, 20, {2: dict(damage=20), 3: dict(damage=20)})]      # The one still running is not one of them.
print("train.py tells matches apart by their last scoreboards, two at once as well")

# Advice by coin: one arm for a life and the death after it, a new coin when the character is alive again or
# elsewhere; the arm without advice is answered "nothing" while its choice is logged; the log reads back.
import arms
assert arms.CHOICE.itemsize == 56 and {arms.coin(1, ME, n) for n in range(20)} == {0, 1}
assert abs(np.mean([arms.coin(1, g, n) for g in range(100) for n in range(100)]) - 0.5) < 0.02      # Four of its standard errors.
with tempfile.TemporaryDirectory() as folder:
    policy, log = os.path.join(folder, "policy.pt"), os.path.join(folder, "log")
    names = features.SpellNames(sys.argv[1], [])
    vocabulary = [names.of[FROSTBOLT], names.of[FIREBALL]]
    torch.manual_seed(0)
    torch.save(dict(model=Policy(len(vocabulary)).state_dict(), names=vocabulary, classes=[8], contract=wbrec.CONTRACT,
                    senses=wbrec.SENSES, last_target=False, at_self=vocabulary), policy)
    adviser, dealt, said = serve.Adviser(policy, sys.argv[1], device="cpu"), arms.Arms("s", log), []

    def live(tick, dead=False, ghost=False, where=489):
        f = frame(tick)
        f["obs"]["dead"], f["obs"]["ghost"], f["obs"]["map"] = dead, ghost, where
        on = dealt.deal(f["obs"])
        picks = adviser.choose(f, draw=on * 0.0)
        dealt.log(f["obs"], on, picks)
        said.append((tick, bool(on[0]), adviser.answers(picks, on)[0], adviser.advise(f)[0]))
    tick = 0
    for life in range(12):
        for state in ({}, {}, dict(dead=True), dict(ghost=True)):
            tick += 1
            live(tick, **state)
    live(tick + 1), live(tick + 2, where=0), live(tick + 3, where=0)
    dealt.close()
    lives, choices = arms.read(log)
    assert [x["tick"] for x in lives] == [1 + 4 * n for n in range(13)] + [50], lives
    assert [x["on"] for x in lives] == [arms.coin("s", ME, n + 1) for n in range(14)]
    assert {x["on"] for x in lives} == {0, 1}
    arm = {x["life"]: x["on"] for x in lives}
    for t, on, sent, would in said:
        assert on == bool(arm[min((t - 1) // 4 + 1, 13) if t < 50 else 14]), t                       # The dead keep the arm they died in.
        assert sent == (would if on else (0, 0, 0.0)), (t, on, sent)
    alive = [(t, would) for t, _, _, would in said if would[0]]
    assert choices["tick"].tolist() == [t for t, _ in alive] and choices["spell"].tolist() == [w[0] for _, w in alive]
    assert all(arm[c["life"]] == c["on"] for c in choices) and (choices["prob"] == 1).all() and not choices["drawn"].any()
    try:
        arms.Arms("s", log)
        raise AssertionError("a second run wrote into the first one's folder")
    except FileExistsError:
        pass
    # Drawn choices come as often as the log says they do.
    f = np.concatenate([frame(1)] * 4000)
    picks = adviser.choose(f, draw=np.full(len(f), 0.5))
    spells = np.unique(picks["spell"])
    assert spells.tolist() == [FROSTBOLT, FIREBALL]
    for spell in spells:
        mine = picks[picks["spell"] == spell]
        assert np.ptp(mine["prob"]) < 1e-6 and abs(len(mine) / len(f) - mine["prob"][0]) < 4 * (0.25 / len(f)) ** 0.5, (spell, len(mine))
    assert abs(picks["drawn"].mean() - 0.5) < 4 * (0.25 / len(f)) ** 0.5
    # The service itself, over its socket, with the same arms.
    service, log = os.path.join(folder, "service"), os.path.join(folder, "served")
    run = subprocess.Popen([sys.executable, "-B", os.path.join(HERE, "serve.py"), policy, sys.argv[1], service, "--idle", "2", "--arms", "s", "--log", log],
                           stdout=subprocess.PIPE, text=True, env={**os.environ, "CUDA_VISIBLE_DEVICES": ""})
    guard = threading.Timer(60, run.kill)
    guard.start()
    try:
        assert run.stdout.readline() == "ready\n"
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
            s.bind(os.path.join(folder, "body"))
            s.settimeout(10)
            for t in range(1, 13):
                f = frame(t)
                f["obs"]["dead"] = t % 2 == 0
                s.sendto(serve.BUS.pack(serve.BUS_MAGIC, serve.K_OBSERVATION, 0, 0, ME) + f.tobytes(), service)
                spell = serve.ADVICE.unpack(s.recv(4096)[serve.BUS.size:])[3]
                assert bool(spell) == bool(t % 2 and arms.coin("s", ME, t // 2 + 1)), t
        run.communicate(timeout=30)
        lives, choices = arms.read(log)
        assert run.returncode == 0 and len(lives) == 6 and choices["tick"].tolist() == [1, 3, 5, 7, 9, 11]
    finally:
        guard.cancel()
        run.kill()
print("serve.py deals advice per life by coin and logs every choice of both arms, with its odds")

# The refusal head's trainer: a press is learned from the last frame that does not show it yet; one cut short is
# not a refusal, one without an answer teaches nothing; and on matches with a plain rule (refused when the target
# is far) the head finds the rule and says so of a match it never saw.
import refusal


def played_match(path):
    """A stand-in for a recording: three matches of 60 presses, a press a second, and one press after the last."""
    rng = np.random.default_rng(int(os.path.basename(path)[0]))
    n = 181
    f, p = np.concatenate([frame(t + 1) for t in range(n)]), np.zeros(n, wbrec.PRESS)
    f["obs"]["units"]["distance"][:, 0] = np.where(rng.random(n) < 0.3, 38, 8)
    p["id"], p["target"], p["pressed_ms"] = np.arange(n) + 1, WOLF, 1000 * np.arange(n) + 500
    p["spell"] = np.where(rng.random(n) < 0.5, FROSTBOLT, FIREBALL)
    far = f["obs"]["units"]["distance"][:, 0] > 20
    p["stage"] = np.where(far, refusal.FAILED, refusal.LAUNCHED)
    p["stage"][3], p["interrupted"][3], p["stage"][4], p["spell"][5] = refusal.FAILED, True, wbrec.STAGES.index("sent"), 999999
    f["obs"]["presses"]["id"][7, 0], p["pressed_ms"][7] = 8, 7500         # This frame shows its own press already.
    ours = lambda t: [dict(guid=g, damage=t) for g in (ME, 100 + int(os.path.basename(path)[0]))]
    return SimpleNamespace(obs=f["obs"], senses=f["senses"], time_ms=1000 * np.arange(n, dtype="u8"), final_presses=lambda: p,
                           scores=[dict(time_ms=1000 * t, ended=e, players=ours(t)) for t, e in ((0, False), (59, False), (60, True), (61, False), (120, True), (121, False), (179.9, True))])


with tempfile.TemporaryDirectory() as folder:
    names = features.SpellNames(sys.argv[1], [])
    vocabulary = [names.of[FROSTBOLT], names.of[FIREBALL]]
    torch.manual_seed(0)
    policy, out = os.path.join(folder, "policy.pt"), os.path.join(folder, "head.pt")
    torch.save(dict(model=Policy(len(vocabulary)).state_dict(), names=vocabulary, classes=[8], contract=wbrec.CONTRACT,
                    senses=wbrec.SENSES, last_target=False, at_self=vocabulary), policy)
    for new in ("new", "old"):
        os.makedirs(os.path.join(folder, new))
        open(os.path.join(folder, new, "1.wbrec"), "w").close()
    read, wbrec.load = wbrec.load, played_match
    argv, visible = sys.argv, torch.cuda.is_available
    try:
        torch.cuda.is_available = lambda: False
        got = refusal.presses("1.wbrec")
        assert got["lost"] == dict(no_answer=1, no_frame=0, not_in_book=1, target_unseen=0), got["lost"]
        assert not got["refused"][3] and got["o"]["tick"][5] == 7 and got["o"]["tick"][6] == 9, got["o"]["tick"][:8]
        assert len(got["slot"]) == 179 and (got["target"] == 1).all()
        sys.argv = ["refusal.py", os.path.join(folder, "new"), argv[1], policy, out, "--hold-out", "1", "--also", os.path.join(folder, "old"), "--epochs", "16", "--batch", "16"]
        with open(os.devnull, "w") as quiet:
            told, sys.stdout = sys.stdout, quiet
            try:
                refusal.main()
            finally:
                sys.stdout = told
    finally:
        wbrec.load, sys.argv, torch.cuda.is_available = read, argv, visible
    report = json.load(open(os.path.join(folder, "head.json")))
    own = report["held_out_own"]
    assert report["held_out_advised"]["presses"] == 0 and own["presses"] == 60 and own["refused"] > 9, own
    assert own["caught"] > 0.9 * own["refused"] and own["good_withheld"] < 0.1 * (60 - own["refused"]), (own, report["tune_loss"])
    assert [v["open_match"] for v in report["lost"].values()] == [1, 1], report["lost"]
    serve.Adviser(policy, sys.argv[1], device="cpu", refusal=out)            # The service takes it as it is.
# The threshold is how often own presses are refused, of each class and over all; the advised ones have no say in it.
no, cls = np.array([0, 1, 0, 0, 1, 1, 1, 0, 0, 0], bool), np.array([1] * 5 + [8] * 5)
mine = np.array([1, 1, 1, 0, 0, 1, 1, 1, 0, 0], bool)
assert refusal.own_rates(no, mine, cls) == (0.25, {1: 0.5, 8: 0.0})
assert refusal.own_rates(np.where(mine, ~no, no), mine, cls) == refusal.own_rates(no, mine, cls)
assert refusal.own_rates(no[:8], mine[:8], cls[:8]) == (0.5, {1: 0.5})                # A class without own presses: the one for all.
print("refusal.py learns which presses the server refuses, class by class, and is scored on a match it never saw")

# Leaning: where one ability of three pays more, the push finds it and its gain holds on matches not fitted on; where
# none does, no strength is sure of a gain.
import lean

rng = np.random.default_rng(3)
n, odds = 6000, None
odds = rng.dirichlet((2, 2, 2), n)
slot = (rng.random(n)[:, None] > odds.cumsum(1)).sum(1).clip(0, 2)
x, match = np.stack([np.ones(n), rng.normal(size=n)], 1), np.arange(n) // 200
noise, kind = 100 + 30 * x[:, 1] + rng.normal(0, 40, n), np.tile([0, 1, -1], (n, 1))
kept = slot < 2                                             # What was pressed always has a kind.
part = lambda done: lean.fit(odds[kept], kind[kept], slot[kept], x[kept], done[kept], match[kept])
worth, found = part(noise + 20 * (slot == 1))
best = max(found, key=lambda f: f["gain"] - f["two_se"])
assert worth[1] > worth[0] and best["gain"] > best["two_se"] and best["gain"] > 0.03, (worth, best["gain"], best["two_se"])
even = lean.leaned(np.array([[0.5, 0.5, 0.0]]), np.array([[0.0, np.log(3), 9.0]]))
assert np.allclose(even, [[0.25, 0.75, 0]])                 # What was not on offer stays off it.
_, found = part(noise)
assert all(f["gain"] < 0.02 for f in found if f["counts_as"] > kept.sum() / 2), [(f["gain"], f["two_se"]) for f in found]
served = {"8": {"Fireball": 0.5, "Scorch": -1.0}}
assert lean.added(served, [("8", "Fireball", 0.25), ("1", "Execute", 1.0)]) == {"8": {"Fireball": 0.75, "Scorch": -1.0}, "1": {"Execute": 1.0}}
assert served == {"8": {"Fireball": 0.5, "Scorch": -1.0}} and lean.added({}, []) == {}
# Healing an own pet or totem is no yield; healing a friend, the pet's own damage and our damage are.
rows = np.zeros(5, wbrec.COMBAT)
rows["source"], rows["target"], rows["kind"], rows["who"], rows["amount"] = [1, 7, 1, 1, 9], [5, 5, 7, 2, 1], [1, 0, 2, 2, 2], [1, 2, 1, 1, 4], [10, 20, 30, 40, 50]
assert lean.yielded(rows)["amount"].tolist() == [10, 20, 40]
print("lean.py finds which choices paid from drawn ones, and gains only where there is something to gain")
