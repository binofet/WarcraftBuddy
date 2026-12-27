#!/usr/bin/env python3
"""Every spell a class can know that interrupts (effect 68) or stuns (aura 12), from the
client's own tables: the book the check `stops_by_class.lua` tries bolt.lua on.

  python3 dev/tools/gen_stops.py <folder with the .dbc files> > dev/brain-checks/data/stops.lua

One spell of each name for each class, the lowest rank; what every class knows (Grovel) and
what a race knows (War Stomp) stands with each class it can be with.
"""
import struct
import sys

CLASSES = {1: "warrior", 2: "paladin", 3: "hunter", 4: "rogue", 5: "priest", 6: "death knight",
           7: "shaman", 8: "mage", 9: "warlock", 11: "druid"}


def table(path):
    data = open(path, "rb").read()
    rows, fields, size, _ = struct.unpack("<4I", data[4:20])
    return ([struct.unpack_from("<%di" % fields, data, 20 + i * size) for i in range(rows)],
            data[20 + rows * size:])


def main(folder):
    spells, text = table(folder + "/Spell.dbc")
    abilities, _ = table(folder + "/SkillLineAbility.dbc")
    who, _ = table(folder + "/SkillRaceClassInfo.dbc")
    casts = {r[0]: r[1] for r in table(folder + "/SpellCastTimes.dbc")[0]}
    ranges = {r[0]: [struct.unpack("<f", struct.pack("<i", v))[0] for v in (r[1], r[3])]
              for r in table(folder + "/SpellRange.dbc")[0]}
    by_id = {r[0]: r for r in spells}
    lines = {}
    for r in who:
        lines.setdefault(r[1], []).append(r[3])       # skill line -> class masks
    books = {c: {} for c in CLASSES}
    for a in abilities:
        s = by_id.get(a[2])
        if not s or not any(e == 68 or e == 6 and x == 12 for e, x in zip(s[71:74], s[95:98])):
            continue
        name = text[s[136]:text.index(b"\0", s[136])].decode()
        for c in CLASSES:
            bit = 1 << (c - 1)
            if a[4] and not a[4] & bit or not any(m & bit or m in (0, -1) for m in lines.get(a[1], [])):
                continue
            if name not in books[c] or books[c][name][0] > s[0]:
                books[c][name] = s
    print("-- Made by dev/tools/gen_stops.py from the client's tables; do not edit by hand.")
    print("return {")
    for c in sorted(books):
        print("  [%d] = {   -- %s" % (c, CLASSES[c]))
        for name, s in sorted(books[c].items()):
            low, high = ranges.get(s[46], (0, 0))
            print('    { id = %d, name = "%s", passive = %s, cast_time = %g, cooldown = %g, range_min = %g, range = %g, cost = %d, cost_percent = %d, '
                  'effects = { %d, %d, %d }, auras = { %d, %d, %d }, targets = { %d, %d, %d } },'
                  % ((s[0], name, "true" if s[4] & 0x40 else "false", max(0, casts.get(s[28], 0)) / 1000, max(s[29], s[30]) / 1000, low, high, s[42], s[204])
                     + s[71:74] + s[95:98] + s[86:89]))
        print("  },")
    print("}")


main(sys.argv[1])
