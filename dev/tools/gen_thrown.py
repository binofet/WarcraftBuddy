#!/usr/bin/env python3
"""examples/brains/dungeon/thrown.lua: what a tank can buy to throw. Every item
of inventory type 25 (thrown) that somebody sells for plain money, best first
by the level it asks for, from AzerothCore's published item_template.sql and
npc_vendor.sql. Usage: gen_thrown.py <db_world folder> > thrown.lua"""
import os, re, sys
VALUE = re.compile(r"'(?:[^'\\]|\\.|'')*'|[^,]+")
ROW = re.compile(r"\(((?:[^()']|'(?:[^'\\]|\\.|'')*')*)\)")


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


sold = {r["item"] for r in table("npc_vendor") if r.get("ExtendedCost") == "0"}
kinds = [(int(r["RequiredLevel"]), int(r["entry"])) for r in table("item_template")
         if r.get("InventoryType") == "25" and r["entry"] in sold]
print("-- Made by dev/tools/gen_thrown.py from AzerothCore's published item_template and npc_vendor:")
print("-- what is thrown (inventory type 25) and sold for money, { level it asks for, item }, best first.")
print("return {")
for level, entry in sorted(kinds, key=lambda k: (-k[0], k[1])):
    print("  { %d, %d }," % (level, entry))
print("}")
