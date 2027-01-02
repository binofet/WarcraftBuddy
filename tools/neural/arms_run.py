#!/usr/bin/env python3
"""Runs advice by coin on a group from start to verdict, unattended: the service, the recordings, the switches, the stops.

    arms_run.py <new folder> <recordings folder> <policy.pt> <dbc> --names FILE --matches N [--refusal head.pt] [--lean lean.json] [--quiet [--lead]] [--seed S]
                [--draw SHARE] [--hours 12] [--gate 2]

Every named character (one a line) is recorded and asks the service (serve.py --arms, on the CPU), which deals advice
to one life at a time. After each match verdict.py reads the recordings; the run ends when N whole matches are in.
N is fixed beforehand: a good result never ends a run. It ends early, and says why in run.jsonl, only when

- a Lua policy reports errors it did not have at the start, the service is gone, or not one character answers any more;
- after the first --gate matches advised presses were refused more often than the characters' own, by more than two
  standard errors (each press as one: with so few matches they cannot be the unit yet);
- --hours are over, a file `stop` lies in the folder, or it is told to (TERM).

However it ends, advice is switched off for everybody, the recordings are closed and the service is stopped.
Exit code 0: N matches are in and verdict.json holds the result; 3: ended early.
"""
import argparse
import json
import os
import signal
import subprocess
import sys
import time

from paired import ctl, field, match_state

HERE = os.path.dirname(os.path.abspath(__file__))
RECORD_MINUTES, RECORD_MB = "360", "4096"      # The most the client's recorder takes; a file that ends is followed by the next.


def refused_more(verdict):
    """Advised presses refused more often than own ones by more than two standard errors, presses as the unit."""
    r = verdict.get("refused")
    if not r:
        return False
    error = sum(p * (1 - p) / n for p, n in zip((r["without"], r["advised"]), r["presses"])) ** 0.5
    return r["more"] > 2 * error


