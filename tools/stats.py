#!/usr/bin/env python3
"""Realm statistics from what the wb processes already write: `wb ps`, the group logs in
local/run and the rosters. Reads only; writes local/stats/stats.json.

  tools/stats.py            one snapshot
  tools/stats.py --print    and a short text summary

Logs carry a time of day and no date, so "today" is whatever the current log files hold
since the processes last started appending (a restart keeps the file)."""
import glob, json, os, re, subprocess, sys, time, collections

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/'
RUN = ROOT + 'local/run/'
TITLES = {'wsg': 'Warsong Gulch 10v10 (stream, level 20)', 'ab': 'Arathi Basin 15v15', 'av': 'Alterac Valley 40v40 (level 80)',
          'lab1': 'Warsong lab 10v10 (level 30)', 'lab2': 'Warsong lab 10v10 (level 40)', 'lab3': 'Warsong lab 10v10 (level 50)',
          'nn': 'Warsong neural-net group 10v10 (level 60)', 'brawl': 'Residents of Hillsbrad', 'aw': 'Alliance questers (from level 1)',
          'hw': 'Horde questers (from level 1)', 'dga': 'Alliance dungeon party', 'dgh': 'Horde dungeon party', 'joel': "The owner's party",
          'brawl2': 'New residents of Hillsbrad', 'raid': 'Raid team (Molten Core, 40)', 'born': 'Newcomers (scale test, levels 1-25)'}
KIND = {'wsg': 'battleground', 'ab': 'battleground', 'av': 'battleground', 'lab1': 'battleground', 'lab2': 'battleground',
        'lab3': 'battleground', 'nn': 'battleground', 'brawl': 'world', 'aw': 'world', 'hw': 'world', 'dga': 'dungeon',
        'dgh': 'dungeon', 'joel': 'dungeon', 'brawl2': 'world', 'raid': 'world', 'born': 'world'}
INSTANCES = {'rfc': 'Ragefire Chasm', 'wc': 'Wailing Caverns', 'dm': 'The Deadmines', 'brd': 'Blackrock Depths',
             'lbrs': 'Lower Blackrock Spire', 'ubrs': 'Upper Blackrock Spire', 'scholo': 'Scholomance', 'strat': 'Stratholme',
             'strat_ud': 'Stratholme (service gate)'}


def rosters():
    groups = {os.path.basename(f)[7:-5]: json.load(open(f)) for f in glob.glob(ROOT + 'local/roster-*.json')}
    other = {r['name'] for rows in groups.values() for r in rows}
    groups['wsg'] = [r for r in json.load(open(ROOT + 'local/roster.json')) if r['name'] not in other]
    # The scale-test waves (roster-born<N><a|h>.json) are shown as one group.
    born = [r for g, rows in groups.items() if g.startswith('born') for r in rows]
    if born: groups['born'] = born
    return {g: rows for g, rows in groups.items() if g in TITLES}


def ps():
    out = subprocess.run([ROOT + 'build/wb', 'ps'], capture_output=True, text=True, timeout=60).stdout
    rows = {}
    for line in out.split('\n')[1:]:
        p = line.split()
        if len(p) >= 7:
            rows[p[0]] = {'state': p[1], 'level': int(p[2]) if p[2].isdigit() else 0, 'class': p[3],
                          'map': int(p[-3]) if p[-3].lstrip('-').isdigit() else -1,
                          'latency': int(p[-1]) if p[-1].isdigit() else None}
    return rows


def lines(pattern, files):
    out = []
    for f in files:
        try:
            with open(f, errors='replace') as h:
                out += [l for l in h if pattern in l]
        except OSError:
            pass
    return out


def dungeon(group, leader_logs):
    runs, bosses = [], []
    for l in lines('lua: DG ', leader_logs):
        m = re.match(r'(\d\d:\d\d:\d\d)\.\d+ \w+ (\w+): lua: DG [\d.]+ (.*)', l)
        if not m: continue
        at, who, text = m.groups()
        e = re.match(r'run (\d+) end (\w+) (.*)', text)
        if e:
            f = dict(x.split('=') for x in e.group(3).split() if '=' in x)
            runs.append({'at': at, 'leader': who, 'instance': INSTANCES.get(e.group(2), e.group(2)),
                         'minutes': round(float(f.get('seconds', 0)) / 60), 'pulls': int(f.get('pulls', 0)),
                         'kills': int(f.get('kills', 0)), 'bosses': int(f.get('bosses', 0)), 'deaths': int(f.get('deaths', 0)),
                         'wipes': int(f.get('wipes', 0)), 'between_pulls_s': float(f.get('gap', 0)),
                         'mana_wait_min': round(float(f['mana_wait']) / 60, 1) if 'mana_wait' in f else None,
                         'dry_min': round(float(f['dry']) / 60, 1) if 'dry' in f else None})
            bosses = []
        b = re.match(r'boss down (.*)', text)
        if b: bosses.append({'at': at, 'boss': b.group(1).strip()})
    return {'runs': runs[-12:], 'runs_total': len(runs), 'current_bosses': bosses}


