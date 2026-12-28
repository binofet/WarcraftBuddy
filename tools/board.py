"""The dungeon board for the statistics page: who has pinned a note up, who is called, who is inside.

  tools/board.py --data DIR        one pass: writes DIR/site/data/board.json

The notes are the ones the characters write for each other (wb.post in examples/brains/world/company.lua),
read from their folder (WB_KEPT_DIR, else ~/.local/state/wb/kept); the calls and the runs are their own log
lines. Nothing is written back. Only names, class, level, side and times leave: no places, no accounts.
"""
import collections, glob, json, os, re, sys, time

HERE = os.path.dirname(os.path.abspath(__file__)) + '/'
ROOT = os.environ.get('WB_ROOT', HERE + '..').rstrip('/') + '/'
CLASSES = {1: 'Warrior', 2: 'Paladin', 3: 'Hunter', 4: 'Rogue', 5: 'Priest', 6: 'Death Knight', 7: 'Shaman', 8: 'Mage', 9: 'Warlock', 11: 'Druid'}
FRESH = 300          # company.lua: a note older than five minutes counts for nothing
TAIL = 1500000       # bytes read from the end of a log at the first pass
KEEP = 3 * 3600      # how long a finished group stays on the page
LONGEST = 3 * 3600   # a group with no end in the log is dropped then
LINE = re.compile(r'^(\d\d):(\d\d):(\d\d)\.\d+ INF (\w+): lua: company: (.*)')


def rows(text):
    """The boards out of company.lua: quest id -> its name, side, levels, size, whether it is a dungeon."""
    part = text[text.index('\nM.OPEN = {'):]
    part = part[:part.index('\n}')]
    out = {}
    for m in re.finditer(r'^  \[(-?\d+)\] = \{(.*?)(?=^  \[-?\d+\] = |\Z)', part, re.M | re.S):
        body = re.sub(r'--[^\n]*', '', m[2])
        def get(k, pat): f = re.search(r'\b%s = %s' % (k, pat), body); return f and f[1]
        name = get('name', r'"([^"]*)"')
        if not name: continue
        out[int(m[1])] = {'name': name, 'side': get('side', r'"(\w+)"'), 'low': int(get('low', r'(\d+)') or 0), 'high': int(get('high', r'(\d+)') or 0),
                          'size': int(get('players', r'(\d+)') or 5), 'dungeon': bool(get('dungeon', r'"(\w+)"')), 'far': 'march = true' in body or 'journey = true' in body}
    return out


def note(text):
    """One pinned note: a flat Lua table of numbers, strings and truths. None when it is not one."""
    if not text.startswith('return {'): return None
    out = {}
    for k, v in re.findall(r'\["(\w+)"\]=("[^"]*"|true|false|-?[\d.]+(?:e[+-]?\d+)?)', text):
        out[k] = v[1:-1] if v[0] == '"' else v == 'true' if v in ('true', 'false') else float(v)
    return out


def notes(kept, quest, now):
    """Those on one board now, the longest waiting first. A note's own times are on the characters' clock; its file says when that was."""
    out = []
    for p in glob.glob('%s/board-company%s/*.pub' % (kept, 'n%d' % -quest if quest < 0 else quest)):
        try: old = now - os.path.getmtime(p); n = note(open(p, errors='replace').read(9000))
        except OSError: continue          # taken down while we looked
        if not n or old > FRESH: continue
        out.append({'name': os.path.basename(p)[:-4], 'class': CLASSES.get(int(n.get('class', 0)), '?'), 'level': int(n.get('level', 0)), 'side': n.get('side'),
                    'waits': max(0, int(old + n.get('time', 0) - n.get('since', n.get('time', 0)))), 'runs': int(n.get('times', 0) or 0), 'quest': bool(n.get('holds'))})
    return sorted(out, key=lambda n: (-n['waits'], n['name']))


def stamp(h, m, s, now):
    """A log line has a time of day and no date: the last such time before now."""
    d = time.localtime(now)
    t = time.mktime((d.tm_year, d.tm_mon, d.tm_mday, h, m, s, 0, 0, -1))
    return t if t <= now + 90 else t - 86400


