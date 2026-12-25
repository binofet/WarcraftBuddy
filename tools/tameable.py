#!/usr/bin/env python3
"""Builds wb's index of tameable beasts from AzerothCore's public world data.

    tools/tameable.py <creature_template.sql> [out dir, default ~/.local/share/wb]

tameable.bin, "WBLIST01" like tools/vendors.py, with one key, 0: pairs of
numbers, a creature entry and its lowest level * 256 + highest level. A kind
is kept when it is a beast (type 1) with the tameable flag (type_flags 1), of
ordinary rank (0) and not exotic (type_flags 0x10000). Where they stand comes
from spawns.bin. Reference data, not the live realm.
"""
import csv, os, struct, sys
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser('~/.local/share/wb')
pairs = []
for line in open(src, encoding='utf8', errors='replace'):
    if not line.startswith('('): continue
    row = next(csv.reader([line.rstrip().rstrip(',;')[1:-1]], quotechar="'", escapechar='\\'))
    flags = int(row[33])
    if int(row[32]) != 1 or not flags & 1 or flags & 0x10000 or int(row[20]) != 0: continue
    lo, hi = max(1, min(255, int(row[10]))), max(1, min(255, int(row[11])))
    pairs.append((int(row[0]), min(lo, hi) * 256 + max(lo, hi)))
pairs.sort()
values = b''.join(struct.pack('<II', *p) for p in pairs)
os.makedirs(out, exist_ok=True)
path = os.path.join(out, 'tameable.bin')
with open(path + '.tmp', 'wb') as f:
    f.write(b'WBLIST01' + struct.pack('<I', 1) + struct.pack('<III', 0, 0, len(pairs) * 2) + values)
os.replace(path + '.tmp', path)
print(len(pairs), 'tameable kinds ->', path)
