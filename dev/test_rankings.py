#!/usr/bin/env python3
"""Checks tools/rankings.py: how many hold each rank, the week's starting line, and who is on the list."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'tools'))
import rankings as r

assert r.seats(1000) == [1000, 845, 697, 566, 436, 327, 228, 159, 100, 60, 35, 20, 8, 3]
assert r.seats(100)[-3:] == [2, 1, 1] and r.seats(0)[-1] == 0
assert [r.rank(i, 1000) for i in (1, 3, 4, 8, 9, 845, 846, 1000)] == [14, 14, 13, 13, 12, 2, 1, 1]
assert r.rank(1, 1) == 14 and r.rank(1, 40) == 14 and r.rank(40, 40) == 1
assert all(r.rank(i, 255) >= r.rank(i + 1, 255) for i in range(1, 255))

s = {'since': 1000, 'week': 1000, 'base': {'Aa': 50, 'Bb': 9}, 'last': {'Aa': 50, 'Bb': 9}}
r.advance(s, {'Aa': 60, 'Bb': None, 'Cc': 500}, 2000)
assert s['last'] == {'Aa': 60, 'Bb': 9, 'Cc': 500} and s['base'] == {'Aa': 50, 'Bb': 9, 'Cc': 500}, s     # one silent, one new: no week of 500
who = {'Aa': ('horde', 'Orc', 'Mage', 20), 'Bb': ('alliance', 'Human', 'Mage', 80), 'Cc': ('horde', 'Troll', 'Priest', 44), 'Dd': ('horde', 'Orc', 'Rogue', 30)}
t = r.table(s, who, 2000)
assert t['rows'] == [['Bb', 'alliance', 'Human', 'Mage', 80, 9, 0, 14], ['Cc', 'horde', 'Troll', 'Priest', 44, 500, 0, 14], ['Aa', 'horde', 'Orc', 'Mage', 20, 60, 10, 2]], t
assert t['waiting'] == 1
r.advance(s, {'Aa': 75}, 1000 + 2 * r.WEEK + 5)      # nobody read for a week: the new week starts from the last reading
assert s['week'] == 1000 + 2 * r.WEEK and s['base']['Aa'] == 60 and s['last']['Aa'] == 75, s
r.advance(s, {'Aa': 3}, 1000 + 2 * r.WEEK + 9)       # made again
assert s['base']['Aa'] == 3
print('rankings: all checks pass')
