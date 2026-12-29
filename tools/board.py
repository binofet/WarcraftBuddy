"""The dungeon board for the statistics page: who has pinned a note up, who is called, who is inside.

  tools/board.py --data DIR        one pass: writes DIR/site/data/board.json

The rows are the characters' own board: the ones written by hand in company.lua's M.OPEN, and the one each
instance of dungeon/instances.lua gets by existing there (dungeon_rows.lua's M.add) — every instance with
levels and a whole door, with its side and its levels; one nobody has a note or a group for is still a row.
No list of dungeons is written here; the files say.

The notes are the ones the characters write for each other (wb.post in examples/brains/world/company.lua),
read from their folder (WB_KEPT_DIR, else ~/.local/state/wb/kept); the calls and the runs are their own log
lines. Nothing is written back. Only names, class, level, side and times leave: no places, no accounts.
"""
import collections, glob, json, math, os, re, sys, time

HERE = os.path.dirname(os.path.abspath(__file__)) + '/'
ROOT = os.environ.get('WB_ROOT', HERE + '..').rstrip('/') + '/'
CLASSES = {1: 'Warrior', 2: 'Paladin', 3: 'Hunter', 4: 'Rogue', 5: 'Priest', 6: 'Death Knight', 7: 'Shaman', 8: 'Mage', 9: 'Warlock', 11: 'Druid'}
FRESH = 300          # company.lua: a note older than five minutes counts for nothing
TAIL = 1500000       # bytes read from the end of a log at the first pass
KEEP = 3 * 3600      # how long a finished group stays on the page
LONGEST = 3 * 3600   # a group with no end in the log is dropped then
LINE = re.compile(r'^(\d\d):(\d\d):(\d\d)\.\d+ INF (\w+): lua: company: (.*)')


def rows(text):
    """The boards out of company.lua: quest id -> its name, side, levels, size, whether it is a dungeon,
    and the fields the rows out of instances.lua read of it (dkey, journey, march, land)."""
    part = text[text.index('\nM.OPEN = {'):]
    part = part[:part.index('\n}')]
    out = {}
    for m in re.finditer(r'^  \[(-?\d+)\] = \{(.*?)(?=^  \[-?\d+\] = |\Z)', part, re.M | re.S):
        body = re.sub(r'--[^\n]*', '', m[2])
        def get(k, pat): f = re.search(r'\b%s = %s' % (k, pat), body); return f and f[1]
        name = get('name', r'"([^"]*)"')
        if not name: continue
        out[int(m[1])] = {'name': name, 'side': get('side', r'"(\w+)"'), 'low': int(get('low', r'(\d+)') or 0), 'high': int(get('high', r'(\d+)') or 0),
                          'size': int(get('players', r'(\d+)') or 5), 'dungeon': bool(get('dungeon', r'"(\w+)"')), 'far': 'march = true' in body or 'journey = true' in body,
                          'dkey': get('dungeon', r'"(\w+)"'), 'journey': 'journey = true' in body, 'march': 'march = true' in body, 'land': get('land', r'"(\w+)"')}
    return out


def _read(rel):
    """A file of the world's own: from the world's root, or from beside this tool."""
    try: return open(ROOT + rel).read()
    except OSError: return open(HERE + '../' + rel).read()


# The characters' board is not written here. dungeon_rows.lua's M.add reads examples/brains/dungeon/
# instances.lua and puts a row beside the hand-written ones of company.lua; these read the same files
# the same way, so the page shows the rows the characters show. Strings and comments are passed over,
# so a word inside one is never taken for a field.

def _match(text, i):
    """text[i] is the '{' of a table: the index just past its matching '}'."""
    depth, n = 0, len(text)
    while i < n:
        c = text[i]
        if c == '"' or c == "'":
            q = c; i += 1
            while i < n and text[i] != q:
                if text[i] == '\\': i += 1
                i += 1
            i += 1
            continue
        if text[i:i + 2] == '--':
            j = text.find('\n', i)
            i = n if j < 0 else j + 1
            continue
        if c == '{': depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0: return i + 1
        i += 1
    return n


