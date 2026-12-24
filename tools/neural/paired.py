#!/usr/bin/env python3
"""Runs a paired advice window: in each pair of same-side, same-class twins, one takes the net's advice and the
other stays on Lua, switched only at the start of a match, with the roles swapped halfway.

    paired.py <socket> --pairs halbel:halhil,korbel:korhil [--matches 12] [--swap 6] [--hours 6] [--log paired.jsonl]

The service (serve.py) must already be listening on <socket>. The window begins at the next match that starts,
so every match it counts is whole. It stops after --matches, after --hours, on SIGTERM, or when a stop rule
fires, and turns advice off on every twin before it exits, whatever the reason:

- a twin's Lua reports errors (lua_errors above what it had when the window began);
- a twin rises more than --drift levels above the one it began at (smaller drift is logged at each match);
- the service's socket is gone;
- at a match end, an advised twin's refused presses are over twice its twin's and over 25% of its presses.

Each event is one JSON line in the log: begin, match (who was advised), stop (and why), off.
"""
import argparse
import json
import os
import re
import signal
import subprocess
import time

WB = os.path.expanduser("~/dev/WarcraftBuddy/build/wb")


def ctl(name, *words):
    try:
        return subprocess.run([WB, "ctl", name, *words], capture_output=True, text=True, timeout=15).stdout
    except subprocess.TimeoutExpired:
        return ""


def field(text, key):
    m = re.search(rf"^{key}=(\S*)", text, re.M)
    return m[1] if m else None


def match_state(text):
    """(in progress, seconds elapsed) from `bg`; (False, 0) between matches."""
    m = re.search(r"in progress.*?(\d+) s elapsed", text)
    return (True, int(m[1])) if m else (False, 0)


def refused_share(text):
    """Refused presses over all resolved presses, from `presses`; cut-short presses are not refusals."""
    done = [ln for ln in text.splitlines() if re.search(r": (launched|failed)", ln)]
    refused = [ln for ln in done if "failed (server reason" in ln and "after it started" not in ln]
    return len(refused) / len(done) if done else 0.0


class Window:
    def __init__(self, pairs, socket_path, matches=12, swap=6, hours=6.0, log=None, ctl=ctl, clock=time.monotonic,
                 sleep=time.sleep, poll=10.0, drift=1):
        self.pairs, self.socket, self.matches, self.swap, self.hours = pairs, socket_path, matches, swap, hours
        self.ctl, self.clock, self.sleep, self.poll = ctl, clock, sleep, poll
        self.log_file, self.stopped, self.count, self.drift = log, None, 0, drift
        self.everyone = [n for p in pairs for n in p]

    def log(self, **event):
        event["wall"] = time.strftime("%Y-%m-%d %H:%M:%S")
        line = json.dumps(event)
        print(line, flush=True)
        if self.log_file:
            with open(self.log_file, "a") as f:
                f.write(line + "\n")

    def advised(self, match):
        """Who takes advice in this match (counted from 1): the first of each pair, then the second after --swap."""
        return [p[0] if match <= self.swap else p[1] for p in self.pairs]

    def switch(self, on):
        for n in self.everyone:
            words = ("brain", "input", "advice", self.socket) if n in on else ("brain", "input", "advice", "off")
            self.ctl(n, *words)

    def check(self):
        """The reason to stop now, or None."""
        if not os.path.exists(self.socket):
            return "the service's socket is gone"
        for n in self.everyone:
            errors = field(self.ctl(n, "brain"), "lua_errors")
            if errors is not None and int(errors) > self.errors[n]:
                return f"{n}: lua_errors {errors}"
            level = field(self.ctl(n, "status"), "level")
            if level is not None and int(level) > self.level[n] + self.drift:
                return f"{n}: level {level}"
        return None

    def refusals(self, match):
        on = set(self.advised(match))
        for p in self.pairs:
            a = next(n for n in p if n in on)
            b = next(n for n in p if n not in on)
            ra, rb = refused_share(self.ctl(a, "presses", "100")), refused_share(self.ctl(b, "presses", "100"))
            if ra > 0.25 and ra > 2 * rb:
                return f"{a}: refused {ra:.0%} against {b} {rb:.0%}"
        return None

    def run(self):
        began = self.clock()
        self.errors = {n: int(field(self.ctl(n, "brain"), "lua_errors") or 0) for n in self.everyone}
        self.level = {n: int(field(self.ctl(n, "status"), "level") or 0) for n in self.everyone}
        self.log(event="begin", pairs=self.pairs, matches=self.matches, swap=self.swap, level=self.level)
        watch = self.pairs[0][0]
        was, elapsed = match_state(self.ctl(watch, "bg"))
        try:
            while not self.stopped:
                if self.clock() - began > self.hours * 3600:
                    self.stopped = "hours"
                    break
                self.sleep(self.poll)
                now, seconds = match_state(self.ctl(watch, "bg"))
                started = now and (not was or seconds < elapsed)
                if self.count and was and (not now or started):
                    self.stopped = self.refusals(self.count)
                    self.log(event="match end", match=self.count)
                    if self.count >= self.matches:
                        self.stopped = self.stopped or "matches"
                    elif not self.stopped:
                        self.switch(())              # Nobody advised between matches.
                if started and not self.stopped:
                    self.count += 1
                    on = self.advised(self.count)
                    self.switch(on)
                    levels = {n: int(field(self.ctl(n, "status"), "level") or 0) for n in self.everyone}
                    self.log(event="match", match=self.count, advised=on, level=levels)
                was, elapsed = now, seconds
                self.stopped = self.stopped or self.check()
        finally:
            self.switch(())
            self.log(event="stop", why=self.stopped or "interrupted", matches=self.count)
            self.log(event="off", twins=self.everyone,
                     advice={n: field(self.ctl(n, "brain"), "advice") or "off" for n in self.everyone})
        return self.stopped


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("socket")
    ap.add_argument("--pairs", required=True, help="a:b,c:d ... same side and class; the first of each is advised first")
    ap.add_argument("--matches", type=int, default=12)
    ap.add_argument("--swap", type=int, default=6)
    ap.add_argument("--hours", type=float, default=6)
    ap.add_argument("--drift", type=int, default=1, help="levels a twin may rise before the window stops")
    ap.add_argument("--log")
    args = ap.parse_args()
    pairs = [tuple(p.split(":")) for p in args.pairs.split(",")]
    window = Window(pairs, args.socket, args.matches, args.swap, args.hours, args.log, drift=args.drift)
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: setattr(window, "stopped", "signal"))
    window.run()


if __name__ == "__main__":
    main()