def read(state, logs, now):
    """The new log lines since the last pass, in order of time: (when, who, what)."""
    out = []
    for p in logs:
        try:
            size = os.path.getsize(p); at = state.get(p)
            if at is None or at > size: at = max(0, size - TAIL)
            at = max(at, size - 4 * TAIL)
            with open(p, 'rb') as h: h.seek(at); b = h.read(size - at)
        except OSError: continue
        end = b.rfind(b'\n') + 1
        state[p] = at + end
        for line in b[:end].split(b'\n'):
            if b'lua: company: ' not in line: continue
            m = LINE.match(line.decode('utf8', 'replace'))
            if m: out.append((stamp(int(m[1]), int(m[2]), int(m[3]), now), m[4], m[5]))
    return sorted(out)


def follow(groups, talk, lines, now):
    """The groups' story from their own words: called, met, inside, back."""
    def find(name, *phases): return next((g for g in reversed(groups) if name in g['who'] and g['phase'] in phases), None)
    for t, who, what in lines:
        me = who.lower()
        if m := re.match(r'(\w+(?:, \w+)*) meet for (.*), \d+ s$', what):
            names = m[1].split(', ')
            groups.append({'for': m[2], 'who': names, 'caller': me, 'phase': 'meeting', 'at': t})
            talk.append([t, who, 'We meet for %s.' % m[2]])
        elif m := re.match(r'calling ((?:\w+, )*\w+) for (.*) \(quest', what):
            talk.append([t, who, 'Who comes along to %s? %s?' % (m[2], ', '.join(n.capitalize() for n in m[1].split(', ')))])
        elif m := re.match(r'(\w+) calls for (.*) \(quest -?\d+\): going', what):
            talk.append([t, who, 'I am in, %s!' % m[1].capitalize()])
        elif m := re.match(r'(\w+(?:, \w+)*) for (.*): the run begins', what):
            names = m[1].split(', ')
            g = next((g for g in reversed(groups) if g['phase'] in ('meeting', 'inside') and len(set(g['who']) & set(names)) >= 3), None)
            if not g: g = {'for': m[2], 'caller': names[0]}; groups.append(g)
            if g.get('phase') != 'inside': g.update(phase='inside', at=t, who=names)
        elif m := re.match(r'back from (.*?) after (\d+) min: (.*?), (\d+) bosses down', what):
            g = find(me, 'inside', 'done')
            if g and g['phase'] == 'inside': g.update(phase='done', at=t, minutes=int(m[2]), bosses=int(m[4]), clear=m[3] == 'the run is done')
        elif what.startswith('over for quest'):
            g = find(me, 'meeting')
            if g and g.get('caller') == me: g['phase'] = 'off'
    keep = [g for g in groups if g['phase'] != 'off' and now - g['at'] < (KEEP if g['phase'] == 'done' else LONGEST)]
    return keep[-400:], talk[-60:]


def once(data, now=None):
    now = now or time.time()
    kept = os.environ.get('WB_KEPT_DIR') or os.path.expanduser('~/.local/state/wb/kept')
    own = data + 'board-state.json'
    try: s = json.load(open(own))
    except (OSError, ValueError): s = {'at': {}, 'groups': [], 'talk': []}
    s['groups'], s['talk'] = follow(s['groups'], s['talk'], read(s['at'], sorted(glob.glob(ROOT + 'local/run/born*.log')), now), now)
    try: src = open(ROOT + 'examples/brains/world/company.lua').read()
    except OSError: src = open(HERE + '../examples/brains/world/company.lua').read()
    boards = []
    for q, r in rows(src).items():
        boards.append(dict(r, id=q, notes=notes(kept, q, now)))
    boards.sort(key=lambda b: (-b['dungeon'], -len(b['notes']), b['name']))
    born = set()          # those born in this world: a child gets a mark on its note
    for p in glob.glob(ROOT + 'local/roster-gen*.json'):
        try: born |= {r['name'].lower() for r in json.load(open(p))}
        except (OSError, ValueError, KeyError, TypeError): pass
    out = {'born': sorted(born), 'generated': int(now), 'boards': boards, 'groups': sorted(s['groups'], key=lambda g: -g['at']), 'talk': s['talk'][::-1]}
    for path, obj in ((own, s), (data + 'site/data/board.json', out)):
        with open(path + '.new', 'w') as h: json.dump(obj, h, separators=(',', ':'))
        os.replace(path + '.new', path)
    return out


if __name__ == '__main__':
    a = sys.argv[1:]
    o = once((a[a.index('--data') + 1] if '--data' in a else ROOT + 'local/stats').rstrip('/') + '/')
    print(sum(len(b['notes']) for b in o['boards']), 'notes;', dict(collections.Counter(g['phase'] for g in o['groups'])))
