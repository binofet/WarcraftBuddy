#!/usr/bin/env python3
"""Builds wb's quest-giver indexes from AzerothCore's public world data.

    tools/quests.py <dir with creature_queststarter.sql, creature_questender.sql,
                     gameobject_queststarter.sql, gameobject_questender.sql> [out dir]

Two files of the same shape ("WBLIST01", u32 key count, then per key (sorted)
u32 key, u32 first value, u32 values; then the u32 values):
  quest_people.bin  quest id -> entries; bit 31 set = a game object, bit 30 = it ends the quest
  giver_quests.bin  entry (bit 31 set = a game object) -> quest ids; bit 30 = it ends the quest
Reference data, not the live realm.
"""
import os, re, struct, sys
src = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser('~/.local/share/wb')
row = re.compile(r'^\((\d+),(\d+)\)')
people, quests = {}, {}
for name, obj, ender in (('creature_queststarter', 0, 0), ('creature_questender', 0, 1),
                         ('gameobject_queststarter', 1, 0), ('gameobject_questender', 1, 1)):
    for line in open(os.path.join(src, name + '.sql'), encoding='utf8', errors='replace'):
        m = row.match(line)
        if not m: continue
        entry, quest = int(m.group(1)), int(m.group(2))
        people.setdefault(quest, []).append(entry | obj << 31 | ender << 30)
        quests.setdefault(entry | obj << 31, []).append(quest | ender << 30)
def write(path, table):
    index, values, at = b'', b'', 0
    for key in sorted(table):
        index += struct.pack('<III', key, at, len(table[key]))
        values += struct.pack('<%dI' % len(table[key]), *table[key])
        at += len(table[key])
    with open(path + '.tmp', 'wb') as f: f.write(b'WBLIST01' + struct.pack('<I', len(table)) + index + values)
    os.replace(path + '.tmp', path)
    print(len(table), 'keys,', at, 'values ->', path)
os.makedirs(out, exist_ok=True)
write(os.path.join(out, 'quest_people.bin'), people)
write(os.path.join(out, 'giver_quests.bin'), quests)
