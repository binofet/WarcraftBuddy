#!/usr/bin/env python3
"""Builds wb's ground-danger index from AzerothCore's public world data.

    tools/levels.py <creature.sql> <creature_template.sql> <FactionTemplate.dbc> [out, default ~/.local/share/wb/levels.bin]

The file answers "how strong are the creatures that would attack me here":
"WBLEVEL1", u32 cell count, then cells sorted by (map, cx, cy): u32 map, i16 cx,
i16 cy (50 yd squares, floor(x / 50)), then u8 typical and highest level of the
creatures hostile to the Alliance, and the same two for the Horde (0 = none).
Creatures that offer a service, critters, those that attack neither side, rares
and spawns outside the ordinary phase are left out. Reference data, not the live realm.
"""
import os, re, struct, sys, statistics
spawn_sql, template_sql, dbc = sys.argv[1:4]
out = sys.argv[4] if len(sys.argv) > 4 else os.path.expanduser('~/.local/share/wb/levels.bin')

b = open(dbc, 'rb').read()
assert b[:4] == b'WDBC'
records, fields, size, _ = struct.unpack_from('<4I', b, 4)
hostile = {}   # faction template -> (to alliance, to horde)
for i in range(records):
    r = struct.unpack_from('<%dI' % fields, b, 20 + i * size)
    enemy = r[5]   # id, faction, flags, our mask, friend mask, enemy mask
    hostile[r[0]] = (bool(enemy & 3), bool(enemy & 5))   # 1 all players, 2 Alliance, 4 Horde

def split(row):   # the fields of one "(...)," SQL tuple; strings may hold commas and \' quotes
    fields, cur, quoted, i = [], '', False, 0
    while i < len(row):
        c = row[i]
        if quoted:
            if c == '\\': cur += row[i:i + 2]; i += 2; continue
            if c == "'": quoted = False
            cur += c
        elif c == "'": quoted = True; cur += c
        elif c == ',': fields.append(cur); cur = ''
        else: cur += c
        i += 1
    fields.append(cur)
    return fields

kinds = {}   # entry -> (level, to alliance, to horde)
for line in open(template_sql, encoding='utf8', errors='replace'):
    if not line.startswith('('): continue
    f = split(line.rstrip().rstrip(',;')[1:-1])
    try:
        entry, low, high, faction, npcflag, kind = int(f[0]), int(f[10]), int(f[11]), int(f[13]), int(f[14]), int(f[32])
        rank = int(f[20])
    except (ValueError, IndexError):
        continue
    a, h = hostile.get(faction, (False, False))
    if npcflag or kind in (8, 10, 11, 12) or not (a or h): continue   # critter, not specified, totem, companion
    # A rare (rank 2 or 4) is one creature that is seldom up, listed at every place it may appear: the Sewer Beast
    # (level 50, six points in Stormwind's canals) made six cells of Stormwind "ground of level 50" for a level-20
    # Alliance character on its way to a trainer (Elndan, 23 Dec). It is a thing to meet, not the ground's level.
    if rank in (2, 4): continue
    kinds[entry] = (min(255, (low + high) // 2), a, h)

# guid, id1-3, map, zone, area, spawnMask, phaseMask, equipment, x, y. Only spawns
# in the ordinary phase (bit 1): the Battle for the Undercity's Stormwind Elite
# (level 75, phase 128) made the Undercity's edge "ground of level 75" for a
# level-32 Horde resident who never sees them (Mughil, 23 Dec).
row = re.compile(r'^\((\d+),(\d+),(\d+),(\d+),(\d+),\d+,\d+,\d+,(\d+),-?\d+,(-?[\d.e+-]+),(-?[\d.e+-]+),')
cells = {}
for line in open(spawn_sql, encoding='utf8', errors='replace'):
    m = row.match(line)
    if not m or not int(m.group(6)) & 1: continue
    k = kinds.get(int(m.group(2)))
    if not k: continue
    key = (int(m.group(5)), int(float(m.group(7)) // 50), int(float(m.group(8)) // 50))
    c = cells.setdefault(key, ([], []))
    if k[1]: c[0].append(k[0])
    if k[2]: c[1].append(k[0])

def pair(levels): return (int(statistics.median(levels)), max(levels)) if levels else (0, 0)
data = b''.join(struct.pack('<IhhBBBB', key[0], key[1], key[2], *pair(c[0]), *pair(c[1])) for key, c in sorted(cells.items()))
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out + '.tmp', 'wb') as f: f.write(b'WBLEVEL1' + struct.pack('<I', len(cells)) + data)
os.replace(out + '.tmp', out)
print(len(kinds), 'hostile kinds,', len(cells), 'cells ->', out)
