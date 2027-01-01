#!/usr/bin/env python3
"""examples/brains/dungeon/door_leaves.lua: where each door of our instances stands and how wide its leaf is,
from AzerothCore's published gameobject.sql and gameobject_template.sql and the box of its model in the
client's GameObjectDisplayInfo.dbc. Of the doors out in the open world only those whose lock wants a key (Lock.dbc)
and that are in sight of the way into one of our instances (`outside.door` in instances.lua; objects are shown to us to 80 yards), with the seconds one stays open before it falls shut (the template's Data2), 0 for one that does not.
Usage: gen_doors.py <db_world folder> <GameObjectDisplayInfo.dbc> <Lock.dbc> > door_leaves.lua"""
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
dbc, keyed = open(sys.argv[3], "rb").read(), set()
count, _, size, _ = struct.unpack("<4I", dbc[4:20])
for i in range(count):
    r = struct.unpack("<%dI" % (size // 4), dbc[20 + i * size:20 + (i + 1) * size])
    if any(r[1 + k] == 1 and r[9 + k] for k in range(8)):   # opened by an item
        keyed.add(r[0])
SIGHT = 80
ways_in = [(int(m), float(x), float(y)) for m, x, y in
           re.findall(r"outside = \{ map = (\d+), door = \{ x = (-?[\d.]+), y = (-?[\d.]+)", open(ROWS).read())]
maps = {int(m) for m in re.findall(r'^ +name = "[^"]*", +map = (\d+)', open(ROWS).read(), re.M)}
# The Giant Door Fake Collision's own box is two yards wide with its top under its foot; it bars what the
# Giant Doors (display 2790) show, so it gets their box.
box[2853] = box.get(2790, box.get(2853))
doors = {r["entry"]: r for r in table("gameobject_template") if r["type"] == "0"}
out = {}
for g in table("gameobject"):
    door = doors.get(g["id"])
    if not door or int(door["displayId"]) not in box:
        continue
    outer = int(door["Data1"]) in keyed and any(
        m == int(g["map"]) and math.hypot(x - float(g["position_x"]), y - float(g["position_y"])) <= SIGHT for m, x, y in ways_in)
    if int(g["map"]) not in maps and not outer:
        continue
    x0, y0, z0, x1, y1, z1 = (v * float(door["size"]) for v in box[int(door["displayId"])])
    x, y, z, o = (float(g[k]) for k in ("position_x", "position_y", "position_z", "orientation"))
    # The leaf is the box's longer side, through its middle.
    ends = ((x0, (y0 + y1) / 2), (x1, (y0 + y1) / 2)) if x1 - x0 > y1 - y0 else (((x0 + x1) / 2, y0), ((x0 + x1) / 2, y1))
    (ax, ay), (bx, by) = ((x + a * math.cos(o) - b * math.sin(o), y + a * math.sin(o) + b * math.cos(o)) for a, b in ends)
    out.setdefault(int(g["map"]), []).append((int(g["id"]), x, y, ax, ay, bx, by, z + z0, z + z1, ", %g" % (int(door["Data2"]) / 1000) if outer else "", door["name"].replace("\\", "")))
print("-- Made by dev/tools/gen_doors.py from AzerothCore's published gameobject and gameobject_template and the")
print("-- client's GameObjectDisplayInfo.dbc: by map, each door's { entry, x, y, leaf from x, y, to x, y, foot z, top z },")
print("-- and of one in the open world, whose lock wants a key, the seconds it stays open (0: it does not fall shut).")
print("return {")
for m in sorted(out):
    print("  [%d] = {" % m)
    for d in sorted(out[m]):
        print("    { %d, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f%s },   -- %s" % d)
    print("  },")
print("}")
