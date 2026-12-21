"""Offline projection of sanitized native v7 opportunities. No model dependencies."""
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

MOMENT = "match moment map time_ms clock generation".split()
PRESS = "actor tick ordinal".split()
FIELDS = MOMENT + PRESS + (
    "source policy version role opportunity hp_pct action effect_tick outcome override cost_us"
).split()
TOKENS = "match moment actor version generation".split()
KEY = "source map role opportunity hp_pct action".split()


def require(condition):
    if not condition:
        raise ValueError("invalid or conflicting offline data")


def natural(x):
    return type(x) is int and x >= 0


def values(row, names):
    return tuple(row[k] for k in names)


def validate(r):
    require(set(r) == set(FIELDS))
    for k in TOKENS:
        require(isinstance(r[k], str) and re.fullmatch('[a-zA-Z0-9_-]+', r[k]))
    require(r['source'] in ('fixture', 'native-v7'))
    require(r['policy'] in ('lua', 'neural'))
    require(r['map'] in ('WSG', 'AB', 'AV'))
    require(r['clock'] in ('match_elapsed', 'source_monotonic', 'fixture_capture', None))
    require(r['role'] in ('healer', 'defender', 'carrier', 'escort', 'attacker'))
    require((r['opportunity'], r['action']) in (
        ('friendly_flag_in_reach', 'return'),
        ('injured_ally', 'heal'), ('flag_threat', 'defend'), ('flag_route', 'escort')))
    for k in PRESS[1:]:
        require(natural(r[k]))
    for k in ('time_ms', 'hp_pct', 'effect_tick', 'cost_us'):
        require(r[k] is None or natural(r[k]))
    require(r['hp_pct'] is None or r['hp_pct'] <= 100)
    require(r['outcome'] in ('success', 'failure', None))
    require(r['override'] is None or type(r['override']) is bool)


def join(data):
    require(set(data) == {'held_out', 'opportunities', 'angles'})
    held = set(data['held_out'])
    rows, moments, views = {}, {}, {}
    for r in data['opportunities']:
        validate(r)
        moment = values(r, MOMENT[:2])
        stamp = values(r, MOMENT)
        require(moments.setdefault(moment, stamp) == stamp)
        # A second angle or highlight cannot create another action.
        key = (r['match'], *values(r, PRESS))
        require(rows.setdefault(key, r) == r)
    require(len({r['source'] for r in rows.values()}) == 1)
    require(held and held < {k[0] for k in rows})
    for v in data['angles']:
        require(set(v) == set(MOMENT + ['angle', 'available']))
        stamp = values(v, MOMENT)
        require(moments.get(stamp[:2]) == stamp and type(v['time_ms']) is not bool)
        require(v['angle'] in ('ally', 'opponent', 'observer', 'A', 'B'))
        state = v['available']
        require(state is None or type(state) is bool)
        require(views.setdefault((*stamp, v['angle']), state) is state)
    for key, r in sorted(rows.items()):
        valid = (r['effect_tick'] is not None and r['effect_tick'] > r['tick']
                 and r['override'] is False
                 and (r['hp_pct'] is not None or r['action'] == 'return')
                 and r['outcome'] is not None)
        yield dict(r, id='/'.join(map(str, (key[0], r['moment'], *key[1:]))), split='test' if key[0] in held else 'train',
                   label=int(r['outcome'] == 'success') if valid else None)


def compare(rows):
    groups = defaultdict(lambda: defaultdict(list))
    for r in rows:
        if r['split'] == 'test':
            groups[values(r, KEY)][values(r, ['policy', 'version'])].append(r)
    for context, versions in groups.items():
        for version, samples in versions.items():
            labels = [r['label'] for r in samples]
            matches = {r['match'] for r in samples}
            # Descriptive replication only. Require complete, opposite results
            # in exactly the same matches and equal opportunity counts per match.
            peers = []
            if len(matches) > 1 and set(labels) == {0}:
                for other, candidates in versions.items():
                    if (sorted(r['match'] for r in candidates) ==
                            sorted(r['match'] for r in samples)
                            and all(r['label'] == 1 for r in candidates)):
                        peers.append(other)
            yield dict(zip(KEY, context), policy=version[0], version=version[1],
                       matches=len(matches), success=labels.count(1), failure=labels.count(0),
                       censored=labels.count(None), peers=peers,
                       flag='improvement_review' if peers else 'abstain')


def export(data, directory):
    rows = list(join(data))
    directory.mkdir()
    def write(name, records):
        with (directory / name).open('x') as f:
            for record in records:
                print(json.dumps(record, sort_keys=True, allow_nan=False), file=f)
    write('audit.jsonl', rows)
    write('angles.jsonl', data['angles'])
    write('review.jsonl', compare(rows))
    for split in ('train', 'test'):
        write(split + '.jsonl', (
            dict(id=r['id'], x={k: r[k] for k in KEY[1:]}, y=r['label'])
            for r in rows if r['split'] == split))
    with (directory / 'lua.tsv').open('x') as f:
        for r in rows:
            print(*(v if v is not None else '?' for v in values(
                r, ['id', 'split', 'policy', 'version', *KEY, 'label'])), sep='\t', file=f)


if __name__ == '__main__':
    export(json.loads(Path(sys.argv[1]).read_text()), Path(sys.argv[2]))