def lua_fields(text, i):
    """The table whose '{' is at text[i]: its own fields as (name, value, kind) — kind str, num, bool,
    table or ident, a table's value kept as its raw text — and the index past the table's '}'."""
    out, n, depth, i = [], len(text), 1, i + 1
    while i < n:
        c = text[i]
        if c == '"' or c == "'":
            q = c; i += 1
            while i < n and text[i] != q:
                if text[i] == '\\': i += 1
                i += 1
            i += 1
            continue
        if text[i:i + 2] == '--':
            j = text.find('\n', i)
            i = n if j < 0 else j + 1
            continue
        if c == '{': depth += 1; i += 1; continue
        if c == '}':
            depth -= 1
            if depth == 0: return out, i + 1
            i += 1; continue
        if depth == 1:
            m = re.match(r'(\w+)\s*=\s*', text[i:])
            if m:
                key, j = m[1], i + m.end()
                if text[j:j + 1] == '{':
                    k = _match(text, j)
                    out.append((key, text[j:k], 'table')); i = k; continue
                if text[j] in '"\'':
                    q = text[j]; k = j + 1
                    while k < n and text[k] != q:
                        if text[k] == '\\': k += 1
                        k += 1
                    out.append((key, text[j + 1:k], 'str')); i = k + 1; continue
                m2 = re.match(r'-?[\d.]+(?:[eE][+-]?\d+)?', text[j:])
                if m2:
                    out.append((key, m2[0], 'num')); i = j + len(m2[0]); continue
                if text[j:j + 4] == 'true': out.append((key, True, 'bool')); i = j + 4; continue
                if text[j:j + 5] == 'false': out.append((key, False, 'bool')); i = j + 5; continue
                m3 = re.match(r'[\w.]+', text[j:])
                if m3: out.append((key, m3[0], 'ident')); i = j + len(m3[0]); continue
        i += 1
    return out, n


def _items(text, i):
    """The top-level '{ ... }' items of the table whose '{' is at text[i], in the file's order."""
    out, n, depth, i, start = [], len(text), 0, i + 1, None
    while i < n:
        c = text[i]
        if c == '"' or c == "'":
            q = c; i += 1
            while i < n and text[i] != q:
                if text[i] == '\\': i += 1
                i += 1
            i += 1
            continue
        if text[i:i + 2] == '--':
            j = text.find('\n', i)
            i = n if j < 0 else j + 1
            continue
        if c == '{':
            if depth == 0: start = i
            depth += 1
        elif c == '}':
            if depth == 0: break
            depth -= 1
            if depth == 0 and start is not None:
                out.append(text[start:i + 1]); start = None
        i += 1
    return out


def _point(raw):
    """A { x = ..., y = ... } table as (x, y); None when it is not one."""
    fd = dict((k, v) for k, v, _ in lua_fields(raw, 0)[0])
    try: return float(fd['x']), float(fd['y'])
    except (KeyError, ValueError): return None


def route_list(text):
    """ride.lua's M.ROUTES: each route's side and its two ends' map, x and y — what dock() reads."""
    m = re.search(r'M\.ROUTES\s*=\s*\{', text)
    if not m: return []
    out = []
    for item in _items(text, m.end() - 1):
        fd = dict((k, (v, kind)) for k, v, kind in lua_fields(item, 0)[0])
        ends = {}
        for end in ('a', 'b'):
            if fd.get(end, ('', ''))[1] == 'table':
                ef = dict((k, v) for k, v, _ in lua_fields(fd[end][0], 0)[0])
                try: ends[end] = {'map': int(float(ef['map'])), 'x': float(ef['x']), 'y': float(ef['y'])}
                except (KeyError, ValueError): pass
        if len(ends) == 2: out.append({'side': fd.get('side', ('', ''))[0], 'a': ends['a'], 'b': ends['b']})
    return out


def instance_list(text):
    """dungeon/instances.lua's M.instances in the file's order: each one's name, levels, land, team,
    its door's map and whether the door is whole (a door and a meeting place, no cut-off), the crossings
    over the sea, and the first boss it has — what M.add and number() read of each."""
    out = {}
    for m in re.finditer(r'M\.instances\.(\w+)\s*=\s*\{', text):
        fd = dict((k, (v, kind)) for k, v, kind in lua_fields(text, m.end() - 1)[0])
        name = fd.get('name', ('', ''))[0]
        if not name: continue
        levels = None
        if fd.get('levels', ('', ''))[1] == 'table':
            nums = re.findall(r'\d+', fd['levels'][0])
            if len(nums) >= 2: levels = int(nums[0]), int(nums[1])
        out_map, door_ok = None, False
        if fd.get('outside', ('', ''))[1] == 'table':
            of = dict((k, (v, kind)) for k, v, kind in lua_fields(fd['outside'][0], 0)[0])
            if of.get('map', ('', ''))[1] == 'num': out_map = int(float(of['map'][0]))
            door_ok = 'door' in of and 'meet' in of and 'cut_off' not in of
        across = {}
        if fd.get('across', ('', ''))[1] == 'table':
            af = dict((k, (v, kind)) for k, v, kind in lua_fields(fd['across'][0], 0)[0])
            for side in ('alliance', 'horde'):
                if af.get(side, ('', ''))[1] == 'table':
                    sf = dict((k, (v, kind)) for k, v, kind in lua_fields(af[side][0], 0)[0])
                    across[side] = {'by': _point(sf['by'][0]) if sf.get('by', ('', ''))[1] == 'table' else None,
                                    'bare': 'bare' in sf, 'dress': 'dress' in sf}
        first_boss = None
        if fd.get('stops', ('', ''))[1] == 'table':
            for item in _items(fd['stops'][0], 0):
                sf = dict((k, (v, kind)) for k, v, kind in lua_fields(item, 0)[0])
                if sf.get('boss', ('', ''))[1] == 'num':
                    first_boss = int(float(sf['boss'][0])); break
        out[m[1]] = {'name': name, 'levels': levels, 'out_map': out_map, 'door_ok': door_ok, 'across': across, 'first_boss': first_boss,
                     'land': fd['land'][0] if fd.get('land', ('', ''))[1] == 'str' else None,
                     'team': fd['team'][0] if fd.get('team', ('', ''))[1] == 'str' else None}
    return out


