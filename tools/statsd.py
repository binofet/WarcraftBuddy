#!/usr/bin/env python3
"""Realm statistics collector: one light reader that keeps history in SQLite and writes
small JSON files for the statistics page (tools/stats_site).

  tools/statsd.py --data DIR            follow for ever: live files each minute, history every five
  tools/statsd.py --data DIR --once     catch up with the logs, take one sample, write all files, stop

DIR (default local/stats) gets stats.db and site/data/*.json. Reads only: the group logs in
local/run (each followed from where the last pass stopped), the rosters (names and sides
only), one `wb discover` per minute and one `wb ps` per five minutes. No ctl calls.

Time. Log lines carry a time of day and no date. Lines of the dungeon and raid policies
also carry the machine's monotonic clock ("DG 160674.3 ..."), which does not wrap at
midnight: those are dated from the clock. Other lines are dated by counting midnights
back from the file's last write.

Nothing written here holds an account name, a host name, a path or an address; the
owner's character is written as "Owner".
"""
import collections, glob, json, math, os, re, sqlite3, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__)) + '/'
ROOT = (os.environ.get('WB_ROOT') or os.path.dirname(HERE.rstrip('/'))).rstrip('/') + '/'   # where build/wb and local/ are
OWNER = {'joel': 'Owner'}
GROUPS = {'wsg': ('Warsong Gulch 10v10, level 30s', 'battleground'), 'ab': ('Arathi Basin 15v15', 'battleground'),
          'av': ('Alterac Valley 40v40, level 80', 'battleground'), 'lab1': ('Warsong lab, level 30', 'battleground'),
          'lab2': ('Warsong lab, level 40', 'battleground'), 'lab3': ('Warsong lab, level 50', 'battleground'),
          'nn': ('Warsong neural-net group, level 60', 'battleground'), 'brawl': ('Residents of Hillsbrad', 'world'),
          'brawl2': ('New residents of Hillsbrad', 'world'), 'aw': ('Alliance questers', 'world'), 'hw': ('Horde questers', 'world'),
          'born': ('Newcomers (scale test)', 'world'), 'dga': ('Alliance dungeon party', 'dungeon'),
          'dgh': ('Horde dungeon party', 'dungeon'), 'joel': ("The owner's party", 'dungeon'), 'raid': ('Raid teams', 'raid')}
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
create table if not exists deaths(ts real, who text, grp text, level int, map int, x int, y int, killer text);
create index if not exists deaths_ts on deaths(ts);
create table if not exists chars(name text primary key, grp text, side text, race text, class text, level int, money int,
  quests int default 0, deaths int default 0, levelups int default 0, dist real default 0, damage int default 0, healing int default 0,
  first_ts real, last_ts real);
