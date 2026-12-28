#!/usr/bin/env python3
"""Writes examples/brains/world/class_chains.lua: each class's quest chains
that teach a spell, with the quest that begins each chain and who starts it.

    dev/class_chains.py <quest_facts.tsv> <dir with creature_queststarter.sql,
                        gameobject_queststarter.sql> <quest_races.tsv> <quest_prereqs.tsv> [out .lua]

quest_facts.tsv is tab-separated, no header: id, level, min_level, sort, next,
reward_spell, reward_cast, title (the server's own quest answers).
quest_races.tsv: id, race mask (bit 1 << (race - 1); 0 any race), title, from
AzerothCore's quest_template. quest_prereqs.tsv ("#" header): id, PrevQuestID,
NextQuestID, ExclusiveGroup, BreadcrumbForQuestId, ... from the same table. Only quest ids, levels, spell ids, race masks and
starter entries go into the output.
"""
import os, re, sys

CLASSES = {-81: 'warrior', -82: 'shaman', -61: 'warlock', -141: 'paladin',
           -161: 'mage', -162: 'rogue', -261: 'hunter', -262: 'priest', -263: 'druid'}

def starters(path, kind):
    out = {}
    if not os.path.exists(path): return out
    text = open(path, encoding='utf8', errors='replace').read()
    for entry, quest in re.findall(r'\((\d+),(\d+)\)', text):
        out.setdefault(int(quest), []).append((kind, int(entry)))
    return out

def main():
    facts_path, sql_dir = sys.argv[1], sys.argv[2]
    races = {}
    for line in open(sys.argv[3]):
        f = line.rstrip('\n').split('\t')
        if len(f) >= 2 and f[0].isdigit(): races[int(f[0])] = int(f[1])
    prev, group, crumb = {}, {}, {}
    for line in open(sys.argv[4]):
        if line.startswith('#'): continue
        f = line.rstrip('\n').split('\t')
        if len(f) >= 4 and f[0].isdigit():
            prev[int(f[0])], group[int(f[0])] = int(f[1]), int(f[3])
            if len(f) >= 5 and int(f[4]) > 0: crumb[int(f[0])] = int(f[4])
    out_path = sys.argv[5] if len(sys.argv) > 5 else 'examples/brains/world/class_chains.lua'
    facts = {}
    for line in open(facts_path, encoding='utf8', errors='replace'):
        f = line.rstrip('\n').split('\t')
        if len(f) < 7: continue
        qid, level, min_level, sort, nxt, spell, cast = (int(x) for x in f[:7])
        facts[qid] = dict(level=level, min=min_level, sort=sort, next=nxt, spell=spell, cast=cast)
    start = starters(os.path.join(sql_dir, 'creature_queststarter.sql'), 'creature')
    for q, rows in starters(os.path.join(sql_dir, 'gameobject_queststarter.sql'), 'object').items():
        start.setdefault(q, []).extend(rows)
    before = {}
    for qid, f in facts.items():
        if f['next'] and facts.get(f['next'], {}).get('sort') == f['sort']:
            before.setdefault(f['next'], []).append(qid)
    # A previous quest that must be done (PrevQuestID > 0) also comes before.
    for qid, p in prev.items():
        if p > 0 and qid in facts and p in facts and p not in before.get(qid, []):
            before.setdefault(qid, []).append(p)
    # A breadcrumb: in an exclusive group (one of them only), pointing at a
    # quest that has a giver of its own. Not a head: the quest it points at is
    # ("The Hunter's Path" 6074-6076 at three givers, then 6064 "Taming the
    # Beast": one done, the others are never offered).
    # Not when that quest asks for it (PrevQuestID): then it is the first ("Devourer of Souls"
    # 1507 before 1508, which its giver offers to nobody without it: 20 of 24 trips for
    # nothing, 26 Dec).
    needs = dict(prev)
    def breadcrumb(q):
        nxt = facts.get(q, {}).get('next')
        return needs.get(nxt) != q and group.get(q, 0) > 0 and bool(nxt) and bool(start.get(nxt))
    chains = {}
    for qid, f in sorted(facts.items()):
        cls = CLASSES.get(f['sort'])
        teach = f['cast'] or f['spell']
        if not cls or not teach: continue
        # Back along 'next' to every first quest of a chain ending here.
        heads, seen, todo = [], set(), [qid]
        while todo:
            q = todo.pop()
            if q in seen: continue
            seen.add(q)
            # The server says itself that it only shows the way (1506 "Gan'rul's Summons" to
            # 1501): once 1501 is taken it is never offered. The quest it leads to is the first.
            if q in crumb and start.get(crumb[q]):
                heads.append(crumb[q])
                continue
            prev = before.get(q, [])
            if prev: todo.extend(prev)
            elif not breadcrumb(q): heads.append(q)
            else: heads.append(facts[q]['next'])
        for h in sorted(set(heads)):
            # A head with no giver is not where a character can begin: a
            # predecessor that points on but offers nothing is walked past,
            # along next, to the first quest of the chain that does have one.
            # Never walk forward from the teaching quest itself, and a
            # walked-to quest with no onward quest of its own leads nowhere,
            # so it is not a start either.
            if h != qid:
                hh = h
                for _ in range(40):
                    if start.get(hh): break
                    nxt = facts.get(hh, {}).get('next')
                    if not nxt or nxt == hh: break
                    hh = nxt
                if not start.get(hh): continue
                if hh != qid and not facts.get(hh, {}).get('next'): continue
                h = hh
            if not start.get(h): continue
            # The strictest race mask along the chain, head to end.
            mask, q, steps = 0, h, 0
            while q and steps < 40:
                m = races.get(q, 0)
                if m: mask = m if not mask else (mask & m)
                if q == qid: break
                q, steps = facts.get(q, {}).get('next'), steps + 1
            chains.setdefault(cls, []).append((facts[h]['min'], h, qid, teach, start[h], mask))
    lines = ['-- Generated by dev/class_chains.py from the server\'s quest answers (quest_facts.tsv)',
             '-- and the quest-starter tables: do not edit by hand. Per class, chains that teach a',
             '-- spell: head = the quest that begins it, ends = the quest that teaches, teach = the',
             '-- spell it gives or casts, min = level to take the head, by = who starts the head,',
             '-- races = the races allowed along the whole chain (bit 1 << (race - 1); 0 any).',
             'return {']
    for cls in sorted(chains):
        lines.append('  %s = {' % cls)
        for mn, h, end, teach, by, mask in sorted(chains[cls]):
            who = ', '.join('{ kind = "%s", entry = %d }' % (k, e) for k, e in sorted(set(by)))
            lines.append('    { head = %d, ends = %d, teach = %d, min = %d, races = %d, by = { %s } },' % (h, end, teach, max(mn, 1), mask, who))
        lines.append('  },')
    lines.append('}')
    open(out_path, 'w').write('\n'.join(lines) + '\n')
    print('%s: %s' % (out_path, ', '.join('%s %d' % (c, len(v)) for c, v in sorted(chains.items()))))

main()
