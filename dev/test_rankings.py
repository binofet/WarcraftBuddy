#!/usr/bin/env python3
"""Checks tools/rankings.py: the old honor system's numbers, the periods, and honor across the server's midnight."""
import copy, datetime, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'tools'))
import rankings as r

# Two hundred players with 50 to 10,000 honor. The expected lines came out of vmangos' own functions, compiled: points earned, points now, rank.
EXPECT = [(0, (13000, 6500, 3)), (1, (11500, 6500, 3)), (4, (9833.333, 12959.333, 4)), (20, (6958.333, 15925, 5)), (100, (2480.769, 35200, 9)), (199, (12.698, 12986.85, 4))]
honor = [(200 - i) * 50 for i in range(200)]; edge, fx = r.scores(honor)
for i, want in EXPECT:
    old, level = (i * 977) % 60000, 20 + (i * 7) % 61
    got = r.earned_points(honor[i], edge, fx); now = min(r.decayed(got, old), r.most_points(level))
    assert abs(got - want[0]) < .01 and abs(now - want[1]) < .01 and r.rank(now) == want[2], (i, got, now, r.rank(now), want)
assert [r.rank(p) for p in (0, 1, 1999, 2000, 4999, 5000, 59999, 60000, 60001, 65000)] == [0, 1, 1, 2, 2, 3, 13, 14, 14, 14]
assert [r.most_points(v) for v in (10, 29, 30, 45, 58, 59, 60, 80)] == [6500, 6500, 7150, 28275, 59800, 62400, 65000, 65000]
points, n = 0.0, 0
while r.rank(points) < 14: points = r.decayed(13000, points); n += 1
assert n == 12                                                   # always first: Grand Marshal after twelve periods
assert r.decayed(0, 10000) == 9000 and r.decayed(0, 60000) == 57500      # who rests loses half of a fifth, 2,500 at most

# Weeks begin on Tuesday; a shorter period counts from the same Tuesday
at = lambda *a: int(datetime.datetime(*a).timestamp())
assert r.period_end(at(2026, 12, 26, 11, 7), 7, 1) == at(2026, 12, 29) and r.period_end(at(2026, 12, 29), 7, 1) == at(2027, 1, 5)
assert r.period_end(at(2026, 12, 26, 11, 7), 1, 1) == at(2026, 12, 27) and r.period_end(at(2026, 12, 26, 11, 7), .5, 1) == at(2026, 12, 26, 12)

assert r.gained((100, 7), (130, 7)) == 30 and r.gained((100, 7), (20, 160)) == 80 and r.gained((0, 0), (5, 0)) == 5 and r.gained((100, 7), (0, 0)) == 0

week = {'days': 7, 'weekday': 1}; kept = {}; keep = kept.__setitem__
me = lambda side, level, today, yesterday, kills: {'side': side, 'race': 'Orc', 'class': 'Mage', 'level': level, 'today': today, 'yesterday': yesterday, 'kills': kills}
t0 = at(2026, 12, 26, 11, 7); s = {'number': 1, 'start': t0, 'people': {}}
r.advance(s, {'Aa': me('horde', 60, 500, 90, 1000), 'Bb': me('horde', 45, 0, 0, 0)}, week, t0, keep)
assert s['people']['Aa']['earned'] == 0                              # what was earned before the starting line does not count
r.advance(s, {'Aa': me('horde', 60, 900, 90, 1014), 'Bb': me('horde', 45, 800, 0, 20), 'Cc': me('alliance', 80, 9999, 0, 400)}, week, t0 + 900, keep)
now = r.result(s['people'])
assert (now['Aa']['honor'], now['Aa']['kills'], now['Aa']['standing'], now['Aa']['rank']) == (400, 14, 0, 0), now      # one kill short
assert (now['Bb']['honor'], now['Bb']['standing']) == (800, 1) and now['Cc']['honor'] == 0 and not kept
before = copy.deepcopy(s['people'])
r.advance(s, {'Aa': me('horde', 60, 100, 950, 1015)}, week, at(2026, 12, 29, 0, 5), keep)
assert list(kept) == [1] and kept[1]['end'] == at(2026, 12, 29) and kept[1]['people']['Bb']['standing'] == 1 and kept[1]['people']['Aa']['honor'] == 400
assert s['number'] == 2 and s['people']['Bb']['points'] == kept[1]['people']['Bb']['points'] > 0 and before['Bb']['points'] == 0
assert s['people']['Aa']['earned'] - s['people']['Aa']['earned0'] == 150      # read after the end: it belongs to the new week
p = r.page(s, [kept[1]], week)
assert p['periods'][0]['horde'] == {'first': ['Bb', 800, 20, kept[1]['people']['Bb']['rank']], 'top': [], 'ranked': 1} and p['periods'][0]['alliance']['first'] is None and list(p['rose']) == ['Bb']
print('rankings: all checks pass')
