#!/usr/bin/env python3
"""Where each dungeon's ways out begin: examples/brains/dungeon/exit_reach.lua.

From AzerothCore's published SQL (areatrigger.sql, areatrigger_teleport.sql):
the triggers of a dungeon's map that set down on another one.

    python3 -I dev/tools/gen_exit_reach.py <acore>/data/sql/base/db_world
"""
import re
import sys

base, here = sys.argv[1].rstrip("/") + "/", "examples/brains/dungeon/"
num = r"([-\d.]+)"
triggers, sets_down = {}, {}
for line in open(base + "areatrigger.sql", errors="replace"):
    m = re.match(r"\((\d+),(\d+)," + ",".join([num] * 8) + r"\)", line)
    if m:
        triggers[int(m[1])] = (int(m[2]), m.groups()[2:])
for line in open(base + "areatrigger_teleport.sql", errors="replace"):
    m = re.match(r"\((\d+),'(?:[^'\\]|\\.|'')*',(\d+),", line)
    if m:
        sets_down[int(m[1])] = int(m[2])
rows = open(here + "instances.lua").read()
maps = set()
for m in re.finditer(r"^M\.instances\.\w+ = \{(.*?)^\}", rows, re.S | re.M):
    own = re.search(r'name = "[^"]*", map = (\d+)', m[1]) or re.search(r"^\s*map = (\d+)", m[1], re.M)
    if own:
        maps.add(int(own[1]))
out = {}
for i, (where, v) in sorted(triggers.items()):
    if where in maps and i in sets_down and sets_down[i] != where:
        out.setdefault(where, []).append("    { %s },   -- %d" % (", ".join("%g" % float(x) for x in v), i))
text = open(here + "exit_reach.lua").read()
body = "".join("  [%d] = {\n%s\n  },\n" % (k, "\n".join(out[k])) for k in sorted(out))
a, b = "-- generated from here\nM.OUT = {\n", "}\n-- to here\n"
start, end = text.index(a) + len(a), text.index(b)
open(here + "exit_reach.lua", "w").write(text[:start] + body + text[end:])
print("%d dungeons, %d ways out; none for map %s" % (len(out), sum(map(len, out.values())), sorted(maps - set(out)) or "-"))