def battleground(rows):
    # One witness: the first roster character; each of its "match over" lines is one match.
    won = collections.Counter(); last = []
    for side in ('alliance', 'horde'):
        pass
    name = rows[0]['name']
    for f in glob.glob(RUN + '*.log'):
        for l in lines(' %s: lua: match over: ' % name, [f]):
            m = re.match(r'(\d\d:\d\d):\d\d\.\d+ .*match over: (\w+) won', l)
            if m: won[m.group(2)] += 1; last.append({'at': m.group(1), 'won': m.group(2)})
    return {'matches': sum(won.values()), 'alliance_wins': won['alliance'], 'horde_wins': won['horde'], 'recent': last[-8:]}


def load():
    cpu = rss = n = 0
    for f in glob.glob(RUN + '*.pid'):
        try:
            pid = int(open(f).read().split()[0])
            if b'wb' not in open('/proc/%d/cmdline' % pid, 'rb').read(): continue
            st = open('/proc/%d/stat' % pid).read().split()
            cpu += int(st[13]) + int(st[14]); n += 1
            rss += int(next(l for l in open('/proc/%d/status' % pid) if l.startswith('VmRSS')).split()[1])
        except (OSError, ValueError, StopIteration):
            pass
    return cpu, rss, n


def snapshot():
    live, groups = ps(), rosters()
    c0, rss, procs = load(); t0 = time.time(); time.sleep(5); c1, _, _ = load()
    out = {'generated': time.strftime('%Y-%m-%d %H:%M:%S'), 'groups': [], 'totals': {}}
    total = 0; lat = []
    for g in ('wsg', 'ab', 'av', 'lab1', 'lab2', 'lab3', 'nn', 'brawl', 'brawl2', 'born', 'aw', 'hw', 'dga', 'dgh', 'raid', 'joel'):
        rows = groups.get(g)
        if not rows: continue
        mine = [live[r['name']] for r in rows if r['name'] in live and live[r['name']]['state'] == 'in_world']
        total += len(mine); lat += [m['latency'] for m in mine if m['latency']]
        levels = sorted(m['level'] for m in mine)
        entry = {'key': g, 'title': TITLES[g], 'kind': KIND[g], 'roster': len(rows), 'online': len(mine),
                 'alliance': sum(1 for r in rows if r['side'] == 'alliance'), 'horde': sum(1 for r in rows if r['side'] == 'horde'),
                 'level_min': levels[0] if levels else None, 'level_max': levels[-1] if levels else None,
                 'classes': dict(collections.Counter(m['class'] for m in mine))}
        if KIND[g] == 'battleground': entry['battleground'] = battleground(rows)
        if KIND[g] == 'dungeon':
            logs = glob.glob(RUN + g + '-*.log') + ([RUN + 'joelwar.log'] if g == 'joel' else [])
            entry['dungeon'] = dungeon(g, logs)
        if g in ('aw', 'hw'):
            entry['characters'] = sorted(({'name': r['name'], 'class': live[r['name']]['class'], 'level': live[r['name']]['level']}
                                          for r in rows if r['name'] in live), key=lambda x: -x['level'])
        out['groups'].append(entry)
    lat.sort()
    out['totals'] = {'characters_online': total, 'processes': procs, 'cpu_cores': round((c1 - c0) / 100 / (time.time() - t0), 2),
                     'memory_mb': rss // 1024, 'latency_median_ms': lat[len(lat) // 2] if lat else None,
                     'latency_p95_ms': lat[int(len(lat) * 0.95)] if lat else None,
                     'battleground_matches': sum(e['battleground']['matches'] for e in out['groups'] if 'battleground' in e),
                     'dungeon_runs': sum(e['dungeon']['runs_total'] for e in out['groups'] if 'dungeon' in e)}
    return out


if __name__ == '__main__':
    s = snapshot()
    os.makedirs(ROOT + 'local/stats', exist_ok=True)
    tmp = ROOT + 'local/stats/stats.json.tmp'
    json.dump(s, open(tmp, 'w'), indent=1); os.replace(tmp, ROOT + 'local/stats/stats.json')
    if '--print' in sys.argv:
        print(json.dumps(s['totals']))
        for e in s['groups']:
            extra = e.get('battleground') and '%d matches A%d H%d' % (e['battleground']['matches'], e['battleground']['alliance_wins'], e['battleground']['horde_wins']) \
                or e.get('dungeon') and '%d runs; now %s' % (e['dungeon']['runs_total'], [b['boss'] for b in e['dungeon']['current_bosses']]) or ''
            print('%-5s %3d/%3d lv %s-%s  %s' % (e['key'], e['online'], e['roster'], e['level_min'], e['level_max'], extra))
