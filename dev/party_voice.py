#!/usr/bin/env python3
"""Yells what the hosts of a party cry out. A policy has no voice in the game: world/party.lua writes `party: cries: ...`
into the log, and this says it with `wb ctl <name> yell`.

  party_voice.py LOG...        follow these logs from their end until the party is over
  party_voice.py --dry LOG...  print instead of yelling

It ends by itself: when the leading host says that the evening is over or stopped, and at the latest when the whole programme
of world/party.lua could have passed, counted from the start and again from the evening's own first line."""
import os, re, subprocess, sys, time

LINE = re.compile(r'INF (\w+): lua: party: cries: (.+)$')
BEGUN = re.compile(r'INF \w+: lua: party: arrive, ')
OVER = re.compile(r'INF \w+: lua: party: (?:the evening is over|stopped)\s*$')
PROGRAMME = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'examples', 'brains', 'world', 'party.lua')


def longest(text):
    """Seconds the programme may take at the most: its stages' minutes, added up."""
    return 60 * sum(int(m) for m in re.findall(r'\{ stage = "\w+", minutes = (\d+)', text))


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
    whole_evening = longest(open(PROGRAMME, encoding='utf-8').read())
    if not whole_evening:
        sys.exit('no programme found in ' + PROGRAMME)
    end = time.monotonic() + whole_evening
    over = False
    while not over and time.monotonic() < end:
        for i, f in enumerate(logs):
            whole, cut, rest[i] = (rest[i] + f.read()).rpartition('\n')
            lines = whole.splitlines()
            if any(BEGUN.search(l) for l in lines):
                end = time.monotonic() + whole_evening
            over = over or any(OVER.search(l) for l in lines)
            for who, what in cries(whole):
                print(who, what, flush=True)
                if not dry:
                    subprocess.run(['build/wb', 'ctl', who.lower(), 'yell', what], timeout=10)
        if not over:
            time.sleep(1)
    print('the evening is over' if over else f'the {whole_evening // 60} minutes of the programme have passed: ended', flush=True)


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except KeyboardInterrupt:
        pass
