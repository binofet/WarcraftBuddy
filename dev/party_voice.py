#!/usr/bin/env python3
"""Yells what the hosts of a party cry out. A policy has no voice in the game: world/party.lua writes `party: cries: ...`
into the log, and this says it with `wb ctl <name> yell`.

  party_voice.py LOG...        follow these logs from their end until stopped (Ctrl-C)
  party_voice.py --dry LOG...  print instead of yelling"""
import re, subprocess, sys, time

LINE = re.compile(r'INF (\w+): lua: party: cries: (.+)$')


def cries(text):
    """(who, what) for every whole line of a piece of log."""
    return [m.groups() for m in map(LINE.search, text.splitlines()) if m]


def main(args):
    dry = '--dry' in args
    logs = [open(a, encoding='utf-8', errors='replace') for a in args if a != '--dry']
    if not logs:
        sys.exit(__doc__)
    for f in logs:
        f.seek(0, 2)
    rest = [''] * len(logs)
    while True:
        for i, f in enumerate(logs):
            whole, cut, rest[i] = (rest[i] + f.read()).rpartition('\n')
            for who, what in cries(whole):
                print(who, what, flush=True)
                if not dry:
                    subprocess.run(['build/wb', 'ctl', who.lower(), 'yell', what], timeout=10)
        time.sleep(1)


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except KeyboardInterrupt:
        pass
