#!/usr/bin/env python3
"""Realm statistics collector: one light reader that keeps history in SQLite and writes
small JSON files for the statistics page (tools/stats_site).

  tools/statsd.py --data DIR            follow for ever: live files each minute, history every five
  tools/statsd.py --data DIR --once     catch up with the logs, take one sample, write all files, stop
  ... --rebuild                         forget what was read from the logs and read them again (the minute samples stay)
  ... --publish tools/stats_publish.sh  after each pass, send the files: "live" each minute, "all" every five

Start the one that follows for ever with tools/stats_start.sh. It needs WB_ROOT when it runs from a worktree.

DIR (default local/stats) gets stats.db and site/ (the page from tools/stats_site, and data/*.json).
Reads only: the group logs in local/run (each followed from where the last pass stopped), the
rosters (names and sides only), and one `wb discover` and one `docker stats` per minute. Its only ctl calls are
those of tools/rankings.py, four short ones for each battleground fighter every fifteen minutes.

Machines. Characters can be played by several machines. `wb discover` here sees all of them (through a relay), so every
count of characters is the whole realm. Processor and memory belong to one machine: this one is measured here, each other
one tells its own in local/machines/<any>.json (see `others`), and costs are only ever added up over machines whose
figure is known. What is read from logs needs the log here: most arrive by themselves in local/run, and those that do not
are fetched as local/stats/far_logs.json says (see `fetch`). How many of each machine's characters wrote a line that was
read here is counted, and the page says who is missing.

Time. Log lines carry a time of day and no date: every line is dated by counting midnights
back from the file's last write. Lines of the dungeon and raid policies also carry the
policy's own clock ("DG 160674.3 ..."); it starts again whenever the client starts, so two
days can show the same reading, and it is used for nothing here.

Nothing written here holds an account name, a host name, a path or an address; the
owner's character is written as "Owner" and the owner's companions are not named.
"""
import collections, glob, gzip, json, math, os, re, shlex, shutil, sqlite3, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__)) + '/'
ROOT = (os.environ.get('WB_ROOT') or os.path.dirname(HERE.rstrip('/'))).rstrip('/') + '/'   # where build/wb and local/ are
STEP = 60   # seconds from one reading to the next; the page tells by it when the readings have stopped
GROUPS = {'wsg': ('Warsong Gulch 10v10, level 30s', 'battleground'), 'ab': ('Arathi Basin 15v15', 'battleground'),
          'av': ('Alterac Valley 40v40, level 80', 'battleground'), 'lab1': ('Warsong lab, level 30', 'battleground'),
          'lab2': ('Warsong lab, level 40', 'battleground'), 'lab3': ('Warsong lab, level 50', 'battleground'),
          'nn': ('Warsong neural-net group, level 60', 'battleground'), 'brawl': ('Residents of Hillsbrad', 'world'),
          'brawl2': ('New residents of Hillsbrad', 'world'), 'aw': ('Alliance questers', 'world'), 'hw': ('Horde questers', 'world'),
          'born': ('Newcomers (scale test)', 'world'), 'dga': ('Alliance dungeon party', 'dungeon'),
          'dgh': ('Horde dungeon party', 'dungeon'), 'owner': ("The owner's party", 'dungeon'), 'raid': ('Raid teams', 'raid')}
INSTANCES = {'rfc': 'Ragefire Chasm', 'wc': 'Wailing Caverns', 'dm': 'The Deadmines', 'sfk': 'Shadowfang Keep', 'bfd': 'Blackfathom Deeps',
             'stocks': 'The Stockade', 'stockade': 'The Stockade', 'gnomer': 'Gnomeregan', 'rfk': 'Razorfen Kraul', 'brd': 'Blackrock Depths',
             'lbrs': 'Lower Blackrock Spire', 'ubrs': 'Upper Blackrock Spire', 'scholo': 'Scholomance', 'strat': 'Stratholme',
             'strat_ud': 'Stratholme (service gate)'}
RAIDS = ('Molten Core', 'Blackwing Lair', "Zul'Gurub", "Ruins of Ahn'Qiraj", "Temple of Ahn'Qiraj", "Onyxia's Lair", 'Naxxramas')
ALLIANCE = {'Human', 'Dwarf', 'Night Elf', 'Gnome', 'Draenei'}
ACT = ('idle', 'rest', 'fight', 'quest', 'errand', 'loot', 'explore', 'travel', 'dead', 'stuck')
BUCKET = 600

SCHEMA = """
create table if not exists meta(k text primary key, v text);
create table if not exists offsets(file text primary key, inode int, pos int, day int, tod real);
create table if not exists samples(ts int primary key, online int, cpu real, mem_mb int, procs int, lat_med int, lat_p95 int,
  in_combat int, dead int, j text);
create table if not exists ev(src text, grp text, leader text, clock real, ts real, kind text, n int, name text, kv text,
  unique(src, leader, clock, kind, n, name));
create index if not exists ev_ts on ev(src, ts);
create table if not exists bg(ts real, grp text, winner text);
create index if not exists bg_i on bg(grp, ts);
create table if not exists world(bucket int, grp text, quests int default 0, levelups int default 0, deaths int default 0,
  bg_seats int default 0, primary key(bucket, grp));
create table if not exists act(bucket int, grp text, idle int default 0, rest int default 0, fight int default 0, quest int default 0,
  errand int default 0, loot int default 0, explore int default 0, travel int default 0, dead int default 0, stuck int default 0,
  primary key(bucket, grp));
create table if not exists pvp(ts real, victim text, level int, x int, y int, side text, helpers text, lines int);
create table if not exists rally(ts real, grp text, side text, plan text, attackers int, coming int, arrived int, lived int);
create table if not exists deaths(ts real, who text, grp text, level int, map int, x int, y int, killer text);
create index if not exists deaths_ts on deaths(ts);
create table if not exists chars(name text primary key, grp text, side text, race text, class text, level int, money int,
  quests int default 0, deaths int default 0, levelups int default 0, dist real default 0, damage int default 0, healing int default 0,
  first_ts real, last_ts real);
create table if not exists rate(ts int, grp text, damage int, healing int, n int, primary key(ts, grp));
create table if not exists econ(ts real, who text, grp text, kind text, item text, qty int, copper int, wait int, other text);
create index if not exists econ_ts on econ(ts);
create table if not exists offer(ts int primary key, sellers int, items int, stock int, low int, high int);
create table if not exists notable(ts real, who text, kind text, text text);
create table if not exists bgm(scene text, first int, last int, map int, players int, lvl_min int, lvl_max int, damage int, healing int,
  deaths int, objectives int, winner text, byclass text, primary key(scene, first));
"""

RE_HEAD = re.compile(rb'^(\d\d):(\d\d):(\d\d)\.(\d+) \w+ (\w+): (.*)')
RE_KV = re.compile(r'(\w+)=(\S+)')
RE_STAT = re.compile(r'(\w+)=(-?\d+)')
ECON = {                                              # the same lines dev/economy.py counts
    'ordered': re.compile(r'supply: ordered (?:(\d+) )?(.+?) of (\w+) at (\d+)c'),
    'got': re.compile(r'supply: got (\d+) (.+?) from (\w+) (?:by hand )?for (\d+)c, (-?\d+) minutes'),
    'won': re.compile(r'market: bought (\d+) (.+?) for (\d+)c'),
    'no': re.compile(r'supply: \w+ asked for (\d+) (.+?): no, (.+)'),
    'lost': re.compile(r'supply: order of (\d+) (.+?) from (\w+) never came'),
    'posted': re.compile(r'supply: posted (\d+) (.+?) to (\w+) for (\d+)c, (-?\d+) minutes'),
    'made': re.compile(r'artisan: made (?:(\d+) )?(.+?), (\d+) of our own'),
    'node': re.compile(r'artisan: node (.+?): .*taken=([1-9]\d*)'),
    'look': re.compile(r'supply: board (\d+) sellers'),
    'hour': re.compile(r'artisan: hour .*money=(\d+)'),
}
BG_MAPS = {489: 'Warsong Gulch', 529: 'Arathi Basin', 30: 'Alterac Valley', 566: 'Eye of the Storm'}


def private():
    """What must not be published, from local/stats/private.json (never in the repository):
    {"rename": {"a character's name in lower case": "Owner"}, "owner_logs": ["first part of a log file's name"],
     "companions": "a roster file under the root whose characters are not to be named"}. With no file, nothing is renamed."""
    p = {'rename': {}, 'owner_logs': [], 'companions': ''}
    try: p.update(json.load(open(ROOT + 'local/stats/private.json')))
    except (OSError, ValueError): pass
    p['rename'] = {k.lower(): v for k, v in p['rename'].items()}; p['owner_logs'] = set(p['owner_logs']) | {'owner'}
    return p


PRIVATE = private()


# A log is written in order, so a time of day that steps back by more than this is a midnight, even when a quiet
# leader wrote nothing for most of a day (15:09, then 14:40 the next afternoon).
BACK = 120


def group_of(fname):
    b = os.path.basename(fname)[:-4].split('-')[0]
    if b.startswith('born'): return 'born'
    if b in PRIVATE['owner_logs']: return 'owner'
    return b


def dungeon_group(grp):
    """The dungeon parties are dga and dgh and any later five named dg<number><side letter>; a new one is known by its log's name."""
    m = re.match(r'dg(\d+)([ah])$', grp or '')
    if m and grp not in GROUPS: GROUPS[grp] = ('%s dungeon party %s' % ('Alliance' if m.group(2) == 'a' else 'Horde', m.group(1)), 'dungeon')
    return grp in GROUPS and re.match(r'dg\d*[ah]$', grp) is not None


def load_instances(paths):
    """The dungeons as the parties know them: per key the name, the levels, and the bosses a full clear needs.
    Read from examples/brains/dungeon/instances.lua: a stop with `boss = ` is a boss; one marked `rare = true` stands
    only on some days and is not needed; one with `side = ` fights that side alone, and only that side needs it. `without`, by side, is whom the row leaves out that a full clear has.
    Of several copies of the file the first that has a key gives its row."""
    out = {}
    for path in paths:
        try: text = open(path).read()
        except OSError: continue
        later = re.search(r'^M\.instances\.\w+ = \{', text, re.M)        # rows inside the first table are indented by two; later ones are named in full
        heads = [(m.start(), m.group(1) or m.group(2)) for m in re.finditer(r'^(?:M\.instances\.(\w+) = \{|  (\w+) = \{)[^\n]*$', text, re.M)
                 if m.group(1) or not later or m.start() < later.start()]
        for i, (at, key) in enumerate(heads):
            block = text[at:heads[i + 1][0] if i + 1 < len(heads) else len(text)]
            nm = re.search(r'name = "([^"]+)", map = \d+', block)
            if not nm or key in out: continue
            lv = re.search(r'levels = \{ *(\d+), *(\d+) *\}', block)
            stops = re.findall(r'\{ *boss = \d+, name = "([^"]+)"([^\n]*)', block)
            out[key] = {'name': nm.group(1), 'levels': [int(lv.group(1)), int(lv.group(2))] if lv else None,
                        'bosses': [n for n, rest in stops if not re.search(r'\brare = true', rest)],
                        'rare': [n for n, rest in stops if re.search(r'\brare = true', rest)]}
            one = {n: m.group(1) for n, rest in stops if (m := re.search(r'\bside = "(alliance|horde)"', rest))}
            if one: out[key]['one_side'] = one
            but = re.search(r'^\s*without = \{([^}]*)\}', block, re.M)
            if but: out[key]['without'] = dict(re.findall(r'(alliance|horde) = "([^"]+)"', but.group(1)))
    return out


