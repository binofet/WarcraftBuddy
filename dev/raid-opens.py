#!/usr/bin/env python3
"""raid-opens.py <wb> <key> <map> <name>...: reads from the server how long each
of these is still saved to that raid, and tells its policy, which then goes in no
sooner ("opens <key> <seconds>", examples/brains/raid/opens.lua). Run it again
after a new login. Exit 1 when one of them could not be told."""
import re, subprocess, sys, time

wb, key, where, names = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]


def ctl(name, *words):
    return subprocess.run([wb, "ctl", name, *words], capture_output=True, text=True).stdout


for name in names:      # asked now, so that the answer read below is a fresh one
    ctl(name, "lockouts")
time.sleep(2)
bad = 0
for name in names:
    text = ctl(name, "lockouts")
    told = re.search(r"told (\d+) s ago", text)
    if not told:
        print(name, "NOT TOLD: the server has not said")
        bad = 1
        continue
    left = 0
    for m in re.finditer(r"map (\d+) .* saved.* resets in (\d+) s", text):
        if m.group(1) == where:
            left = max(left, int(m.group(2)) - int(told.group(1)))
    said = ctl(name, "brain", "input", f"opens {key} {left}").strip()
    print(name, left, said)
    if said != "delivered":
        bad = 1
sys.exit(bad)
