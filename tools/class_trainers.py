#!/usr/bin/env python3
"""Writes examples/brains/world/class_trainers/<side>.lua: every class trainer not hostile to that side, on every map.

    tools/class_trainers.py <db_world dir of AzerothCore's published SQL> <FactionTemplate.dbc> <out dir> [services.bin]

For world/lessons_away.lua: wb.services tells only of the map we are on. One line a trainer:
    class map x y z entry top
top: the highest level any of its lessons asks for (6 for the starting zones' trainers, 80 for the rest). Who teaches what
is from AzerothCore's public world data, where they stand from our own index (tools/services.py); not the live realm.
"""
import os, re, struct, sys
SRC, DBC, OUT = sys.argv[1:4]
INDEX = sys.argv[4] if len(sys.argv) > 4 else os.path.expanduser('~/.local/share/wb/services.bin')
HOSTILE = {'alliance': 1 | 2, 'horde': 1 | 4}            # a faction template's enemies: 1 players, 2 the Alliance, 4 the Horde
def rows(table, width):
    for line in open(os.path.join(SRC, table + '.sql'), encoding='utf8', errors='replace'):
        m = re.match(r'\(' + ','.join([r'(\d+)'] * width), line)
        if m: yield tuple(map(int, m.groups()))
b = open(DBC, 'rb').read()
n, fields, size, _ = struct.unpack_from('<4I', b, 4)
enemies = {r[0]: r[5] for r in (struct.unpack_from('<%dI' % fields, b, 20 + i * size) for i in range(n))}
cls = {i: need for i, kind, need in rows('trainer', 3) if kind == 0 and need}      # kind 0: a class's
top = {}
for r in rows('trainer_spell', 9): top[r[0]] = max(top.get(r[0], 0), r[8])
teaches = dict(rows('creature_default_trainer', 2))
b = open(INDEX, 'rb').read()
n, = struct.unpack_from('<I', b, 8)
os.makedirs(OUT, exist_ok=True)
stand = [struct.unpack_from('<IfffIIHBB', b, 12 + i * 28) for i in range(n)]
for side, mask in HOSTILE.items():
    lines = sorted({(cls[t], m, round(x), round(y), round(z), entry, top[t]) for m, x, y, z, entry, _, faction, _, _ in stand
                    for t in [teaches.get(entry)] if t in cls and t in top and not enemies.get(faction, 0) & mask})
    with open(os.path.join(OUT, side + '.lua'), 'w') as f:
        f.write("-- Written by tools/class_trainers.py from AzerothCore's published world data: do not edit.\nreturn [[\n%s\n]]\n" % '\n'.join('%d %d %d %d %d %d %d' % l for l in lines))
    print(side, len(lines))