def needed(row, side):
    """The bosses a full clear by that side needs: not those who are the other side's fight alone."""
    one = (row or {}).get('one_side') or {}
    return [n for n in (row or {}).get('bosses') or [] if one.get(n, side) == side]


def felled(r, hand):
    """The names of the bosses a run killed: those its log names, and those the hand-kept file has under `seen` for the
    run of that dungeon, group and (where several of a group run at once) leader that ended at that second."""
    out = {n.split(' (seen by')[0] for _, n in r['bosses']}
    for s in (hand or {}).get('seen', []):
        if (s['dungeon'], s['group']) == (r['instance'], r['grp']) and s.get('leader', r.get('leader')) == r.get('leader') \
                and abs((r.get('end') or 0) - time.mktime(time.strptime(s['ended'], '%Y-%m-%d %H:%M:%S'))) < 2: out.add(s['boss'])
    return out


def close_by_hand(runs, hand):
    """A party sent home by the stone after its last boss leaves no "run end" line. The hand-kept file names such a run
    under `closed`, by dungeon, group, leader and start; it then ends at its last boss. Deaths and wipes stay what the log
    shows: a run with a death in it is never made clean here. Such a run counts, but its time does not: it lacks the way out."""
    for c in (hand or {}).get('closed', []):
        t0 = time.mktime(time.strptime(c['started'], '%Y-%m-%d %H:%M:%S'))
        for r in runs:
            if (r['instance'], r['grp'], r['leader']) != (c['dungeon'], c['group'], c['leader']) or abs(r['start'] - t0) >= 2 or r.get('end') or not r['bosses']: continue
            r['end'] = r['bosses'][-1][0]; r['by_hand'] = True
            r['stats'] = {'deaths': float(max(r['dead'], sum(f[4] for f in r['fights']))), 'wipes': float(c.get('wipes', 0))}
    return runs


# Parties of the newcomers share one name in the logs' group; the page says whose side each is on.
BORN = {'horde': 'Born-Horde', 'alliance': 'Born-Alliance'}


def side_of(grp):
    return 'horde' if grp.endswith(('h', '-horde')) else 'alliance'


def finished(r, row, hand):
    """An ended run in the live feed: ('clear' or 'ended', the text). It says "6 of 7 bosses" when a boss the dungeon's
    row needs did not fall, and names whom the row itself leaves out; only a run that missed nobody is a clear."""
    killed = felled(r, hand); need = needed(row, side_of(r['grp'])); but = ((row or {}).get('without') or {}).get(side_of(r['grp']))
    n = len(killed & set(need)); whole = bool(need) and n == len(need) and not but
    count = ('all %d bosses' % n if n > 1 else 'its one boss') if whole else '%d of %d bosses' % (n, len(need)) if n < len(need) else '%d boss%s' % (len(killed), '' if len(killed) == 1 else 'es')
    return 'clear' if whole else 'ended', 'finished %s: %s%s, %d deaths' % (r['instance'], count, ', without ' + but if but else '', (r.get('stats') or {}).get('deaths') or 0)


def mastery(runs, inst, hand):
    """The mastery table, from the runs themselves. A dungeon is mastered at a clean full clear: a run with a "run end"
    line that says deaths=0 and wipes=0, in which every boss its row in instances.lua needs fell (rare ones excepted).
    The rows are as they stand now, so a run from before a boss was added to its row is no full clear, and neither is
    one of a row that says it leaves somebody out for that side (`without`): the dungeon stays in progress, and the note
    says "all but" whom for the clean run that came nearest. A kill no log line names, because the boss had no stop yet,
    is told in the hand-kept file under `seen`, with what shows it.
    Per dungeon: when it was first mastered and by whom, the shortest clean full clear, how many there were, and,
    until then, the most needed bosses any run killed. `hand` is the hand-kept file: levels where the row has none,
    a note, the "on film" mark, and rows for dungeons not yet tried. Only the dungeon parties' runs count,
    those of a raid's members who went as five, and those of the newcomers, who make up their own fives (from 26 December 2026
    on they are the ones who learn the dungeons): there the leader is named."""
    by_name = {v['name']: v for v in inst.values()}
    rows, left = {}, {}
    def row(name):
        i = by_name.get(name) or {}
        return rows.setdefault(name, {'dungeon': name, 'levels': '%d-%d' % tuple(i['levels']) if i.get('levels') else None, 'needed': len(i.get('bosses') or []) or None,
                                      'status': 'not tried', 'mastered_at': None, 'by': None, 'best_s': None, 'best_at': None, 'best_by': None, 'clean': 0, 'runs': 0, 'most': 0, 'note': None, 'film': False})
    for r in runs:
        new = r['grp'].split('-')[0] == 'born'
        if not r.get('instance') or not (dungeon_group(r['grp']) or new or r['grp'] == 'raid' and str(r.get('size')) == '5') or not (r['fights'] or r.get('end')): continue
        d = row(r['instance']); d['runs'] += 1; d['status'] = 'in progress' if d['status'] == 'not tried' else d['status']
        need = needed(by_name.get(r['instance']), side_of(r['grp']))
        killed = felled(r, hand)
        n = len(killed & set(need)) if need else len(killed)
        # the run that came nearest to its own side's full clear, with that side's number
        if not need: d['most'] = max(d['most'], n)
        elif n * (d['needed'] or 1) > d['most'] * len(need): d['most'], d['needed'] = n, len(need)
        st = r.get('stats') or {}
        if not (r.get('end') and need and 'deaths' in st and not st.get('deaths') and not st.get('wipes')): continue
        side = side_of(r['grp'])
        but = ((by_name.get(r['instance']) or {}).get('without') or {}).get(side)
        missing = [n for n in need if n not in killed]
        if missing or but:
            if len(missing) * 2 < len(need): left.setdefault(r['instance'], {}).setdefault(side, []).append((len(missing), ', '.join(missing + [but]) if but else ' and '.join(filter(None, [', '.join(missing[:-1]), missing[-1]]))))
            continue
        secs = st.get('seconds') or r['end'] - r['start']; who = 'Five of the raid' if r['grp'] == 'raid' else "Newcomers, %s's five" % (r.get('leader') or '?') if new else GROUPS[r['grp']][0]
        d['clean'] += 1; d['status'] = 'mastered'
        if d['mastered_at'] is None or r['end'] < d['mastered_at']: d['mastered_at'], d['by'] = r['end'], who
        if not r.get('by_hand') and (d['best_s'] is None or secs < d['best_s']): d['best_s'], d['best_at'], d['best_by'] = secs, r['end'], who
    for h in (hand or {}).get('rows', []):
        if not h.get('dungeon'): continue
        d = row(h['dungeon']); d['note'] = h.get('note'); d['film'] = bool(h.get('film')); d['levels'] = d['levels'] or h.get('levels')
    for name, by in left.items():
        if rows[name]['status'] == 'mastered': continue
        near = min(min(x)[0] for x in by.values()); by = {s: min(x)[1] for s, x in by.items() if min(x)[0] == near}
        said = ['all but ' + by[s] + (' (%s)' % s.capitalize() if len(set(by.values())) > 1 else '') for s in sorted(by)]
        rows[name]['note'] = '; '.join(dict.fromkeys(said + ([rows[name]['note']] if rows[name]['note'] else [])))
    low = lambda d: (int(re.match(r'\d+', d['levels']).group()) if d['levels'] else 99, d['dungeon'])
    return sorted(rows.values(), key=low)


THREADS = os.cpu_count() or 64


def ticks_between(before, now):
    """Processor time used between two readings, counted process by process over those in both: a process that was
    restarted in between has a new counter and is left out of this one difference, where a plain sum would fall."""
    return sum(max(0, t - before[k]) for k, t in now.items() if k in before)


def cores(v, threads=None):
    """A processor figure in cores, or None when it cannot be one: below zero or above the machine's threads (this machine's
    if none are given). Such a figure comes from a counter that started again (a group or the machine restarted between two readings)."""
    return v if isinstance(v, (int, float)) and 0 <= v <= (threads or THREADS) else None


def players(machines, online=None, cpu=None, mem_mb=None, programs=None):
    """What all characters' programs cost together, and for how many characters: the sum over the machines that play any.
    A sum lacking one of them would be one machine's figure over everybody's count, so it is None. With no machines
    listed (readings from before 28 December 2026) one machine played everybody: its own figures are the total."""
    ms = [m for m in machines or [] if m.get('chars')]
    if not ms: return {'chars': online, 'cpu': cores(cpu), 'mem_mb': mem_mb, 'programs': programs}
    add = lambda k: None if any(m.get(k) is None for m in ms) else round(sum(m[k] for m in ms), 2)
    return {'chars': sum(m['chars'] for m in ms), 'cpu': add('cpu'), 'mem_mb': add('mem_mb'), 'programs': add('programs')}


HOLD = 10   # readings a change must last before a chart is marked with it: a restart, or a watcher that is away for some minutes, is none


def machine_marks(readings):
    """When the set of machines that play characters changed, for the charts: [[time, what happened]]. `readings` is
    [(time, machines)] in order; those with no machines are from the time when one machine played everybody."""
    out = []; now = new = None; since = n = 0; before = False
    for ts, ms in readings:
        if not ms: before = True; continue
        have = frozenset(m['name'] for m in ms if m.get('chars'))
        if now is None:
            now = have if not before else frozenset([ms[0]['name']])
            if before: out.append([ts, 'From here on each machine is measured by itself. The older figures of cost are those of %s alone.' % ms[0]['name']])
        if have == now: new = None; continue
        if have != new: new, since, n = have, ts, 0
        n += 1
        if n < HOLD: continue
        out += [[since, '%s plays characters from here on.' % m] for m in sorted(have - now)]
        out += [[since, '%s plays no characters from here on, or cannot be seen.' % m] for m in sorted(now - have)]
        now, new = have, None
    return out


def restart(r):
    """A leader starting again inside a copy that is already cleared (after a client restart) writes a start and an
    end line, but it is not a run: it ended in under ten minutes with no boss, nobody dead and no wipe."""
    st = r.get('stats') or {}
    return bool(r.get('end')) and not r['bosses'] and (st.get('seconds') or r['end'] - r['start']) < 600 and not r['dead'] \
        and not any(f[4] for f in r['fights']) and not float(st.get('wipes', 0) or 0) and not float(st.get('deaths', 0) or 0)


