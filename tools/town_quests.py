#!/usr/bin/env python3
"""Writes examples/brains/world/town_quests.lua: how many quests start at each town for each level.

    tools/town_quests.py <dir with quest_template.sql, quest_template_addon.sql> <FactionTemplate.dbc> [index dir] > town_quests.lua

A town is an innkeeper with a flight master of the same side within 300 yd; its quests are those started by givers
within 300 yd (spawns.bin, objects.bin, giver_quests.bin, services.bin: our own indexes). Counted for a level: what
quest.lua takes of its own accord: quest level from five under us to three above, its least level reached, for our
side, and no class, trade, reputation, seasonal, repeatable, group, dungeon or raid quest. Built from AzerothCore's
public world data; reference data, not the live realm.
"""
import math, os, re, struct, sys
SRC, DBC = sys.argv[1], sys.argv[2]
IDX = sys.argv[3] if len(sys.argv) > 3 else os.path.expanduser('~/.local/share/wb')
TOP = 80
def rows(name):
    for line in open(os.path.join(SRC, name), encoding='utf8', errors='replace'):
        if line.startswith('('): yield line
quests, addon = {}, {}
for line in rows('quest_template.sql'):
    if ",'" not in line: continue
    h = line[1:line.index(",'")].split(',')
    quests[int(h[0])] = dict(method=int(h[1]), level=int(h[2]), least=int(h[3]), sort=int(h[4]), info=int(h[5]), races=int(h[-1]))
for line in rows('quest_template_addon.sql'):
    h = line[1:line.rindex(')')].split(',')
    addon[int(h[0])] = dict(cls=int(h[2]), skill=int(h[10]), rep=int(h[14]), special=int(h[17]))
def points(name):
    b = open(os.path.join(IDX, name), 'rb').read()
    n, = struct.unpack_from('<I', b, 8)
    base, out = 12 + n * 12, {}
    for i in range(n):
        entry, at, count = struct.unpack_from('<III', b, 12 + i * 12)
        out[entry] = [struct.unpack_from('<Ifff', b, base + (at + k) * 16) for k in range(count)]
    return out
creatures, objects = points('spawns.bin'), points('objects.bin')
b = open(os.path.join(IDX, 'giver_quests.bin'), 'rb').read()
n, = struct.unpack_from('<I', b, 8)
base, givers = 12 + n * 12, []
for i in range(n):
    entry, at, count = struct.unpack_from('<III', b, 12 + i * 12)
    starts = [v & 0x3fffffff for v in struct.unpack_from('<%dI' % count, b, base + at * 4) if not v & 0x40000000]
    for m, x, y, z in (objects if entry >> 31 else creatures).get(entry & 0x7fffffff, []): givers.append((m, x, y, starts))
b = open(DBC, 'rb').read()
n, fields, size, _ = struct.unpack_from('<4I', b, 4)
friend = {}
for i in range(n):
    r = struct.unpack_from('<%dI' % fields, b, 20 + i * size)
    friend[r[0]] = (not r[5] & 3, not r[5] & 5)              # not hostile to the Alliance, to the Horde
b = open(os.path.join(IDX, 'services.bin'), 'rb').read()
n, = struct.unpack_from('<I', b, 8)
inns, flights = [], []
for i in range(n):
    m, x, y, z, entry, flags, faction, _, _ = struct.unpack_from('<IfffIIHBB', b, 12 + i * 28)
    if flags & 0x10000: inns.append((m, x, y, entry, friend.get(faction, (False, False))))
    if flags & 0x2000: flights.append((m, x, y, friend.get(faction, (False, False))))
RACES = (1101, 690)
def takes(quest, level, side):
    q, a = quests.get(quest), addon.get(quest, {})
    return bool(q) and q['method'] != 0 and q['level'] > 0 and level - 5 <= q['level'] <= level + 3 and q['least'] <= level and \
        (not q['races'] or q['races'] & RACES[side] != 0) and q['info'] == 0 and q['sort'] > 0 and \
        not (a.get('cls') or a.get('skill') or a.get('rep') or a.get('special', 0) & 1)
print("-- Written by tools/town_quests.py: do not edit. Quests that start within 300 yd of an inn, by our level (first number:")
print("-- the level the list begins at), then the inn's map and its y; one table a side; what is not listed is none.")
print("return {")
for side, name in ((0, 'alliance'), (1, 'horde')):
    print("  %s = {" % name)
    for m, x, y, entry, ok in sorted(set(inns)):
        if not ok[side] or not any(f[0] == m and f[3][side] and math.hypot(f[1] - x, f[2] - y) < 300 for f in flights): continue
        near = {q for g in givers if g[0] == m and math.hypot(g[1] - x, g[2] - y) <= 300 for q in g[3]}
        counts = [sum(takes(q, level, side) for q in near) for level in range(1, TOP + 1)]
        if not any(counts): continue
        first, last = next(i for i, c in enumerate(counts) if c), max(i for i, c in enumerate(counts) if c)
        print("    [%d] = { %d, { %s }, %d, %.0f }," % (entry, first + 1, ', '.join(map(str, counts[first:last + 1])), m, y))
    print("  },")
print("}")
