#!/usr/bin/env python3
"""examples/brains/dungeon/neutral.lua: the faction templates that are neither
friends nor enemies of players, from the game's own FactionTemplate.dbc.
Creatures of these stand quiet until they are struck; a blow at everything
around strikes them. Usage: gen_neutral.py <FactionTemplate.dbc> > neutral.lua"""
import struct, sys
b = open(sys.argv[1], "rb").read()
count, fields, size, _ = struct.unpack("<4I", b[4:20])
PLAYERS = 1 | 2 | 4      # the groups: every player, Alliance, Horde
ids = []
for i in range(count):
    r = struct.unpack("<6I", b[20 + i * size:20 + i * size + 24])
    if not (r[4] & PLAYERS or r[5] & PLAYERS):
        ids.append(r[0])
print("-- Made by dev/tools/gen_neutral.py from FactionTemplate.dbc: neither friend nor enemy of players.")
print("local set = {}")
print("for _, id in ipairs({")
for i in range(0, len(ids), 20):
    print("  " + ", ".join(map(str, ids[i:i + 20])) + ",")
print("}) do set[id] = true end")
print("return set")
