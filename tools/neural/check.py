#!/usr/bin/env python3
"""Holds serve.py to the C++ contract and to what it promises, with an untrained net on the CPU.

    check.py <dbc folder>
"""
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
