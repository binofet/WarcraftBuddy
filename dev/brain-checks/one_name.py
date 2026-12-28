#!/usr/bin/env python3
# one_name.py <brains folder>: functions a file names twice at its outermost level (`local function x`, `local x = function`,
# `function M.x`). Exit 1 when there are any. Those inside another function are their own affair.
import os, re, sys

NAMED = re.compile(r"(?:local\s+function\s+(\w+)|local\s+(\w+)\s*=\s*function\b|function\s+([\w.:]+))")


def twice(text):
    seen, found = {}, []
    lines = text.split("\n")
    for i, line in enumerate(lines, 1):
        m = NAMED.match(line)
        name = m and next(g for g in m.groups() if g)
        if name and name in seen:
            # One kept under another name first (`local decide_run = decide`) is wrapped, not lost.
            kept = re.compile(r"\s*(?:local\s+)?[\w.]+\s*=\s*" + re.escape(name) + r"\s*(?:--.*)?$")
            if not any(kept.match(l) for l in lines[seen[name]:i - 1]):
                found.append((name, seen[name], i))
        if name:
            seen[name] = i
    return found


# The case it is for, and what it must let pass.
assert twice("local function a() end\nlocal function b() end\nlocal function a() end") == [("a", 1, 3)]
assert twice("local function a() end\nfunction M.a() end\n  local function a() end\nlocal b = a") == []
assert twice("function a() end\nlocal was = a\nfunction a() was() end") == []

bad = 0
for folder, _, files in os.walk(sys.argv[1]):
    for f in sorted(files):
        if f.endswith(".lua"):
            path = os.path.join(folder, f)
            for name, first, second in twice(open(path, encoding="utf-8", errors="replace").read()):
                print(f"{os.path.relpath(path, sys.argv[1])}: {name} at line {first} and again at line {second}")
                bad = 1
sys.exit(bad)
