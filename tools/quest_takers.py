#!/usr/bin/env python3
"""Writes examples/brains/world/quest_takers/<side>_<map>.lua: where a finished quest is taken, and what it brings.

    tools/quest_takers.py <db_world dir of AzerothCore's published SQL> <FactionTemplate.dbc> <QuestXP.dbc> <out dir> [index dir]

For world/over_sea.lua: wb.spawns tells only of the map we are on. One line a quest whose taker stands on that map:
    id x y z level xp
xp: by the quest's own level (QuestXP.dbc), before what is taken off for being over it. Kept: every quest that brings any
and is not repeatable, of a taker not hostile to the side. Places from our own indexes, the first of several; the rest
from AzerothCore's public world data, not the live realm.
"""
import collections, os, re, struct, sys
SRC, DBC, XP, OUT = sys.argv[1:5]
IDX = sys.argv[5] if len(sys.argv) > 5 else os.path.expanduser('~/.local/share/wb')
FIELD = re.compile(r"'(?:[^'\\]|\\.|'')*'|[^,()]+")
WORLD = (0, 1, 530)
SIDES = {'alliance': 1101, 'horde': 690}
def rows(table):
    columns = []
    for line in open(os.path.join(SRC, table + '.sql'), encoding='utf8', errors='replace'):
        m = re.match(r'\s+`(\w+)`', line)
        if m: columns.append(m[1])
        elif line.startswith('('): yield dict(zip(columns, (v.strip() for v in FIELD.findall(line.strip().rstrip(',;')[1:-1]))))
def points(name):
    b = open(os.path.join(IDX, name), 'rb').read()
    n, = struct.unpack_from('<I', b, 8)
    base, out = 12 + n * 12, {}
    for i in range(n):
        entry, at, count = struct.unpack_from('<III', b, 12 + i * 12)
        out[entry] = [struct.unpack_from('<Ifff', b, base + (at + k) * 16) for k in range(count)]
    return out
def table(path):
    b = open(path, 'rb').read()
    n, fields, size, _ = struct.unpack_from('<4I', b, 4)
    return [struct.unpack_from('<%dI' % fields, b, 20 + i * size) for i in range(n)]
def number(row, key): return int(float(row.get(key) or 0))
friend = {r[0]: {'alliance': not r[5] & 3, 'horde': not r[5] & 5} for r in table(DBC)}
xp = {r[0]: r[1:] for r in table(XP)}
again = {number(r, 'ID') for r in rows('quest_template_addon') if number(r, 'SpecialFlags') & 1}
quests = {}
for r in rows('quest_template'):
    i, level, d = number(r, 'ID'), number(r, 'QuestLevel'), number(r, 'RewardXPDifficulty')
    if i not in again and 0 < level <= 80 and xp[level][d]: quests[i] = (level, xp[level][d], number(r, 'AllowableRaces'))
who = {number(r, 'entry'): friend.get(number(r, 'faction'), {}) for r in rows('creature_template')}
both = {'alliance': True, 'horde': True}
out = collections.defaultdict(dict)
for kind, name, index in (('', 'creature_questender', 'spawns.bin'), ('o', 'gameobject_questender', 'objects.bin')):
    where = points(index)
    for r in rows(name):
        i, entry = number(r, 'quest'), number(r, 'id')
        if i not in quests: continue
        level, brings, mask = quests[i]
        for side, races in SIDES.items():
            if mask and not mask & races or not (both if kind else who.get(entry, {})).get(side): continue
            for m, x, y, z in where.get(entry, [])[:1]:
                if m in WORLD: out[side, m].setdefault(i, '%d %d %d %d %d %d' % (i, round(x), round(y), round(z), level, brings))
os.makedirs(OUT, exist_ok=True)
for (side, m), lines in sorted(out.items()):
    with open(os.path.join(OUT, '%s_%d.lua' % (side, m)), 'w') as f:
        f.write('-- Written by tools/quest_takers.py from AzerothCore\'s published world data: do not edit.\nreturn [[\n%s\n]]\n' % '\n'.join(lines[i] for i in sorted(lines)))
    print(side, m, len(lines), 'quests', sum(len(l) + 1 for l in lines.values()), 'bytes')