create table if not exists rate(ts int, grp text, damage int, healing int, n int, primary key(ts, grp));
"""

RE_HEAD = re.compile(rb'^(\d\d):(\d\d):(\d\d)\.(\d+) \w+ (\w+): (.*)')
RE_KV = re.compile(r'(\w+)=(\S+)')
RE_STAT = re.compile(r'(\w+)=(-?\d+)')


def group_of(fname):
    b = os.path.basename(fname)[:-4].split('-')[0]
    if b.startswith('born'): return 'born'
    if b in ('joelwar', 'owner'): return 'joel'
    return b


class Collector:
    def __init__(self, data, run):
        self.data, self.run = data, run
        os.makedirs(data + 'site/data', exist_ok=True)
        self.db = sqlite3.connect(data + 'stats.db')
        self.db.executescript(SCHEMA)
        self.epoch0 = None
        self.pending = collections.defaultdict(lambda: collections.Counter())     # (table, bucket, grp) -> counts
        self.chars = collections.defaultdict(lambda: collections.Counter())       # name -> quests, deaths, levelups
        self.money, self.killed_by, self.char_grp = {}, {}, {}
        self.prev_pos, self.prev_cpu = {}, None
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
                    if last is not None and t < last - 43200: n += 1
                    last = t
            else:
                for pos in list(range(0, size, 2 << 20)) + [max(0, size - 4096)]:
                    t = self.tod_at(h, pos)
                    if t is None: continue
                    if last is not None and t < last - 43200: n += 1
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
    def follow(self):
        cur = self.db.cursor()
        known = {r[0]: r[1:] for r in cur.execute('select file, inode, pos, day, tod from offsets')}
        for path in sorted(glob.glob(self.run + '*.log')):
            name = os.path.basename(path); grp = group_of(name)
            if grp not in GROUPS: continue
            try: st = os.stat(path)
            except OSError: continue
            inode, pos, day, tod = known.get(name, (None, 0, None, 0.0))
            if inode != st.st_ino or pos > st.st_size: pos, day, tod = 0, None, 0.0
            if pos == st.st_size: continue
            if day is None: day = self.start_day(path)
            with open(path, 'rb') as h:
                h.seek(pos)
                while True:
                    line = h.readline()
                    if not line or not line.endswith(b'\n'): break
                    pos += len(line)
                    if line[2:3] != b':' or line[8:9] != b'.': continue
                    try: t = int(line[0:2]) * 3600 + int(line[3:5]) * 60 + int(line[6:8])
                    except ValueError: continue
                    if t < tod - 43200: day = self.day_before(day, -1)
                    tod = t
                    if b'lua: ' not in line and b' level ' not in line: continue
                    self.line(grp, line, day, t)
            cur.execute('insert or replace into offsets values(?,?,?,?,?)', (name, st.st_ino, pos, day, tod))
        self.flush()

    def line(self, grp, raw, day, tod):
        m = RE_HEAD.match(raw)
        if not m: return
        who = m.group(5).decode('ascii', 'replace'); text = m.group(6).decode('utf-8', 'replace').rstrip()
        ts = self.midnight(day) + tod + float('0.' + m.group(4).decode())
        if text.startswith('lua: DG ') or text.startswith('lua: RAID '):
            return self.policy(grp, who, text[5:], ts)
        if not text.startswith('lua: '):
            lv = re.match(r'level (\d+) -> (\d+)', text)
            if lv:
                self.pending[('world', int(ts // BUCKET), grp)]['levelups'] += 1; self.chars[who]['levelups'] += 1; self.char_grp[who] = grp
            return
        text = text[5:]
        if text.startswith('handing in quest'):
            self.pending[('world', int(ts // BUCKET), grp)]['quests'] += 1; self.chars[who]['quests'] += 1; self.char_grp[who] = grp
        elif text.startswith('stat level='):
            f = dict(RE_STAT.findall(text)); b = self.pending[('act', int(ts // BUCKET), grp)]
            for k in ACT: b[k] += int(f.get(k, 0))
            if 'money' in f: self.money[who] = int(f['money'])
            self.char_grp[who] = grp
        elif text.startswith('killed: '):
            k = re.search(r'; 1: (.+?) \d+ at ', text)
            self.killed_by[who] = k.group(1) if k else ''
        elif text.startswith('died at level'):
            d = re.match(r'died at level (\d+) at (-?\d+) (-?\d+) (-?\d+)', text)
            if d:
                self.pending[('world', int(ts // BUCKET), grp)]['deaths'] += 1; self.chars[who]['deaths'] += 1; self.char_grp[who] = grp
                self.db.execute('insert into deaths values(?,?,?,?,?,?,?,?)', (ts, who, grp, int(d.group(1)), int(d.group(2)), int(d.group(3)),
                                                                              int(d.group(4)), self.killed_by.pop(who, '')))
        elif text.startswith('match over: '):
            w = text[12:].split()[0]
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
        if self.epoch0: ts = self.epoch0 + clock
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
        cpu = rss = n = 0
        for f in glob.glob(self.run + '*.pid'):
            try:
                pid = int(open(f).read().split()[0])
                if b'wb' not in open('/proc/%d/cmdline' % pid, 'rb').read(): continue
                st = open('/proc/%d/stat' % pid).read().rsplit(')', 1)[1].split()
                cpu += int(st[11]) + int(st[12]); n += 1
                rss += int(next(l for l in open('/proc/%d/status' % pid) if l.startswith('VmRSS')).split()[1])
            except (OSError, ValueError, StopIteration, IndexError): pass
        return cpu, rss, n, time.time()

    def latency(self):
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
        now = int(time.time())
        cpu, rss, procs, at = self.load(); cores = None
        if self.prev_cpu: cores = round((cpu - self.prev_cpu[0]) / os.sysconf('SC_CLK_TCK') / max(1e-6, at - self.prev_cpu[1]), 2)
        self.prev_cpu = (cpu, at)
        lat = self.latency() if with_latency else (None, None)
        levels = [0] * 81; classes = collections.Counter(); races = collections.Counter(); kinds = collections.Counter(); maps = collections.Counter()
        sides = collections.Counter(); pts = []; grp_rate = collections.defaultdict(lambda: [0, 0, 0]); combat = dead = 0
        for r in rows:
            name = r['character']; lv = min(80, int(r.get('level') or 0)); levels[lv] += 1
            classes[r.get('class', '?')] += 1; races[r.get('race', '?')] += 1; kinds[r.get('scene_kind', '?')] += 1
            side = 'alliance' if r.get('race') in ALLIANCE else 'horde'; sides[side] += 1
            mp = r.get('map', -1); maps[mp] += 1; pos = r.get('position') or [0, 0, 0]
            if mp in (0, 1, 530, 571): pts.append([mp, int(pos[0]), int(pos[1]), lv])
            combat += r.get('in_combat') == 'yes'; dead += r.get('dead') == 'yes'
            prev = self.prev_pos.get(name); d = 0.0
            if prev and prev[0] == mp:
                d = math.hypot(pos[0] - prev[1], pos[1] - prev[2])
                if d > 1500: d = 0.0
            self.prev_pos[name] = (mp, pos[0], pos[1])
            self.db.execute('insert or ignore into chars(name, first_ts) values(?,?)', (name, now))
            self.db.execute('update chars set side=?, race=?, class=?, level=?, dist=dist+?, damage=?, healing=?, last_ts=? where name=?',
                            (side, r.get('race'), r.get('class'), lv, d, r.get('damage_done', 0), r.get('healing_done', 0), now, name))
        party = {n: g for n, g in self.db.execute("select name, grp from chars where grp in ('dga','dgh','raid','joel')")}
        for r in rows:
            g = party.get(r['character'])
            if g: a = grp_rate[g]; a[0] += r.get('damage_done', 0); a[1] += r.get('healing_done', 0); a[2] += 1
        for g, a in grp_rate.items(): self.db.execute('insert or replace into rate values(?,?,?,?,?)', (now, g, a[0], a[1], a[2]))
        j = {'levels': levels, 'classes': classes, 'races': races, 'kinds': kinds, 'sides': sides,
             'maps': dict(sorted(maps.items(), key=lambda x: -x[1])[:24])}
        self.db.execute('insert or replace into samples values(?,?,?,?,?,?,?,?,?,?)',
                        (now, len(rows), cores, rss // 1024, procs, lat[0], lat[1], combat, dead, json.dumps(j)))
        self.db.commit()
        return {'pts': pts}

    # ---- the files the page reads -----------------------------------------------------------------------------
    def put(self, name, obj):
        obj['generated'] = int(time.time())
        tmp = self.data + 'site/data/.' + name
        with open(tmp, 'w') as h: json.dump(obj, h, separators=(',', ':'))
        os.replace(tmp, self.data + 'site/data/' + name)

    @staticmethod
    def nm(s):
        return OWNER.get(str(s).lower(), str(s)[:1].upper() + str(s)[1:]) if s else s

    def write_live(self, extra):
        q = self.db.execute
        row = q('select ts, online, cpu, mem_mb, procs, lat_med, lat_p95, in_combat, dead, j from samples order by ts desc limit 1').fetchone()
        if not row: return
        lat = q('select lat_med, lat_p95, ts from samples where lat_med is not null order by ts desc limit 1').fetchone() or (None, None, None)
        j = json.loads(row[9]); now = time.time()
        ticker = []
        for src, grp, leader, ts, name in q("select src, grp, leader, ts, name from ev where kind='boss_down' order by ts desc limit 12"):
            ticker.append([int(ts), 'boss', self.nm(leader) + "'s " + ('raid' if src == 'raid' else 'party'), name])
        for ts, grp, w in q('select ts, grp, winner from bg order by ts desc limit 8'):
            ticker.append([int(ts), 'match', GROUPS[grp][0], w + ' won'])
        ticker.sort(reverse=True)
        hour = q('select coalesce(sum(quests),0), coalesce(sum(levelups),0), coalesce(sum(deaths),0) from world where bucket>=?', (int((now - 3600) // BUCKET),)).fetchone()
        self.put('live.json', {
            'at': row[0], 'online': row[1], 'cpu': row[2], 'mem_mb': row[3], 'procs': row[4], 'lat_med': lat[0], 'lat_p95': lat[1], 'lat_at': lat[2],
            'in_combat': row[7], 'dead': row[8], 'levels': j['levels'], 'classes': j['classes'], 'races': j['races'], 'kinds': j['kinds'],
            'sides': j['sides'], 'maps': j['maps'], 'pts': (extra or {}).get('pts', []), 'ticker': ticker[:16],
            'hour': {'quests': hour[0], 'levelups': hour[1], 'deaths': hour[2]},
            'totals': {'bg_matches': q('select count(*) from bg').fetchone()[0],
                       'dungeon_runs': q("select count(*) from ev where src='dg' and kind='run_end'").fetchone()[0],
                       'raid_bosses': q("select count(*) from ev where src='raid' and kind='boss_down'").fetchone()[0],
                       'quests': q('select coalesce(sum(quests),0) from world').fetchone()[0]},
            'tz': -time.timezone if not time.localtime().tm_isdst else -time.altzone})

    def runs(self, src):
        """Runs of a party or raid, each with its fights and bosses, from the ordered events of one leader."""
        out = []; cur = {}
        for grp, leader, ts, kind, n, name, kv in self.db.execute('select grp, leader, ts, kind, n, name, kv from ev where src=? order by leader, clock', (src,)):
            f = json.loads(kv) if kv else {}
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
                r['end'] = int(ts); r['instance'] = r['instance'] or INSTANCES.get(name, name); r['n'] = r['n'] or n
                r['stats'] = {k: (float(v) if re.match(r'^-?[\d.]+$', v) else v) for k, v in f.items()}
                out.append(r); cur.pop(key)
        out += [r for r in cur.values()]
        for r in out:
            r.pop('open', None)
            if src == 'raid' and r['instance']:       # the log shortens some names ("Molten")
                r['instance'] = next((full for full in RAIDS if full.startswith(r['instance'])), r['instance'])
        return sorted(out, key=lambda r: r['start'])

    def write_history(self):
        q = self.db.execute; now = time.time()
        samples = [list(r) for r in q('select ts, online, cpu, mem_mb, lat_med, lat_p95, in_combat, dead from samples order by ts')]
        if len(samples) > 3000:                       # older than a day: one point in five
            cut = now - 86400; samples = [s for i, s in enumerate(samples) if s[0] >= cut or i % 5 == 0]
        old = []
        try:                                          # the old page's five-minute history, for the time before this collector
            for l in open(self.data + 'history.jsonl' if os.path.exists(self.data + 'history.jsonl') else ROOT + 'local/stats/history.jsonl'):
                h = json.loads(l); old.append([int(time.mktime(time.strptime(h['at'], '%Y-%m-%d %H:%M:%S'))), h.get('n'), h.get('cpu'), None, h.get('lat'), None, None, None])
        except (OSError, ValueError, KeyError): pass
        first = samples[0][0] if samples else now
        world = collections.defaultdict(lambda: [0, 0, 0, 0])
        bykind = collections.defaultdict(lambda: collections.defaultdict(lambda: [0, 0, 0]))
        whole = int(now // BUCKET)                    # the bucket still filling is left out
        for b, grp, qn, lv, de, seats in q('select bucket, grp, quests, levelups, deaths, bg_seats from world where bucket<? order by bucket', (whole,)):
            w = world[b]; w[0] += qn; w[1] += lv; w[2] += de; w[3] += seats
            k = bykind[grp][b]; k[0] += qn; k[1] += lv; k[2] += de
        act = collections.defaultdict(lambda: [0] * len(ACT))
        for row in q('select bucket, %s from act where bucket<? order by bucket' % ', '.join(ACT), (whole,)):
            a = act[row[0]]
            for i in range(len(ACT)): a[i] += row[1 + i]
        self.put('history.json', {
            'samples': [s for s in old if s[0] < first] + samples, 'bucket': BUCKET,
            'world': [[b * BUCKET] + v for b, v in sorted(world.items())],
            'world_by_group': {g: [[b * BUCKET] + v for b, v in sorted(d.items())] for g, d in bykind.items()},
            'act_keys': ACT, 'act': [[b * BUCKET] + v for b, v in sorted(act.items())],
            'groups': {k: {'title': v[0], 'kind': v[1]} for k, v in GROUPS.items()}})
        # dungeons and raids
        rate = collections.defaultdict(list)
        for ts, grp, dmg, heal, n in q('select ts, grp, damage, healing, n from rate order by ts'): rate[grp].append([ts, dmg, heal, n])
        mastery = []
        try: mastery = json.load(open(HERE + 'stats_site/mastery.json'))
        except (OSError, ValueError): pass
        self.put('dungeons.json', {'runs': self.runs('dg'), 'rate': {g: v for g, v in rate.items() if g != 'raid'}, 'mastery': mastery})
        raids = self.runs('raid'); kills = {}; tries = collections.Counter()
        for r in raids:
            for f in r['fights']:
                if f[2]: tries[(r['instance'], f[2])] += 1
            for ts, boss in r['bosses']:
                k = kills.setdefault(boss, {'boss': boss, 'instance': r['instance'], 'first': ts, 'kills': 0, 'leader': r['leader']}); k['kills'] += 1
                if ts < k['first']: k['first'], k['leader'], k['instance'] = ts, r['leader'], r['instance']
                fight = next((f for f in reversed(r['fights']) if f[0] <= ts and ts <= f[0] + f[1] + 5), None)
                if fight and ('best_seconds' not in k or fight[1] < k['best_seconds']): k['best_seconds'] = fight[1]; k['best_deaths'] = fight[4]
        for k in kills.values(): k['tries'] = max(k['kills'], sum(n for (inst, first), n in tries.items() if first == k['boss']))
        self.put('raids.json', {'runs': raids, 'bosses': sorted(kills.values(), key=lambda k: k['first']), 'rate': rate.get('raid', [])})
        # battlegrounds
        bgs = {}
        for grp in [g for g, v in GROUPS.items() if v[1] == 'battleground']:
            m = [[int(ts), w] for ts, w in q('select ts, winner from bg where grp=? order by ts', (grp,))]
            if m: bgs[grp] = {'title': GROUPS[grp][0], 'matches': m}
        self.put('bg.json', {'groups': bgs})
        # world and people
        killers = [list(r) for r in q("select killer, count(*), round(avg(level),1) from deaths where killer<>'' group by killer order by 2 desc limit 40")]
        bylevel = [list(r) for r in q('select level, count(*) from deaths group by level order by level')]
        dpts = [list(r) for r in q('select map, x, y, level from deaths where map in (0,1,530) order by ts desc limit 4000')]
        self.put('world.json', {'killers': killers, 'deaths_by_level': bylevel, 'death_points': dpts,
                                'deaths_total': q('select count(*) from deaths').fetchone()[0],
                                'since': q('select min(bucket) from world').fetchone()[0]})
        cols = ['name', 'grp', 'side', 'race', 'class', 'level', 'money', 'quests', 'deaths', 'levelups', 'dist', 'damage', 'healing']
        people = [[self.nm(r[0])] + list(r[1:10]) + [int(r[10] or 0), r[11], r[12]] for r in q('select %s from chars where last_ts>? order by name' % ', '.join(cols), (now - 86400,))]
        self.put('people.json', {'cols': cols, 'rows': people, 'dist_since': q('select min(ts) from samples').fetchone()[0]})

    # ---- main -------------------------------------------------------------------------------------------------
    def loop(self, once):
        self.find_epoch0()
        n = 0
        while True:
            t0 = time.time()
            self.follow()
            extra = self.sample(with_latency=(n % 5 == 0))
            self.write_live(extra)
            if n % 5 == 0: self.write_history()
            if n % 30 == 0: self.find_epoch0()
            if once: return
            n += 1
            time.sleep(max(5, 60 - (time.time() - t0)))


if __name__ == '__main__':
    a = sys.argv[1:]
    data = (a[a.index('--data') + 1] if '--data' in a else ROOT + 'local/stats').rstrip('/') + '/'
    run = (a[a.index('--run') + 1] if '--run' in a else ROOT + 'local/run').rstrip('/') + '/'
    try: os.nice(15)
    except OSError: pass
    Collector(data, run).loop('--once' in a)
