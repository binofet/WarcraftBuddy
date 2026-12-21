#!/usr/bin/env python3
"""A reference brain service for wb, and a stand-in for a neural-net one.

It binds one Unix datagram socket, receives Observation datagrams from any
number of characters, and answers each with Actions. A real inference service
has the same shape: collect the observations that arrived, run one batched
forward pass, send each character its actions.

    hunter.py <socket path> <creature entry> [<creature entry> ...]

Point a character at it with `brain = external:<socket path>` in its config,
or live with `wb ctl <name> brain use external:<socket path>`.

The policy here is deliberately small: walk to the nearest living creature of
the given kinds, attack it, and press the first bar spell when there is power
for it. Layouts mirror src/brain/contract.h, version 7.
"""
import os
import socket
import struct
import sys

BUS = struct.Struct("<IHHIQ")            # magic, kind, flags, seq, sender guid
BUS_MAGIC, K_OBSERVATION, K_ACTIONS = 0x31424257, 40, 41
HEAD = struct.Struct("<IHHIIQQQQQ4f4IIfff8B4B2I4B")  # 128 bytes; ends money, base mana, quests, items, free slots
BAR = struct.Struct("<IfIfffBBBx")       # spell, cooldown, cost, cast time, range, friend range, known, power type, has data
LOOT = struct.Struct("<QIIfBBBB")
CORPSE = struct.Struct("<5fBB2x")         # x, y, z, distance, wait, known, same map
ERRAND = struct.Struct("<QIIIIfBB2x")     # guid, id, arg, count, code, age, kind, stage
OBJECTIVE = struct.Struct("<IHHB3x")      # target, have, need, kind
QUEST = struct.Struct("<IBBBx")           # id, complete, failed, known; then 6 objectives
ITEM = struct.Struct("<QIIIHBBBBBBBB2x")  # guid, entry, sell price, use spell, count, bag, slot, worn, ...
PRESS = struct.Struct("<QIIfBBBx")
AURA = struct.Struct("<IfBBBx")
UNIT = struct.Struct("<QQ9IIf3f4f8BB7x")  # 104 bytes (ends in_party, quest status), then 4 auras
MEMBER = struct.Struct("<Q4I4f8B16s")  # 64 bytes
BAR_SLOTS, PRESS_SLOTS, SELF_AURAS, UNIT_AURAS, UNIT_SLOTS, PARTY_SLOTS = 12, 4, 16, 4, 24, 4
ERRAND_SLOTS, QUEST_SLOTS, OBJECTIVE_SLOTS, ITEM_SLOTS = 4, 12, 6, 64
QUEST_SIZE = QUEST.size + OBJECTIVE_SLOTS * OBJECTIVE.size
OBJECT = struct.Struct("<QI4fBBBx")        # guid, entry, x, y, z, distance, type, ready, marked
ERRANDS_TO_ITEMS = (CORPSE.size + 3 * 16 + ERRAND_SLOTS * ERRAND.size + QUEST_SLOTS * QUEST_SIZE + ITEM_SLOTS * ITEM.size
                    + 16 * OBJECT.size)
UNIT_SIZE = UNIT.size + UNIT_AURAS * AURA.size
OBS_SIZE = (HEAD.size + BAR_SLOTS * BAR.size + PRESS_SLOTS * PRESS.size + LOOT.size + ERRANDS_TO_ITEMS
            + SELF_AURAS * AURA.size
            + PARTY_SLOTS * MEMBER.size + UNIT_SLOTS * UNIT_SIZE)
ACTIONS = struct.Struct("<IHHQ")
ACTION = struct.Struct("<BBHIIfQ3fIQ")    # kind, flags, -, tag, spell, param, guid, x, y, z, -, target
OBS_MAGIC, ACT_MAGIC, VERSION = 0x3153424F, 0x31544341, 8
MOVE_TO, APPROACH, STOP, FACE, FACE_UNIT, CAST, CANCEL, ATTACK, STOP_ATTACK = range(1, 10)
TAPPED_BY_OTHER = 0x4
assert (HEAD.size, UNIT_SIZE, ACTION.size, OBS_SIZE) == (128, 152, 48, 8400)