def _dock(routes, map_, by, side):
    """dungeon_rows.lua's dock(): of the routes of `side` that set down on `map`, the one whose pier
    lies nearest `by`; its departure end, or None when no route comes over the sea there."""
    best, least = None, None
    for r in routes:
        if r['side'] != side and r['side'] != 'both': continue
        for frm, to in ((r['a'], r['b']), (r['b'], r['a'])):
            if to['map'] == map_ and frm['map'] != map_:
                d = math.hypot(to['x'] - by[0], to['y'] - by[1])
                if least is None or d < least: best, least = frm, d
    return best


def _covered(open_rows, key, side):
    """dungeon_rows.lua's covered(): a row already on the board takes this dungeon for this side — a
    hand-written one does, having no land of its own; a journey does not."""
    for w in open_rows.values():
        if w.get('dkey') == key and not w.get('journey') and (w.get('side') == 'both' or w.get('side') == side) and not w.get('land'):
            return True
    return False


def instance_rows(inst_text, route_text, hand):
    """The rows M.add puts beside the hand-written ones: every instance with levels and a whole door,
    one row for each side it is open to, and one for those crossing over the sea when a ship of its own
    meets there; its number is the negative of its first boss's, as number() gives. A side a row already
    on the board covers, or an id already taken, gets none. The hand-written rows' dkey, journey and land
    say what is covered; the rows added here carry a land of their own and so cover nothing."""
    insts, routes, merged, out = instance_list(inst_text), route_list(route_text), dict(hand), {}
    for key, row in insts.items():
        if not (row['levels'] and row['out_map'] is not None and row['door_ok'] and not row['team']):
            continue                       # M.add: without levels, a cut-off door, or the raid team's alone
        for over in (False, True):
            sides, land, n = {}, None, 0
            for side in ('alliance', 'horde'):
                a = row['across'].get(side) or {}
                ship = _dock(routes, row['out_map'], a['by'], side) if over and a.get('by') and not a['bare'] and not a['dress'] else None
                if (row['land'] and row['land'] != side) or _covered(merged, key, side):
                    continue                          # its door is in one side's own country, or a row on the board covers this side
                if over:
                    if not ship or (land is not None and ship['map'] != land):
                        continue                      # no ship of its own meets here, or the sides would cross from different lands
                    sides[side], n, land = ship, n + 1, ship['map']
                else:
                    sides[side], n, land = True, n + 1, row['out_map']
            rid = -(row['first_boss'] * 10 + (1 if over else 0)) if row['first_boss'] is not None else None
            if n > 0 and rid is not None and rid not in merged:
                side = 'both' if n == 2 else ('horde' if 'horde' in sides else 'alliance')
                merged[rid] = {'dkey': key, 'journey': False, 'side': side, 'land': land}
                out[rid] = {'name': row['name'] or key, 'side': side, 'low': row['levels'][0], 'high': row['levels'][1], 'size': 5,
                            'dungeon': True, 'far': False, 'dkey': key, 'journey': False, 'march': False, 'land': land}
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
    hand = rows(_read('examples/brains/world/company.lua'))
    allrows = dict(hand)
    try:
        allrows.update(instance_rows(_read('examples/brains/dungeon/instances.lua'),
                                     _read('examples/brains/world/ride.lua'), hand))
    except OSError:
        pass                          # no instance list to be had: the hand-written rows alone, as before
    boards = [dict(r, id=q, notes=notes(kept, q, now)) for q, r in allrows.items()]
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
