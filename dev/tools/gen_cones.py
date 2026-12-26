#!/usr/bin/env python3
"""examples/brains/dungeon/cones.lua: how wide the cone of a spell is, in
degrees, where the server's published table gives one (spell_cone: base file
and all updates in order). Left out are those that strike behind or in a line
(spell_custom_attr 2 and 4). Usage: gen_cones.py <azerothcore>/data/sql > cones.lua"""
import glob, re, sys
root = sys.argv[1]
files = [root + "/base/db_world/spell_cone.sql", root + "/base/db_world/spell_custom_attr.sql"] + sorted(glob.glob(root + "/updates/db_world/*.sql"))
tables = {"spell_cone": {}, "spell_custom_attr": {}}


def which(where, rows):
    m = re.search(r"IN\s*\(([^)]*)\)", where, re.I)
    if m:
        return {int(x) for x in m[1].split(",") if x.strip()}
    m = re.search(r"([=>])\s*(\d+)", where)
    if not m:
        raise SystemExit("not understood: " + where)
    return {int(m[2])} if m[1] == "=" else {k for k in rows if k > int(m[2])}


for name in files:
    text = open(name, encoding="utf-8", errors="replace").read()
    if "spell_cone" not in text and "spell_custom_attr" not in text:
        continue
    text = re.sub(r"--[^\n]*", "", text)
    for s in text.split(";"):
        m = re.search(r"\b(DROP TABLE|DELETE FROM|UPDATE|INSERT INTO|REPLACE INTO)\b[^`]*`(spell_cone|spell_custom_attr)`(.*)", s, re.S | re.I)
        if not m:
            continue
        verb, rows, rest = m[1].upper(), tables[m[2]], m[3]
        if verb == "DROP TABLE":
            rows.clear()
        elif verb == "DELETE FROM":
            for k in which(rest, rows):
                rows.pop(k, None)
        elif verb == "UPDATE":
            to = re.search(r"SET\s*`\w+`\s*=\s*(\(?`\w+`\s*([|&])\s*~?)?\s*\(?\s*(-?0x[0-9A-Fa-f]+|-?\d+)", rest)
            if not to:
                raise SystemExit("not understood: " + s.strip()[:200])
            for k in which(rest.split("WHERE", 1)[1], rows):
                v = int(to[3], 0)
                rows[k] = v if not to[2] else (rows.get(k, 0) | v if to[2] == "|" else rows.get(k, 0) & ~v)
        else:
            for a, b in re.findall(r"\(\s*(\d+)\s*,\s*(-?\d+|0x[0-9A-Fa-f]+)\s*\)", rest):
                rows[int(a)] = int(b, 0)
wide, attr = tables["spell_cone"], tables["spell_custom_attr"]
rows = sorted((k, v) for k, v in wide.items() if v > 0 and not attr.get(k, 0) & 6)
print("-- Made by dev/tools/gen_cones.py from AzerothCore's published spell_cone: spell -> degrees, the whole width.")
print("return {")
for i in range(0, len(rows), 10):
    print("  " + ", ".join("[%d] = %d" % r for r in rows[i:i + 10]) + ",")
print("}")
