#!/usr/bin/env python3
"""The realm's player-versus-player ranks, by the honor system the game had until patch 2.0.

  tools/rankings.py --data DIR     one reading of everybody who fights in battlegrounds, then stop

The rules are those of patch 1.12 as the open server project vmangos has them (src/game/HonorMgr.cpp: GenerateScores,
CalculateRpEarning, CalculateRpDecay, MaximumRpAtLevel, CalculateRank; World.cpp: MinHonorKills, RpDecay):
each period everybody with 15 honorable kills stands in his side by the honor he earned; the place gives rank points, from
0 to 13,000; a fifth of the points he had falls away; the points, bounded by his level, give the rank.

DIR is the statistics collector's directory: races, classes and levels come from its stats.db, read only. Written there:
  rankings/settings.json      {"days": 7, "weekday": 1}: the length of a period, and the day it starts (Monday is 0), at midnight
  rankings/state.json         the running period, and what everybody had at the last reading
  rankings/period-NNNN.json   the result of each finished period; never written again
  site/data/rankings.json     what the page shows

Honor comes from the realm server's own fields in each client, "today" and "yesterday" (`wb ctl <name> self <field>`): they count
on when the purse is full or emptied, and over a restart of the client. The server's day changes at midnight UTC, so two
readings must never lie more than a day apart.
"""
import concurrent.futures, datetime, json, math, os, re, sqlite3, subprocess, sys, time

ROOT = (os.environ.get('WB_ROOT') or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).rstrip('/') + '/'
GROUPS = ('brawl', 'brawl2', 'ab', 'lab1', 'lab2', 'lab3', 'nn', 'eots', 'av', 'sota', 'ioc')      # everybody who fights in battlegrounds
TODAY, YESTERDAY, KILLS = 0x4ca, 0x4cb, 0x4cc
SETTINGS = {'days': 7, 'weekday': 1}      # the American realms had their weekly reset on Tuesday

MIN_KILLS = 15
DECAY = 0.2
BRACKETS = (1.000, 0.845, 0.697, 0.566, 0.436, 0.327, 0.228, 0.159, 0.100, 0.060, 0.035, 0.020, 0.008, 0.003)      # the part of a side at or above each
POINTS = (0, 400) + tuple(1000 * i for i in range(1, 13)) + (13000,)


def scores(honor):
    """The honor at each bracket's edge, from a side's honor in falling order."""
    at = lambda i: honor[i - 1] if 1 <= i <= len(honor) else 0
    edge = [math.floor(b * len(honor) + 0.5) for b in BRACKETS]
    fx = [0.0] * 15; top = False
    for i in range(1, 14):
        h = at(edge[i]) + at(edge[i] + 1) if at(edge[i]) else 0
        fx[i] = h / 2
        if not top and not h: fx[i] = honor[0] if fx[i - 1] else 0; top = True
    if not top: fx[14] = honor[0]
    return edge, fx


def earned_points(h, edge, fx):
    i = 0
    while i < 14 and edge[i] > 0 and fx[i] <= h: i += 1
    if i and fx[i] > h >= fx[i - 1]: return (POINTS[i] - POINTS[i - 1]) * (h - fx[i - 1]) / (fx[i] - fx[i - 1]) + POINTS[i - 1]
    return float(POINTS[i])


def decayed(new, old):
    d = new - math.floor(DECAY * old + 0.5)
    if d < 0: d = max(d / 2, -2500)
    return old + d


def most_points(level):
    if level <= 29: return 6500
    if level <= 35: return 7150 + 975 * (level - 30)
    if level <= 39: return 12025 + 1300 * (level - 35)
    if level <= 43: return 17225 + 1625 * (level - 39)
    if level <= 52: return 23725 + 2275 * (level - 43)
    if level <= 60: return 44200 + 2600 * (level - 52)
    return 65000


def rank(points):
    """0 for none, 1 Private or Scout, 14 Grand Marshal or High Warlord."""
    if points <= 0: return 0
    if points < 2000: return 1
    return 14 if points > 60000 else int(points / 5000) + 2


def result(people):
    """The period's result if it ended with these people: name -> honor, kills, standing (0: too few kills), points earned, points now, rank."""
    out = {}
    for side in ('alliance', 'horde'):
        in_side = {n: (p['earned'] - p['earned0'], p['kills'] - p['kills0']) for n, p in people.items() if p['side'] == side}
        order = sorted((n for n, (h, k) in in_side.items() if k >= MIN_KILLS), key=lambda n: (-in_side[n][0], n))
        edge, fx = scores([in_side[n][0] for n in order]) if order else ((), ())
        place = {n: i + 1 for i, n in enumerate(order)}
        for n, (h, k) in in_side.items():
            old = people[n]['points']; got = earned_points(h, edge, fx) if n in place else 0.0
            new = decayed(got, old)
            if n in place: new = min(new, most_points(people[n]['level']))
            new = round(max(new, 0), 1)
            out[n] = {'honor': h, 'kills': k, 'standing': place.get(n, 0), 'got': round(got, 1), 'points': new, 'rank': rank(new)}
    return out


def period_end(start, days, weekday):
    """The first boundary after start. Boundaries lie `days` apart, at midnight, counted from the given day of the week."""
    if days <= 0: raise ValueError('a period needs a length')
    first = datetime.datetime(2026, 12, 21) + datetime.timedelta(days=weekday)      # that week's Monday, before the first period; local time
    t = datetime.datetime.fromtimestamp(start)
    return int((first + datetime.timedelta(days=days) * (math.floor((t - first) / datetime.timedelta(days=days)) + 1)).timestamp())


