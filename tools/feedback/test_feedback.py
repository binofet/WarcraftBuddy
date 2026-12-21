import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from feedback import export, join, compare, MOMENT


def fixture():
    rows, views = [], []
    for match in ['m1', 'm2', 'm3']:
        for actor, version, result in [('a', 'v1', 'failure'), ('b', 'v2', 'success')]:
            r = dict(match=match, moment='p1', map='WSG', time_ms=500,
                     clock='match_elapsed', generation='g1', actor=actor, tick=7,
                     ordinal=0, source='fixture', policy='lua', version=version,
                     role='healer', opportunity='injured_ally', hp_pct=25, action='heal',
                     effect_tick=9, outcome=result, override=False, cost_us=None)
            rows.extend([r, dict(r, ordinal=1, tick=10, hp_pct=60, outcome=None, effect_tick=None)])
        if match == 'm2':
            views.extend(dict({k: r[k] for k in MOMENT}, angle=name, available=True)
                         for name in ('ally', 'observer'))
    return dict(held_out=['m2', 'm3'], opportunities=rows + [rows[4]], angles=views)


def warsong():
    attempt = dict(match='wsg-demo-1', moment='return-7', map='WSG', time_ms=21000,
                   clock='fixture_capture', generation='g1', actor='defender1', tick=7,
                   ordinal=0, source='fixture', policy='lua', version='fixture-v1',
                   role='defender', opportunity='friendly_flag_in_reach', hp_pct=None,
                   action='return', effect_tick=8, outcome='success', override=False,
                   cost_us=None)
    failure = dict(attempt, moment='return-9', tick=9, effect_tick=10,
                   time_ms=27000, outcome='failure')
    unknown = dict(failure, moment='return-11', tick=11, effect_tick=None,
                   time_ms=33000, outcome=None)
    held = dict(attempt, match='wsg-demo-2')
    angles = [dict({k: attempt[k] for k in MOMENT}, angle=a, available=a == 'A')
              for a in ('A', 'B')]
    return dict(held_out=['wsg-demo-2'], angles=angles,
                opportunities=[attempt, attempt.copy(), failure, unknown, held])


class TestFeedback(unittest.TestCase):
    def test_shared_return(self):
        data = warsong()
        with tempfile.TemporaryDirectory() as tmp:
            before = Path(tmp) / 'before'
            after = Path(tmp) / 'after'
            export(data, before)
            data['angles'][0]['available'] = False
            export(data, after)
            for name in ('lua.tsv', 'train.jsonl', 'test.jsonl', 'review.jsonl', 'audit.jsonl'):
                self.assertEqual((before / name).read_bytes(), (after / name).read_bytes())
            lua = subprocess.check_output(['lua5.4', 'review.lua', after / 'lua.tsv'], text=True)
            labels = {s[0]: s[-1] for s in map(str.split, lua.splitlines())}
            train = [json.loads(s) for s in (after / 'train.jsonl').read_text().splitlines()]
            self.assertEqual(len(labels), 4)
            self.assertCountEqual([r['y'] for r in train], [1, 0, None])
            for r in train:
                self.assertEqual(labels[r['id']], {1:'success', 0:'failure', None:'censored'}[r['y']])
            key = 'wsg-demo-1/return-7/defender1/7/0'
            self.assertEqual(labels[key], 'success')
            self.assertEqual(next(r['x'] for r in train if r['id'] == key),
                             dict(map='WSG', role='defender', opportunity='friendly_flag_in_reach',
                                  hp_pct=None, action='return'))
            self.assertTrue(all(r['flag'] == 'abstain' for r in compare(join(data))))

    def test_consumers(self):
        data = fixture()
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'out'
            export(data, path)
            lua = subprocess.check_output(['lua5.4', 'review.lua', path / 'lua.tsv'], text=True)
            def records(name):
                return [json.loads(s) for s in (path / (name + '.jsonl')).read_text().splitlines()]
            ids = {}
            matches = {}
            for split in ('train', 'test'):
                matches[split] = set()
                for r in records(split):
                    self.assertEqual(set(r['x']), {'map', 'role', 'opportunity', 'hp_pct', 'action'})
                    matches[split].add(r['id'].split('/')[0])
                    self.assertNotIn(r['id'], ids)
                    ids[r['id']] = (split, {1:'success', 0:'failure', None:'censored'}[r['y']])
            self.assertEqual(matches, dict(train={'m1'}, test={'m2', 'm3'}))
            self.assertEqual(len(ids), 12)
            self.assertEqual(len(lua.splitlines()), 12)
            self.assertEqual(ids, {s[0]: (s[1], s[-1]) for s in map(str.split, lua.splitlines())})
            self.assertEqual([r['flag'] for r in records('review')].count('improvement_review'), 1)

    def test_repeated_press(self):
        data = fixture()
        first = data["opportunities"][0]
        data["opportunities"].append(dict(first, ordinal=2, outcome=None))
        self.assertEqual(len(list(join(data))), 13)

    def test_no_selection(self):
        data = fixture()
        before = list(join(data))
        data['angles'] = []
        data['opportunities'].reverse()
        self.assertEqual(before, list(join(data)))
        self.assertEqual(sum(r['label'] is None for r in before), 6)

    def test_abstention(self):
        for change in [dict(effect_tick=7), dict(outcome=None), dict(override=True),
                       dict(override=None), dict(hp_pct=None), dict(role='escort')]:
            data = fixture()
            data['opportunities'][4].update(change)
            self.assertTrue(all(r['flag'] == 'abstain' for r in compare(join(data))))
        data = fixture()
        data['held_out'] = ['m3']
        self.assertTrue(all(r['flag'] == 'abstain' for r in compare(join(data))))

    def test_conflicts(self):
        for change in [dict(moment='p2'), dict(outcome='success'), dict(popularity=1),
                       dict(source='native-v7'), dict(hp_pct=True), dict(action='launch')]:
            data = fixture()
            data['opportunities'].append(dict(data['opportunities'][0], **change))
            with self.assertRaises(ValueError):
                list(join(data))
        for change in [dict(generation='g2'), dict(clock=None), dict(time_ms=501),
                       dict(map='AB'), dict(moment='unknown'), dict(score=1)]:
            data = fixture()
            data['angles'][0].update(change)
            with self.assertRaises(ValueError):
                list(join(data))


if __name__ == '__main__':
    unittest.main()
