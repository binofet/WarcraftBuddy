#!/usr/bin/env python3
"""Writes examples/brains/dungeon/callers.lua from what our parties have seen,
nothing from the server's encounter scripts (the owner, 26 December 2026: "I'd
prefer that we learn our scripts").
  ran off    a creature under 30% health, one of us within 8 yards, whose next
             path ended 15 yards or more from all of us: from the recordings,
             the largest of each folder. party.lua asks the same in play.
  summoned   it cast a spell that calls a creature (effects 28 and 56 in the
             client's own Spell.dbc), from the recordings, or the leader's
             "caller seen once" and "learned caller" lines. Totems, mines and
             clouds are not callers; nor is what a boss of ours calls.
  beside     others came into being beside it (BESIDE, by hand, with where).
Usage: gen_callers.py <wb> <recordings> <leaders' logs> <Spell.dbc> <instances.lua> <creature_template.sql>
The last is for names and kinds only."""
import collections, glob, math, os, re, struct, subprocess, sys
wb, rec, logs, dbc, inst, templ = sys.argv[1:7]
BESIDE = {7849: "50 fights in the leaders' logs to 26 December 2026, others joined in 28 of them; a Mechanized Sentry and a Leprous Defender within five yards of it in the recording dg4a-gnomer-pk2",
          7275: "30 December 2026, the leaders' logs of four fives at Zul'Farrak's stair: from half a minute into the fight on two and more at once, every ten to twenty seconds, at 1874 1199 and 1895 1199, ten yards from where he stands, until he fell; none after"}
NONE = {16925: "a Bonechewer Raider gets off its wolf: one becomes two, nobody is fetched"}
row = open(inst).read()
bosses = {int(x) for x in re.findall(r"boss = (\d+)", row)}
name, kind = {}, {}
cols = []
for line in open(templ, errors='ignore'):
    m = re.match(r"\s+`(\w+)`", line)
    if m: cols.append(m.group(1))
    m = re.match(r"\((\d+),(?:\d+,){5}'((?:[^'\\]|\\.)*)'", line)
    if m:
        name[int(m.group(1))] = m.group(2).replace("\\'", "'")
        f = re.findall(r"'(?:[^'\\]|\\.)*'|[^,()]+", line[1:])
        kind[int(m.group(1))] = f[cols.index("type")] if "type" in cols else "0"
b = open(dbc, 'rb').read()
n, fields, size, _ = struct.unpack('<4I', b[4:20])
calls = {}
for i in range(n):
    f = struct.unpack_from('<%dI' % fields, b, 20 + i * size)
    for effect, misc in zip(f[71:74], f[110:113]):
        if effect in (28, 56): calls[f[0]] = misc
largest = {}
for f in glob.glob(rec + '/**/*.spc', recursive=True):
    d = os.path.dirname(f)
    if d not in largest or os.path.getsize(f) > os.path.getsize(largest[d]): largest[d] = f
low, ran, cast = collections.Counter(), collections.Counter(), collections.defaultdict(set)
for d, f in sorted(largest.items()):
    pos, hp, weak, off = {}, {}, set(), set()
    p = subprocess.Popen([wb, 'dump', f], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    for line in p.stdout:
        w = line.split()
        if len(w) < 6 and not (len(w) == 5 and w[1] == b'='): continue
        k, g = w[1], w[2]
        try:
            if k == b'=' and w[3] == b'health':
                a, m = w[4].split(b'/')
                hp[g] = int(a) / (int(m) or 1)
                if g.startswith(b'f130') and 0 < hp[g] < 0.3: weak.add(g)
            elif k == b'>':
                to = (float(w[4]), float(w[5]), float(w[6]))
                if g in weak and g in pos and 0 < hp[g] < 0.3:
                    us = [q for h, q in pos.items() if h.startswith(b'0000') and math.dist(q, pos[g]) < 60]
                    if us and min(math.dist(q, pos[g]) for q in us) <= 8 and min(math.dist(q, to) for q in us) >= 15: off.add(g)
                pos[g] = to
            elif k == b'+': pos[g] = (float(w[8]), float(w[9]), float(w[10]))
            elif k == b'~' and w[3] == b'launches' and g.startswith(b'f130') and int(w[5]) in calls:
                cast[int(g[4:10], 16)].add((d, g, int(w[5])))
        except (ValueError, IndexError): pass
    p.wait()
    for g in weak: low[int(g[4:10], 16)] += 1
    for g in off: ran[int(g[4:10], 16)] += 1
said = collections.Counter()
for f in glob.glob(logs + '/*.log'):
    for line in open(f, 'rb'):
        if b'caller seen once: ' in line or b'learned caller: ' in line:
            m = re.search(rb"(?:seen once|learned caller): .+? \(entry (\d+)\): .*? cast (.+?), \d+ yards", line)
            if m and not re.search(rb"Totem|Ward|Land Mine", m.group(2)): said[int(m.group(1))] += 1
out = {}
for e in ran:
    if e not in bosses: out[e] = ("ran off", "ran off %d of the %d times it was low" % (ran[e], low[e]))
for e, v in cast.items():
    fighters = {x for x in v if kind.get(calls[x[2]], "0") not in ("10", "11") and "Mine" not in name.get(calls[x[2]], "")}
    if fighters and e not in bosses: out[e] = ("summoned", "%d of them seen to call" % len({g for _, g, _ in fighters}))
for e, k in said.items():
    if e not in bosses and out.get(e, ("",))[0] != "summoned": out[e] = ("summoned", "in %d lines of our leaders" % k)
for e in NONE: out.pop(e, None)
for e, why in BESIDE.items(): out[e] = ("summons", why)
print("""-- Made by dev/tools/gen_callers.py from our own recordings and our leaders'
-- logs: who was seen to run off at low health ("ran off": finished first once
-- low), who was seen to call others with a spell ("summoned": killed first,
-- never put to sleep, gone to when it stays back) and who has them come into
-- being beside it as long as it lives ("summons"). See party.lua, which adds
-- to it in play, by the same tests. Nothing here is from encounter scripts.
return {""")
for e in sorted(out): print('  [%d] = { name = "%s", how = "%s" },   -- %s' % (e, name.get(e, "?"), out[e][0], out[e][1]))
print("}")
sys.stderr.write("%d recordings; low %d, ran off %d; %d entries\n" % (len(largest), sum(low.values()), sum(ran.values()), len(out)))
