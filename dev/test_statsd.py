#!/usr/bin/env python3
"""Checks of tools/statsd.py on a small made-up log folder: dating across midnight, raid boss fights, the economy lines.
Run: python3 -B dev/test_statsd.py"""
import sqlite3, json, os, sys, tempfile, time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import statsd


def stamp(day, hms):
    return time.mktime(time.strptime(day + ' ' + hms, '%Y-%m-%d %H:%M:%S'))


def main():
    tmp = tempfile.mkdtemp(); run = tmp + '/run/'; os.makedirs(run)
    # A raid leader's log over one midnight. Clock zero is 2026-01-01 23:00:00.
    raid = [
        ('23:50:00.000', 'RAID 3000.0 run 1 start Molten Core with 40'),
        ('23:55:00.000', 'RAID 3300.0 pulling Bossone, 2 with it, 40 yards'),
        ('23:55:05.000', 'RAID 3305.0 fight 1 size=3 first=Bossone Guard here=40'),
        ('23:56:00.000', 'RAID 3360.0 Rando is dead'),
        ('23:56:10.000', 'RAID 3370.0 fight 1 over seconds=65.0 most=3 deaths=1 hp=0.50'),
        ('23:56:11.000', 'RAID 3371.0 phase lost'),
        ('00:05:00.000', 'RAID 3900.0 pulling Bossone, 2 with it, 40 yards'),
        ('00:05:04.000', 'RAID 3904.0 fight 2 size=3 first=Bossone Guard here=40'),
        ('00:07:00.000', 'RAID 4020.0 boss down Bossone'),
        ('00:07:01.000', 'RAID 4021.0 fight 2 over seconds=117.0 most=3 deaths=0 hp=0.90'),
        # a boss that dies seconds after a short fight on its guards opens: the kill is counted from the pull
        ('00:20:00.000', 'RAID 4800.0 pulling Bosstwo, 1 with it, 45 yards'),
        ('00:20:03.000', 'RAID 4803.0 fight 3 size=1 first=Bosstwo here=40'),
        ('00:20:50.000', 'RAID 4850.0 fight 3 over seconds=47.0 most=1 deaths=0 hp=0.95'),
        ('00:20:52.000', 'RAID 4852.0 fight 4 size=1 first=Some Add here=40'),
        ('00:21:00.000', 'RAID 4860.0 boss down Bosstwo'),
        ('00:21:01.000', 'RAID 4861.0 fight 4 over seconds=8.0 most=1 deaths=0 hp=0.95'),
    ]
    with open(run + 'raid-aldan.log', 'w') as f:
        for t, text in raid: f.write('%s INF Aldan: lua: %s\n' % (t, text))
    os.utime(run + 'raid-aldan.log', (stamp('2026-01-02', '00:21:01'),) * 2)
    # A dungeon leader's log over a client restart: the policy's clock starts again, so the second day repeats the first day's readings
    dg = [('20:00:00.000', 'DG 500.0 run 1 start dm with 5'), ('20:20:00.000', 'DG 1700.0 boss down First Boss'), ('20:40:00.000', 'DG 2900.0 run 1 end dm seconds=2400 deaths=0 wipes=0'),
          ('21:30:00.000', 'DG 5900.0 run 1 start dm with 5'), ('21:40:00.000', 'DG 6500.0 fight 1 over seconds=20.0 most=1 deaths=0 hp=0.9'),
          ('22:10:00.000', 'DG 30.0 run 1 end dm seconds=27 deaths=0 wipes=0'), ('17:00:00.000', 'DG 400.0 waiting'),
          ('18:00:00.000', 'DG 500.0 run 2 start stocks with 5'), ('18:20:00.000', 'DG 1700.0 boss down Second Boss'), ('18:30:00.000', 'DG 2300.0 died: by nothing on us'), ('18:40:00.000', 'DG 2900.0 run 2 end stocks seconds=2400 deaths=0 wipes=0')]
    with open(run + 'dga-alliance.log', 'w') as f:
        for t, text in dg: f.write('%s INF %s: lua: %s\n' % (t, 'Member' if ' died: ' in text else 'Lead', text))
    os.utime(run + 'dga-alliance.log', (stamp('2026-01-02', '18:40:00'),) * 2)
    # World PvP as the residents write it: three residents log one death, a fourth line is another death; two calls for help
    pvp = [('20:02:19.327', 'Cal', 'lua: rally: player Rakfay (level 40) died at 399 -340, with us: gilmir'),
           ('20:04:09.398', 'Vok', 'lua: rally: player Calfay (level 41) died at -22 -981, with us: urknus, tardan'),
           ('20:04:09.409', 'Mug', 'lua: rally: player Calfay (level 41) died at -22 -981, with us: nobody'),
           ('20:04:09.507', 'Dra', 'lua: rally: player Calfay (level 41) died at -22 -981, with us: zagbel, urknus'),
           ('20:04:20.000', 'Vok', 'lua: rally: player Boss (level 60) died at 5 6, with us: boss, tardan'),   # the owner's character, as victim and as helper
           ('20:04:24.325', 'Zag', 'lua: rally: outcome zag:40 plan=run attackers=1 coming=1 arrived=1 arrived_alive=1 defenders_dead=0 caller=lived'),
           ('20:04:30.783', 'Gor', 'lua: rally: outcome gor:16 plan=fight attackers=2 coming=0 arrived=0 arrived_alive=0 defenders_dead=0 caller=died')]
    with open(run + 'brawl-horde.log', 'w') as f:
        for t, who, text in pvp: f.write('%s INF %s: %s\n' % (t, who, text))
    os.utime(run + 'brawl-horde.log', (stamp('2026-01-02', '20:05:00'),) * 2)
    # A quester's log over two midnights, few lines: the first line is two days before the last write.
    world = [
        ('22:00:00.000', 'Walker', 'lua: handing in quest 11'),
        ('22:10:00.000', 'Walker', 'lua: xp level=5 have=100 need=2800'),
        ('23:10:00.000', 'Walker', 'lua: xp level=5 have=600 need=2800'),
        ('01:00:00.000', 'Walker', 'lua: handing in quest 12'),
        ('23:30:00.000', 'Walker', 'lua: supply: ordered 2 Healing Potion of Brewer at 300c'),
        ('00:30:00.000', 'Walker', 'lua: supply: got 2 Healing Potion from Brewer for 600c, 60 minutes'),
        ('00:31:00.000', 'Brewer', 'lua: artisan: made 3 Healing Potion, 1 of our own'),
        ('00:32:00.000', 'Pal', 'lua: handing in quest 13'),
    ]
    with open(run + 'aw-alliance.log', 'w') as f:
        for t, who, text in world: f.write('%s INF %s: %s\n' % (t, who, text))
    os.utime(run + 'aw-alliance.log', (stamp('2026-01-03', '00:32:00'),) * 2)

    c = statsd.Collector(tmp + '/data/', run)
    c.companions = {'pal'}
    statsd.PRIVATE['rename']['boss'] = 'Owner'
    c.find_epoch0(); c.follow(); c.db.commit()
    bosses = {b['boss']: b for b in c.boss_fights(c.runs('raid'))}
    one, two = bosses['Bossone'], bosses['Bosstwo']
    assert one['tries'] == 2 and one['kills'] == 1, one
    assert one['best_seconds'] == 120.0 and one['best_deaths'] == 0, one
    assert one['first'] == int(stamp('2026-01-02', '00:07:00')), (one['first'], time.ctime(one['first']))
    assert one['instance'] == 'Molten Core' and one['leader'] == 'Aldan', one
    assert two['tries'] == 1 and two['best_seconds'] == 60.0, two
    assert one['tries'] == 2, one                                            # the first try ended with no kill, ten minutes before
    q = dict(c.db.execute('select bucket, sum(quests) from world group by bucket'))
    first = int(stamp('2026-01-01', '22:00:00') // statsd.BUCKET)
    assert q.get(first) == 1, (q, first)                                   # two midnights back from the last write
    assert sum(q.values()) == 3, q
    assert c.db.execute('select sum(xp) from world').fetchone()[0] == 500
    got = c.db.execute("select ts, qty, copper, wait, other from econ where kind='got'").fetchone()
    assert got[1:] == (2, 600, 60, 'Brewer') and int(got[0]) == int(stamp('2026-01-03', '00:30:00')), got
    assert c.db.execute("select sum(qty) from econ where kind='made'").fetchone()[0] == 3
    assert c.nm('pal') == "Owner's companion" and c.nm('walker') == 'Walker'
    assert c.nm('Boss') == 'Owner' and statsd.group_of('owner-alliance.log') == 'owner'
    c.write_history()
    out = ''.join(open(os.path.join(d, f)).read() for d, _, fs in os.walk(tmp + '/data/site/data') for f in fs)     # the pulls of each day too
    assert '"Pal"' not in out, 'a companion is named in the data files'
    assert tmp not in out and '/home/' not in out, 'a path is in the data files'
    eco = json.load(open(tmp + '/data/site/data/economy.json'))['hours']
    assert sum(h['sold'] for h in eco) == 2 and sum(h['made'] for h in eco) == 3, eco
    full = json.load(open(tmp + '/data/site/data/economy.json'))
    assert full['sellers'][0]['name'] == 'Brewer' and full['sellers'][0]['sold'] == 2 and full['sellers'][0]['copper'] == 600, full['sellers']
    assert full['prices'][0]['item'] == 'Healing Potion' and full['prices'][0]['median'] == 300.0, full['prices']
    assert full['makers'][0]['made'] == 3, full['makers']
    # a member who died and stood up at once: the leader's end line says deaths=0, the member's own line counts all the same
    ends = {r['start']: (r['stats']['deaths'], r['dead']) for r in c.runs('dg') if r.get('end') and r['grp'] == 'dga'}
    assert ends[int(stamp('2026-01-02', '18:00:00'))] == (1.0, 1) and sum(d for d, _ in ends.values()) == 1, ends
    # a second pass reads nothing twice
    c.follow(); c.db.commit()
    assert c.db.execute("select count(*) from ev where src='raid' and kind='boss_down'").fetchone()[0] == 2
    assert c.db.execute('select sum(quests) from world').fetchone()[0] == 3
    # a leader starting again in a cleared copy is not a run; a short run with a death, a boss or no end line still is
    base = {'start': 1000, 'end': 1264, 'bosses': [], 'dead': 0, 'fights': [[1010, 20.0, '', 0, 0, 0.9]], 'stats': {}}
    assert statsd.restart(base)
    assert not statsd.restart({**base, 'dead': 1}) and not statsd.restart({**base, 'bosses': [[1200, 'X']]})
    assert not statsd.restart({**base, 'end': 1700}) and not statsd.restart({**base, 'end': None})
    assert not statsd.restart({**base, 'fights': [[1010, 20.0, '', 0, 2, 0.1]]}) and not statsd.restart({**base, 'stats': {'wipes': 1.0}})
    # per dungeon and per boss: the boss belongs to the pull that its "boss down" line fell in
    runs = [{'instance': 'Cave', 'grp': 'dga', 'start': 1000, 'end': 2800, 'dead': 1, 'stats': {'seconds': 1800.0, 'deaths': 2.0, 'wipes': 1.0},
             'fights': [[1100, 30.0, '', 0, 0, 0.9], [1500, 60.0, '', 0, 1, 0.5]], 'bosses': [[1562, 'Big One (seen by xx)']]},
            {'instance': 'Cave', 'grp': 'dga', 'start': 5000, 'end': 6000, 'dead': 0, 'stats': {},
             'fights': [[5300, 40.0, '', 0, 0, 0.9]], 'bosses': [[5338, 'Big One']]},
            {'instance': 'Cave', 'grp': 'dga', 'start': 7000, 'dead': 0, 'fights': [[7100, 10.0, '', 0, 0, 1.0]], 'bosses': []}]
    a, b = statsd.dungeon_summary([dict(runs[0], bosses=[[1, 'X'], [2, 'Y']], end=runs[0]['start'] + 900, stats={'seconds': 900}), dict(runs[0], bosses=[[1, 'X']], end=runs[0]['start'] + 60, stats={'seconds': 60})])
    assert a[0]['best_s'] == 900 and a[0]['median_s'] == 480, a     # the short one missed a boss
    a, b = statsd.dungeon_summary(runs)
    assert len(a) == 1 and (a[0]['runs'], a[0]['ended'], a[0]['median_s'], a[0]['best_s'], a[0]['wipes'], a[0]['deaths_per_run']) == (3, 2, 1400.0, 1000, 1, 1.0), a
    assert len(b) == 1 and (b[0]['boss'], b[0]['kills'], b[0]['pull_median'], b[0]['pull_best'], b[0]['into_median'], b[0]['deaths']) == ('Big One', 2, 50.0, 40.0, 450.0, 1), b
    two = json.load(open(tmp + '/data/site/data/dungeons.json'))
    # the quiet afternoon (22:10, then 17:00) is a midnight; the run begun at 21:30 has no end; the 27-second end line is a restart, not a run
    assert [(r['instance'], r['start'], bool(r.get('end')), [b[1] for b in r['bosses']]) for r in two['runs'] if r['instance']] == [
        ('The Deadmines', int(stamp('2026-01-01', '20:00:00')), True, ['First Boss']), ('The Deadmines', int(stamp('2026-01-01', '21:30:00')), False, []),
        ('The Stockade', int(stamp('2026-01-02', '18:00:00')), True, ['Second Boss'])], two['runs']
    # a run's pulls are not in dungeons.json but in the file of its day, under its group, leader and start; the figures of them are
    for r in two['runs']:
        assert 'fights' not in r and (r['pulls'] > 0) == bool(r['day']), r
        if r['pulls']:
            got = json.load(open(tmp + '/data/site/data/pulls/%s.json' % r['day']))['%s|%s|%d' % (r['grp'], r.get('leader', ''), r['start'])]
            assert len(got) == r['pulls'] and all(len(x) == 2 for x in got) and r['pull'] == round(sum(x[1] for x in got) / len(got), 1), (r, got)
    assert any(r['pulls'] for r in two['runs']), two['runs']
    assert [(b['dungeon'], b['boss'], b['into_median']) for b in two['bosses']] == [('The Deadmines', 'First Boss', 1200), ('The Stockade', 'Second Boss', 1200)], two['bosses']
    wj = json.load(open(tmp + '/data/site/data/world.json'))
    assert 'Boss' not in json.dumps(wj) and 'boss' not in json.dumps(wj['pvp'])
    assert wj['pvp_total'] == 3 and [(d['victim'], d['level'], d['victim_side'], d['helpers']) for d in wj['pvp']] == [
        ('Owner', 60, 'alliance', ['Owner', 'Tardan']), ('Calfay', 41, 'alliance', ['Tardan', 'Urknus', 'Zagbel']), ('Rakfay', 40, 'alliance', ['Gilmir'])], wj['pvp']
    assert wj['pvp_hours'] == [[int(stamp('2026-01-02', '20:00:00')), 0, 3]] and wj['rally_hours'][0][1:] == [2, 1, 1, 0, 1, 1], (wj['pvp_hours'], wj['rally_hours'])
    # mastery is counted from the runs: every needed boss, deaths=0, wipes=0; a rare boss is not needed
    lua = tmp + '/instances.lua'
    open(lua, 'w').write('M.instances = {\n  aa = {\n    name = "Alpha", map = 1,\n    stops = {\n      { boss = 1, name = "One", x = 0 },\n      { boss = 2, name = "Two", x = 0 },\n    },\n  },\n}\n'
                         'M.instances.bb = {\n  levels = { 20, 30 },\n  name = "Beta: Wing", map = 2,\n  stops = {\n    { boss = 3, name = "Three", x = 0 },\n    { boss = 4, name = "Sometimes", rare = true, x = 0 },\n    { name = "a door", x = 0 },\n  },\n}\n')
    inst = statsd.load_instances([tmp + '/none.lua', lua])
    assert inst == {'aa': {'name': 'Alpha', 'levels': None, 'bosses': ['One', 'Two'], 'rare': []}, 'bb': {'name': 'Beta: Wing', 'levels': [20, 30], 'bosses': ['Three'], 'rare': ['Sometimes']}}, inst
    run = lambda g, i, t0, secs, bosses, deaths=0, wipes=0, end=True: dict({'grp': g, 'instance': i, 'start': t0, 'fights': [[t0, 5, '', 0, 0, 1]], 'bosses': [[t0 + 9, b] for b in bosses], 'dead': deaths},
                                                                        **({'end': t0 + secs, 'stats': {'seconds': secs, 'deaths': deaths, 'wipes': wipes}} if end else {}))
    rows = statsd.mastery([run('dgh', 'Alpha', 1000, 900, ['One']), run('dgh', 'Alpha', 3000, 800, ['One', 'Two (seen by Xx)'], deaths=1), run('dg3h', 'Alpha', 5000, 700, ['One', 'Two']),
                           run('dga', 'Alpha', 7000, 500, ['Two', 'One']), run('dga', 'Alpha', 9000, 100, ['One', 'Two'], end=False), run('raid', 'Alpha', 9500, 50, ['One', 'Two']),
                           run('dga', 'Beta: Wing', 8000, 600, ['Three'], wipes=1), run('dga', 'Beta: Wing', 9000, 650, ['Three'])],
                          inst, {'rows': [{'dungeon': 'Alpha', 'levels': '10-15', 'film': True}, {'dungeon': 'Gamma', 'levels': '30-40', 'note': 'next'}]})
    al, be, ga = rows
    assert (al['dungeon'], al['levels'], al['status'], al['mastered_at'], al['by'], al['best_s'], al['best_at'], al['best_by'], al['clean'], al['runs'], al['most'], al['needed'], al['film']) == \
        ('Alpha', '10-15', 'mastered', 5700, 'Horde dungeon party 3', 500, 7500, 'Alliance dungeon party', 2, 5, 2, 2, True), al
    assert (be['dungeon'], be['levels'], be['status'], be['mastered_at'], be['best_s'], be['clean'], be['most'], be['needed']) == ('Beta: Wing', '20-30', 'mastered', 9650, 650, 1, 1, 1), be
    assert (ga['dungeon'], ga['status'], ga['note'], ga['runs'], ga['mastered_at']) == ('Gamma', 'not tried', 'next', 0, None), ga
    half = statsd.mastery([run('dgh', 'Alpha', 1000, 900, ['One'])], inst, {})
    assert (half[0]['status'], half[0]['most'], half[0]['clean'], half[0]['best_s']) == ('in progress', 1, 0, None), half
    # a row that leaves somebody out for a side: a clean run of all its stops is no full clear for that side
    open(lua, 'a').write('M.instances.cc = {\n  name = "Delta", map = 3,\n  without = { alliance = "Last", horde = "Last and Baelog\'s three" },   -- not yet\n  stops = {\n    { boss = 5, name = "Five", x = 0 },\n  },\n}\n'
                         'M.instances.dd = {\n  name = "Epsilon", map = 4,\n  without = { horde = "Six" },\n  stops = {\n    { boss = 7, name = "Seven", x = 0 },\n  },\n}\n')
    part = statsd.load_instances([lua])
    assert 'without' not in part['aa'] and part['cc']['without'] == {'alliance': 'Last', 'horde': "Last and Baelog's three"}, part
    got = lambda runs, hand={}: [(d['status'], d['note'], d['mastered_at'], d['best_s'], d['clean']) for d in statsd.mastery(runs, part, hand)]
    assert got([run('dg4h', 'Delta', 1000, 900, ['Five'], deaths=1)]) == [('in progress', None, None, None, 0)]
    assert got([run('dga', 'Delta', 1000, 900, ['Five'])], {'rows': [{'dungeon': 'Delta', 'note': 'kept'}]}) == [('in progress', 'all but Last; kept', None, None, 0)]
    assert got([run('dga', 'Delta', 1000, 900, ['Five']), run('dg4h', 'Delta', 3000, 900, ['Five'])]) == [('in progress', "all but Last (Alliance); all but Last and Baelog's three (Horde)", None, None, 0)]
    assert got([run('dg4h', 'Epsilon', 1000, 900, ['Seven'])]) == [('in progress', 'all but Six', None, None, 0)]
    assert got([run('dg4h', 'Epsilon', 1000, 900, ['Seven']), run('dga', 'Epsilon', 3000, 800, ['Seven'])]) == [('mastered', None, 3800, 800, 1)]
    # a boss added to the row later: the older clean run is no full clear, and the note names him, unless the hand-kept file has the kill
    part['ee'] = {'name': 'Zeta', 'levels': None, 'bosses': ['A', 'B', 'C', 'D', 'E'], 'rare': []}
    old = [run('dga', 'Zeta', 1000, 900, ['A', 'B', 'D', 'E']), run('dga', 'Zeta', 3000, 900, ['A', 'B', 'D'])]
    assert got(old) == [('in progress', 'all but C', None, None, 0)] and got(old[1:]) == [('in progress', 'all but C and E', None, None, 0)], (got(old), got(old[1:]))
    assert got([run('dga', 'Zeta', 1000, 900, ['A'])]) == [('in progress', None, None, None, 0)]
    kill = {'seen': [{'dungeon': 'Zeta', 'group': 'dga', 'ended': time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(1900)), 'boss': 'C'}]}
    assert got(old, kill) == [('mastered', None, 1900, 900, 1)], got(old, kill)
    part['ee']['without'] = {'alliance': 'F and G'}
    assert got(old) == [('in progress', 'all but C, F and G', None, None, 0)] and got(old, kill) == [('in progress', 'all but F and G', None, None, 0)], got(old)
    # five of the raid count as a party does, a larger band does not; several run at once, so `seen` names the leader
    five = lambda who, size, bosses: dict(run('raid', 'Zeta', 1000, 900, bosses), leader=who, size=size)
    del part['ee']['without']; kill['seen'][0].update(group='raid', leader='Aa')
    assert got([five('Aa', '5', ['A', 'B', 'D', 'E'])], kill) == [('mastered', None, 1900, 900, 1)] and got([five('Aa', '10', ['A', 'B', 'C', 'D', 'E'])]) == []
    assert got([five('Bb', '5', ['A', 'B', 'D', 'E'])], kill) == [('in progress', 'all but C', None, None, 0)]
    # the newcomers' own fives count too, by their leader's name, whichever way their side is told; a run with a death does not
    born = lambda g, who, t0, secs, deaths=0: dict(run(g, 'Alpha', t0, secs, ['One', 'Two'], deaths=deaths), leader=who)
    assert [statsd.side_of(g) for g in ('born-horde', 'born-alliance', 'dg4h', 'dga')] == ['horde', 'alliance', 'horde', 'alliance']
    new = statsd.mastery([born('born-alliance', 'Aa', 1000, 900), born('born', 'Bb', 1100, 700), born('born-horde', 'Cc', 500, 100, deaths=1)], inst, {})[0]
    assert (new['status'], new['by'], new['mastered_at'], new['best_by'], new['best_s'], new['clean'], new['runs']) == \
        ('mastered', "Newcomers, Bb's five", 1800, "Newcomers, Bb's five", 700, 2, 3), new
    # the live feed: only a run that missed nobody is a clear
    said = lambda r, row, hand={}: statsd.finished(r, row, hand)
    assert said(five('Aa', '5', ['A', 'B', 'D', 'E']), part['ee']) == ('ended', 'finished Zeta: 4 of 5 bosses, 0 deaths')
    assert said(five('Aa', '5', ['A', 'B', 'D', 'E']), part['ee'], kill) == ('clear', 'finished Zeta: all 5 bosses, 0 deaths')
    assert said(run('dga', 'Zeta', 1, 9, list('ABCDE')), dict(part['ee'], without={'alliance': 'F'})) == ('ended', 'finished Zeta: 5 bosses, without F, 0 deaths')
    assert said(run('dga', 'New', 1, 9, ['A'], deaths=2), None) == ('ended', 'finished New: 1 boss, 2 deaths')
    # a party sent home after its last boss has no end line: closed by hand it counts, untimed, and only if nobody died
    sent = lambda dead=0: dict(run('raid', 'Zeta', 1000, 900, list('ABCDE'), end=False), leader='Cc', size='5', dead=dead, fights=[[1000, 5, '', 0, dead, 1]])
    shut = {'closed': [{'dungeon': 'Zeta', 'group': 'raid', 'leader': 'Cc', 'started': time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(1000))}]}
    assert 'end' not in sent() or not sent()['end'], sent()
    assert got(statsd.close_by_hand([sent()], shut)) == [('mastered', None, 1009, None, 1)], got(statsd.close_by_hand([sent()], shut))
    assert got(statsd.close_by_hand([sent(1)], shut))[0][0] == 'in progress' and got(statsd.close_by_hand([sent()], {}))[0][0] == 'in progress'
    assert statsd.dungeon_summary(statsd.close_by_hand([sent()], shut))[0][0]['best_s'] is None
    # a run whose start line was lost in a client restart: its bosses go with it, not with the unfinished one before
    lost = statsd.Collector.__new__(statsd.Collector); lost.companions = set(); lost.db = sqlite3.connect(':memory:')
    lost.db.execute('create table ev(src, grp, leader, ts, clock, kind, n, name, kv)')
    for ts, kind, name, kv in [(1000, 'run_start', 'dm', {'size': '5'}), (1500, 'boss_down', 'A', {}), (5000, 'boss_down', 'A', {}), (6000, 'boss_down', 'B', {}), (7000, 'run_end', 'dm', {'seconds': '3000', 'bosses': '2'})]:
        lost.db.execute('insert into ev values(?,?,?,?,?,?,?,?,?)', ('dg', 'dga', 'Aa', ts, ts, kind, 1, name, json.dumps(kv)))
    assert [(r['start'], r.get('end'), [b for _, b in r['bosses']]) for r in lost.runs('dg')] == [(1000, None, ['A']), (4000, 7000, ['A', 'B'])], lost.runs('dg')
    real = statsd.load_instances([statsd.HERE + '../examples/brains/dungeon/instances.lua'])
    ul = real['ulda']   # nobody left out; Baelog's three are the Horde's fight alone
    assert 'without' not in ul and ul['one_side'] == {'Baelog': 'horde', 'Eric the Swift': 'horde', 'Olaf': 'horde'}, ul
    assert len(statsd.needed(ul, 'horde')) == 9 and len(statsd.needed(ul, 'alliance')) == 6 and 'Ironaya' in statsd.needed(ul, 'alliance'), ul
    # "most of needed" is of the side whose run came nearest: six of the Alliance's six, not of the row's nine
    ours = statsd.needed(ul, 'alliance'); theirs = statsd.needed(ul, 'horde')
    most = lambda *rr: [(d['most'], d['needed'], d['status']) for d in statsd.mastery(list(rr), {'ulda': ul}, {})]
    assert most(run('dga', ul['name'], 1000, 900, ours), run('dgh', ul['name'], 3000, 900, theirs[:7])) == [(6, 6, 'mastered')]
    assert most(run('dgh', ul['name'], 1000, 900, theirs[:7]), run('dga', ul['name'], 3000, 900, ours[:3])) == [(7, 9, 'in progress')]
    assert real['smgy']['bosses'] == ['Interrogator Vishas', 'Bloodmage Thalnos'] and len(real['smgy']['rare']) == 3 and len(real['sfk']['bosses']) == 8 and real['rfc']['name'] == 'Ragefire Chasm', real['smgy']
    # a processor figure below zero or above the machine's threads is no sample: a counter that started again
    statsd.THREADS = 64   # the checks must not depend on the machine they run on (a CI runner has four)
    assert [statsd.cores(v) for v in (-1050.41, -0.01, 0, 24.5, statsd.THREADS, statsd.THREADS + 0.5, None)] == [None, None, 0, 24.5, statsd.THREADS, None, None]
    assert statsd.ticks_between({('1', 'a'): 100, ('2', 'a'): 5000, ('3', 'a'): 70}, {('1', 'a'): 160, ('2', 'b'): 3, ('4', 'a'): 900}) == 60     # 2 restarted, 3 gone, 4 new
    t9 = int(stamp('2026-01-03', '10:00:00'))
    for i, (cpu, srv) in enumerate([(24.0, 3.5), (-1050.41, 3.6), (25.0, -2.0), (statsd.THREADS + 400.0, 3.7)]):
        c.db.execute('insert into samples(ts, online, cpu, mem_mb, procs, in_combat, dead, j) values(?,?,?,?,?,?,?,?)', (t9 + 60 * i, 10, cpu, 100, 5, 0, 0, json.dumps({'srv_cpu': srv, 'levels': {}, 'classes': {}, 'races': {}, 'kinds': {}, 'sides': {}, 'maps': {}})))
    c.db.commit(); c.write_history(); c.write_live({})
    got = [(x[2], x[8]) for x in json.load(open(tmp + '/data/site/data/history.json'))['samples'] if t9 <= x[0] < t9 + 240]
    assert got == [(24.0, 3.5), (None, 3.6), (25.0, None), (None, 3.7)], got
    lv = json.load(open(tmp + '/data/site/data/live.json'))
    assert not any('seen by' in t[3] for t in lv['ticker']), lv['ticker']
    ends = [r['end'] for r in c.dungeon_runs() if r.get('end') and r['bosses']]
    assert ends and lv['last_run'][0] == max(ends) and lv['last_run'][1] in ('clear', 'ended') and 'finished' in lv['last_run'][3], (lv['last_run'], ends)
    assert lv['cpu'] == 25.0 and lv['srv_cpu'] is None, (lv['cpu'], lv['srv_cpu'])
    assert lv['step'] == statsd.STEP, lv
    # other machines: one seen now with its characters, one silent for ten minutes, one file that is no JSON
    os.makedirs(tmp + '/machines')
    for n, at in (('a', 1000), ('b', 400)): json.dump({'name': n, 'at': at, 'threads': 16, 'busy': 0.1, 'rows': [{'character': 'X'}, {'state': 'in_world'}]}, open(tmp + '/machines/%s.json' % n, 'w'))
    open(tmp + '/machines/c.json', 'w').write('{')
    got = c.others(1030, tmp + '/machines/*.json')
    assert [(m['name'], m['seen'], m['busy'], len(m['rows'])) for m in got] == [('a', True, 0.1, 1), ('b', False, None, 0)], got
    # everybody is put on the machine that plays them, once; a machine that cannot be seen keeps its name and how many lived there
    far = lambda n, at, **k: json.dump({'name': n, 'at': at, 'threads': 16, 'busy': 6.0, 'cpu': 5.0, 'mem_mb': 200, 'programs': 2, **k}, open(tmp + '/machines/%s.json' % n, 'w'))
    far('a', 1000, names=['ann', 'bob', 'gone'], rows=[]); far('b', 400, names=['cat', 'dan']); far('d', 1000, rows=[{'character': 'Eve', 'state': 'in_world'}, {'character': 'Ann', 'state': 'in_world'}])
    ms = c.others(1030, tmp + '/machines/*.json'); rows, own = c.share([{'character': n} for n in ('Ann', 'Bob', 'Zoe')], ms, 1030)
    assert [r['character'] for r in rows] == ['Ann', 'Bob', 'Zoe', 'Eve'] and own == {'zoe'} and c.asleep == {'cat', 'dan'}, (rows, own, c.asleep)
    assert [(m['name'], m['seen'], m['chars'], m['lives'], m['cpu'], m['at']) for m in ms] == [('a', True, 2, 3, 5.0, 1000), ('b', False, 0, 2, None, 400), ('d', True, 1, 2, 5.0, 1000)], ms
    assert not any(k in m for m in ms for k in ('names', 'rows', 'asleep')), ms      # no list of names goes to the page
    c.began = 0; c.heard = {'ann': 100000 - 60, 'bob': 100000 - 7200}
    assert c.logged({'ann', 'bob', 'zoe'}, 100000) == 1
    # costs are added up over the machines that play; with one of them unknown there is no total; an old reading was one machine's
    m1, m2, m3 = {'name': 'A', 'chars': 300, 'cpu': 6.0, 'mem_mb': 900, 'programs': 9}, {'name': 'B', 'chars': 100, 'cpu': 2.0, 'mem_mb': 300, 'programs': 3}, {'name': 'C', 'chars': 0, 'cpu': None, 'mem_mb': None}
    assert statsd.players([m1, m2, m3]) == {'chars': 400, 'cpu': 8.0, 'mem_mb': 1200, 'programs': 12}
    assert statsd.players([m1, {**m2, 'cpu': None}])['cpu'] is None and statsd.players(None, 400, 7.0, 1000, 9) == {'chars': 400, 'cpu': 7.0, 'mem_mb': 1000, 'programs': 9}
    # the charts are marked where the set of machines that play changed, not at a gap of a few minutes
    line = [(i, None) for i in range(3)] + [(i, [m1, m3]) for i in range(3, 10)] + [(i, [m1, m2, m3]) for i in range(10, 25)] + [(i, [m1, m3]) for i in range(25, 30)] + [(i, [m1, m2]) for i in range(30, 45)] + [(i, [m1]) for i in range(45, 60)]
    assert [(t, x.split(' ')[0], 'plays no' in x) for t, x in statsd.machine_marks(line)] == [(3, 'From', False), (10, 'B', False), (45, 'B', True)], statsd.machine_marks(line)
    assert statsd.machine_marks([(i, None) for i in range(9)]) == []
    # the history keeps old values as they were and adds each machine's from now on
    for i, ms in enumerate([[], [{**m1, 'seen': True}, {**m2, 'seen': True}], [{**m1, 'seen': True}, {**m2, 'seen': False, 'chars': 0, 'cpu': None}]]):
        c.db.execute('insert into samples(ts, online, cpu, mem_mb, procs, in_combat, dead, j) values(?,?,?,?,?,?,?,?)', (t9 + 600 + 60 * i, 400, 6.0, 900, 9, 0, 0, json.dumps({'machines': ms, 'levels': {}, 'classes': {}, 'races': {}, 'kinds': {}, 'sides': {}, 'maps': {}})))
    c.db.commit(); c.write_history(); c.write_live({}); h = json.load(open(tmp + '/data/site/data/history.json'))
    assert [(x[2], x[10]) for x in h['samples'] if x[0] >= t9 + 600] == [(6.0, 6.0), (6.0, 8.0), (6.0, 6.0)], h['samples'][-3:]
    assert [x[1:] for x in h['machines']['B']] == [[100, 2.0, 300], [None, None, 300]] and len(h['machines']['A']) == 2, h['machines']
    assert json.load(open(tmp + '/data/site/data/live.json'))['players'] == {'chars': 300, 'cpu': 6.0, 'mem_mb': 900, 'programs': 9}
    # a log fetched from another machine: read like any other, only what is new, and again from the start when it was begun anew there
    bin_ = tmp + '/bin'; os.makedirs(bin_); far_log = tmp + '/there.log'
    with open(bin_ + '/ssh', 'w') as f: f.write('#!/bin/sh\nfor a; do :; done\nexec sh -c "$a"\n')      # runs the command here
    os.chmod(bin_ + '/ssh', 0o755); os.environ['PATH'] = bin_ + ':' + os.environ['PATH']
    json.dump([{'ssh': ['nowhere'], 'from': far_log, 'to': 'lab3-alliance.far.log'}, {'ssh': ['nowhere'], 'from': far_log + '.none', 'to': 'lab3-horde.far.log'}], open(tmp + '/far.json', 'w'))
    now = time.strftime('%H:%M:%S'); say = lambda how, *texts: open(far_log, how).writelines('%s.000 INF Farwalker: lua: handing in quest %s\n' % (now, t) for t in texts)
    copy = tmp + '/data/far/lab3-alliance.far.log'; quests = lambda: c.db.execute("select sum(quests) from world where grp='lab3'").fetchone()[0]
    say('w', 1, 2); c.fetch(tmp + '/far.json'); c.follow(); assert quests() == 2
    say('a', 3); c.fetch(tmp + '/far.json'); c.fetch(tmp + '/far.json'); c.follow(); assert quests() == 3 and open(copy).read() == open(far_log).read()
    say('w', 4); c.fetch(tmp + '/far.json'); c.follow(); assert quests() == 4 and open(copy).read() == open(far_log).read()
    # lines that arrive late, after newer ones, are not from tomorrow
    clock = time.time; time.time = lambda: stamp('2026-01-04', '12:00:00')
    with open(tmp + '/run/hw-horde.log', 'w') as f: f.writelines('%s.000 INF Latecomer: lua: handing in quest 9\n' % t for t in ('10:00:00', '11:59:00', '11:00:00', '11:59:30'))
    os.utime(tmp + '/run/hw-horde.log', (stamp('2026-01-04', '11:59:30'),) * 2)
    c.start_day = lambda path: 20260104        # as when the file has been followed since the morning
    c.follow(); time.time = clock; del c.start_day
    got = [r[0] * statsd.BUCKET for r in c.db.execute("select bucket from world where grp='hw'")]
    assert len(got) == 3 and max(got) == stamp('2026-01-04', '11:50:00'), got
    # started where there is nothing to read it says so and stops, before it writes anything
    empty = tmp + '/empty/'; os.makedirs(empty + 'local/run'); os.makedirs(empty + 'build')
    assert 'no logs' in statsd.nothing_to_read(empty + 'local/run/', empty)
    open(empty + 'local/run/dga.log', 'w').close()
    assert 'no build/wb' in statsd.nothing_to_read(empty + 'local/run/', empty)
    with open(empty + 'build/wb', 'w') as f: f.write('#!/bin/sh\n')
    os.chmod(empty + 'build/wb', 0o755)
    assert statsd.nothing_to_read(empty + 'local/run/', empty) is None
    # The raiders' pictures: no folder is no error; what is newer is copied, nothing but pictures and their list goes to the site.
    pics = statsd.Collector.__new__(statsd.Collector); pics.data = tmp + '/pics/'
    pics.portraits(); assert not os.path.exists(pics.data)
    os.makedirs(pics.data + 'portraits')
    def write(f, text, age):
        with open(pics.data + 'portraits/' + f, 'w') as g: g.write(text)
        os.utime(pics.data + 'portraits/' + f, (time.time() - age,) * 2)
    for f in ('ana-full.webp', 'ana-turn.webp', 'portraits.json', '.ana-full.part', 'notes.log'): write(f, 'old', 60)
    pics.portraits()
    there = pics.data + 'site/data/portraits/'
    assert sorted(os.listdir(there)) == ['ana-full.webp', 'ana-turn.webp', 'portraits.json']
    write('ana-full.webp', 'new', -60); write('ana-turn.webp', 'older', 3600)
    pics.portraits()
    assert open(there + 'ana-full.webp').read() == 'new' and open(there + 'ana-turn.webp').read() == 'old'
    print('statsd: all checks pass')


main()
