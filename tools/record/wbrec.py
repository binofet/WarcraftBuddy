#!/usr/bin/env python3
"""Reads a recording made with `wb ctl <name> record <file>` into numpy arrays.

    rec = wbrec.load("/path/run.wbrec")
    rec.obs["health"]            one row per brain tick, fields as in src/brain/contract.h
    rec.obs["units"]["distance"] (ticks, 24)
    rec.senses["spells"]         the spellbook: cooldowns, last press, launch and refusal
    rec.actions                  every action asked for; "tick" is the row of rec.obs it followed
    rec.presses                  every change in what is known of a press
    rec.final_presses()          one row per press: how it ended
    rec.combat, rec.deaths, rec.scores, rec.policies, rec.header, rec.end

    wbrec.py <file> ...          prints what each holds

numpy is the only dependency. The format is described in docs/recording.md.
"""
import struct
import sys
import zlib

import numpy as np

CONTRACT, SENSES = 8, 1
UNITS, SPELLS, FULL_AURAS, STATES = 24, 64, 12, 96


def _t(*fields):
    return np.dtype([f if len(f) == 2 else (f[0], f[1], f[2]) for f in fields])


AURA = _t(("spell", "<u4"), ("remaining", "<f4"), ("stacks", "u1"), ("harmful", "u1"), ("mine", "u1"), ("_", "u1"))
BAR = _t(("spell", "<u4"), ("cooldown", "<f4"), ("cost", "<u4"), ("cast_time", "<f4"), ("range", "<f4"),
         ("range_friend", "<f4"), ("known", "u1"), ("power_type", "u1"), ("has_data", "u1"), ("_", "u1"))
LOOT = _t(("guid", "<u8"), ("id", "<u4"), ("gold", "<u4"), ("age", "<f4"), ("stage", "u1"), ("items_taken", "u1"),
          ("items_left", "u1"), ("error", "u1"))
PRESS_SLOT = _t(("id", "<u8"), ("spell", "<u4"), ("tag", "<u4"), ("age", "<f4"), ("stage", "u1"),
                ("fail_reason", "u1"), ("interrupted", "u1"), ("_", "u1"))
CORPSE = _t(("x", "<f4"), ("y", "<f4"), ("z", "<f4"), ("distance", "<f4"), ("wait", "<f4"), ("known", "u1"),
            ("same_map", "u1"), ("_", "u1", 2))
ERRAND = _t(("guid", "<u8"), ("id", "<u4"), ("arg", "<u4"), ("count", "<u4"), ("code", "<u4"), ("age", "<f4"),
            ("kind", "u1"), ("stage", "u1"), ("_", "u1", 2))
OBJECTIVE = _t(("target", "<u4"), ("have", "<u2"), ("need", "<u2"), ("kind", "u1"), ("_", "u1", 3))
QUEST = _t(("id", "<u4"), ("complete", "u1"), ("failed", "u1"), ("known", "u1"), ("_", "u1"),
           ("objectives", OBJECTIVE, 6))
ITEM = _t(("guid", "<u8"), ("entry", "<u4"), ("sell_price", "<u4"), ("use_spell", "<u4"), ("count", "<u2"),
          ("bag", "u1"), ("slot", "u1"), ("worn", "u1"), ("inventory_type", "u1"), ("quality", "u1"),
          ("damaged", "u1"), ("required_level", "u1"), ("known", "u1"), ("durability", "u1"), ("max_durability", "u1"))
BATTLEFIELD = _t(("type", "<u4"), ("map", "<u4"), ("time_ms", "<u4"), ("status", "u1"), ("team", "u1"), ("_", "<u2"))
OBJECT = _t(("guid", "<u8"), ("entry", "<u4"), ("x", "<f4"), ("y", "<f4"), ("z", "<f4"), ("distance", "<f4"),
            ("type", "u1"), ("ready", "u1"), ("marked", "u1"), ("_", "u1"))
