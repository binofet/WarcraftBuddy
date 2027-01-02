#!/usr/bin/env python3
"""One inference process that advises any number of characters.

    serve.py <policy.pt> <dbc folder> <socket path> [--minutes 60] [--classes 8] [--idle 300] [--refusal head.pt] [--lean lean.json]
             [--quiet [--lead]] [--arms SEED --log <new folder> [--draw SHARE]]
    wb ctl <name> brain input advice <socket path>

It takes every (Observation, Senses) datagram that has arrived, runs one
forward pass over them and answers each with an Advice: the spell the net
would press now if it had to press one, at whom, and how sure it is. When to
press stays with the Lua policy. Out of a fight it advises nothing (spell 0).
With --refusal, a second net that predicts the server's refusal of a press
takes what it expects to be refused off the offer, so that the next choice is advised; with nothing left, nothing
is advised (spell 0 again; counted as withheld). And only what a class's own policy presses is offered to it.
With --lean, the net's odds are pushed towards the choices that paid (lean.py).
With --quiet, a tick on which the net thinks it likelier that nothing is pressed than that its choice is gets no advice
(spell 0; counted as silent). In 60 matches of 1 Jan 2027 the Lua pressed on 7% of its ticks in a fight; the net's own
answer was "a spell" on 79% of those and on 1.4% of the others, and without this it named a spell on every one.
With --lead as well, in a fight every answer without a spell says "wait" (spell 0 with confidence 1), and a policy that
honours it (class.lua) presses nothing of its rotation: the net then decides when as well as what, a tick late. Outside
a fight, and in a life without advice, it says nothing as before. Why: with --quiet alone 83% of 15,947 pieces of advice
arrived inside the global cooldown of a press the Lua had just made itself (1 Jan 2027, 45 matches), and 0.8 a life were pressed.
With --arms, advice is on or off for one life at a time by a coin, and every
choice of either arm is logged (arms.py). With --draw as well, that share of the
choices in lives with advice is drawn from the net's own odds instead of being
its first choice, and the log holds how likely each choice was.
It stops by itself after --minutes, or --idle seconds without a datagram, and
prints its counts and timings as it goes.
"""
import argparse
import json
import os
import signal
import socket
import struct
import time

import numpy as np
import torch

import arms
import features
import wbrec
from model import Policy, Refusal, sizes

BUS = struct.Struct("<IHHIQ")
BUS_MAGIC, K_OBSERVATION, K_ADVICE = 0x31424257, 40, 42
ADVICE = struct.Struct("<IHHIfQQ")
ADVICE_MAGIC, ADVICE_VERSION = 0x31564441, 1
OBS_MAGIC, SENSES_MAGIC = 0x3153424F, 0x31534E53
# What the net chose for a character: spell 0 for nothing; `prob` is how likely this spell was to be chosen
# (1 unless some are drawn), `withheld` that the refusal head let nothing through, `drawn` that it was drawn.
PICK = np.dtype([("spell", "<u4"), ("target", "<u8"), ("sure", "<f4"), ("prob", "<f4"), ("withheld", "?"), ("drawn", "?"), ("wait", "?")])


