#!/usr/bin/env python3
"""examples/brains/dungeon/notice_far.lua: the creatures that notice one of
their own level from farther than twenty yards, from AzerothCore's published
world data (creature_template.detection_range, with its later updates). Those
that can only swim are left out: on dry ground nobody is in their reach.
Usage: gen_notice.py <acore>/data/sql > notice_far.lua"""
import glob, os, re, sys

root = sys.argv[1]
base = os.path.join(root, "base", "db_world")

def rows(path):
    """The columns' names, then each row as a list of texts."""
    text = open(path, encoding="utf-8", errors="replace").read()
    head = text[text.index("CREATE TABLE"):]
    yield re.findall(r"^\s+`(\w+)`", head[:head.index(") ENGINE")], re.M)
    for line in text.splitlines():
        if re.match(r"\(\d", line):
            yield re.findall(r"'(?:[^'\\]|\\.|'')*'|[^,()]+", line.rstrip(",;")[1:-1])

far, name = {}, {}
it = rows(os.path.join(base, "creature_template.sql"))
cols = next(it)
at, who = cols.index("detection_range"), cols.index("name")
for r in it:
    assert len(r) == len(cols), r[:8]
    far[int(r[0])] = float(r[at])
    name[int(r[0])] = r[who][1:-1].replace("\\'", "'").replace('\\"', '"')
for path in sorted(glob.glob(os.path.join(root, "updates", "db_world", "*.sql"))):
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.search(r"UPDATE `creature_template` SET .*`detection_range`\s*=\s*([\d.]+)[^;]*WHERE([^;]*)", line)
        if m:
            for e in re.findall(r"\d+", m[2]):
                far[int(e)] = float(m[1])
it = rows(os.path.join(base, "creature_template_movement.sql"))
cols = next(it)
for r in it:
    d = dict(zip(cols, r))
    if d["Ground"] == "0" and d["Flight"] in ("0", "NULL") and d["Swim"] == "1":
        far.pop(int(d["CreatureId"]), None)
print("-- Made by dev/tools/gen_notice.py from AzerothCore's published world data: the")
print("-- yards from which these notice one of their own level; all others twenty or less.")
print("return {")
for e in sorted(far):
    if far[e] > 20:
        print("  [%d] = %g,   -- %s" % (e, far[e], name.get(e, "?")))
print("}")
