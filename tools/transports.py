#!/usr/bin/env python3
"""Builds wb's transport index from AzerothCore's public gameobject_template.sql.

    tools/transports.py <gameobject_template.sql> [out, default ~/.local/share/wb/transports.bin]

Every type-15 template (a boat or zeppelin that runs a taxi path on a clock):
"WBTRAN01", u32 row count, then 64-byte rows sorted by entry: u32 entry,
u32 taxi path (data0), u32 move speed (data1), u32 acceleration (data2),
u32 flags (bit 0: data8, a script can stop it), 44 bytes of name, NUL padded.
wb works the path itself out from the client's TaxiPathNode.dbc
(src/data/transports.cpp). Reference data, not the live realm.
"""
import os, re, struct, sys
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser('~/.local/share/wb/transports.bin')
text = r"'((?:[^'\\]|\\.)*)'"   # entry, type, displayId, name, IconName, castBarCaption, unk1, size, Data0..
row = re.compile(r'^\((\d+),15,\d+,' + text + ',' + text + ',' + text + ',' + text + r',-?[\d.e+-]+,((?:-?\d+,){24})')
rows = {}
for line in open(src, encoding='utf8', errors='replace'):
    m = row.match(line)
    if not m: continue
    data = [int(v) for v in m.group(6).split(',')[:24]]
    name = re.sub(r'\\(.)', r'\1', m.group(2)).encode('utf8')[:43]
    rows[int(m.group(1))] = struct.pack('<5I44s', int(m.group(1)), data[0], max(data[1], 0), data[2], 1 if data[8] else 0, name)
os.makedirs(os.path.dirname(out) or '.', exist_ok=True)
with open(out + '.tmp', 'wb') as f: f.write(b'WBTRAN01' + struct.pack('<I', len(rows)) + b''.join(rows[e] for e in sorted(rows)))
os.replace(out + '.tmp', out)
print(len(rows), 'transports ->', out)