def parse(body):
    h = HEAD.unpack_from(body, 0)   # Senses follow the observation; this policy has no use for them.
    if h[0] != OBS_MAGIC or h[1] != VERSION or h[3] != OBS_SIZE or len(body) < OBS_SIZE:
        return None
    me = dict(unit_count=h[2], tick=h[5], guid=h[7], attack_target=h[8], party_leader=h[9],
              health=h[14], power=h[16], moving=h[26], attacking=h[27], dead=h[30])
    at = HEAD.size
    me["bar"] = [BAR.unpack_from(body, at + i * BAR.size) for i in range(BAR_SLOTS)]
    at += BAR_SLOTS * BAR.size
    me["presses"] = [PRESS.unpack_from(body, at + i * PRESS.size) for i in range(PRESS_SLOTS)]
    at += PRESS_SLOTS * PRESS.size + LOOT.size + ERRANDS_TO_ITEMS + SELF_AURAS * AURA.size + PARTY_SLOTS * MEMBER.size
    units = []
    for i in range(me["unit_count"]):
        u = UNIT.unpack_from(body, at + i * UNIT_SIZE)
        units.append(dict(guid=u[0], entry=u[2], health=u[3], dynamic_flags=u[9],
                          distance=u[16], bearing=u[17], reach=u[19]))
    me["units"] = units
    return me


def action(kind, guid=0, spell=0, param=0.0, tag=0):
    return ACTION.pack(kind, 0, 0, tag, spell, param, guid, 0.0, 0.0, 0.0, 0, 0)


def decide(me, prey):
    if me["dead"]:
        return []
    alive = [u for u in me["units"] if u["health"] > 0]
    target = next((u for u in alive if u["guid"] == me["attack_target"]), None)
    if target is None:
        target = next((u for u in alive if u["entry"] in prey
                       and not u["dynamic_flags"] & TAPPED_BY_OTHER), None)
    if target is None:
        return []
    if target["distance"] > 4.0:
        return [] if me["moving"] else [action(APPROACH, target["guid"], param=2.5)]
    out = []
    if abs(target["bearing"]) > 0.3:
        out.append(action(FACE_UNIT, target["guid"]))
    if not me["attacking"] or me["attack_target"] != target["guid"]:
        out.append(action(ATTACK, target["guid"]))
    spell, _, cost, _, _, _, known, _, has_data = me["bar"][0]
    waiting = me["presses"][0][0] and me["presses"][0][4] in (1, 2)  # sent or started
    if spell and known and me["power"] >= (cost if has_data else 150) and not waiting:
        out.append(action(CAST, target["guid"], spell=spell, tag=me["tick"] & 0xFFFFFFFF))
    return out


def main():
    path, prey = sys.argv[1], {int(x) for x in sys.argv[2:]}
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        os.unlink(path)
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    sock.bind(path)
    seq = 0
    while True:
        data, sender = sock.recvfrom(65536)
        if len(data) < BUS.size or not sender:
            continue
        magic, kind, _, _, _ = BUS.unpack_from(data, 0)
        if magic != BUS_MAGIC or kind != K_OBSERVATION:
            continue
        me = parse(data[BUS.size:])
        if me is None:
            continue
        actions = decide(me, prey)
        if not actions:
            continue
        seq += 1
        body = ACTIONS.pack(ACT_MAGIC, VERSION, len(actions), me["tick"]) + b"".join(actions)
        try:
            sock.sendto(BUS.pack(BUS_MAGIC, K_ACTIONS, 0, seq, 0) + body, sender)
        except OSError:
            pass  # The character went away.


if __name__ == "__main__":
    main()