UNIT = _t(("guid", "<u8"), ("target", "<u8"), ("entry", "<u4"), ("health", "<u4"), ("max_health", "<u4"),
          ("power", "<u4"), ("max_power", "<u4"), ("unit_flags", "<u4"), ("npc_flags", "<u4"),
          ("dynamic_flags", "<u4"), ("faction", "<u4"), ("casting_spell", "<u4"), ("cast_remaining", "<f4"),
          ("x", "<f4"), ("y", "<f4"), ("z", "<f4"), ("distance", "<f4"), ("bearing", "<f4"), ("orientation", "<f4"),
          ("combat_reach", "<f4"), ("level", "u1"), ("is_player", "u1"), ("power_type", "u1"), ("moving", "u1"),
          ("unit_class", "u1"), ("race", "u1"), ("targeting_me", "u1"), ("in_party", "u1"), ("quest_status", "u1"),
          ("hostile", "u1"), ("in_sight", "u1"), ("_", "u1", 5), ("auras", AURA, 4))  # in_sight: 1 clear, 2 blocked, 0 unknown
MEMBER = _t(("guid", "<u8"), ("health", "<u4"), ("max_health", "<u4"), ("power", "<u4"), ("max_power", "<u4"),
            ("x", "<f4"), ("y", "<f4"), ("z", "<f4"), ("distance", "<f4"), ("online", "u1"), ("in_view", "u1"),
            ("dead", "u1"), ("power_type", "u1"), ("level", "u1"), ("unit_slot", "u1"), ("is_leader", "u1"),
            ("has_position", "u1"), ("name", "S16"))
OBSERVATION = _t(
    ("magic", "<u4"), ("version", "<u2"), ("unit_count", "<u2"), ("size", "<u4"), ("map", "<u4"), ("tick", "<u8"),
    ("time_ms", "<u8"), ("guid", "<u8"), ("attack_target", "<u8"), ("party_leader", "<u8"), ("x", "<f4"),
    ("y", "<f4"), ("z", "<f4"), ("orientation", "<f4"), ("health", "<u4"), ("max_health", "<u4"), ("power", "<u4"),
    ("max_power", "<u4"), ("casting_spell", "<u4"), ("cast_remaining", "<f4"), ("move_remaining", "<f4"),
    ("run_speed", "<f4"), ("level", "u1"), ("unit_class", "u1"), ("race", "u1"), ("power_type", "u1"),
    ("moving", "u1"), ("attacking", "u1"), ("rooted", "u1"), ("in_combat", "u1"), ("dead", "u1"),
    ("party_count", "u1"), ("is_leader", "u1"), ("pending_invite", "u1"), ("money", "<u4"), ("base_mana", "<u4"),
    ("quest_count", "u1"), ("item_count", "u1"), ("free_slots", "u1"), ("ghost", "u1"), ("bar", BAR, 12),
    ("presses", PRESS_SLOT, 4), ("loot", LOOT), ("corpse", CORPSE), ("battlefields", BATTLEFIELD, 3),
    ("errands", ERRAND, 4), ("quests", QUEST, 12), ("items", ITEM, 64), ("objects", OBJECT, 16), ("auras", AURA, 16),
    ("party", MEMBER, 4), ("units", UNIT, UNITS))
SPELL = _t(("spell", "<u4"), ("cooldown", "<f4"), ("since_press", "<f4"), ("since_launch", "<f4"),
           ("since_fail", "<f4"), ("cost", "<u4"), ("cast_ms", "<u2"), ("range", "u1"), ("fail_reason", "u1"),
           ("power_type", "u1"), ("_", "u1", 3))
STATE = _t(("id", "<u4"), ("value", "<i4"))
SENSE = _t(("magic", "<u4"), ("version", "<u2"), ("spell_count", "u1"), ("state_count", "u1"), ("size", "<u4"),
           ("channel_spell", "<u4"), ("combo_target", "<u8"), ("pet", "<u8"), ("combo_points", "u1"),
           ("mounted", "u1"), ("_", "u1", 6), ("spells", SPELL, SPELLS),
           ("unit_auras", AURA, (UNITS, FULL_AURAS)), ("states", STATE, STATES))
