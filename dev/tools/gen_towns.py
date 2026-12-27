#!/usr/bin/env python3
"""examples/brains/dungeon/towns.lua: where the people of each side live, who
fight the other side on sight, from AzerothCore's published world data
(creature, creature_template) and the game's own FactionTemplate.dbc. Creatures
standing within forty yards of one another are one place: twenty yards is how
far one notices somebody of its own level, so no way leads unseen between two.
Usage: gen_towns.py <acore>/data/sql <FactionTemplate.dbc> > towns.lua"""
import collections, math, os, re, struct, sys

SIDES = {"alliance": (2, 4), "horde": (4, 2)}     # the DBC's groups: Alliance 2, Horde 4 (and 1, every player)
MAPS = {0, 1, 530, 571}
LINK = 40.0

base = os.path.join(sys.argv[1], "base", "db_world")
b = open(sys.argv[2], "rb").read()
count, fields, size, _ = struct.unpack("<4I", b[4:20])
group = {}
for i in range(count):
    r = struct.unpack("<6I", b[20 + i * size:20 + i * size + 24])
    group[r[0]] = (r[3], r[4], r[5])

def rows(name):
    text = open(os.path.join(base, name + ".sql"), encoding="utf-8", errors="replace").read()
    head = text[text.index("CREATE TABLE"):]
    yield re.findall(r"^\s+`(\w+)`", head[:head.index(") ENGINE")], re.M)
    for line in text.splitlines():
        if re.match(r"\(\d", line):
            yield re.findall(r"'(?:[^'\\]|\\.|'')*'|[^,()]+", line.rstrip(",;")[1:-1])

kind = {}
it = rows("creature_template"); cols = next(it)
C = {k: cols.index(k) for k in ("entry", "maxlevel", "faction", "unit_flags", "type")}
for r in it:
    own, friend, enemy = group.get(int(r[C["faction"]]), (0, 0, 0))
    if int(r[C["unit_flags"]]) & 0x302 or int(r[C["type"]]) in (8, 10, 11, 12): continue   # not to be attacked, or fights no player; critters, no kind, totems
    for side, (mine, theirs) in SIDES.items():
        if own & mine and enemy & theirs: kind[int(r[C["entry"]])] = (side, int(r[C["maxlevel"]]))
spots = collections.defaultdict(list)
it = rows("creature"); cols = next(it)
C = {k: cols.index(k) for k in ("id1", "map", "position_x", "position_y", "phaseMask")}
for r in it:
    k = kind.get(int(r[C["id1"]]))
    if k and int(r[C["map"]]) in MAPS and int(r[C["phaseMask"]]) & 1:
        spots[(int(r[C["map"]]), k[0])].append((float(r[C["position_x"]]), float(r[C["position_y"]]), k[1]))

out = []
for (m, side), pts in sorted(spots.items()):
    grid = collections.defaultdict(list)
    for i, p in enumerate(pts): grid[(int(p[0] // LINK), int(p[1] // LINK))].append(i)
    seen = [False] * len(pts)
    for i in range(len(pts)):
        if seen[i]: continue
        seen[i] = True; todo, lot = [i], []
        while todo:
            a = todo.pop(); lot.append(pts[a]); gx, gy = int(pts[a][0] // LINK), int(pts[a][1] // LINK)
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for c in grid[(gx + dx, gy + dy)]:
                        if not seen[c] and math.dist(pts[a][:2], pts[c][:2]) <= LINK: seen[c] = True; todo.append(c)
        x = (min(p[0] for p in lot) + max(p[0] for p in lot)) / 2; y = (min(p[1] for p in lot) + max(p[1] for p in lot)) / 2
        out.append((m, side, x, y, max(math.dist((x, y), p[:2]) for p in lot), max(p[2] for p in lot), len(lot)))
print("-- Made by dev/tools/gen_towns.py from AzerothCore's published world data and FactionTemplate.dbc:")
print("-- the places of each side's people who fight the other side on sight. { map, side, x, y, radius, highest level, how many }")
print("return {")
for o in out: print("  { %d, %r, %.0f, %.0f, %.0f, %d, %d }," % o)
print("}")
