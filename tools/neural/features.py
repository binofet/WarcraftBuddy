"""Turns recorded or live (Observation, Senses) rows into model inputs.

The same function serves training and inference, so a policy is served on
exactly what it learned from. Spells are known by name, never by id, so ranks
of one spell are one thing.
"""
import os
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "record"))
import wbrec  # noqa: E402

UNITS, SPELLS = wbrec.UNITS, wbrec.SPELLS
NONE = 0                 # Button 0 is "press nothing"; button i + 1 is spell slot i.
SELF = 0                 # Target 0 is ourselves or nobody; target i + 1 is unit slot i.
AURAS_SELF, AURAS_UNIT = 16, 12


class SpellNames:
    """id -> name from the client's Spell.dbc (field 136), and name -> a number for the model."""

    def __init__(self, dbc_dir, names=None):
        with open(os.path.join(dbc_dir, "Spell.dbc"), "rb") as f:
            data = f.read()
        magic, rows, fields, size, _ = struct.unpack_from("<4s4I", data)
        if magic != b"WDBC" or size != fields * 4:
            raise ValueError("not a Spell.dbc")
        table = np.frombuffer(data, "<u4", rows * fields, 20).reshape(rows, fields)
        text = data[20 + rows * size:]
        self.of = {}
        for spell, at in zip(table[:, 0].tolist(), table[:, 136].tolist()):
            self.of[spell] = text[at:text.index(b"\0", at)].decode(errors="replace")
        self.names = names
        self._map = None

    def learn(self, ids):
        """Fixes the vocabulary: every name among these ids. 0 is for no spell, 1 for one not seen in training."""
        self.names = ["", "?"] + sorted({self.of.get(int(i), "?") for i in ids if i} - {"?", ""})
        self._map = None

    def index(self, ids):
        if self._map is None:
            at = {n: i for i, n in enumerate(self.names)}
            self._map = np.zeros(max(self.of) + 2, "i4") + 1
            for spell, name in self.of.items():
                self._map[spell] = at.get(name, 1)
            self._map[0] = 0
        return self._map[np.minimum(ids, len(self._map) - 1)]


def _part(a, b):
    return a / np.maximum(b, 1)


def _since(t, longest):
    """Seconds ago, -1 for never: whether it happened, and how recent it is."""
    seen = t >= 0
    t = np.where(seen, np.minimum(t, longest), longest)
    return [seen.astype("f4"), np.log1p(t) / np.log1p(longest)]


def _stack(columns):
    return np.nan_to_num(np.stack([np.asarray(c, "f4") for c in columns], -1), posinf=0, neginf=0)


def sight_of(u):
    """Line of sight to each unit: ObsUnit.in_sight, 0 unknown, 1 in sight, 2 blocked (0 in every recording made
    before the client filled it)."""
    return u["in_sight"] if "in_sight" in u.dtype.names else u["_"][..., 0]


def build(o, s, names, last_target=None, sight=False):
    """o, s: rows of wbrec.OBSERVATION and wbrec.SENSE.

    sight: give each unit its line of sight (sight_of) as two inputs, in sight and blocked.

    last_target: guid of each row's last cast target. Only a recording knows
    it: a service is not told whom a policy pressed at, so a model to be
    served must be trained without."""
    if last_target is None:
        last_target = np.zeros(len(o), "u8")
    u, q = o["units"], s["spells"]
    n = len(o)
    presses = o["presses"][:, 0]
    pressed = np.where(q["since_press"] >= 0, q["since_press"], 1e9).min(1)
    self_x = [_part(o["health"], o["max_health"]), _part(o["power"], o["max_power"]), np.minimum(o["power"] / 1000, 3),
              o["moving"], o["in_combat"], o["attacking"], o["rooted"], o["casting_spell"] != 0,
              np.minimum(o["cast_remaining"], 5) / 5, np.minimum(o["move_remaining"], 40) / 40, s["combo_points"] / 5,
              s["mounted"], s["channel_spell"] != 0, s["pet"] != 0, o["level"] / 80]
    self_x += _since(np.where(pressed < 1e8, pressed, -1), 10)
    self_x += [o["power_type"] == k for k in (0, 1, 3)]
    self_x += [(presses["stage"] == k) & (presses["id"] != 0) for k in range(6)]
    self_x += _since(np.where(presses["id"] != 0, presses["age"], -1), 10)

    there = np.arange(UNITS)[None] < o["unit_count"][:, None]
    friend = there & (u["hostile"] == 0)
    focus = np.zeros((n, UNITS), "f4")      # How many of our side are on each unit.
    for i in range(UNITS):
        focus[:, i] = (friend & (u["target"] == u["guid"][:, i:i + 1])).sum(1)
    unit_x = [_part(u["health"], u["max_health"]), np.log1p(u["max_health"]) / 12, _part(u["power"], u["max_power"]),
              u["distance"] / 40, u["distance"] <= 5, u["distance"] <= 8, u["distance"] <= 30, np.sin(u["bearing"]),
              np.cos(u["bearing"]), (u["z"] - o["z"][:, None]) / 10, u["hostile"], u["is_player"], u["health"] <= 1,
              u["in_party"], u["targeting_me"], u["guid"] == o["attack_target"][:, None],
              (u["guid"] == last_target[:, None]) & (last_target[:, None] != 0), u["moving"], u["casting_spell"] != 0,
              np.minimum(u["cast_remaining"], 5) / 5, (u["level"].astype("f4") - o["level"][:, None]) / 5,
              np.minimum(focus, 5) / 5, u["npc_flags"] != 0]
    if sight:
        seen = sight_of(u)
        unit_x += [seen == 1, seen == 2]
    known = q["spell"] != 0
    price = np.where(q["cost"] == 0, 0, q["cost"] / np.maximum(o["max_power"][:, None], 1))
    spell_x = [np.minimum(q["cooldown"], 60) / 60, q["cooldown"] == 0, price,
               (q["cost"] == 0) | ((q["cost"] <= o["power"][:, None]) & (q["power_type"] == o["power_type"][:, None])),
               q["cast_ms"] / 3000, q["cast_ms"] == 0, q["range"] / 40]
    spell_x += _since(q["since_press"], 120) + _since(q["since_launch"], 120) + _since(q["since_fail"], 60)

    def auras(a):
        timed = np.where(a["remaining"] < 0, 60, np.minimum(a["remaining"], 60)) / 60
        return names.index(a["spell"]), _stack([a["mine"], a["harmful"], timed, np.minimum(a["stacks"], 10) / 10])

    self_aura, self_aura_x = auras(o["auras"])
    unit_aura, unit_aura_x = auras(s["unit_auras"])
    return dict(self_x=_stack(self_x), cls=o["unit_class"].astype("i4"), self_aura=self_aura, self_aura_x=self_aura_x,
                unit_x=_stack(unit_x), unit_cls=np.where(u["is_player"] != 0, u["unit_class"], 0).astype("i4"),
                unit_mask=there, unit_aura=unit_aura, unit_aura_x=unit_aura_x,
                spell_x=_stack(spell_x), spell_name=names.index(q["spell"]), spell_mask=known)


def in_fight(o, s):
    """The ticks this policy answers for: alive, in the open, an enemy player or creature within 40 yards."""
    u = o["units"]
    there = np.arange(UNITS)[None] < o["unit_count"][:, None]
    enemy = (there & (u["hostile"] != 0) & (u["health"] > 1) & (u["distance"] <= 40)).any(1)
    return (o["health"] > 1) & (o["dead"] == 0) & (o["ghost"] == 0) & (s["mounted"] == 0) & enemy
