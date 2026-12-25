#!/usr/bin/env python3
"""Checks of tools/statsd.py on a small made-up log folder: dating across midnight, raid boss fights, the economy lines.
Run: python3 -B dev/test_statsd.py"""
import json, os, sys, tempfile, time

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
    out = ''.join(open(tmp + '/data/site/data/' + f).read() for f in os.listdir(tmp + '/data/site/data'))
    assert '"Pal"' not in out, 'a companion is named in the data files'
    assert tmp not in out and '/home/' not in out, 'a path is in the data files'
    eco = json.load(open(tmp + '/data/site/data/economy.json'))['hours']
    assert sum(h['sold'] for h in eco) == 2 and sum(h['made'] for h in eco) == 3, eco
    full = json.load(open(tmp + '/data/site/data/economy.json'))
    assert full['sellers'][0]['name'] == 'Brewer' and full['sellers'][0]['sold'] == 2 and full['sellers'][0]['copper'] == 600, full['sellers']
    assert full['prices'][0]['item'] == 'Healing Potion' and full['prices'][0]['median'] == 300.0, full['prices']
    assert full['makers'][0]['made'] == 3, full['makers']
    # a second pass reads nothing twice
    c.follow(); c.db.commit()
    assert c.db.execute("select count(*) from ev where kind='boss_down'").fetchone()[0] == 2
    assert c.db.execute('select sum(quests) from world').fetchone()[0] == 3
    # a leader starting again in a cleared copy is not a run; a short run with a death, a boss or no end line still is
    base = {'start': 1000, 'end': 1264, 'bosses': [], 'dead': 0, 'fights': [[1010, 20.0, '', 0, 0, 0.9]], 'stats': {}}
    assert statsd.restart(base)
    assert not statsd.restart({**base, 'dead': 1}) and not statsd.restart({**base, 'bosses': [[1200, 'X']]})
    assert not statsd.restart({**base, 'end': 1700}) and not statsd.restart({**base, 'end': None})
    assert not statsd.restart({**base, 'fights': [[1010, 20.0, '', 0, 2, 0.1]]}) and not statsd.restart({**base, 'stats': {'wipes': 1.0}})
    print('statsd: all checks pass')


main()
