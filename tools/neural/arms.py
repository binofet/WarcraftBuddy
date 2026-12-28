"""Advice on or off for one life at a time, dealt by a coin, and a log of every choice in either arm.

A life and the death after it is the unit: a character comes back with full
health and mana, so nothing the last life spent reaches the next one. A life
begins when a character is first seen alive, comes back from the dead, or is
alive on another map than before. The coin is a hash of the seed, the
character and the life's number, so the same seed deals the same arms again.

In a life without advice the net is asked all the same and what it would have
advised is logged, but the character is answered "nothing" (spell 0).

The folder holds lives.tsv, a line per life dealt, and choices.bin, a CHOICE
per tick the net chose something. Both join a recording by the character's
guid and the observation's tick. Read them with `read`.
"""
import hashlib
import os

import numpy as np

CHOICE = np.dtype([("guid", "<u8"), ("tick", "<u8"), ("time_ms", "<u8"), ("target", "<u8"), ("life", "<u4"), ("spell", "<u4"),
                   ("sure", "<f4"), ("prob", "<f4"), ("on", "u1"), ("withheld", "u1"), ("drawn", "u1"), ("_", "u1", 5)])
LIVES = ("guid", "life", "on", "tick", "time_ms", "map")


def coin(seed, guid, life):
    return hashlib.sha256(f"{seed} {guid} {life}".encode()).digest()[0] & 1


class Arms:
    def __init__(self, seed, folder):
        os.makedirs(folder)              # Fails if it is there: one run, one folder.
        self.seed, self.of = seed, {}    # guid -> [life, on, map, dead at the last tick]
        self.lives = open(os.path.join(folder, "lives.tsv"), "w", buffering=1)
        self.lives.write(f"# seed {seed}\n" + "\t".join(LIVES) + "\n")
        self.choices = open(os.path.join(folder, "choices.bin"), "wb")

    def deal(self, o):
        """Which rows are in a life with advice; a life that begins here is dealt and written down."""
        on = np.zeros(len(o), bool)
        for i, r in enumerate(o):
            guid, where, dead = int(r["guid"]), int(r["map"]), bool(r["dead"] or r["ghost"])
            mine = self.of.setdefault(guid, [0, 0, None, True])
            if not dead and (mine[3] or mine[2] != where):
                mine[0] += 1
                mine[1], mine[2] = coin(self.seed, guid, mine[0]), where
                self.lives.write("\t".join(str(int(x)) for x in (guid, *mine[:2], r["tick"], r["time_ms"], where)) + "\n")
            mine[3] = dead
            on[i] = mine[1]
        return on

    def log(self, o, on, picks):
        """`picks` as Adviser.choose gives them, for the same rows."""
        rows = np.flatnonzero(picks["spell"] != 0)
        out = np.zeros(len(rows), CHOICE)
        for k in ("guid", "tick", "time_ms"):
            out[k] = o[k][rows]
        for k in ("spell", "target", "sure", "prob", "withheld", "drawn"):
            out[k] = picks[k][rows]
        out["life"], out["on"] = [self.of[int(g)][0] for g in out["guid"]], on[rows]
        self.choices.write(out.tobytes())

    def close(self):
        self.lives.close()
        self.choices.close()


def read(folder):
    """(lives, choices): a list of dicts of whole numbers, and an array of CHOICE."""
    with open(os.path.join(folder, "lives.tsv")) as f:
        rows = [line.rstrip("\n").split("\t") for line in f if not line.startswith("#")]
    with open(os.path.join(folder, "choices.bin"), "rb") as f:
        data = f.read()
    whole = len(data) // CHOICE.itemsize * CHOICE.itemsize      # A run that was killed may end inside a record.
    return [dict(zip(rows[0], map(int, r))) for r in rows[1:]], np.frombuffer(data[:whole], CHOICE)
