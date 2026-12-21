#!/usr/bin/env python3
"""Builds wb's vendor indexes from AzerothCore's public npc_vendor.sql.

    tools/vendors.py <npc_vendor.sql> [out dir, default ~/.local/share/wb]

vendor_items.bin (vendor entry -> item ids) and item_vendors.bin (item id ->
vendor entries), both "WBLIST01" like tools/quests.py. Only goods sold for
money are kept. Reference data, not the live realm.
"""
import os, re, struct, sys
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser('~/.local/share/wb')
row = re.compile(r'^\((\d+),-?\d+,(-?\d+),\d+,\d+,(\d+),')
items, vendors = {}, {}
for line in open(src, encoding='utf8', errors='replace'):
    m = row.match(line)
    if not m or int(m.group(2)) <= 0 or int(m.group(3)) != 0: continue
    items.setdefault(int(m.group(1)), []).append(int(m.group(2)))
    vendors.setdefault(int(m.group(2)), []).append(int(m.group(1)))
def write(path, table):
    index, values, at = b'', b'', 0
    for key in sorted(table):
        index += struct.pack('<III', key, at, len(table[key]))
        values += struct.pack('<%dI' % len(table[key]), *sorted(table[key]))
        at += len(table[key])
    with open(path + '.tmp', 'wb') as f: f.write(b'WBLIST01' + struct.pack('<I', len(table)) + index + values)
    os.replace(path + '.tmp', path)
    print(len(table), 'keys,', at, 'values ->', path)
os.makedirs(out, exist_ok=True)
write(os.path.join(out, 'vendor_items.bin'), items)
write(os.path.join(out, 'item_vendors.bin'), vendors)
