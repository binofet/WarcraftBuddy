#!/usr/bin/env python3
"""examples/brains/dungeon/door_leaves.lua: where each door of our instances stands and how wide its leaf is,
from AzerothCore's published gameobject.sql and gameobject_template.sql and the box of its model in the
client's GameObjectDisplayInfo.dbc. Usage: gen_doors.py <db_world folder> <GameObjectDisplayInfo.dbc> > door_leaves.lua"""
import math, os, re, struct, sys
VALUE = re.compile(r"'(?:[^'\\]|\\.|'')*'|[^,]+")
ROW = re.compile(r"\(((?:[^()']|'(?:[^'\\]|\\.|'')*')*)\)")
ROWS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../examples/brains/dungeon/instances.lua")


def table(name):
    names = []
    for line in open(os.path.join(sys.argv[1], name + ".sql"), errors="replace"):
        line = line.strip()
        column = re.match(r"`(\w+)` ", line)
        if column:
            names.append(column[1])
        if line.startswith("INSERT") and "VALUES" in line:
            line = line[line.index("VALUES") + 6:].strip()
        if line.startswith("("):
            for row in ROW.finditer(line):
                yield dict(zip(names, (v.strip().strip("'") for v in VALUE.findall(row[1]))))


dbc, box = open(sys.argv[2], "rb").read(), {}
count, _, size, _ = struct.unpack("<4I", dbc[4:20])
for i in range(count):
    r = dbc[20 + i * size:20 + (i + 1) * size]
    box[struct.unpack("<I", r[:4])[0]] = struct.unpack("<6f", r[48:72])
maps = {int(m) for m in re.findall(r'^ +name = "[^"]*", +map = (\d+)', open(ROWS).read(), re.M)}
doors = {r["entry"]: r for r in table("gameobject_template") if r["type"] == "0"}
out = {}
for g in table("gameobject"):
    door = doors.get(g["id"])
    if not door or int(g["map"]) not in maps or int(door["displayId"]) not in box:
        continue
    x0, y0, z0, x1, y1, z1 = (v * float(door["size"]) for v in box[int(door["displayId"])])
    x, y, z, o = (float(g[k]) for k in ("position_x", "position_y", "position_z", "orientation"))
    # The leaf is the box's longer side, through its middle.
    ends = ((x0, (y0 + y1) / 2), (x1, (y0 + y1) / 2)) if x1 - x0 > y1 - y0 else (((x0 + x1) / 2, y0), ((x0 + x1) / 2, y1))
    (ax, ay), (bx, by) = ((x + a * math.cos(o) - b * math.sin(o), y + a * math.sin(o) + b * math.cos(o)) for a, b in ends)
    out.setdefault(int(g["map"]), []).append((int(g["id"]), x, y, ax, ay, bx, by, z + z0, z + z1, door["name"].replace("\\", "")))
print("-- Made by dev/tools/gen_doors.py from AzerothCore's published gameobject and gameobject_template and the")
print("-- client's GameObjectDisplayInfo.dbc: by map, each door's { entry, x, y, leaf from x, y, to x, y, foot z, top z }.")
print("return {")
for m in sorted(out):
    print("  [%d] = {" % m)
    for d in sorted(out[m]):
        print("    { %d, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f },   -- %s" % d)
    print("  },")
print("}")