class Run:
    def __init__(self, names, folder, recordings, matches, judge, service_alive, hours=12.0, gate=2, ctl=ctl, clock=time.monotonic,
                 sleep=time.sleep, poll=15.0):
        self.names, self.folder, self.recordings, self.matches, self.judge = names, folder, recordings, matches, judge
        self.service_alive, self.hours, self.gate, self.ctl = service_alive, hours, gate, ctl
        self.clock, self.sleep, self.poll, self.stopped, self.files = clock, sleep, poll, None, dict.fromkeys(names, 0)

    def log(self, **event):
        event["wall"] = time.strftime("%Y-%m-%d %H:%M:%S")
        with open(os.path.join(self.folder, "run.jsonl"), "a") as f:
            f.write(json.dumps(event) + "\n")

    def record(self, name):
        self.files[name] += 1
        path = os.path.join(self.recordings, f"r{self.files[name]}", name + ".wbrec")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self.ctl(name, "record", path, RECORD_MINUTES, RECORD_MB)

    def check(self):
        """The reason to stop now, or None. Follows up a recording that has reached its time."""
        if not self.service_alive():
            return "the service is gone"
        if os.path.exists(os.path.join(self.folder, "stop")):
            return "told to by the file stop"
        for n in self.names:
            errors = field(self.ctl(n, "brain"), "lua_errors")
            if errors is not None and int(errors) > self.errors[n]:
                return f"{n}: lua_errors {errors}"
            if field(self.ctl(n, "record"), "recording") == "no":
                self.record(n)
                self.log(event="next recording", name=n, file=self.files[n])
        return None

    def run(self):
        began, gated, was = self.clock(), False, {}
        self.errors = {n: int(field(self.ctl(n, "brain"), "lua_errors") or 0) for n in self.names}
        self.log(event="begin", names=self.names, matches=self.matches, level={n: field(self.ctl(n, "status"), "level") for n in self.names})
        got = {}
        try:
            for n in self.names:
                self.record(n)
            for n in self.names:
                self.ctl(n, "brain", "input", "advice", os.path.join(self.folder, "advice.sock"))
            while not self.stopped:
                if self.clock() - began > self.hours * 3600:
                    self.stopped = "hours"
                    break
                self.sleep(self.poll)
                ended = answered = False
                for n in self.names:
                    said = self.ctl(n, "bg")
                    answered |= bool(said)
                    now = match_state(said)
                    ended |= n in was and was[n][0] and (not now[0] or now[1] < was[n][1])
                    was[n] = now
                self.stopped = self.stopped or (None if answered else "nobody answers") or self.check()
                if self.stopped or not ended:
                    continue
                self.sleep(60)                           # The recorders write in chunks: the last scoreboard is in the next one.
                fresh = self.judge()
                if fresh is None or fresh.get("matches", 0) == got.get("matches", 0):
                    continue
                got = fresh
                self.log(event="matches", so_far=got["matches"], level={n: field(self.ctl(n, "status"), "level") for n in self.names})
                if not gated and got["matches"] >= self.gate:
                    gated = True
                    self.log(event="gate", refused=got.get("refused"))
                    if refused_more(got):
                        self.stopped = "advised presses are refused more often"
                if got["matches"] >= self.matches:
                    self.stopped = self.stopped or "matches"
        finally:
            for n in self.names:
                self.ctl(n, "brain", "input", "advice", "off")
            for n in self.names:
                self.ctl(n, "record", "stop")
            self.log(event="end", why=self.stopped or "interrupted", matches=got.get("matches", 0),
                     advice={n: field(self.ctl(n, "brain"), "advice") or "off" for n in self.names})
        return self.stopped


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for a in ("folder", "recordings", "policy", "dbc"):
        ap.add_argument(a)
    ap.add_argument("--names", required=True), ap.add_argument("--matches", type=int, required=True)
    ap.add_argument("--refusal"), ap.add_argument("--lean"), ap.add_argument("--seed", default="1"), ap.add_argument("--draw", type=float, default=0)
    ap.add_argument("--hours", type=float, default=12), ap.add_argument("--gate", type=int, default=2), ap.add_argument("--quiet", action="store_true"), ap.add_argument("--lead", action="store_true")
    args = ap.parse_args()
    os.makedirs(args.folder), os.makedirs(args.recordings)         # Both new: one run, one folder.
    names = open(args.names).read().split()
    sock, choices, result = (os.path.join(args.folder, x) for x in ("advice.sock", "choices", "verdict.json"))
    env = dict(os.environ, CUDA_VISIBLE_DEVICES="", OMP_NUM_THREADS="2")
    more = [x for k in ("refusal", "lean") if getattr(args, k) for x in ("--" + k, getattr(args, k))] + ["--quiet"] * args.quiet + ["--lead"] * args.lead
    service = subprocess.Popen([sys.executable, "-B", os.path.join(HERE, "serve.py"), args.policy, args.dbc, sock, "--minutes", str(args.hours * 60 + 30),
                                "--idle", "1800", "--arms", args.seed, "--log", choices, "--draw", str(args.draw), *more],
                               stdout=open(os.path.join(args.folder, "serve.log"), "w"), stderr=subprocess.STDOUT, env=env)

    def judge(limit=args.matches):
        done = subprocess.run([sys.executable, "-B", os.path.join(HERE, "verdict.py"), args.recordings, choices, "--json", result, "--matches", str(limit)],
                              capture_output=True, text=True, env=env)
        if done.returncode:
            run.log(event="verdict failed", error=done.stderr[-500:])
            return None
        return json.load(open(result))

    run = Run(names, args.folder, args.recordings, args.matches, judge, lambda: service.poll() is None and os.path.exists(sock), args.hours, args.gate)
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: setattr(run, "stopped", run.stopped or "told to"))
    try:
        while not os.path.exists(sock):
            if service.poll() is not None:
                raise SystemExit("the service did not start: see serve.log")
            time.sleep(1)
        why = run.run()
        judge()
    finally:
        service.terminate()
        service.wait()
    raise SystemExit(0 if why == "matches" else 3)


if __name__ == "__main__":
    main()
