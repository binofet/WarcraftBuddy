#!/usr/bin/env python3
"""One inference process that advises any number of characters.

    serve.py <policy.pt> <dbc folder> <socket path> [--minutes 60] [--classes 8] [--idle 300] [--refusal head.pt]
    wb ctl <name> brain input advice <socket path>

It takes every (Observation, Senses) datagram that has arrived, runs one
forward pass over them and answers each with an Advice: the spell the net
would press now if it had to press one, at whom, and how sure it is. When to
press stays with the Lua policy. Out of a fight it advises nothing (spell 0).
With --refusal, a second net that predicts the server's refusal of a press
withholds advice it expects to be refused (spell 0 again; counted as withheld).
It stops by itself after --minutes, or --idle seconds without a datagram, and
prints its counts and timings as it goes.
"""
import argparse
import os
import signal
import socket
import struct
import time

import numpy as np
import torch

import features
import wbrec
from model import Policy, Refusal, sizes

BUS = struct.Struct("<IHHIQ")
BUS_MAGIC, K_OBSERVATION, K_ADVICE = 0x31424257, 40, 42
ADVICE = struct.Struct("<IHHIfQQ")
ADVICE_MAGIC, ADVICE_VERSION = 0x31564441, 1
OBS_MAGIC, SENSES_MAGIC = 0x3153424F, 0x31534E53


class Adviser:
    def __init__(self, path, dbc, classes=(), device=None, refusal=None):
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
        if refusal:
            head = torch.load(refusal, map_location=self.device, weights_only=True)
            if list(head["names"]) != list(saved["names"]) or bool(head.get("sight", False)) != self.sight:
                raise SystemExit("this refusal head was not trained on this policy's inputs")
            self.refusal = Refusal(len(head["names"]), sizes=sizes(self.sight)).to(self.device)
            self.refusal.load_state_dict(head["model"])
            self.refusal.eval()
            self.threshold = float(head["threshold"])

    def warm_up(self):
        """The first passes set up the GPU and are slow; no character should wait for them."""
        for size in (1, 32, 1):
            self.advise(np.zeros(size, wbrec.FRAME), everyone=True)

    @torch.inference_mode()
    def advise(self, frames, everyone=False):
        """(spell, target guid, confidence) for each row; spell 0 for no advice."""
        o, s = frames["obs"], frames["senses"]
        out = [(0, 0, 0.0)] * len(frames)
        want = features.in_fight(o, s) & (s["spells"]["spell"] != 0).any(1)
        if self.classes:
            want &= np.isin(o["unit_class"], self.classes)
        rows = np.arange(len(frames)) if everyone else np.flatnonzero(want)
        if not len(rows):
            return out
        o, s = o[rows], s[rows]
        x = features.build(o, s, self.names, sight=self.sight)
        x = {k: torch.as_tensor(v if v.dtype != np.int32 else v.astype("i8")).to(self.device) for k, v in x.items()}
        buttons, targets = self.net(x)
        sure, slot = buttons[:, 1:].softmax(1).max(1)      # Given that something is pressed.
        at = targets[torch.arange(len(rows)), slot].argmax(1)
        veto = np.zeros(len(rows), bool)
        if self.refusal is not None:
            veto = (self.refusal.refuse(x, slot, at).sigmoid() > self.threshold).cpu().numpy()
            self.withheld += int(veto.sum())
        sure, slot, at = sure.cpu().numpy(), slot.cpu().numpy(), at.cpu().numpy()
        for k, row in enumerate(rows):
            if veto[k]:
                continue
            spell = int(s["spells"]["spell"][k, slot[k]])
            if at[k]:
                guid = int(o["units"]["guid"][k, at[k] - 1])
            else:
                guid = int(o["guid"][k]) if self.names.of.get(spell) in self.at_self else 0
            out[row] = (spell, guid, float(sure[k]))
        return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("policy"), ap.add_argument("dbc"), ap.add_argument("socket")
    ap.add_argument("--minutes", type=float, default=60)
    ap.add_argument("--idle", type=float, default=300)
    ap.add_argument("--classes", default="")
    ap.add_argument("--refusal", help="a refusal head (model.Refusal, with its threshold): advice it expects refused is withheld")
    args = ap.parse_args()
    torch.set_num_threads(2)
    adviser = Adviser(args.policy, args.dbc, [int(c) for c in args.classes.split(",") if c], refusal=args.refusal)
    adviser.warm_up()
    adviser.withheld = 0
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 8 << 20)
    sock.bind(args.socket)       # Fails if the path is taken: never pushes another service off it.
    stop = []
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: stop.append(1))
    began = last = told = time.monotonic()
    seen, passes, advised, bad, unsent, spent, slowest = set(), 0, 0, 0, 0, 0.0, 0.0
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
            for sender, tick, (spell, guid, sure) in zip(senders, frames["obs"]["tick"], adviser.advise(frames)):
                body = ADVICE.pack(ADVICE_MAGIC, ADVICE_VERSION, 0, spell, sure, guid, int(tick))
                try:
                    sock.sendto(BUS.pack(BUS_MAGIC, K_ADVICE, 0, 0, 0) + body, sender)
                    advised += spell != 0
                except OSError:
                    unsent += 1
            seen.update(senders)
            took = time.monotonic() - start
            passes, spent, slowest = passes + 1, spent + took, max(slowest, took)
            if time.monotonic() - told > 60:
                told = time.monotonic()
                print(f"characters {len(seen)} passes {passes} advised {advised} withheld {adviser.withheld} bad {bad} unsent {unsent} "
                      f"mean {1000 * spent / passes:.1f} ms slowest {1000 * slowest:.0f} ms cpu {time.process_time():.0f} s", flush=True)
    finally:
        sock.close()
        os.unlink(args.socket)
        print(f"stopped: characters {len(seen)} passes {passes} advised {advised} withheld {adviser.withheld} bad {bad} unsent {unsent} "
              f"mean {1000 * spent / max(passes, 1):.1f} ms slowest {1000 * slowest:.0f} ms cpu {time.process_time():.0f} s", flush=True)


if __name__ == "__main__":
    main()
