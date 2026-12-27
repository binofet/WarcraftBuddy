#!/usr/bin/env python3
"""examples/brains/dungeon/creature_levels.lua: how high the creatures of each
dungeon are, from our own recordings of runs. Counted is every creature of the
dungeon's own that came to a fight, once a recording: not what somebody called
up, nor what a player commands. Read by next.lua, which enters a dungeon from
their middle level on. Run again after new recordings; it reads them all.
Usage: gen_levels.py <recordings> > creature_levels.lua
  <recordings>: a folder of run folders, each with `started` (the log's "run N
  start <dungeon>" line) and the leader's .spc."""
import collections, datetime, glob, os, re, struct, sys

ENTITY, VALUES = 3, 5          # src/spectator/spectator.h
SUMMONED, CREATED, FLAGS, LEVEL = 0xE, 0x10, 0x3B, 0x36
IN_FIGHT, COMMANDED = 0x80000, 0x8

def fought(path):
    """guid -> level of the creatures that came to a fight."""
    level, called, out = {}, set(), {}
    def look(g, v):
        if v.get(LEVEL): level[g] = v[LEVEL]
        if v.get(SUMMONED) or v.get(CREATED) or v.get(FLAGS, 0) & COMMANDED: called.add(g)
        if v.get(FLAGS, 0) & IN_FIGHT and g in level and g not in called: out[g] = level[g]
    with open(path, "rb") as f:
        f.read(8)
        while len(h := f.read(4)) == 4:
            n = struct.unpack("<I", h)[0]
            b = f.read(n)
            if len(b) < n: break
            at = 40
            while at + 24 <= len(b):
                kind, _, size = struct.unpack_from("<HHI", b, at)
                g = struct.unpack_from("<Q", b, at + 16)[0]
                if size < 24 or at + size > len(b): break
                o = at + 24
                at += size
                if g >> 52 != 0xF13: continue
                if kind == ENTITY:
                    _, bits, auras, fields, _ = struct.unpack_from("<BBHHH", b, o)
                    q = o + 48
                    if bits & 2: q += 16 + 12 * struct.unpack_from("<I", b, q + 12)[0]
                    q += 24 * auras
                    called.discard(g)
                    look(g, dict(struct.unpack_from("<HI", b, q + 6 * i) for i in range(fields)))
                elif kind == VALUES:
                    fields = struct.unpack_from("<H", b, o)[0]
                    look(g, dict(struct.unpack_from("<HI", b, o + 4 + 6 * i) for i in range(fields)))
    return out

rows = collections.defaultdict(list)
for start in sorted(glob.glob(os.path.join(sys.argv[1], "*", "started"))):
    m = re.search(r"INF (\w+): lua: DG [\d.]+ run \d+ start (\w+)", open(start, errors="replace").read(400))
    film = m and os.path.join(os.path.dirname(start), m[1].lower() + ".spc")
    if not film or not os.path.exists(film): continue
    seen = sorted(fought(film).values())
    if seen: rows[m[2]].append((datetime.date.fromtimestamp(os.path.getmtime(start)).isoformat(), seen))
print("-- The middle level of the creatures we fought in each dungeon, how many they were, in how many")
print("-- recordings, and the day of the last. Made by dev/tools/gen_levels.py; read by next.lua. Not to be")
print("-- edited by hand.")
print("return {")
for key, films in sorted(rows.items()):
    all_ = sorted(l for _, seen in films for l in seen)
    print("  %s = { middle = %d, creatures = %d, recordings = %d, last = \"%s\" }," %
          (key, all_[len(all_) // 2], len(all_), len(films), max(d for d, _ in films)))
print("}")
