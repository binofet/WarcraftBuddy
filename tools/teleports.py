#!/usr/bin/env python3
"""Writes examples/brains/world/teleports.lua: the spells a character can learn that carry the caster itself somewhere.

    tools/teleports.py <SkillLineAbility.dbc> <Spell.dbc> <spell_target_position.sql> > teleports.lua

A spell of a class or trade (SkillLineAbility), whose first effect moves the caster (5, target 1) to a place of the
data (17): AzerothCore's published spell_target_position. Reference data, not the live realm.
"""
import re, struct, sys
def dbc(path):
    b = open(path, 'rb').read()
    n, fields, size, _ = struct.unpack_from('<4I', b, 4)
    return [struct.unpack_from('<%dI' % fields, b, 20 + i * size) for i in range(n)], b[20 + n * size:]
learned = {r[2] for r in dbc(sys.argv[1])[0]}
spells, text = dbc(sys.argv[2])
spells = {r[0]: r for r in spells}
print("-- Written by tools/teleports.py from the client's spells and AzerothCore's published data: do not edit.")
print("-- Spells a character can learn that carry it somewhere: where to, and what one cast uses up.\nreturn {")
for line in open(sys.argv[3], encoding='utf8'):
    m = re.match(r'\((\d+),0,(\d+),([-\d.]+),([-\d.]+),([-\d.]+),', line)
    r = m and int(m[1]) in learned and spells.get(int(m[1]))
    if not r or (r[71], r[86], r[89]) != (5, 1, 17): continue
    name = text[r[136]:text.index(b'\0', r[136])].decode()
    uses = ', uses = %d' % r[52] if r[52] else ''
    print('  [%s] = { map = %s, x = %.0f, y = %.0f, z = %.0f, name = "%s"%s },' % (m[1], m[2], float(m[3]), float(m[4]), float(m[5]), name, uses))
print("}")
