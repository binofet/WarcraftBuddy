"""includes.py <brains folder> <policy, as raid/raid>: every file a policy can ask
for is found as the client finds it: beside the policy, one folder up, two up
(LuaBrain::l_include), and nowhere else. The Lua checks' own include() also looks
in dungeon/, so none of them saw that raid.lua had no "bags": 2026-12-26 15:01,
all forty stood with "include: cannot read raid/bags.lua". Read from the text, so
that a file asked for only in the middle of a fight counts too."""
import os, re, sys

brains, policy = sys.argv[1:]
home = os.path.dirname(os.path.join(brains, policy))


def find(name):
    for up in (".", "..", "../.."):
        path = os.path.normpath(os.path.join(home, up, name + ".lua"))
        if os.path.exists(path):
            return path


bad, seen, todo = 0, set(), [(os.path.basename(policy), "the client")]
while todo:
    name, by = todo.pop()
    if name in seen:
        continue
    seen.add(name)
    path = find(name)
    if not path:
        bad = 1
        print(f'WRONG {policy}.lua cannot find "{name}", asked for by {by}')
        continue
    for line in open(path, encoding="utf-8"):
        for asked in re.findall(r'include\(?\s*"([^"]+)"', line.split("--")[0]):
            todo.append((asked, name))
sys.exit(bad)