class Adviser:
    def __init__(self, path, dbc, classes=(), device=None, refusal=None, lean=None, quiet=False, lead=False):
        self.device = device or ("cuda:0" if torch.cuda.is_available() else "cpu")
        saved = torch.load(path, map_location=self.device, weights_only=True)
        if saved["contract"] != wbrec.CONTRACT or saved["senses"] != wbrec.SENSES or saved["last_target"]:
            raise SystemExit("this policy was not trained on what a service is sent")
        self.names = features.SpellNames(dbc, saved["names"])
        self.sight = bool(saved.get("sight", False))
        self.net = Policy(len(saved["names"]), sizes=sizes(self.sight)).to(self.device)
        self.net.load_state_dict(saved["model"])
        self.net.eval()
        self.at_self = set(saved["at_self"])
        self.classes = list(classes or saved["classes"])
        self.refusal, self.withheld = None, 0
        self.quiet, self.silent, self.lead = quiet, 0, lead
        if refusal:
            head = torch.load(refusal, map_location=self.device, weights_only=True)
            if list(head["names"]) != list(saved["names"]) or bool(head.get("sight", False)) != self.sight:
                raise SystemExit("this refusal head was not trained on this policy's inputs")
            self.refusal = Refusal(len(head["names"]), sizes=sizes(self.sight)).to(self.device)
            self.refusal.load_state_dict(head["model"])
            self.refusal.eval()
            self.threshold, self.thresholds = float(head["threshold"]), {int(c): float(t) for c, t in head.get("thresholds", {}).items()}

        self.offer = None
        if refusal and "pressed" in head:              # Which abilities a class's own policy uses; no other is offered.
            self.offer = torch.zeros(16, len(saved["names"]), dtype=torch.bool, device=self.device)
            for c, of in head["pressed"].items():
                self.offer[int(c)] = torch.tensor([n in of for n in saved["names"]], device=self.device)
        self.push = None
        if lean:                                       # Added to the logarithm of each choice's odds, by class and ability.
            self.push = torch.zeros(16, len(saved["names"]), device=self.device)
            at = {n: i for i, n in enumerate(saved["names"])}
            for c, of in json.load(open(lean))["push"].items():
                for name, much in of.items():
                    self.push[int(c), at[name]] = much

    def warm_up(self):
        """The first passes set up the GPU and are slow; no character should wait for them."""
        for size in (1, 32, 1):
            self.advise(np.zeros(size, wbrec.FRAME), everyone=True)

    def advise(self, frames, everyone=False):
        """(spell, target guid, confidence) for each row; spell 0 for no advice."""
        return self.answers(self.choose(frames, everyone))

    def answers(self, picks, on=None):
        """What is sent for `picks`: nothing where it is withheld, or where `on` is given and says no. A service that
        leads says "wait" (spell 0, sure of it) where it has no spell to name in a fight, and nothing to those it does not lead."""
        say = ~picks["withheld"] if on is None else ~picks["withheld"] & on
        wait = picks["wait"] if on is None else picks["wait"] & on
        if wait.any():
            return [(int(p["spell"]), int(p["target"]), float(p["sure"])) if yes else (0, 0, 1.0 if hold else 0.0)
                    for p, yes, hold in zip(picks, say, wait)]
        return [(int(p["spell"]), int(p["target"]), float(p["sure"])) if yes else (0, 0, 0.0) for p, yes in zip(picks, say)]

    @torch.inference_mode()
    def odds(self, o, s, every=False):
        """The odds of each spell slot given that something is pressed, each slot's target, and with `every` whether
        the refusal head withholds each. Without, the last is what the head needs to be asked about one of them."""
        x = features.build(o, s, self.names, sight=self.sight)
        x = {k: torch.as_tensor(v if v.dtype != np.int32 else v.astype("i8")).to(self.device) for k, v in x.items()}
        buttons, targets = self.net(x)
        nothing, buttons = buttons[:, 0], buttons[:, 1:]
        if self.push is not None:
            buttons = buttons + self.push[x["cls"][:, None], x["spell_name"]]
        if self.offer is not None:
            buttons = buttons.masked_fill(~self.offer[x["cls"][:, None], x["spell_name"]], -torch.inf)
        odds = buttons.softmax(1).nan_to_num(0)            # All 0: nothing in this book is on offer.
        # The odds an ability must have to be likelier than the net's own answer "nothing is pressed now".
        x["floor"] = (nothing - buttons.logsumexp(1)).exp().nan_to_num(torch.inf)
        at = targets.argmax(2)
        if not every:
            return odds, at, x
        veto = torch.zeros_like(odds, dtype=torch.bool)
        if self.refusal is not None:
            veto = (self.refusal.refuse_each(x, at).sigmoid() > self.limit(x)) & x["spell_mask"]
        return odds.cpu().numpy(), at.cpu().numpy(), veto.cpu().numpy()

    def limit(self, x):
        """The odds of a refusal above which a row's abilities are not offered: its class's, or the one for all."""
        each = torch.full((16,), self.threshold, device=self.device)
        for c, t in self.thresholds.items():
            each[c] = t
        return each[x["cls"]][:, None]

    @torch.inference_mode()
    def choose(self, frames, everyone=False, draw=None):
        """A PICK for each row. `draw`: per row, the share of choices to draw from the net's odds."""
        o, s = frames["obs"], frames["senses"]
        out = np.zeros(len(frames), PICK)
        want = features.in_fight(o, s) & (s["spells"]["spell"] != 0).any(1)
        if self.classes:
            want &= np.isin(o["unit_class"], self.classes)
        rows = np.arange(len(frames)) if everyone else np.flatnonzero(want)
        if not len(rows):
            return out
        o, s = o[rows], s[rows]
        odds, targets, x = self.odds(o, s)
        asked = odds
        if self.refusal is not None:                       # What the head expects refused is not on offer: the next choice is.
            veto = (self.refusal.refuse_each(x, targets).sigmoid() > self.limit(x)) & x["spell_mask"]
            odds = odds.masked_fill(veto, 0)
            odds = odds / odds.sum(1, keepdim=True).clamp_min(1e-30)
        some = odds.sum(1) > 0
        odds = torch.where(some[:, None], odds, 1.0)       # Drawn from all the same, and withheld below.
        first = slot = odds.argmax(1)
        share = torch.zeros(len(rows), device=self.device) if draw is None else torch.as_tensor(draw[rows], dtype=odds.dtype, device=self.device)
        drawn = torch.rand(len(rows), device=self.device) < share
        if drawn.any():
            slot = torch.where(drawn, torch.multinomial(odds, 1).squeeze(1), first)
        sure = odds.gather(1, slot[:, None]).squeeze(1)
        prob = share * sure + (1 - share) * (slot == first)
        at = targets[torch.arange(len(rows)), slot]
        veto = np.zeros(len(rows), bool)
        if self.refusal is not None:
            veto = ~some.cpu().numpy()                     # Nothing in the book that the head lets through.
            self.withheld += int(veto.sum())
        if self.quiet:                                     # The net itself thinks a wait likelier than this choice: no advice.
            hush = (asked.gather(1, slot[:, None]).squeeze(1) <= x["floor"]).cpu().numpy() & ~veto
            self.silent += int(hush.sum())
            veto = veto | hush
        sure, prob, drawn, slot, at = (v.cpu().numpy() for v in (sure, prob, drawn, slot, at))
        for k, row in enumerate(rows):
            spell = int(s["spells"]["spell"][k, slot[k]])
            if at[k]:
                guid = int(o["units"]["guid"][k, at[k] - 1])
            else:
                guid = int(o["guid"][k]) if self.names.of.get(spell) in self.at_self else 0
            out[row] = (spell, guid, sure[k], prob[k], veto[k], drawn[k], self.lead and veto[k])
        return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("policy"), ap.add_argument("dbc"), ap.add_argument("socket")
    ap.add_argument("--minutes", type=float, default=60)
    ap.add_argument("--idle", type=float, default=300)
    ap.add_argument("--classes", default="")
    ap.add_argument("--refusal", help="a refusal head (model.Refusal, with its threshold): what it expects refused is not offered")
    ap.add_argument("--lean", help="lean.py's push on the odds")
    ap.add_argument("--quiet", action="store_true", help="no advice on a tick where the net thinks it likelier that nothing is pressed")
    ap.add_argument("--lead", action="store_true", help="with --quiet: in a fight, where it names no spell it says to wait (a policy that honours it presses nothing)")
    ap.add_argument("--arms", metavar="SEED", help="advice on or off per life by a coin of this seed; needs --log")
    ap.add_argument("--log", help="a new folder for the lives dealt and every choice; needs --arms")
    ap.add_argument("--draw", type=float, default=0, metavar="SHARE", help="the share of choices drawn from the net's odds in lives with advice")
    args = ap.parse_args()
    if (args.arms is None) != (args.log is None) or (args.draw and args.arms is None) or not 0 <= args.draw <= 1:
        ap.error("--arms and --log go together, and --draw is a share (0 to 1) that needs both")
    if args.lead and not args.quiet:
        ap.error("--lead needs --quiet: without the net's own \"nothing\" it would never say to wait of itself")
    torch.set_num_threads(2)
    adviser = Adviser(args.policy, args.dbc, [int(c) for c in args.classes.split(",") if c], refusal=args.refusal, lean=args.lean, quiet=args.quiet, lead=args.lead)
    adviser.warm_up()
    adviser.withheld = adviser.silent = 0
    dealt = arms.Arms(args.arms, args.log) if args.arms is not None else None
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 8 << 20)
    sock.bind(args.socket)       # Fails if the path is taken: never pushes another service off it.
    stop = []
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: stop.append(1))
    began = last = told = time.monotonic()
    seen, passes, advised, waits, bad, unsent, spent, slowest = set(), 0, 0, 0, 0, 0, 0.0, 0.0
    print("ready", flush=True)
    try:
        while not stop and time.monotonic() - began < args.minutes * 60 and time.monotonic() - last < args.idle:
            sock.settimeout(1.0)
            try:
                got = [sock.recvfrom(65536)]
            except (TimeoutError, InterruptedError):
                continue
            time.sleep(0.002)            # Characters of one process tick together: let the rest of them arrive.
            sock.setblocking(False)
            while len(got) < 512:
                try:
                    got.append(sock.recvfrom(65536))
                except BlockingIOError:
                    break
            start = last = time.monotonic()
            newest = {}
            for data, sender in got:
                if len(data) != BUS.size + wbrec.FRAME.itemsize or not sender:
                    bad += 1
                    continue
                magic, kind, _, _, _ = BUS.unpack_from(data)
                if magic != BUS_MAGIC or kind != K_OBSERVATION:
                    bad += 1
                    continue
                newest[sender] = data[BUS.size:]          # A second tick from one character replaces its first.
            if not newest:
                continue
            frames = np.frombuffer(b"".join(newest.values()), wbrec.FRAME)
            good = (frames["obs"]["magic"] == OBS_MAGIC) & (frames["obs"]["version"] == wbrec.CONTRACT) & \
                   (frames["senses"]["magic"] == SENSES_MAGIC) & (frames["senses"]["version"] == wbrec.SENSES)
            bad += int((~good).sum())
            senders = [x for x, ok in zip(newest, good) if ok]
            frames = frames[good]
            if dealt:
                on = dealt.deal(frames["obs"])
                picks = adviser.choose(frames, draw=on * args.draw)
                dealt.log(frames["obs"], on, picks)
                said = adviser.answers(picks, on)
            else:
                said = adviser.advise(frames)
            for sender, tick, (spell, guid, sure) in zip(senders, frames["obs"]["tick"], said):
                body = ADVICE.pack(ADVICE_MAGIC, ADVICE_VERSION, 0, spell, sure, guid, int(tick))
                try:
                    sock.sendto(BUS.pack(BUS_MAGIC, K_ADVICE, 0, 0, 0) + body, sender)
                    advised += spell != 0
                    waits += spell == 0 and sure > 0
                except OSError:
                    unsent += 1
            seen.update(senders)
            took = time.monotonic() - start
            passes, spent, slowest = passes + 1, spent + took, max(slowest, took)
            if time.monotonic() - told > 60:
                told = time.monotonic()
                print(f"characters {len(seen)} passes {passes} advised {advised} waits {waits} withheld {adviser.withheld} silent {adviser.silent} bad {bad} unsent {unsent} "
                      f"mean {1000 * spent / passes:.1f} ms slowest {1000 * slowest:.0f} ms cpu {time.process_time():.0f} s", flush=True)
    finally:
        if dealt:
            dealt.close()
        sock.close()
        os.unlink(args.socket)
        print(f"stopped: characters {len(seen)} passes {passes} advised {advised} waits {waits} withheld {adviser.withheld} silent {adviser.silent} bad {bad} unsent {unsent} "
              f"mean {1000 * spent / max(passes, 1):.1f} ms slowest {1000 * slowest:.0f} ms cpu {time.process_time():.0f} s", flush=True)


if __name__ == "__main__":
    main()