FRAME = _t(("obs", OBSERVATION), ("senses", SENSE))
ACTION = _t(("kind", "u1"), ("flags", "u1"), ("_", "<u2"), ("tag", "<u4"), ("spell", "<u4"), ("param", "<f4"),
            ("guid", "<u8"), ("x", "<f4"), ("y", "<f4"), ("z", "<f4"), ("_2", "<u4"), ("target", "<u8"),
            ("result", "<u8"), ("origin", "u1"), ("_3", "u1", 7))
PRESS = _t(("id", "<u8"), ("spell", "<u4"), ("tag", "<u4"), ("target", "<u8"), ("pressed_ms", "<u8"),
           ("resolved_ms", "<u8"), ("cast_time_ms", "<u4"), ("yards", "<f4"), ("facing", "<f4"), ("angle", "<f4"),
           ("stage", "u1"), ("fail_reason", "u1"), ("interrupted", "u1"), ("hits", "u1"), ("misses", "u1"),
           ("item_error", "u1"), ("_", "u1", 2))
COMBAT = _t(("source", "<u8"), ("target", "<u8"), ("spell", "<u4"), ("amount", "<u4"), ("over", "<u4"),
            ("kind", "u1"), ("who", "u1"), ("_", "u1", 2))
DEATH = _t(("guid", "<u8"), ("player", "u1"), ("ourselves", "u1"), ("_", "u1", 6))
assert (OBSERVATION.itemsize, UNIT.itemsize, SENSE.itemsize, ACTION.itemsize, PRESS.itemsize, COMBAT.itemsize) == \
       (8400, 152, 6312, 64, 64, 32)

T_TICK, T_ACTION, T_PRESS, T_COMBAT, T_DEATH, T_SCORE, T_POLICY, T_END = range(1, 9)
STAGES = ("not_sent", "sent", "started", "launched", "failed", "unknown")
IN_TICK, BETWEEN_TICKS, BY_HAND = 0, 1, 2
# Action kinds a combat policy uses; the rest are in contract.h.
MOVE_TO, APPROACH, STOP, FACE, FACE_UNIT, CAST, CANCEL_CAST, ATTACK, STOP_ATTACK = range(1, 10)
RECORD = struct.Struct("<HHIQ")


def _with(dtype, *extra):
    return np.dtype(dtype.descr + list(extra))


class Recording:
    def final_presses(self):
        """One row per press: the last thing known of it."""
        if not len(self.presses):
            return self.presses
        backwards = self.presses[::-1]
        _, first = np.unique(backwards["id"], return_index=True)
        return backwards[first]


def _chunks(data, at):
    """Whole chunks only: a file still being written, or cut short, ends before its last one."""
    while at + 12 <= len(data):
        magic, raw, packed = struct.unpack_from("<III", data, at)
        if magic != 0x4B4E4843:
            raise ValueError(f"damaged recording: no chunk at byte {at}")
        if at + 12 + packed > len(data):
            return
        chunk = zlib.decompress(data[at + 12:at + 12 + packed])
        if len(chunk) != raw:
            raise ValueError(f"damaged recording: chunk at byte {at}")
        yield chunk
        at += 12 + packed


def _scores(payload, time_ms):
    ended, winner, rows = struct.unpack_from("<BBH", payload)
    at, players = 4, []
    for _ in range(rows):
        row = struct.unpack_from("<Q7I", payload, at)
        at += 36
        players.append(dict(zip(("guid", "killing_blows", "honorable_kills", "deaths", "honor", "damage", "healing"), row),
                            objectives=struct.unpack_from(f"<{row[7]}I", payload, at)))
        at += 4 * row[7]
    return dict(time_ms=time_ms, ended=bool(ended), winner=("horde", "alliance", "none")[min(winner, 2)] if ended else None, players=players)