def median(v):
    v = sorted(v); n = len(v)
    return None if not n else v[n // 2] if n % 2 else (v[n // 2 - 1] + v[n // 2]) / 2


def dungeon_summary(runs):
    """Two tables from the dungeon runs. Per dungeon and party: runs begun and ended, run time, bosses, deaths, wipes.
    Per dungeon and boss: kills, the length of the pull that killed it, and how far into the run it fell.
    The shortest run is one of those that killed the most bosses that party has killed in an ended run of that dungeon:
    a run broken off early, or picked up again after a client restart, is short without being fast.
    A boss belongs to the pull during which, or within six seconds after which, its "boss down" line came."""
    by = {}; boss = {}
    for r in runs:
        if not r['instance'] or not (r['fights'] or r.get('end')): continue
        st = r.get('stats') or {}
        d = by.setdefault((r['instance'], r['grp']), {'dungeon': r['instance'], 'grp': r['grp'], 'runs': 0, 'ended': 0, 'times': [], 'full': [], 'bosses': [], 'deaths': [], 'wipes': 0, 'last': 0})
        d['runs'] += 1; d['last'] = max(d['last'], r['start']); d['bosses'].append(len(r['bosses']))
        if r.get('end'):
            d['ended'] += 1
            if not r.get('by_hand'):
                d['times'].append(st.get('seconds') or r['end'] - r['start'])
                d['full'].append((-len({n.split(' (seen by')[0] for _, n in r['bosses']}), d['times'][-1]))
            d['deaths'].append(st.get('deaths', r['dead'])); d['wipes'] += int(st.get('wipes', 0) or 0)
        for ts, name in r['bosses']:
            name = name.split(' (seen by')[0]
            b = boss.setdefault((r['instance'], name), {'dungeon': r['instance'], 'boss': name, 'kills': 0, 'grps': set(), 'pull': [], 'into': [], 'dead': 0, 'first': ts, 'last': ts})
            b['kills'] += 1; b['grps'].add(r['grp']); b['into'].append(ts - r['start']); b['first'] = min(b['first'], ts); b['last'] = max(b['last'], ts)
            f = next((f for f in r['fights'] if f[0] <= ts <= f[0] + f[1] + 6), None)
            if f: b['pull'].append(f[1]); b['dead'] += f[4]
    a = [{'dungeon': d['dungeon'], 'grp': d['grp'], 'runs': d['runs'], 'ended': d['ended'], 'median_s': median(d['times']), 'best_s': min(d['full'])[1] if d['full'] else None,
          'most_bosses': max(d['bosses']), 'deaths_per_run': round(sum(d['deaths']) / len(d['deaths']), 1) if d['deaths'] else None, 'wipes': d['wipes'], 'last': d['last']}
         for d in by.values()]
    b = [{'dungeon': x['dungeon'], 'boss': x['boss'], 'kills': x['kills'], 'grps': sorted(x['grps']), 'pull_median': median(x['pull']), 'pull_best': min(x['pull']) if x['pull'] else None,
          'timed': len(x['pull']), 'into_median': median(x['into']), 'deaths': x['dead'], 'first': x['first'], 'last': x['last']} for x in boss.values()]
    return sorted(a, key=lambda d: (d['dungeon'], d['grp'])), sorted(b, key=lambda x: (x['dungeon'], x['into_median']))


class Collector:
    def __init__(self, data, run):
        self.data, self.run = data, run
        os.makedirs(data + 'site/data', exist_ok=True)
        self.db = sqlite3.connect(data + 'stats.db')
        self.db.executescript(SCHEMA)
        for col in ('xp', 'skins'):
            try: self.db.execute('alter table world add column %s int default 0' % col)
            except sqlite3.OperationalError: pass
        self.xp_last, self.match_over, self.scenes = {}, {}, {}
        self.companions = set()
        try: self.companions = {r['name'].lower() for r in json.load(open(ROOT + PRIVATE['companions']))} - set(PRIVATE['rename'])
        except (OSError, ValueError, KeyError, TypeError): pass
        self.epoch0 = None
        self.instances()
        self.pending = collections.defaultdict(lambda: collections.Counter())     # (table, bucket, grp) -> counts
        self.chars = collections.defaultdict(lambda: collections.Counter())       # name -> quests, deaths, levelups
        self.money, self.killed_by, self.char_grp = {}, {}, {}
        self.prev_pos, self.prev_cpu, self.prev_stat = {}, None, None
        self.began, self.heard, self.asleep = time.time(), {}, set()              # heard: name -> time of the last log line read
        self.side = {}
        for f in glob.glob(ROOT + 'local/roster*.json'):
            try:
                for r in json.load(open(f)): self.side[r['name']] = r.get('side', '')
            except (OSError, ValueError, KeyError, TypeError): pass

    # ---- time -------------------------------------------------------------------------------------------------
    @staticmethod
    def midnight(day): return time.mktime(time.strptime(str(day), '%Y%m%d'))

    @staticmethod
    def day_before(day, n=1): return int(time.strftime('%Y%m%d', time.localtime(Collector.midnight(day) - 86400 * n + 43200)))

    @staticmethod
    def tod_at(h, pos):
        h.seek(pos)
        if pos: h.readline()
        for _ in range(50):
            m = RE_HEAD.match(h.readline())
            if m: return int(m.group(1)) * 3600 + int(m.group(2)) * 60 + int(m.group(3))
        return None

    def start_day(self, path):
        """The date of a file's first line: its last write, less the midnights in it. A small file is read through
        (it may hold days in a few lines); a large one is probed every 2 MB."""
        size = os.path.getsize(path); last = None; n = 0
        with open(path, 'rb') as h:
            if size <= 32 << 20:
                for line in h:
                    if line[2:3] != b':' or line[8:9] != b'.': continue
                    try: t = int(line[0:2]) * 3600 + int(line[3:5]) * 60 + int(line[6:8])
                    except ValueError: continue
                    if last is not None and t < last - BACK: n += 1
                    last = t
            else:
                for pos in list(range(0, size, 2 << 20)) + [max(0, size - 4096)]:
                    t = self.tod_at(h, pos)
                    if t is None: continue
                    if last is not None and t < last - BACK: n += 1
                    last = t
        mt = time.localtime(os.path.getmtime(path)); day = int(time.strftime('%Y%m%d', mt))
        if last is not None and last > mt.tm_hour * 3600 + mt.tm_min * 60 + mt.tm_sec + 3600: n += 1
        return self.day_before(day, n) if n else day

    def find_epoch0(self):
        """Wall time of the policies' clock zero, from the newest dated clock line."""
        best = None
        for f in glob.glob(self.run + 'dg*-*.log') + glob.glob(self.run + 'raid-*.log'):
            try:
                mt = os.path.getmtime(f)
                with open(f, 'rb') as h:
                    h.seek(max(0, os.path.getsize(f) - 200000)); tail = h.read().split(b'\n')
            except OSError: continue
            for l in reversed(tail):
                m = re.match(rb'(\d\d):(\d\d):(\d\d)\.(\d+) \w+ \w+: lua: (?:DG|RAID) ([\d.]+) ', l)
                if m:
                    tod = int(m.group(1)) * 3600 + int(m.group(2)) * 60 + int(m.group(3)) + float(b'0.' + m.group(4))
                    lt = time.localtime(mt); mid = mt - (lt.tm_hour * 3600 + lt.tm_min * 60 + lt.tm_sec)
                    wall = mid + tod - (86400 if tod > mt - mid + 3600 else 0)
                    if best is None or mt > best[0]: best = (mt, wall - float(m.group(5)))
                    break
        self.epoch0 = best[1] if best else None

    # ---- the logs ---------------------------------------------------------------------------------------------
    def fetch(self, path=None):
        """Logs on another machine that nobody sends here: what they gained since the last time, over ssh, at most 4 MB each.
        local/stats/far_logs.json (never in the repository): [{"ssh": ["-F", "a config file", "a host"], "from": "a path there",
        "to": "lab3-alliance.far.log"}]. The copy goes to far/ in the data folder and is read like any other log; `to` begins
        with the group's name and must not be the name of a log in local/run. The copy's length is where the next piece begins."""
        try: jobs = json.load(open(path or ROOT + 'local/stats/far_logs.json'))
        except (OSError, ValueError): return
        os.makedirs(self.data + 'far', exist_ok=True)
        for j in jobs:
            to = self.data + 'far/' + os.path.basename(j['to']); have = os.path.getsize(to) if os.path.exists(to) else 0; f = shlex.quote(j['from'])
            ask = 's=$(stat -c %%s %s) || exit 1; a=%d; [ $s -ge $a ] || a=0; echo $a; tail -c +$((a+1)) %s | head -c 4194304 | gzip -3' % (f, have, f)
            try: out = subprocess.run(['ssh', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=8'] + j['ssh'] + [ask], capture_output=True, timeout=40, stdin=subprocess.DEVNULL)
            except (OSError, subprocess.SubprocessError): continue
            head, _, body = out.stdout.partition(b'\n')
            if out.returncode or not head.isdigit(): continue
            try: got = gzip.decompress(body)
            except (OSError, EOFError): continue
            if got or int(head) < have:                       # a shorter file there is a new one: the copy begins again
                with open(to, 'ab' if int(head) else 'wb') as h: h.write(got)

    def follow(self):
        cur = self.db.cursor()
        known = {r[0]: r[1:] for r in cur.execute('select file, inode, pos, day, tod from offsets')}
        for path in sorted(glob.glob(self.run + '*.log') + glob.glob(self.data + 'far/*.log')):
            name = os.path.basename(path); grp = group_of(name)
            if grp not in GROUPS and not dungeon_group(grp): continue
            try: st = os.stat(path)
            except OSError: continue
            inode, pos, day, tod = known.get(name, (None, 0, None, 0.0))
            if inode != st.st_ino or pos > st.st_size: pos, day, tod = 0, None, 0.0
            if pos == st.st_size: continue
            if day is None: day = self.start_day(path)
            self.file_side = 'alliance' if '-alliance' in name else 'horde' if '-horde' in name else ''
            with open(path, 'rb') as h:
                h.seek(pos)
                while True:
                    line = h.readline()
                    if not line or not line.endswith(b'\n'): break
                    pos += len(line)
                    if line[2:3] != b':' or line[8:9] != b'.': continue
                    try: t = int(line[0:2]) * 3600 + int(line[3:5]) * 60 + int(line[6:8])
                    except ValueError: continue
                    # A midnight; but no line is from tomorrow: lines of another machine that arrive late, after newer ones, step back too.
                    if t < tod - BACK and self.midnight(day) + 86400 + t < time.time() + 3600: day = self.day_before(day, -1)
                    tod = t
                    if b'lua: ' not in line and b' level ' not in line: continue
                    self.line(grp, line, day, t)
            cur.execute('insert or replace into offsets values(?,?,?,?,?)', (name, st.st_ino, pos, day, tod))
        self.flush()

    def line(self, grp, raw, day, tod):
        m = RE_HEAD.match(raw)
        if not m: return
        who = m.group(5).decode('ascii', 'replace'); text = m.group(6).decode('utf-8', 'replace').rstrip()
        ts = self.midnight(day) + tod + float('0.' + m.group(4).decode()); self.heard[who.lower()] = max(ts, self.heard.get(who.lower(), 0))
        if text.startswith('lua: DG ') or text.startswith('lua: RAID '):
            return self.policy(grp, who, text[5:], ts)
        if not text.startswith('lua: '):
            lv = re.match(r'level (\d+) -> (\d+)', text)
            if lv:
                self.pending[('world', int(ts // BUCKET), grp)]['levelups'] += 1; self.chars[who]['levelups'] += 1; self.char_grp[who] = grp
                if int(lv.group(2)) % 10 == 0: self.db.execute('insert into notable values(?,?,?,?)', (ts, who, 'level', lv.group(2)))
            return
        text = text[5:]
        if text.startswith('handing in quest'):
            self.pending[('world', int(ts // BUCKET), grp)]['quests'] += 1; self.chars[who]['quests'] += 1; self.char_grp[who] = grp
        elif text.startswith('stat level='):
            f = dict(RE_STAT.findall(text)); b = self.pending[('act', int(ts // BUCKET), grp)]
            for k in ACT: b[k] += int(f.get(k, 0))
            if 'money' in f: self.money[who] = int(f['money'])
            self.char_grp[who] = grp
        elif text.startswith('xp level='):
            f = dict(RE_STAT.findall(text)); cur = (int(f.get('level', 0)), int(f.get('have', 0)), int(f.get('need', 0))); old = self.xp_last.get(who)
            if old:
                gain = cur[1] - old[1] if cur[0] == old[0] else (old[2] - old[1]) + cur[1] if cur[0] == old[0] + 1 else 0
                if gain > 0: self.pending[('world', int(ts // BUCKET), grp)]['xp'] += gain
            self.xp_last[who] = cur
        elif text.startswith('skinned one'):
            self.pending[('world', int(ts // BUCKET), grp)]['skins'] += 1
        elif text.startswith(('supply: ', 'artisan: ', 'market: ')):
            for kind, rule in ECON.items():
                m = rule.match(text)
                if not m: continue
                g = m.groups(); item = other = None; qty = copper = wait = 0
                if kind == 'got': qty, item, other, copper, wait = int(g[0]), g[1], g[2], int(g[3]), int(g[4])
                elif kind == 'won': qty, item, copper = int(g[0]), g[1], int(g[2])
                elif kind == 'ordered': qty, item, other, copper = int(g[0] or 1), g[1], g[2], int(g[3])
                elif kind == 'no': qty, item, other = int(g[0]), g[1], g[2][:60]
                elif kind == 'lost': qty, item, other = int(g[0]), g[1], g[2]
                elif kind == 'posted': qty, item, other, copper, wait = int(g[0]), g[1], g[2], int(g[3]), int(g[4])
                elif kind == 'made': qty, item = int(g[0] or 1), g[1]
                elif kind == 'node': qty, item = 1, g[0]
                elif kind == 'look': qty = int(g[0])
                elif kind == 'hour': copper = int(g[0])
                self.db.execute('insert into econ values(?,?,?,?,?,?,?,?,?)', (ts, who, grp, kind, item, qty, copper, wait, other))
                break
        elif text.startswith('killed: '):
            k = re.search(r'; 1: (.+?) \d+ at ', text)
            self.killed_by[who] = k.group(1) if k else ''
        elif text.startswith('died at level'):
            d = re.match(r'died at level (\d+) at (-?\d+) (-?\d+) (-?\d+)', text)
            if d:
                self.pending[('world', int(ts // BUCKET), grp)]['deaths'] += 1; self.chars[who]['deaths'] += 1; self.char_grp[who] = grp
                self.db.execute('insert into deaths values(?,?,?,?,?,?,?,?)', (ts, who, grp, int(d.group(1)), int(d.group(2)), int(d.group(3)),
                                                                              int(d.group(4)), self.killed_by.pop(who, '')))
        elif text.startswith('rally: player '):
            # An enemy player seen dead by the resident it had attacked. Several residents can write the same death:
            # one death is one victim at one place within fifteen seconds; the helpers named are joined.
            d = re.match(r'rally: player (\S+) \(level (\d+)\) died at (-?\d+) (-?\d+), with us: (.*)', text)
            if d:
                v, lv, x, y = d.group(1), int(d.group(2)), int(d.group(3)), int(d.group(4))
                helpers = set() if d.group(5).strip() == 'nobody' else {h.strip().capitalize() for h in d.group(5).split(',') if h.strip()}
                old = self.db.execute('select rowid, helpers from pvp where victim=? and x=? and y=? and ts between ? and ?', (v, x, y, ts - 15, ts + 15)).fetchone()
                if old: self.db.execute('update pvp set helpers=?, lines=lines+1 where rowid=?', (','.join(sorted(helpers | set(filter(None, old[1].split(','))))), old[0]))
                else: self.db.execute('insert into pvp values(?,?,?,?,?,?,?,1)', (ts, v, lv, x, y, getattr(self, 'file_side', ''), ','.join(sorted(helpers))))
        elif text.startswith('rally: outcome '):
            f = dict(re.findall(r'(\w+)=(\S+)', text))
            if 'plan' in f and 'caller' in f:
                num = lambda k: int(f[k]) if f.get(k, '').isdigit() else 0
                self.db.execute('insert into rally values(?,?,?,?,?,?,?,?)', (ts, grp, getattr(self, 'file_side', ''), f['plan'], num('attackers'), num('coming'), num('arrived'), int(f['caller'] == 'lived')))
        elif text.startswith('match over: '):
            w = text[12:].split()[0]; self.match_over[who] = (ts, w)
            if GROUPS[grp][1] == 'battleground':
                if not self.db.execute('select 1 from bg where grp=? and ts between ? and ?', (grp, ts - 30, ts + 30)).fetchone():
                    self.db.execute('insert into bg values(?,?,?)', (ts, grp, w))
            else:
                self.pending[('world', int(ts // BUCKET), grp)]['bg_seats'] += 1

    def policy(self, grp, who, text, ts):
        p = text.split(' ', 2)
        if len(p) < 3: return
        src = 'dg' if p[0] == 'DG' else 'raid'
        try: clock = float(p[1])
        except ValueError: return
        clock = ts        # the policy's own clock starts again with each client start, so it cannot date or order a line: the line's wall time does both
        rest = p[2]; kind = n = name = None; kv = ''
        m = re.match(r'run (\d+) start (.+?) with (\d+)', rest)
        if m: kind, n, name, kv = 'run_start', int(m.group(1)), m.group(2), json.dumps({'size': int(m.group(3))})
        if not kind:
            m = re.match(r'run (\d+) end (\S+)\s*(.*)', rest)
            if m: kind, n, name, kv = 'run_end', int(m.group(1)), m.group(2), json.dumps(dict(RE_KV.findall(m.group(3))))
        if not kind:
            m = re.match(r'fight (\d+) over (.*)', rest)
            if m: kind, n, name, kv = 'fight_over', int(m.group(1)), '', json.dumps(dict(RE_KV.findall(m.group(2))))
        if not kind:
            m = re.match(r'fight (\d+) size=(\d+)(?: of \d+)?(?: first=(.+?))?(?: here=\d+)?$', rest)
            if m: kind, n, name, kv = 'fight_start', int(m.group(1)), m.group(3) or '', json.dumps({'size': int(m.group(2))})
        if not kind and rest.startswith('boss down '): kind, n, name = 'boss_down', 0, rest[10:].strip()
        if not kind:
            m = re.match(r'pulling (.+?), ', rest)
            if m: kind, n, name = 'pull', 0, m.group(1)
        if not kind and rest.startswith('phase lost'): kind, n, name = 'lost', 0, ''
        if not kind:
            m = re.match(r'(\w+) is dead$', rest)
            if m: kind, n, name = 'dead', 0, m.group(1)
        if not kind and rest.startswith('died'): kind, n, name = 'dead', 0, rest[4:].strip()[:40]
        if not kind:
            m = re.match(r'stop (\d+)\b(.*)', rest)
            if m: kind, n, name = 'stop', int(m.group(1)), m.group(2).strip()[:60]
        if kind:
            self.db.execute('insert or ignore into ev values(?,?,?,?,?,?,?,?,?)', (src, grp, who, clock, ts, kind, n, name, kv))

    def flush(self):
        for (table, bucket, grp), c in self.pending.items():
            cols = list(c)
            self.db.execute('insert or ignore into %s(bucket, grp) values(?,?)' % table, (bucket, grp))
            self.db.execute('update %s set %s where bucket=? and grp=?' % (table, ', '.join('%s=%s+?' % (k, k) for k in cols)),
                            [c[k] for k in cols] + [bucket, grp])
        self.pending.clear()
        now = time.time()
        for name in set(self.chars) | set(self.money):
            c = self.chars.get(name, {})
            self.db.execute('insert or ignore into chars(name, first_ts) values(?,?)', (name, now))
            self.db.execute('update chars set quests=quests+?, deaths=deaths+?, levelups=levelups+?, money=coalesce(?, money), grp=coalesce(?, grp) where name=?',
                            (c.get('quests', 0), c.get('deaths', 0), c.get('levelups', 0), self.money.get(name), self.char_grp.get(name), name))
        self.chars.clear(); self.money.clear()
        self.db.commit()

    # ---- the live sample --------------------------------------------------------------------------------------
    def load(self):
        """Processor time (clock ticks, per process), memory and count of the player processes."""
        cpu = {}; rss = n = 0
        for f in glob.glob(self.run + '*.pid'):
            try:
                pid = int(open(f).read().split()[0])
                if b'wb' not in open('/proc/%d/cmdline' % pid, 'rb').read(): continue
                st = open('/proc/%d/stat' % pid).read().rsplit(')', 1)[1].split()
                cpu[(pid, st[19])] = int(st[11]) + int(st[12]); n += 1      # keyed by pid and start time: a new process is not the old one
                rss += int(next(l for l in open('/proc/%d/status' % pid) if l.startswith('VmRSS')).split()[1])
            except (OSError, ValueError, StopIteration, IndexError): pass
        return cpu, rss, n, time.time()

    def busy(self):
        """Threads of this machine that had work since the last reading, whatever the work: the other machines tell the same figure."""
        try: v = [int(x) for x in open('/proc/stat').readline().split()[1:9]]
        except (OSError, ValueError): return None
        old, self.prev_stat = self.prev_stat, (v[3] + v[4], sum(v))
        if not old or self.prev_stat[1] <= old[1]: return None
        return round((os.cpu_count() or 1) * (1 - (self.prev_stat[0] - old[0]) / (self.prev_stat[1] - old[1])), 1)

    def others(self, now, path=None):
        """The other machines that play characters or do other work for the realm: local/machines/<any>.json, written by
        whoever watches that machine, each {name, at, threads, busy, cpu, mem_mb, programs, does, rows, names}: `rows` as in
        `wb discover` for characters who cannot be seen from here, `names` (lower case) for those who can, through a relay.
        `cpu` and `mem_mb` are of its characters' programs, `busy` of the whole machine.
        A file older than three minutes is a machine that cannot be seen: named, with the time it was last seen and how many
        characters lived there then, and without any other number."""
        out = []
        for f in sorted(glob.glob(path or ROOT + 'local/machines/*.json')):
            try:
                m = json.load(open(f)); seen = 0 <= now - m['at'] < 180; th = m.get('threads')
                rows = [r for r in m.get('rows') or [] if isinstance(r, dict) and r.get('character')]; names = [str(n).lower() for n in m.get('names') or []]
                o = {'name': str(m['name']), 'does': str(m.get('does', '')), 'seen': seen, 'at': int(m['at']), 'threads': th, 'lives': len(set(names) | {r['character'].lower() for r in rows})}
                o.update({'busy': cores(m.get('busy'), th), 'cpu': cores(m.get('cpu'), th), 'mem_mb': m.get('mem_mb'), 'programs': m.get('programs'), 'names': names, 'rows': rows} if seen else
                         {'busy': None, 'cpu': None, 'mem_mb': None, 'programs': None, 'names': [], 'rows': [], 'asleep': names + [r['character'].lower() for r in rows]})
                out.append(o)
            except (OSError, ValueError, KeyError, TypeError): pass
        return out

    def share(self, rows, machines, now):
        """Puts every character on the machine that plays it. Gives all rows, and the names of those played here."""
        here = {r['character'].lower() for r in rows}; own = set(here); self.asleep = set()
        for m in machines:
            joined = own & set(m.pop('names')); own -= joined          # seen from here through a relay, played there
            more = [r for r in m.pop('rows') if r.get('state') == 'in_world' and r['character'].lower() not in here]
            here |= {r['character'].lower() for r in more}; rows = rows + more
            self.asleep |= set(m.pop('asleep', []))
            m['chars'] = len(more) + len(joined); m['logs'] = self.logged(joined | {r['character'].lower() for r in more}, now)
        return rows, own

    def logged(self, names, now):
        """How many of these characters wrote a log line that was read here in the last half hour (everybody writes one every
        few minutes); None while this collector has not run that long."""
        return sum(self.heard.get(n, 0) > now - 1800 for n in names) if now - self.began > 1800 else None

    def latency(self):
        """Not used on the page. The client's "latency" runs from the moment it sends a ping to the moment its own loop
        reads the answer, so it holds the realm server's wait for its next world update and the client's wait for its
        next turn, and says nothing about the network."""
        try: out = subprocess.run([ROOT + 'build/wb', 'ps'], capture_output=True, text=True, timeout=90).stdout
        except (OSError, subprocess.SubprocessError): return None, None
        lat = sorted(int(p[-1]) for p in (l.split() for l in out.split('\n')[1:]) if len(p) >= 7 and p[-1].isdigit() and int(p[-1]) > 0)
        return (lat[len(lat) // 2], lat[int(len(lat) * 0.95)]) if lat else (None, None)

    def sample(self, with_latency):
        try: out = subprocess.run([ROOT + 'build/wb', 'discover'], capture_output=True, text=True, timeout=120).stdout
        except (OSError, subprocess.SubprocessError): return None
        rows = []
        for l in out.split('\n'):
            if l.startswith('{'):
                try: rows.append(json.loads(l))
                except ValueError: pass
        rows = [r for r in rows if r.get('state') == 'in_world']
        if not rows: return None
        now = int(time.time()); machines = self.others(now); rows, own = self.share(rows, machines, now)
        cpu, rss, procs, at = self.load(); used = None
        if self.prev_cpu: used = cores(round(ticks_between(self.prev_cpu[0], cpu) / os.sysconf('SC_CLK_TCK') / max(1e-6, at - self.prev_cpu[1]), 2))
        self.prev_cpu = (cpu, at)
        machines.insert(0, {'name': PRIVATE.get('machine') or 'Main machine', 'does': PRIVATE.get('machine_does') or 'the realm server, the stream and characters', 'seen': True, 'at': now, 'main': True,
                            'threads': os.cpu_count(), 'busy': self.busy(), 'cpu': used, 'mem_mb': rss // 1024, 'programs': procs, 'chars': len(own), 'lives': len(own), 'logs': self.logged(own, now)})
        lat = self.latency() if with_latency else (None, None)
        srv = self.server()
        levels = [0] * 81; classes = collections.Counter(); races = collections.Counter(); kinds = collections.Counter(); maps = collections.Counter()
        sides = collections.Counter(); pts = []; grp_rate = collections.defaultdict(lambda: [0, 0, 0]); combat = dead = 0
        for r in rows:
            name = r['character']; lv = min(80, int(r.get('level') or 0)); levels[lv] += 1
            classes[r.get('class', '?')] += 1; races[r.get('race', '?')] += 1; kinds[r.get('scene_kind', '?')] += 1
            side = 'alliance' if r.get('race') in ALLIANCE else 'horde'; sides[side] += 1
            mp = r.get('map', -1); maps[mp] += 1; pos = r.get('position') or [0, 0, 0]
            if mp in (0, 1, 530, 571): pts.append([mp, int(pos[0]), int(pos[1]), lv, 0 if side == 'alliance' else 1, self.nm(name), r.get('class', '')])
            combat += r.get('in_combat') == 'yes'; dead += r.get('dead') == 'yes'
            prev = self.prev_pos.get(name); d = 0.0
            if prev and prev[0] == mp:
                d = math.hypot(pos[0] - prev[1], pos[1] - prev[2])
                if d > 1500: d = 0.0
            self.prev_pos[name] = (mp, pos[0], pos[1])
            self.db.execute('insert or ignore into chars(name, first_ts) values(?,?)', (name, now))
            self.db.execute('update chars set side=?, race=?, class=?, level=?, dist=dist+?, damage=?, healing=?, last_ts=? where name=?',
                            (side, r.get('race'), r.get('class'), lv, d, r.get('damage_done', 0), r.get('healing_done', 0), now, name))
        party = {n: g for n, g in self.db.execute("select name, grp from chars") if g in ('raid', 'owner') or dungeon_group(g)}
        for r in rows:
            g = party.get(r['character'])
            if g: a = grp_rate[g]; a[0] += r.get('damage_done', 0); a[1] += r.get('healing_done', 0); a[2] += 1
        for g, a in grp_rate.items(): self.db.execute('insert or replace into rate values(?,?,?,?,?)', (now, g, a[0], a[1], a[2]))
        self.battlegrounds(rows, now); self.boards(now)
        j = {'levels': levels, 'classes': classes, 'races': races, 'kinds': kinds, 'sides': sides, 'srv_cpu': cores(srv[0]), 'srv_mem_mb': srv[1], 'machines': machines,
             'maps': dict(sorted(maps.items(), key=lambda x: -x[1])[:24])}
        self.db.execute('insert or replace into samples values(?,?,?,?,?,?,?,?,?,?)',
                        (now, len(rows), used, rss // 1024, procs, lat[0], lat[1], combat, dead, json.dumps(j)))
        self.db.commit()
        return {'pts': pts}

    def server(self):
        """Cores and memory of the realm server's container, from one `docker stats` reading."""
        try:
            out = subprocess.run(['docker', 'stats', '--no-stream', '--format', '{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}'],
                                 capture_output=True, text=True, timeout=30).stdout
        except (OSError, subprocess.SubprocessError): return None, None
        for l in out.split('\n'):
            p = l.split('\t')
            if len(p) == 3 and 'worldserver' in p[0]:
                m = re.match(r'([\d.]+)\s*(GiB|MiB)', p[2])
                try: return round(float(p[1].rstrip('%')) / 100, 2), (int(float(m.group(1)) * (1024 if m.group(2) == 'GiB' else 1)) if m else None)
                except ValueError: return None, None
        return None, None

    def battlegrounds(self, rows, now):
        """One row per battleground match, from the players' own counters, differenced between readings.
        A match is measured from its first reading here, so up to a minute at its start is not counted."""
        seen = set()
        for r in rows:
            if r.get('scene_kind') != 'battleground' or r.get('map') not in BG_MAPS: continue
            sc = r.get('scene'); seen.add(sc)
            st = self.scenes.setdefault(sc, {'first': now, 'map': r['map'], 'chars': {}, 'dmg': 0, 'heal': 0, 'deaths': 0, 'obj': 0,
                                             'cls': collections.defaultdict(lambda: [0, 0, 0]), 'lv': [99, 0], 'names': set()})
            st['last'] = now; name = r['character']; st['names'].add(name)
            cur = (r.get('damage_done', 0), r.get('healing_done', 0), r.get('deaths', 0), r.get('objective_events', 0)); old = st['chars'].get(name)
            lv = int(r.get('level') or 0); st['lv'] = [min(st['lv'][0], lv), max(st['lv'][1], lv)]
            c = st['cls'][r.get('class', '?')]
            if old:
                d = [max(0, a - b) for a, b in zip(cur, old)]
                st['dmg'] += d[0]; st['heal'] += d[1]; st['deaths'] += d[2]; st['obj'] += d[3]; c[0] += d[0]; c[1] += d[1]; c[2] += 1
            st['chars'][name] = cur
        for sc in [k for k, v in self.scenes.items() if k not in seen and now - v['last'] > 150]:
            st = self.scenes.pop(sc)
            if st['last'] - st['first'] < 120: continue
            wins = collections.Counter(w for n in st['names'] for ts, w in [self.match_over.get(n, (0, ''))] if ts >= st['last'] - 240)
            winner = wins.most_common(1)[0][0] if wins else None
            self.db.execute('insert or replace into bgm values(?,?,?,?,?,?,?,?,?,?,?,?,?)', (sc, st['first'], st['last'], st['map'], len(st['names']), st['lv'][0],
                            st['lv'][1], st['dmg'], st['heal'], st['deaths'], st['obj'], winner, json.dumps(st['cls'])))

    def boards(self, now):
        """What the sellers' boards offer at this moment: boards, kinds of goods, pieces in stock, lowest and highest price.
        A board names its goods by number, and by name too once the seller runs a client that writes it."""
        n = 0; goods = {}
        for path in glob.glob(os.path.expanduser('~/.local/state/wb/kept/board-sellers/*.pub')):
            try: text = open(path).read()
            except OSError: continue
            side = (re.search(r'\["side"\]="(\w+)"', text) or [None, ''])[1]; found = False
            for block in re.findall(r'\{([^{}]*\["entry"\][^{}]*)\}', text):
                f = dict(re.findall(r'\["(\w+)"\]=("[^"]*"|-?\d+)', block))
                try: entry, price, stock = int(f['entry']), int(f['price']), int(f['stock'])
                except (KeyError, ValueError): continue
                found = True; g = goods.setdefault((entry, price, side), {'entry': entry, 'name': None, 'price': price, 'side': side, 'stock': 0, 'boards': 0})
                g['stock'] += stock; g['boards'] += 1
                if f.get('name', '').strip('"'): g['name'] = f['name'].strip('"')
            n += found
        self.offer_now = sorted(goods.values(), key=lambda g: (-g['stock'], g['entry']))
        prices = [g['price'] for g in goods.values()]
        self.db.execute('insert or replace into offer values(?,?,?,?,?,?)', (now, n, len({g['entry'] for g in goods.values()}), sum(g['stock'] for g in goods.values()),
                                                                              min(prices) if prices else None, max(prices) if prices else None))

    def rebuild(self):
        """Forget everything read from the logs and read them again from the start. The minute samples are kept."""
        for t in ('offsets', 'ev', 'bg', 'world', 'act', 'deaths', 'econ', 'notable', 'pvp', 'rally'): self.db.execute('delete from ' + t)
        self.db.execute('update chars set quests=0, deaths=0, levelups=0')
        self.db.commit()

    # ---- the files the page reads -----------------------------------------------------------------------------
    def put(self, name, obj):
        obj['generated'] = int(time.time())
        tmp = self.data + 'site/data/.' + name
        with open(tmp, 'w') as h: json.dump(obj, h, separators=(',', ':'))
        os.replace(tmp, self.data + 'site/data/' + name)

    def keep(self, name, obj):
        """A file written only when what it holds has changed: a day that is over is sent to the web server once."""
        path = self.data + 'site/data/' + name; text = json.dumps(obj, separators=(',', ':'), sort_keys=True)
        try:
            if open(path).read() == text: return
        except OSError: pass
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path + '.new', 'w') as h: h.write(text)
        os.replace(path + '.new', path)

    def instances(self):
        """The dungeon rows, read again each time (a new dungeon gets its row while we run); their names replace the keys."""
        inst = load_instances([HERE + '../examples/brains/dungeon/instances.lua', ROOT + 'examples/brains/dungeon/instances.lua'])
        INSTANCES.update({k: v['name'] for k, v in inst.items()})
        return inst

    def hand(self):
        """The hand-kept file beside the page: levels, notes, films, and kills the log shows only by their loot."""
        try: return json.load(open(HERE + 'stats_site/mastery.json'))
        except (OSError, ValueError): return {}

    def dungeon_runs(self):
        out = [r for r in self.runs('dg') if not restart(r)]
        for r in out: r['instance'] = INSTANCES.get(r['instance'], r['instance'])      # a key first seen before its row was known
        return close_by_hand(out, self.hand())

    def nm(self, s):
        if not s: return s
        low = str(s).lower()
        if low in self.companions: return "Owner's companion"
        return PRIVATE['rename'].get(low, str(s)[:1].upper() + str(s)[1:])

    def write_live(self, extra):
        q = self.db.execute
        row = q('select ts, online, cpu, mem_mb, procs, lat_med, lat_p95, in_combat, dead, j from samples order by ts desc limit 1').fetchone()
        if not row: return
        lat = q('select lat_med, lat_p95, ts from samples where lat_med is not null order by ts desc limit 1').fetchone() or (None, None, None)
        j = json.loads(row[9]); now = time.time()
        cpu = q('select cpu, j from samples where cpu between 0 and ? order by ts desc limit 1', (THREADS,)).fetchone() or (None, '{}')
        srv = json.loads(cpu[1])
        everybody = {}                                # the newest of the last ten readings in which every machine's cost is known
        for on, c, mem, pr, js in q('select online, cpu, mem_mb, procs, j from samples order by ts desc limit 10'):
            everybody = players(json.loads(js or '{}').get('machines'), on, c, mem, pr)
            if everybody['cpu'] is not None: break
        ticker = []
        for ts, who, kind, text in q("select ts, who, kind, text from notable where kind='level' order by ts desc limit 12"):
            ticker.append([int(ts), 'level', self.nm(who), 'reached level ' + text])
        rows = {v['name']: v for v in self.instances().values()}; hand = self.hand()
        for r in sorted((r for r in self.dungeon_runs() if r.get('end') and r['bosses']), key=lambda r: -r['end'])[:6]:
            kind, text = finished(r, rows.get(r['instance']), hand); dungeon_group(r['grp'])
            ticker.append([r['end'], kind, GROUPS.get(r['grp'], (BORN.get(r['grp'][5:], r['grp']),))[0], text])
        for src, grp, leader, ts, name in q("select src, grp, leader, ts, name from ev where kind='boss_down' order by ts desc limit 12"):
            ticker.append([int(ts), 'boss', self.nm(leader) + "'s " + ('raid' if src == 'raid' else 'party'), (name or '').split(' (seen by')[0]])
        for ts, grp, w in q('select ts, grp, winner from bg order by ts desc limit 8'):
            ticker.append([int(ts), 'match', GROUPS[grp][0], w + ' won'])
        ticker.sort(reverse=True)
        last_run = next((t for t in ticker if t[1] in ('clear', 'ended')), None)     # stays in view until the next run ends
        hour = q('select coalesce(sum(quests),0), coalesce(sum(levelups),0), coalesce(sum(deaths),0), coalesce(sum(xp),0) from world where bucket>=?', (int((now - 3600) // BUCKET),)).fetchone()
        self.put('live.json', {
            'at': row[0], 'step': STEP, 'online': row[1], 'cpu': cpu[0], 'srv_cpu': cores(srv.get('srv_cpu')), 'srv_mem_mb': srv.get('srv_mem_mb'), 'mem_mb': row[3], 'procs': row[4], 
            'in_combat': row[7], 'dead': row[8], 'levels': j['levels'], 'classes': j['classes'], 'races': j['races'], 'kinds': j['kinds'],
            'sides': j['sides'], 'maps': j['maps'], 'machines': j.get('machines', []), 'players': everybody, 'pts': (extra or {}).get('pts', []), 'ticker': ticker[:24], 'last_run': last_run,
            'hour': {'quests': hour[0], 'levelups': hour[1], 'deaths': hour[2], 'xp': hour[3]},
            'totals': {'bg_matches': q('select count(*) from bg').fetchone()[0],
                       'dungeon_runs': q("select count(*) from ev where src='dg' and kind='run_end'").fetchone()[0],
                       'raid_bosses': q("select count(*) from ev where src='raid' and kind='boss_down'").fetchone()[0],
                       'quests': q('select coalesce(sum(quests),0) from world').fetchone()[0]},
            'tz': -time.timezone if not time.localtime().tm_isdst else -time.altzone})

    def runs(self, src):
        """Runs of a party or raid, each with its fights and bosses, from the ordered events of one leader."""
        out = []; cur = {}; side = getattr(self, 'side', {})
        for grp, leader, ts, kind, n, name, kv in self.db.execute('select grp, leader, ts, kind, n, name, kv from ev where src=? order by leader, clock', (src,)):
            f = json.loads(kv) if kv else {}
            if grp == 'born' and side.get(leader) in BORN: grp = 'born-' + side[leader]
            key = (grp, leader); r = cur.get(key)
            if kind == 'run_start' or r is None:
                if r and not r.get('end'): out.append(r)
                r = cur[key] = {'grp': grp, 'leader': self.nm(leader), 'n': n if kind == 'run_start' else None,
                                'instance': INSTANCES.get(name, name) if kind == 'run_start' else None, 'size': f.get('size'), 'start': int(ts),
                                'fights': [], 'bosses': [], 'dead': 0, 'open': None}
                if kind == 'run_start': continue
            if kind == 'fight_start': r['open'] = [int(ts), name, f.get('size', 0)]
            elif kind == 'fight_over':
                o = r['open'] or [int(ts - float(f.get('seconds', 0))), '', 0]
                r['fights'].append([o[0], round(float(f.get('seconds', 0)), 1), o[1], o[2], int(f.get('deaths', 0)), float(f.get('hp', 0) or 0)]); r['open'] = None
            elif kind == 'boss_down': r['bosses'].append([int(ts), name])
            elif kind == 'dead': r['dead'] += 1
            elif kind == 'run_end':
                secs = float(f.get('seconds', 0) or 0)
                if secs and ts - r['start'] - secs > 600:     # the end line of a shorter run than the one open: that one's start line was lost
                    r.pop('end', None); out.append(r)         # in a client restart; the open run stays without an end, and
                    t0 = int(ts - secs); was = r              # what fell since the shorter one began goes with that one
                    r = cur[key] = {'grp': grp, 'leader': self.nm(leader), 'n': n, 'instance': None, 'size': was.get('size'), 'start': t0,
                                    'fights': [x for x in was['fights'] if x[0] >= t0], 'bosses': [x for x in was['bosses'] if x[0] >= t0], 'dead': 0, 'open': None}
                    was['fights'] = [x for x in was['fights'] if x[0] < t0]; was['bosses'] = [x for x in was['bosses'] if x[0] < t0]
                r['end'] = int(ts); r['instance'] = r['instance'] or INSTANCES.get(name, name); r['n'] = r['n'] or n
                r['stats'] = {k: (float(v) if re.match(r'^-?[\d.]+$', v) else v) for k, v in f.items()}
                out.append(r); cur.pop(key)
        out += [r for r in cur.values()]
        if src == 'dg': self.missed_deaths(out)
        for r in out:
            r.pop('open', None)
            if src == 'raid' and r['instance']:       # the log shortens some names ("Molten")
                r['instance'] = next((full for full in RAIDS if full.startswith(r['instance'])), r['instance'])
        return sorted(out, key=lambda r: r['start'])

    def missed_deaths(self, runs):
        """A leader counts the deaths it sees. One who stood up at once by a soulstone was missed, and the run said deaths=0.
        Everybody logs a line of their own when they die, so a run has at least as many deaths as its party wrote.
        Only for the groups that are one party each: among the newcomers no line says whose party somebody was in."""
        died = collections.defaultdict(list)
        for grp, ts in self.db.execute("select grp, ts from ev where src='dg' and kind='dead' and (name='' or name like ':%')"):
            if GROUPS.get(grp, ('', ''))[1] == 'dungeon': died[grp].append(ts)
        later = {}
        for r in sorted((r for r in runs if r['instance'] and r['grp'] in died), key=lambda r: -r['start']):
            until = r['end'] + 1 if r.get('end') else later.get(r['grp'], float('inf'))      # the end is kept in whole seconds
            later[r['grp']] = r['start']
            n = sum(1 for ts in died[r['grp']] if r['start'] <= ts < until)
            r['dead'] = max(r['dead'], n)
            if 'stats' in r: r['stats']['deaths'] = max(float(r['stats'].get('deaths', 0) or 0), float(n))

    def boss_fights(self, raids):
        """Per boss and raid leader: tries, kills, first kill and best kill.
        Fights that follow one another within 15 seconds are one engagement (a boss that hides, its guards, its waves).
        A kill is timed from the leader's pull line to "boss down": the last pull line that names the boss, else the
        last pull line of the engagement, else its first fight. A try is an engagement in which the boss was named."""
        inst = {}
        for r in raids:
            for ts, boss in r['bosses']: inst[(r['leader'], boss)] = r['instance']
        bosses = {name for (name,) in self.db.execute("select distinct name from ev where src='raid' and kind='boss_down'")}
        out = {}; tries = collections.Counter(); cur = {}

        def close(leader):
            e = cur.pop(leader, None)
            if e and e['first'] is not None:
                for name in (e['names'] & bosses) | e['down']: tries[(name, leader)] += 1

        for leader, ts, kind, name in self.db.execute("select leader, ts, kind, name from ev where src='raid' and kind in ('pull','fight_start','fight_over','boss_down','dead','lost') order by leader, clock"):
            e = cur.get(leader)
            if kind in ('pull', 'fight_start'):
                stale = e and not e['in'] and (ts - e['over'] > 15 if e['over'] is not None else ts - e['pulls'][-1][0] > 90)
                if e is None or stale:
                    close(leader); e = cur[leader] = {'pulls': [], 'first': None, 'in': False, 'over': None, 'names': set(), 'down': set(), 'dead': []}
                e['names'].add(name)
                if kind == 'pull': e['pulls'].append((ts, name))
                else:
                    e['in'] = True
                    if e['first'] is None: e['first'] = ts
            elif e is None: continue
            elif kind == 'fight_over': e['in'] = False; e['over'] = ts
            elif kind == 'dead': e['dead'].append(ts)
            elif kind == 'lost': close(leader)
            elif kind == 'boss_down':
                e['down'].add(name); mine = [t for t, n in e['pulls'] if n == name and t <= ts] or [t for t, n in e['pulls'] if t <= ts]
                start = mine[-1] if mine else e['first']; who = self.nm(leader)
                k = out.setdefault((name, leader), {'boss': name, 'leader': who, 'instance': inst.get((who, name)), 'first': int(ts), 'kills': 0})
                k['kills'] += 1; k['last'] = int(ts)
                if start is not None:
                    secs = round(ts - start, 1); deaths = sum(1 for d in e['dead'] if start <= d <= ts)
                    if 'best_seconds' not in k or secs < k['best_seconds']: k['best_seconds'], k['best_deaths'], k['best_at'] = secs, deaths, int(ts)
        for leader in list(cur): close(leader)
        for key, k in out.items(): k['tries'] = max(k['kills'], tries[key])
        return sorted(out.values(), key=lambda k: k['first'])

    def write_history(self):
        q = self.db.execute; now = time.time()
        samples = []; told = []                       # `cpu` and `mem_mb` of a sample are this machine's; the two last columns are all machines'
        for r in q('select ts, online, cpu, mem_mb, null, null, in_combat, dead, j from samples order by ts'):
            jj = json.loads(r[8]) if r[8] else {}
            samples.append([r[0], r[1], cores(r[2])] + list(r[3:8]) + [cores(jj.get('srv_cpu')), jj.get('srv_mem_mb')]); ms = jj.get('machines') or []
            all_ = players(ms, r[1], r[2], r[3]); samples[-1] += [all_['cpu'], all_['mem_mb']]; told.append((r[0], ms))
        marks = machine_marks(told)
        if len(samples) > 3000:                       # older than a day: one point in five
            cut = now - 86400; keep = [i for i, s in enumerate(samples) if s[0] >= cut or i % 5 == 0]; samples, told = [samples[i] for i in keep], [told[i] for i in keep]
        machines = {}
        for ts, ms in told:
            for m in ms: machines.setdefault(m['name'], []).append([ts, m.get('chars') if m.get('seen') else None, cores(m.get('cpu'), m.get('threads')), m.get('mem_mb')])
        machines = {n: v for n, v in machines.items() if any(x[1] for x in v)}        # those that play characters
        old = []
        try:                                          # the old page's five-minute history, for the time before this collector
            for l in open(self.data + 'history.jsonl' if os.path.exists(self.data + 'history.jsonl') else ROOT + 'local/stats/history.jsonl'):
                h = json.loads(l); old.append([int(time.mktime(time.strptime(h['at'], '%Y-%m-%d %H:%M:%S'))), h.get('n'), cores(h.get('cpu')), None, h.get('lat'), None, None, None, None, None, cores(h.get('cpu')), None])
        except (OSError, ValueError, KeyError): pass
        first = samples[0][0] if samples else now
        world = collections.defaultdict(lambda: [0, 0, 0, 0, 0, 0])
        bykind = collections.defaultdict(lambda: collections.defaultdict(lambda: [0, 0, 0]))
        whole = int(now // BUCKET)                    # the bucket still filling is left out
        for b, grp, qn, lv, de, seats, xp, skins in q('select bucket, grp, quests, levelups, deaths, bg_seats, coalesce(xp,0), coalesce(skins,0) from world where bucket<? order by bucket', (whole,)):
            w = world[b]; w[0] += qn; w[1] += lv; w[2] += de; w[3] += seats; w[4] += xp; w[5] += skins
            k = bykind[grp][b]; k[0] += qn; k[1] += lv; k[2] += de
        act = collections.defaultdict(lambda: [0] * len(ACT))
        for row in q('select bucket, %s from act where bucket<? order by bucket' % ', '.join(ACT), (whole,)):
            a = act[row[0]]
            for i in range(len(ACT)): a[i] += row[1 + i]
        self.put('history.json', {
            'samples': [s for s in old if s[0] < first] + samples, 'machines': machines, 'marks': marks, 'bucket': BUCKET,
            'world': [[b * BUCKET] + v for b, v in sorted(world.items())],
            'world_by_group': {g: [[b * BUCKET] + v for b, v in sorted(d.items())] for g, d in bykind.items()},
            'act_keys': ACT, 'act': [[b * BUCKET] + v for b, v in sorted(act.items())],
            'groups': {k: {'title': v[0], 'kind': v[1]} for k, v in GROUPS.items()}})
        # dungeons and raids
        rate = collections.defaultdict(list)
        for ts, grp, dmg, heal, n in q('select ts, grp, damage, healing, n from rate order by ts'): rate[grp].append([ts, dmg, heal, n])
        hand = self.hand(); inst = self.instances(); dgr = self.dungeon_runs()
        by_dungeon, dg_bosses = dungeon_summary(dgr)
        # The pulls of each run go into one file a day, fetched when a run is picked: with them in dungeons.json that file
        # was 17 MB for 8,164 runs (30 December 2026) and the page read it again at every refresh.
        days, slim = collections.defaultdict(dict), []
        for r in dgr:
            f = r['fights']; gaps = sorted(f[i][0] - (f[i - 1][0] + f[i - 1][1]) for i in range(1, len(f)))
            day = time.strftime('%Y%m%d', time.gmtime(r['start'])) if f else None
            if f: days[day]['%s|%s|%d' % (r['grp'], r.get('leader', ''), r['start'])] = [[x[0], x[1]] for x in f]
            slim.append({**{k: v for k, v in r.items() if k != 'fights'}, 'pulls': len(f), 'day': day,
                         'gap': round(gaps[len(gaps) >> 1], 1) if gaps else None, 'pull': round(sum(x[1] for x in f) / len(f), 1) if f else None})
        for day, runs in days.items(): self.keep('pulls/%s.json' % day, runs)
        self.put('dungeons.json', {'runs': slim, 'by_dungeon': by_dungeon, 'bosses': dg_bosses, 'rate': {g: v for g, v in rate.items() if g != 'raid'},
                                   'mastery': {'rows': mastery(dgr, inst, hand), 'source': hand.get('source')},
                                   'groups': {**{g: v[0] for g, v in GROUPS.items() if v[1] in ('dungeon', 'raid')}, **{'born-' + s: t for s, t in BORN.items()}}})
        raids = self.runs('raid')
        self.put('raids.json', {'runs': raids, 'bosses': self.boss_fights(raids), 'rate': rate.get('raid', [])})
        # battlegrounds
        bgs = {}
        for grp in [g for g, v in GROUPS.items() if v[1] == 'battleground']:
            m = [[int(ts), w] for ts, w in q('select ts, winner from bg where grp=? order by ts', (grp,))]
            if m: bgs[grp] = {'title': GROUPS[grp][0], 'matches': m}
        try: self.put('nets.json', json.load(open(HERE + 'stats_site/nets.json')))
        except (OSError, ValueError): pass
        matches = [list(r[:12]) + [json.loads(r[12])] for r in q('select scene, first, last, map, players, lvl_min, lvl_max, damage, healing, deaths, objectives, winner, byclass from bgm order by first')]
        for m in matches: m[0] = None
        self.put('bg.json', {'groups': bgs, 'maps': {str(k): v for k, v in BG_MAPS.items()}, 'matches': matches,
                             'match_cols': ['scene', 'first', 'last', 'map', 'players', 'lvl_min', 'lvl_max', 'damage', 'healing', 'deaths', 'objectives', 'winner', 'byclass'],
                             'matches_since': q('select min(ts) from samples').fetchone()[0]})
        hours = collections.defaultdict(lambda: {'n': collections.Counter(), 'made': collections.Counter(), 'sold': collections.Counter(), 'gathered': collections.Counter(),
                                                 'waits': [], 'buyers': set(), 'sellers': collections.Counter(), 'purse': {}})
        for ts, who, kind, item, qty, copper, wait, other in q('select ts, who, kind, item, qty, copper, wait, other from econ order by ts'):
            h = hours[int(ts // 3600) * 3600]; n = h['n']
            if kind == 'got': h['sold'][item] += qty; n['copper'] += copper; n['filled'] += 1; h['waits'].append(wait); h['buyers'].add(who); h['sellers'][self.nm(other)] += qty
            elif kind == 'won': h['sold'][item] += qty; n['copper'] += copper; h['buyers'].add(who)
            elif kind == 'ordered': n['asked'] += 1
            elif kind == 'made': h['made'][item] += qty
            elif kind == 'node': h['gathered'][item] += 1
            elif kind == 'look': n['looks'] += 1; n['no_seller'] += qty == 0
            elif kind == 'hour': h['purse'][who] = copper
            else: n[kind] += 1
        side = {n.lower(): (sd, cl) for n, sd, cl in q('select name, side, class from chars')}
        sellers = {}; makers = {}; price = collections.defaultdict(list)
        for ts, who, kind, item, qty, copper, other in q("select ts, who, kind, item, qty, copper, other from econ where kind in ('got','made') order by ts"):
            if kind == 'made':
                m = makers.setdefault(who.lower(), {'name': self.nm(who), 'side': side.get(who.lower(), ('', ''))[0], 'made': 0, 'items': collections.Counter(), 'first': int(ts)})
                m['made'] += qty; m['items'][item] += qty; continue
            sl = sellers.setdefault(other.lower(), {'name': self.nm(other), 'side': side.get(other.lower(), ('', ''))[0], 'class': side.get(other.lower(), ('', ''))[1],
                                                    'sold': 0, 'lots': 0, 'copper': 0, 'items': collections.Counter(), 'first': int(ts)})
            sl['sold'] += qty; sl['lots'] += 1; sl['copper'] += copper; sl['items'][item] += qty; sl['last'] = int(ts)
            if qty: price[item].append((int(ts), round(copper / qty, 1), qty))
            hours[int(ts // 3600) * 3600]['n']['sold_' + (sl['side'] or 'unknown')] += qty
        merged = {}                                   # the owner's companions are one row
        for v in list(sellers.values()):
            m = merged.setdefault(v['name'], v)
            if m is not v:
                for k in ('sold', 'lots', 'copper'): m[k] += v[k]
                m['items'] += v['items']; m['first'] = min(m['first'], v['first']); m['last'] = max(m['last'], v['last'])
        for v in merged.values():
            v['items'] = v['items'].most_common(6)
            if v['name'].lower() in self.companions or v['name'] == "Owner's companion": v['class'] = ''
        mk = {}
        for v in makers.values():
            m = mk.setdefault(v['name'], v)
            if m is not v: m['made'] += v['made']; m['items'] += v['items']; m['first'] = min(m['first'], v['first'])
        for v in mk.values(): v['items'] = v['items'].most_common(6)
        prices = []
        for item, pts in sorted(price.items(), key=lambda kv: -sum(p[2] for p in kv[1])):
            u = sorted(p[1] for p in pts)
            prices.append({'item': item, 'lots': len(pts), 'pieces': sum(p[2] for p in pts), 'low': u[0], 'median': u[len(u) // 2], 'high': u[-1], 'points': [[p[0], p[1]] for p in pts][-400:]})
        try: notes = json.load(open(HERE + 'stats_site/economy_notes.json'))
        except (OSError, ValueError): notes = {}
        offer = [list(r) for r in q('select ts, sellers, items, stock, low, high from offer order by ts')]
        econ = []
        for t in sorted(hours):
            h = hours[t]; n = h['n']; w = sorted(h['waits']); pu = sorted(h['purse'].values())
            econ.append({'t': t, 'made': sum(h['made'].values()), 'sold': sum(h['sold'].values()), 'copper': n['copper'], 'asked': n['asked'], 'filled': n['filled'],
                         'refused': n['no'], 'never_came': n['lost'], 'posted': n['posted'], 'wait_median': round((w[(len(w) - 1) // 2] + w[len(w) // 2]) / 2) if w else None, 'wait_max': w[-1] if w else None,
                         'buyers': len(h['buyers']), 'sellers': len(h['sellers']), 'looks': n['looks'], 'no_seller': n['no_seller'], 'gathered': sum(h['gathered'].values()),
                         'purse_median': round((pu[(len(pu) - 1) // 2] + pu[len(pu) // 2]) / 2) if pu else None, 'artisans': len(pu), 'top_made': h['made'].most_common(5), 'top_sold': h['sold'].most_common(5),
                         'top_gathered': h['gathered'].most_common(5), 'top_sellers': h['sellers'].most_common(5),
                         'sold_alliance': n['sold_alliance'], 'sold_horde': n['sold_horde']})
        tot = lambda kind: [list(r) for r in q('select item, sum(qty) from econ where kind=? group by item order by 2 desc limit 15', (kind,))]
        self.put('economy.json', {'sellers': sorted(merged.values(), key=lambda v: -v['sold']), 'makers': sorted(mk.values(), key=lambda v: -v['made']),
                                  'prices': prices[:20], 'notes': notes, 'offer': offer, 'offer_now': getattr(self, 'offer_now', []), 'now_hour': econ[-1] if econ and econ[-1]['t'] + 3600 > now else None,
                                  'hours': econ[:-1] if econ and econ[-1]['t'] + 3600 > now else econ, 'made': tot('made'), 'gathered': tot('node'),
                                  'sold': [list(r) for r in q("select item, sum(qty) from econ where kind in ('got','won') group by item order by 2 desc limit 15")]})
        # world and people
        killers = [list(r) for r in q("select killer, count(*), round(avg(level),1) from deaths where killer<>'' group by killer order by 2 desc limit 40")]
        bylevel = [list(r) for r in q('select level, count(*) from deaths group by level order by level')]
        dpts = [list(r) for r in q('select map, x, y, level from deaths where map in (0,1,530) order by ts desc limit 4000')]
        other = {'alliance': 'horde', 'horde': 'alliance'}
        pvp = [{'ts': int(r[0]), 'victim': self.nm(r[1]), 'level': r[2], 'victim_side': other.get(r[5], ''), 'by_side': r[5],
                'helpers': [self.nm(h) for h in r[6].split(',') if h], 'x': r[3], 'y': r[4]} for r in q('select ts, victim, level, x, y, side, helpers from pvp order by ts desc limit 400')]
        pvp_hours = [list(r) for r in q("select cast(ts/3600 as int)*3600, sum(side='alliance'), sum(side='horde') from pvp group by 1 order by 1")]
        rally = [list(r) for r in q("select cast(ts/3600 as int)*3600, count(*), sum(plan='fight'), sum(plan='run'), sum(plan='alone'), sum(lived), sum(arrived>0) from rally group by 1 order by 1")][-240:]
        self.put('world.json', {'pvp': pvp, 'pvp_total': q('select count(*) from pvp').fetchone()[0], 'pvp_since': q('select min(ts) from pvp').fetchone()[0], 'pvp_hours': pvp_hours, 'rally_hours': rally,
                                'killers': killers, 'deaths_by_level': bylevel, 'death_points': dpts,
                                'deaths_total': q('select count(*) from deaths').fetchone()[0],
                                'since': q('select min(bucket) from world').fetchone()[0]})
        cols = ['name', 'grp', 'side', 'race', 'class', 'level', 'money', 'quests', 'deaths', 'levelups', 'dist', 'damage', 'healing']
        people = [[self.nm(r[0])] + list(r[1:10]) + [int(r[10] or 0), r[11], r[12]] for r in q('select %s, last_ts from chars order by name' % ', '.join(cols))
                  if ((r[13] or 0) > now - 86400 or r[0].lower() in self.asleep) and r[0].lower() not in self.companions]
        self.put('people.json', {'cols': cols, 'rows': people, 'dist_since': q('select min(ts) from samples').fetchone()[0]})

    # ---- main -------------------------------------------------------------------------------------------------
    def page(self):
        """Copies the page's own files beside the data, when they are newer: the statistics page and the three pages below it, with the theme.css they all share."""
        for sub in ('', 'rankings/', 'board/', 'raid/'): self.copy_page(HERE + 'stats_site/' + sub, self.data + 'site/' + sub)

    def copy_page(self, src, dst):
        os.makedirs(dst, exist_ok=True)
        for f in os.listdir(src):
            a, b = src + f, dst + f
            if os.path.isfile(a) and f != 'index.html' and (not os.path.exists(b) or os.path.getmtime(a) > os.path.getmtime(b)): shutil.copy2(a, b)
        # the page names its style and scripts with their age, so a browser never runs an old script on new data
        html = open(src + 'index.html').read()
        for f in re.findall(r'(?:href|src)="([\w./]+\.(?:css|js))"', html):
            html = html.replace('"%s"' % f, '"%s?v=%d"' % (f, int(os.path.getmtime(src + f))))
        if not os.path.exists(dst + 'index.html') or open(dst + 'index.html').read() != html:
            with open(dst + '.index.html', 'w') as h: h.write(html)
            os.replace(dst + '.index.html', dst + 'index.html')

    def send(self, what):
        if not self.publish: return
        try: subprocess.run([self.publish, self.data + 'site', what], timeout=120, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except (OSError, subprocess.SubprocessError): pass

    def board(self):
        """The notes the characters pin up for a dungeon group, each minute (board.py). A failed reading leaves the last one."""
        try: subprocess.run([sys.executable, HERE + 'board.py', '--data', self.data], timeout=30, stdout=subprocess.DEVNULL, env=dict(os.environ, WB_ROOT=ROOT))
        except (OSError, subprocess.SubprocessError): pass

    def raidteam(self):
        """The raid team file another program keeps, copied as it stands when it is newer, so the raid page can read it. A missing or unreadable file leaves the last one."""
        try:
            src, dst = self.data + 'raidteam.json', self.data + 'site/data/raidteam.json'
            if os.path.exists(src) and (not os.path.exists(dst) or os.path.getmtime(src) > os.path.getmtime(dst)):
                with open(src, 'rb') as f, open(dst + '.tmp', 'wb') as g: shutil.copyfileobj(f, g)
                os.replace(dst + '.tmp', dst)
        except OSError: pass

    def portraits(self):
        """The raiders' pictures (tools/portraits draws them), copied when they are newer: each whole or not at all, the list of them last. No folder, no pictures."""
        src, dst = self.data + 'portraits/', self.data + 'site/data/portraits/'
        try: names = [f for f in os.listdir(src) if re.fullmatch(r'[a-z]+-(full|bust|turn)\.webp', f)] + ['portraits.json']
        except OSError: return
        os.makedirs(dst, exist_ok=True)
        for f in names:
            try:
                if os.path.exists(dst + f) and os.path.getmtime(src + f) <= os.path.getmtime(dst + f): continue
                shutil.copyfile(src + f, dst + '.' + f)
                os.replace(dst + '.' + f, dst + f)
            except OSError: pass

    def rankings(self):
        """Every fifteen minutes everybody who fights in battlegrounds is asked for their honor and kills. A failed reading leaves the last one."""
        try: subprocess.run([sys.executable, HERE + 'rankings.py', '--data', self.data], timeout=50, stdout=subprocess.DEVNULL, env=dict(os.environ, WB_ROOT=ROOT))
        except (OSError, subprocess.SubprocessError): pass

    def loop(self, once):
        self.find_epoch0()
        n = 0
        while True:
            t0 = time.time()
            if n % 10 == 0: self.fetch()
            self.follow()
            extra = self.sample(with_latency=False)   # the client's figure is not network latency: see latency()
            self.write_live(extra)
            self.board()
            self.raidteam()
            self.portraits()
            if n % 15 == 0: self.rankings()
            if n % 5 == 0: self.page(); self.write_history()
            self.send('all' if n % 5 == 0 else 'live')
            if n % 30 == 0: self.find_epoch0()
            if once: return
            n += 1
            time.sleep(max(5, STEP - (time.time() - t0)))


def nothing_to_read(run, root):
    """Why a collector started here would read nothing, or None. It would go on writing its files all the same, and the page would stand still."""
    if not glob.glob(run + '*.log'): return 'no logs in ' + run
    if not os.access(root + 'build/wb', os.X_OK): return 'no build/wb in ' + root
    return None


if __name__ == '__main__':
    a = sys.argv[1:]
    data = (a[a.index('--data') + 1] if '--data' in a else ROOT + 'local/stats').rstrip('/') + '/'
    run = (a[a.index('--run') + 1] if '--run' in a else ROOT + 'local/run').rstrip('/') + '/'
    why = nothing_to_read(run, ROOT)
    if why: sys.exit('statsd: %s: set WB_ROOT to the checkout that has build/ and local/' % why)
    try: os.nice(15)
    except OSError: pass
    c = Collector(data, run)
    c.publish = a[a.index('--publish') + 1] if '--publish' in a else None
    if '--rebuild' in a: c.rebuild()
    c.loop('--once' in a)
