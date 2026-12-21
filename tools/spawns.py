#!/usr/bin/env python3
"""Builds wb's spawn indexes from AzerothCore's public world data.

    tools/spawns.py <creature.sql> [out, default ~/.local/share/wb/spawns.bin]
    tools/spawns.py --objects <gameobject.sql> [out, default ~/.local/share/wb/objects.bin]

The file answers "where does this kind of creature stand": "WBSPAWN1", u32
entry count, then per entry (sorted) u32 entry, u32 first point, u32 points;
then the points: u32 map, f32 x, y, z. wb maps it read-only, so every process
shares one copy. It is reference data, not the live realm: a realm may differ.
"""
import os, re, struct, sys
objects = sys.argv[1] == '--objects'
args = sys.argv[2:] if objects else sys.argv[1:]
src = args[0]
out = args[1] if len(args) > 1 else os.path.expanduser('~/.local/share/wb/' + ('objects.bin' if objects else 'spawns.bin'))
if objects:   # guid, id, map, zone, area, spawnMask, phaseMask, x, y, z
    row = re.compile(r'^\((\d+),(\d+),()()(\d+),\d+,\d+,\d+,\d+,(-?[\d.e+-]+),(-?[\d.e+-]+),(-?[\d.e+-]+),')
else:         # guid, id1, id2, id3, map, zone, area, spawnMask, phaseMask, equipment, x, y, z
    row = re.compile(r'^\((\d+),(\d+),(\d+),(\d+),(\d+),\d+,\d+,\d+,\d+,-?\d+,(-?[\d.e+-]+),(-?[\d.e+-]+),(-?[\d.e+-]+),')
by = {}
for line in open(src, encoding='utf8', errors='replace'):
    m = row.match(line)
    if not m: continue
    point = (int(m.group(5)), float(m.group(6)), float(m.group(7)), float(m.group(8)))
    for entry in {int(g) for g in m.group(2, 3, 4) if g} - {0}:
        by.setdefault(entry, []).append(point)
os.makedirs(os.path.dirname(out), exist_ok=True)
index, points = b'', b''
at = 0
for entry in sorted(by):
    index += struct.pack('<III', entry, at, len(by[entry]))
    for p in by[entry]: points += struct.pack('<Ifff', *p)
    at += len(by[entry])
with open(out + '.tmp', 'wb') as f: f.write(b'WBSPAWN1' + struct.pack('<I', len(by)) + index + points)
os.replace(out + '.tmp', out)
print(len(by), 'kinds,', at, 'spawns ->', out)