def load(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != b"WBREC001":
        raise ValueError(f"{path}: not a wb recording")
    length, = struct.unpack_from("<I", data, 8)
    rec = Recording()
    header = dict(line.split("=", 1) for line in data[12:12 + length].decode().splitlines() if "=" in line)
    rec.header = {k: int(v) if v.isdigit() else v for k, v in header.items()}
    want = dict(contract=CONTRACT, observation_bytes=OBSERVATION.itemsize, senses_version=SENSES,
                senses_bytes=SENSE.itemsize, action_bytes=48)
    for key, value in want.items():
        if rec.header.get(key) != value:
            raise ValueError(f"{path}: {key} is {rec.header.get(key)}, this reader knows {value}")

    words = FRAME.itemsize // 4
    mask_bytes = (words + 7) // 8
    frames, times, tick = [], [], -1
    rows = {T_ACTION: [], T_PRESS: [], T_COMBAT: [], T_DEATH: []}
    rec.why, rec.scores, rec.policies, rec.end = [], [], [], None
    for chunk in _chunks(data, 12 + length):
        frame = np.zeros(words, "<u4")
        at = 0
        while at < len(chunk):
            kind, _, size, time_ms = RECORD.unpack_from(chunk, at)
            at += RECORD.size
            if at + size > len(chunk):
                raise ValueError(f"{path}: damaged record")
            if kind == T_TICK:
                mask = np.unpackbits(np.frombuffer(chunk, "u1", mask_bytes, at), bitorder="little")[:words]
                changed = np.flatnonzero(mask)
                if mask_bytes + 4 * len(changed) != size:
                    raise ValueError(f"{path}: damaged tick")
                frame[changed] = np.frombuffer(chunk, "<u4", len(changed), at + mask_bytes)
                frames.append(frame.tobytes())
                times.append(time_ms)
                tick += 1
            elif kind in rows:
                fixed = {T_ACTION: ACTION, T_PRESS: PRESS, T_COMBAT: COMBAT, T_DEATH: DEATH}[kind].itemsize
                rows[kind].append(chunk[at:at + fixed] + struct.pack("<qQ", tick, time_ms))
                if kind == T_ACTION:
                    rec.why.append(chunk[at + fixed:at + size].decode(errors="replace"))
            elif kind == T_SCORE:
                rec.scores.append(_scores(chunk[at:at + size], time_ms))
            elif kind == T_POLICY:
                rec.policies.append((time_ms, chunk[at:at + size].decode(errors="replace")))
            elif kind == T_END:
                rec.end = chunk[at:at + size].decode(errors="replace")
            at += size
    both = np.frombuffer(b"".join(frames), FRAME)
    rec.obs, rec.senses, rec.time_ms = both["obs"], both["senses"], np.array(times, "u8")
    extra = (("tick", "<i8"), ("time_ms", "<u8"))
    for name, kind, dtype in (("actions", T_ACTION, ACTION), ("presses", T_PRESS, PRESS), ("combat", T_COMBAT, COMBAT),
                              ("deaths", T_DEATH, DEATH)):
        setattr(rec, name, np.frombuffer(b"".join(rows[kind]), _with(dtype, *extra)))
    return rec


def describe(path):
    import os
    rec = load(path)
    h, size, n = rec.header, os.path.getsize(path), max(len(rec.obs), 1)
    seconds = (rec.time_ms[-1] - rec.time_ms[0]) / 1000 if len(rec.obs) else 0
    ends = rec.final_presses()
    print(f"{path}: {h['character']} class {h['class']} level {h['level']}, {len(rec.obs)} ticks in {seconds:.0f} s, "
          f"{size} bytes ({size / n:.0f} a tick), ended: {rec.end or 'cut short or still running'}")
    kinds, counts = np.unique(rec.actions["kind"], return_counts=True)
    print("  actions by kind:", dict(zip(kinds.tolist(), counts.tolist())), "not carried out:", int((rec.actions["result"] == 0).sum()))
    print("  presses:", {STAGES[s]: int((ends["stage"] == s).sum()) for s in np.unique(ends["stage"])})
    did, heal = (rec.combat["who"] & 3) != 0, rec.combat["kind"] == 2
    print(f"  damage done {rec.combat['amount'][did & ~heal].sum()}, healing done {rec.combat['amount'][did & heal].sum()}, "
          f"damage taken {rec.combat['amount'][((rec.combat['who'] & 4) != 0) & ~heal].sum()}, "
          f"own deaths {int(rec.deaths['ourselves'].sum())}, matches ended {sum(s['ended'] for s in rec.scores)}")


if __name__ == "__main__":
    for name in sys.argv[1:]:
        describe(name)
