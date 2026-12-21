#!/usr/bin/env python3
"""Builds wb's service index from AzerothCore's public world data: every
spawned NPC that offers a service, by map.

    tools/services.py <creature_template.sql> <creature.sql> [out, default ~/.local/share/wb/services.bin]

"WBSERV01", u32 rows, then rows sorted by map: u32 map, f32 x, y, z, u32 entry,
u32 npcflag, u16 faction template, u8 class a class trainer teaches (0 = not
one), u8 0. Reference data, not the live realm.
"""
import csv, os, re, struct, sys
template, spawns = sys.argv[1], sys.argv[2]
out = sys.argv[3] if len(sys.argv) > 3 else os.path.expanduser('~/.local/share/wb/services.bin')
SERVICE = 0x10 | 0x20 | 0x40 | 0x80 | 0x1000 | 0x2000 | 0x4000 | 0x10000 | 0x20000 | 0x200000 | 0x400000
CLASSES = {'warrior': 1, 'paladin': 2, 'hunter': 3, 'rogue': 4, 'priest': 5, 'death knight': 6,
           'shaman': 7, 'mage': 8, 'warlock': 9, 'druid': 11}
kinds = {}
for line in open(template, encoding='utf8', errors='replace'):
    if not line.startswith('('): continue
    row = next(csv.reader([line.rstrip().rstrip(',;')[1:-1]], quotechar="'", escapechar='\\'))
    flags = int(row[14])
    if not flags & SERVICE: continue
    m = re.match(r'(.+) trainer$', (row[7] or '').strip().lower())
    kinds[int(row[0])] = (flags, int(row[13]) & 0xffff, CLASSES.get(m.group(1), 0) if m and flags & 0x20 else 0)
row = re.compile(r'^\((\d+),(\d+),\d+,\d+,(\d+),\d+,\d+,\d+,\d+,-?\d+,(-?[\d.e+-]+),(-?[\d.e+-]+),(-?[\d.e+-]+),')
rows = []
for line in open(spawns, encoding='utf8', errors='replace'):
    m = row.match(line)
    if not m or int(m.group(2)) not in kinds: continue
    entry = int(m.group(2))
    rows.append((int(m.group(3)), float(m.group(4)), float(m.group(5)), float(m.group(6)), entry) + kinds[entry])
rows.sort()
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out + '.tmp', 'wb') as f:
    f.write(b'WBSERV01' + struct.pack('<I', len(rows)))
    for r in rows: f.write(struct.pack('<IfffIIHBB', *r, 0))
os.replace(out + '.tmp', out)
print(len(kinds), 'kinds,', len(rows), 'service NPCs,', sum(1 for r in rows if r[7]), 'class trainers ->', out)
