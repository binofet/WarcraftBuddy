#!/usr/bin/env python3
"""Builds wb's item-source index from AzerothCore's public loot tables.

    tools/loot.py <dir with creature_loot_template.sql, gameobject_loot_template.sql,
                   reference_loot_template.sql, gameobject_template.sql>
                  <creature_template.sql> [out dir, default ~/.local/share/wb]

item_sources.bin ("WBLIST01" like tools/quests.py): item id -> pairs of u32:
entry (bit 31 set = a game object) and chance in hundredths of a percent
(0 = shares what its group leaves). At most 24 sources an item, likeliest
first. Reference data, not the live realm.
"""
import csv, os, re, struct, sys
src, templates = sys.argv[1], sys.argv[2]
out = sys.argv[3] if len(sys.argv) > 3 else os.path.expanduser('~/.local/share/wb')
row = re.compile(r'^\((\d+),(\d+),(\d+),(-?[\d.]+),')

def table(name):   # loot id -> [(item, reference, chance)]
    t = {}
    for line in open(os.path.join(src, name + '.sql'), encoding='utf8', errors='replace'):
        m = row.match(line)
        if m: t.setdefault(int(m.group(1)), []).append((int(m.group(2)), int(m.group(3)), abs(float(m.group(4)))))
    return t

refs = table('reference_loot_template')
def expand(rows, scale=1.0, depth=0):   # -> {item: chance}
    got = {}
    for item, ref, chance in rows:
        if ref:
            if depth < 4:
                for i, c in expand(refs.get(ref, []), scale * (chance or 100.0) / 100.0, depth + 1).items():
                    got[i] = max(got.get(i, 0), c)
        else:
            got[item] = max(got.get(item, 0), chance * scale)
    return got

sources = {}   # item -> {key: chance}
def credit(loot, keys):
    for item, chance in loot.items():
        s = sources.setdefault(item, {})
        for k in keys: s[k] = max(s.get(k, 0), chance)

by_loot = {}
for line in open(templates, encoding='utf8', errors='replace'):
    if not line.startswith('('): continue
    r = next(csv.reader([line.rstrip().rstrip(',;')[1:-1]], quotechar="'", escapechar='\\'))
    if int(r[34]): by_loot.setdefault(int(r[34]), []).append(int(r[0]))
for loot_id, rows in table('creature_loot_template').items():
    if loot_id in by_loot: credit(expand(rows), by_loot[loot_id])
by_loot = {}
for line in open(os.path.join(src, 'gameobject_template.sql'), encoding='utf8', errors='replace'):
    if not line.startswith('('): continue
    r = next(csv.reader([line.rstrip().rstrip(',;')[1:-1]], quotechar="'", escapechar='\\'))
    if int(r[1]) in (3, 25) and int(r[9]): by_loot.setdefault(int(r[9]), []).append(int(r[0]) | 1 << 31)   # chest, fishing hole: Data1
for loot_id, rows in table('gameobject_loot_template').items():
    if loot_id in by_loot: credit(expand(rows), by_loot[loot_id])

index, values, at = b'', b'', 0
for item in sorted(sources):
    best = sorted(sources[item].items(), key=lambda kv: -kv[1])[:24]
    index += struct.pack('<III', item, at, len(best) * 2)
    for key, chance in best: values += struct.pack('<II', key, min(int(round(chance * 100)), 10000))
    at += len(best) * 2
os.makedirs(out, exist_ok=True)
path = os.path.join(out, 'item_sources.bin')
with open(path + '.tmp', 'wb') as f: f.write(b'WBLIST01' + struct.pack('<I', len(sources)) + index + values)
os.replace(path + '.tmp', path)
print(len(sources), 'items,', at // 2, 'sources ->', path)
