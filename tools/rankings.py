#!/usr/bin/env python3
"""Battleground rankings of the realm: reads everybody's honorable kills and writes site/data/rankings.json.

  tools/rankings.py --data DIR [--start FILE]     one reading (about ten seconds for 510 characters), then stop

DIR is the statistics collector's directory: names, races, classes and levels come from its stats.db, read only.
FILE is the first reading, taken before there was a page; it is used once, to begin DIR/rankings.json.
Kills are the client's own answer to `wb ctl <name> inventory`. An older client does not say them: such a
character is left out until it does, and one that does not answer keeps its last number.

Honor is not here. The purse goes down when gear is bought and stops at 75,000, and what was earned in all is
kept nowhere, so any number would be a guess.
"""
import concurrent.futures, json, math, os, re, sqlite3, subprocess, sys, time

ROOT = (os.environ.get('WB_ROOT') or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).rstrip('/') + '/'
GROUPS = ('brawl', 'brawl2', 'ab', 'lab1', 'lab2', 'lab3', 'nn', 'eots', 'av', 'sota', 'ioc')      # everybody who fights in battlegrounds
WEEK = 7 * 86400
# The part of a side that stood at or above each rank, from the first to the fourteenth: the standing brackets of
# patch 1.12, as the open server project vmangos keeps them (src/game/HonorMgr.cpp, GenerateScores).
SHARES = (1.000, 0.845, 0.697, 0.566, 0.436, 0.327, 0.228, 0.159, 0.100, 0.060, 0.035, 0.020, 0.008, 0.003)


def seats(n):
    """How many of n hold each rank or a higher one, rounded as the old servers did. Our one addition: the first of a side
    always holds the highest rank, also while the side is too small for a full seat."""
    s = [math.floor(x * n + 0.5) for x in SHARES]
    if n: s[-1] = max(1, s[-1])
    return s


def rank(standing, n):
    """The rank, 1 to 14, of the one who stands at this place (from 1) among n."""
    return max(i + 1 for i, k in enumerate(seats(n)) if standing <= k or i == 0)


def advance(state, kills, now):
    """Takes one reading into the state: a new week starts from the last reading before it, a new character from its first."""
    if now >= state['week'] + WEEK:
        state['week'] += (now - state['week']) // WEEK * WEEK
        state['base'] = dict(state['last'])
    for name, k in kills.items():
        if k is None: continue
        if k < state['base'].get(name, k + 1): state['base'][name] = k      # new here, or the character was made again
        state['last'][name] = k
    return state


def table(state, people, now):
    """The page's rows, best first: name, side, race, class, level, kills in all, kills this week, rank."""
    rows = []
    for side in ('alliance', 'horde'):
        got = sorted(((-k, n) for n, k in state['last'].items() if k > 0 and people.get(n, ('',))[0] == side))
        for i, (k, n) in enumerate(got):
            _, race, cls, level = people[n]
            rows.append([n, side, race, cls, level, -k, -k - state['base'][n], rank(i + 1, len(got))])
    return {'cols': ['name', 'side', 'race', 'class', 'level', 'kills', 'week', 'rank'], 'rows': rows, 'since': state['since'], 'week': state['week'],
            'waiting': sum(1 for n in people if n not in state['last']), 'generated': int(now)}


def ask(name):
    try: out = subprocess.run([ROOT + 'build/wb', 'ctl', name.lower(), 'inventory'], capture_output=True, text=True, timeout=8).stdout
    except (OSError, subprocess.TimeoutExpired): return name, None
    m = re.search(r'^honor: \d+ points, \d+ arena points, (\d+) kills', out, re.M)
    return name, int(m.group(1)) if m else None


def names():
    out = set()
    for g in GROUPS:
        try: out |= {r['name'] for r in json.load(open(ROOT + 'local/roster-%s.json' % g))}
        except (OSError, ValueError): pass
    return out


def write(path, obj):
    tmp = os.path.join(os.path.dirname(path), '.' + os.path.basename(path))
    with open(tmp, 'w') as f: json.dump(obj, f, separators=(',', ':'))
    os.replace(tmp, path)


def main(data, start=None):
    now = int(time.time()); path = data + 'rankings.json'
    who = names()
    db = sqlite3.connect('file:%sstats.db?mode=ro' % data, uri=True)
    people = {n: (side, race, cls, lv) for n, side, race, cls, lv in db.execute('select name, side, race, class, level from chars') if n in who and side and race and cls and lv}
    try: state = json.load(open(path))
    except FileNotFoundError:
        first = json.load(open(start)) if start else {'at': now, 'residents': {}}
        k = {n: v['kills'] for n, v in first['residents'].items() if v['kills'] is not None}
        state = {'since': first['at'], 'week': first['at'], 'base': dict(k), 'last': k}
    with concurrent.futures.ThreadPoolExecutor(8) as pool: kills = dict(pool.map(ask, sorted(people)))
    write(path, advance(state, kills, now))
    os.makedirs(data + 'site/data', exist_ok=True)
    write(data + 'site/data/rankings.json', table(state, people, now))


if __name__ == '__main__':
    a = sys.argv[1:]
    try: os.nice(15)
    except OSError: pass
    main((a[a.index('--data') + 1] if '--data' in a else ROOT + 'local/stats').rstrip('/') + '/', a[a.index('--start') + 1] if '--start' in a else None)
