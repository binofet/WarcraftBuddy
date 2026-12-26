#!/usr/bin/env python3
"""dev/kin_hours.py LOG...: writes examples/brains/world/kin_hours.lua to standard output: how long the middle one of
each race and class played from level 1 to each level. Read from the logs of characters begun at level 1: their
'stat' line, once a minute, four ticks a second, added up over restarts. A level fewer than half of them have
reached has no middle and is left out."""
import re, subprocess, sys, collections
RACE = {'Human': 1, 'Orc': 2, 'Dwarf': 3, 'Night Elf': 4, 'Undead': 5, 'Tauren': 6, 'Gnome': 7, 'Troll': 8, 'Blood Elf': 10, 'Draenei': 11}
CLASS = {'Warrior': 1, 'Paladin': 2, 'Hunter': 3, 'Rogue': 4, 'Priest': 5, 'Shaman': 7, 'Mage': 8, 'Warlock': 9, 'Druid': 11}
lives = {}
for path in sys.argv[1:]:
    grep = subprocess.Popen(['grep', '-aE', 'in world: level|lua: stat level', path], stdout=subprocess.PIPE)
    for line in grep.stdout:
        line = line.decode(errors='ignore')
        m = re.match(r'\S+ INF (\w+): in world: level (\d+) (.+?) (\w+), map', line)
        if m:
            lives.setdefault(m[1], {'from': int(m[2]), 'race': RACE.get(m[3]), 'class': CLASS.get(m[4]), 'before': 0, 'last': 0, 'at': {}})
            continue
        m = re.match(r'\S+ INF (\w+): lua: stat level=(\d+) .*?ticks=(\d+)', line)
        if not m or m[1] not in lives: continue
        life, ticks = lives[m[1]], int(m[3])
        if ticks < life['last']: life['before'] += life['last']
        life['last'] = ticks
        for level in range(2, int(m[2]) + 1): life['at'].setdefault(level, (life['before'] + ticks) // 4)
kinds = collections.defaultdict(list)
for life in lives.values():
    if life['from'] == 1 and life['race'] and life['class']:
        kinds['%d:%d' % (life['race'], life['class'])].append(life['at'])
        kinds['0:%d' % life['class']].append(life['at'])
print('-- Made by dev/kin_hours.py from the logs of %d characters begun at level 1. Seconds of play from' % sum(len(v) for k, v in kinds.items() if k[:2] != '0:'))
print('-- there to each level, for the middle one of each race and class ("race:class"; race 0: all')
print('-- of the class). They began together and crowded each other, so one who begins alone is')
print('-- far quicker at first: who is behind these has fallen a long way back.')
print('return {')
for kind in sorted(kinds, key=lambda k: tuple(map(int, k.split(':')))):
    ats, row = kinds[kind], []
    for level in range(2, 81):
        got = sorted(a.get(level, float('inf')) for a in ats)
        middle = got[len(got) // 2]
        if middle == float('inf'): break
        row.append('[%d] = %d' % (level, middle))
    print('  ["%s"] = { n = %d, %s },' % (kind, len(ats), ', '.join(row)))
print('}')
