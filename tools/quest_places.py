#!/usr/bin/env python3
"""Writes examples/brains/world/quest_places/<side>_<map>.lua: who gives which quests, and to whom.

    tools/quest_places.py <db_world dir of AzerothCore's published SQL> <FactionTemplate.dbc> <out dir> [index dir]

For world/quest_places.lua, which chooses where to go for quests. One line a giver that stands on that map:
    entry (o before an object's) | x | y | z | name | quests, each id:level:least level:races:before:group:crumb
races: the mask within the side, empty for all of it. before: PrevQuestID (below 0: that quest must be in the log).
group: ExclusiveGroup above 0, one of the group only. crumb: BreadcrumbForQuestId, no use once that one is taken.
Kept are the quests of tools/town_quests.py: no class, trade, reputation, seasonal, repeatable, group, dungeon or raid
quest. Places from our own indexes (spawns.bin, objects.bin: no event's creatures), quests and names from the SQL.
Built from AzerothCore's public world data; reference data, not the live realm.
"""
import collections, os, re, struct, sys
SRC, DBC, OUT = sys.argv[1:4]
IDX = sys.argv[4] if len(sys.argv) > 4 else os.path.expanduser('~/.local/share/wb')
FIELD = re.compile(r"'(?:[^'\\]|\\.|'')*'|[^,()]+")
WORLD = (0, 1, 530, 571)                                       # the open maps; inside a dungeon nobody looks for a town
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
def number(row, key): return int(float(row.get(key) or 0))
addon = {number(r, 'ID'): r for r in rows('quest_template_addon')}
off = {number(r, 'entry') for r in rows('disables') if number(r, 'sourceType') == 1}
quests = {}
for r in rows('quest_template'):
    i, a = number(r, 'ID'), addon.get(number(r, 'ID'), {})
    if i in off or not number(r, 'QuestType') or number(r, 'QuestLevel') <= 0 or number(r, 'QuestInfoID') or number(r, 'QuestSortID') <= 0: continue
    if number(a, 'AllowableClasses') or number(a, 'RequiredSkillID') or number(a, 'RequiredMinRepFaction') or number(a, 'SpecialFlags') & 1: continue
    quests[i] = (number(r, 'QuestLevel'), number(r, 'MinLevel'), number(r, 'AllowableRaces'), number(a, 'PrevQuestID'),
                 max(number(a, 'ExclusiveGroup'), 0), number(a, 'BreadcrumbForQuestId'))
b = open(DBC, 'rb').read()
n, fields, size, _ = struct.unpack_from('<4I', b, 4)
friend = {}
for i in range(n):
    r = struct.unpack_from('<%dI' % fields, b, 20 + i * size)
    friend[r[0]] = {'alliance': not r[5] & 3, 'horde': not r[5] & 5}           # not hostile to that side
who = {}
for r in rows('creature_template'): who['', number(r, 'entry')] = (r['name'], friend.get(number(r, 'faction'), {}))
both = {'alliance': True, 'horde': True}
for r in rows('gameobject_template'): who['o', number(r, 'entry')] = (r['name'], both)
gives = collections.defaultdict(set)
for kind, table in (('', 'creature_queststarter'), ('o', 'gameobject_queststarter')):
    for r in rows(table):
        if number(r, 'quest') in quests: gives[kind, number(r, 'id')].add(number(r, 'quest'))
where = {'': points('spawns.bin'), 'o': points('objects.bin')}
out = collections.defaultdict(list)
for (kind, entry), ids in sorted(gives.items()):
    name, ok = who.get((kind, entry), ('', {}))
    name = re.sub(r"[|\n\"\\]", '', name.strip("'").replace("\\'", "'").replace("''", "'"))
    for side, races in SIDES.items():
        if not ok.get(side): continue
        texts = []
        for i in sorted(ids):
            level, least, mask, before, group, crumb = quests[i]
            if mask and not mask & races: continue
            mask = '' if not mask or mask & races == races else mask & races
            texts.append(':'.join(str(v or '') for v in (i, level, least, mask, before, group, crumb)).rstrip(':'))
        if not texts: continue
        for m, x, y, z in where[kind].get(entry, [])[:1]:          # one that walks or stands in several places: the first
            if m not in WORLD: continue
            out[side, m].append('%s%d|%d|%d|%d|%s|%s' % (kind, entry, round(x), round(y), round(z), name, ' '.join(texts)))
os.makedirs(OUT, exist_ok=True)
for (side, m), lines in sorted(out.items()):
    with open(os.path.join(OUT, '%s_%d.lua' % (side, m)), 'w') as f:
        f.write('-- Written by tools/quest_places.py from AzerothCore\'s published world data: do not edit.\nreturn [[\n%s\n]]\n' % '\n'.join(lines))
    print(side, m, len(lines), 'givers', sum(len(l) + 1 for l in lines), 'bytes')