def gained(old, new):
    """Honor between two readings of (today, yesterday). When the server's day changed, today's count moved to yesterday."""
    (t0, y0), (t1, y1) = old, new
    return t1 - t0 if y1 == y0 and t1 >= t0 else max(y1 - t0, 0) + t1


def advance(state, reading, settings, now, keep):
    """Closes the periods that ended before now, each with what was known at its end, then takes in the reading.
    keep(number, record) stores a finished period."""
    while now >= (end := period_end(state['start'], settings['days'], settings['weekday'])):
        res = result(state['people'])
        keep(state['number'], {'number': state['number'], 'start': state['start'], 'end': end, 'days': settings['days'],
             'people': {n: dict(res[n], **{k: state['people'][n][k] for k in ('side', 'race', 'class', 'level')}, before=state['people'][n]['points']) for n in res}})
        for n, p in state['people'].items():
            p.update(points=res[n]['points'], best=max(p['best'], res[n]['rank']), earned0=p['earned'], kills0=p['kills'])
        state['number'] += 1; state['start'] = end
    for n, r in reading.items():
        p = state['people'].get(n)
        if p is None: p = state['people'][n] = {'earned': 0, 'earned0': 0, 'kills': r['kills'], 'kills0': r['kills'], 'points': 0.0, 'best': 0}
        else: p['earned'] += gained((p['today'], p['yesterday']), (r['today'], r['yesterday']))
        p.update(r)
        p['kills0'] = min(p['kills0'], p['kills'])      # fewer kills than before: the character was made again
    state['read'] = now
    return state


def ask(name):
    """today, yesterday, kills; None when the client does not answer, or the server's day changes just now."""
    def field(i):
        out = subprocess.run([ROOT + 'build/wb', 'ctl', name.lower(), 'self', str(i)], capture_output=True, text=True, timeout=8).stdout
        m = re.match(r'field %d = 0x([0-9a-f]{8})$' % i, out.strip())
        return int(m.group(1), 16) if m else None
    try: y, t, k, again = field(YESTERDAY), field(TODAY), field(KILLS), field(YESTERDAY)
    except (OSError, subprocess.TimeoutExpired): return name, None
    return name, None if None in (y, t, k) or y != again else {'today': t, 'yesterday': y, 'kills': k}


def names():
    out = set()
    for g in GROUPS:
        try: out |= {r['name'] for r in json.load(open(ROOT + 'local/roster-%s.json' % g))}
        except (OSError, ValueError): pass
    return out


def write(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = os.path.join(os.path.dirname(path), '.' + os.path.basename(path))
    with open(tmp, 'w') as f: json.dump(obj, f, separators=(',', ':'))
    os.replace(tmp, path)


def page(state, periods, settings):
    """What the page shows: the standing so far with the rank each would get, the ranks held, and every finished period."""
    res = result(state['people']); rows = []
    for n, p in sorted(state['people'].items()):
        r = res[n]
        if p['kills']: rows.append([n, p['side'], p['race'], p['class'], p['level'], p['kills'], r['honor'], r['kills'], r['standing'], r['points'], r['rank'], p['points'], rank(p['points']), p['best']])
    old = []; rose = {}
    for q in periods:
        first = lambda side: next(([n, v['honor'], v['kills'], v['rank']] for n, v in q['people'].items() if v['side'] == side and v['standing'] == 1), None)
        top = lambda side: sorted(n for n, v in q['people'].items() if v['side'] == side and v['rank'] == 14)
        old.append({'number': q['number'], 'start': q['start'], 'end': q['end'], **{s: {'first': first(s), 'top': top(s), 'ranked': sum(1 for v in q['people'].values() if v['side'] == s and v['standing'])} for s in ('alliance', 'horde')}})
        for n, v in q['people'].items():
            if v['standing'] or v['points']: rose.setdefault(n, []).append([q['number'], v['standing'], v['points'], v['rank']])
    return {'cols': ['name', 'side', 'race', 'class', 'level', 'total', 'honor', 'kills', 'standing', 'soon', 'soonrank', 'points', 'rank', 'best'], 'rows': rows,
            'number': state['number'], 'start': state['start'], 'end': period_end(state['start'], settings['days'], settings['weekday']), 'days': settings['days'],
            'min_kills': MIN_KILLS, 'periods': old, 'rose': rose, 'generated': state['read']}


def main(data):
    now = int(time.time()); own = data + 'rankings/'
    try: settings = {**SETTINGS, **json.load(open(own + 'settings.json'))}
    except FileNotFoundError: settings = SETTINGS; write(own + 'settings.json', settings)
    who = names()
    db = sqlite3.connect('file:%sstats.db?mode=ro' % data, uri=True)
    people = {n: {'side': s, 'race': r, 'class': c, 'level': lv} for n, s, r, c, lv in db.execute('select name, side, race, class, level from chars') if n in who and s and r and c and lv}
    with concurrent.futures.ThreadPoolExecutor(8) as pool: got = {n: dict(r, **people[n]) for n, r in pool.map(ask, sorted(people)) if r}
    try: state = json.load(open(own + 'state.json'))
    except FileNotFoundError: state = {'number': 1, 'start': now, 'people': {}}
    file = lambda n: own + 'period-%04d.json' % n
    write(own + 'state.json', advance(state, got, settings, now, lambda n, rec: write(file(n), rec)))
    write(data + 'site/data/rankings.json', page(state, [json.load(open(file(n))) for n in range(1, state['number'])], settings))


if __name__ == '__main__':
    a = sys.argv[1:]
    try: os.nice(15)
    except OSError: pass
    main((a[a.index('--data') + 1] if '--data' in a else ROOT + 'local/stats').rstrip('/') + '/')
