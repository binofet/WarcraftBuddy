"""What a character of ours sees this moment, from its spectator stream (src/spectator/spectator.h): everybody in view with place, facing,
looks and what they wear. Only listens, as the stream's own cameras do."""
import math
import os
from pathlib import Path
import socket
import struct
import subprocess
import tempfile
import time

REPO = Path(__file__).resolve().parent.parent.parent
BUS, BATCH = 0x31424257, 0x31435053                                 # "WBB1", "SPC1"
BEGIN, END, ENTITY, MOVE, VALUES, AURAS, CAST, COMBAT, DESTROY, CLEAR = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
CREATURE, PLAYER = 3, 4
# Places in an entity's fields, as src/game/update_fields.h counts them; the worn things others see are from the same client's list.
ENTRY, SCALE, TARGET, RACE_CLASS, HEALTH, LEVEL, HELD, DISPLAY, OWN_DISPLAY, MOUNT, STATE, SKIN, BEARD, GENDER, WORN = 3, 4, 0x12, 0x17, 0x18, 0x36, 0x38, 0x43, 0x44, 0x45, 0x4F, 0x99, 0x9A, 0x9B, 0x11B
CHANNELS = 0x16                                 # the spell it holds
FLAGS, FLAGS_2, STUNNED, NO_TURNING = 0x3B, 0x3C, 0x40000, 0x8000
STEPPING = 0xFF                                 # of the move flags: forward, back, to a side, turning (moveflag in src/game)
PLACES = {0: "head", 2: "shoulders", 4: "chest", 5: "waist", 6: "legs", 7: "feet", 8: "wrists", 9: "hands", 14: "back", 15: "main_hand", 16: "off_hand", 17: "ranged"}


def ask(*words):
    program = os.environ.get("WB") or str(REPO / "build/wb")
    return subprocess.run([program, *words], capture_output=True, text=True, check=True).stdout


class Being:
    """Somebody or something in view."""
    def __init__(self, kind):
        self.kind, self.fields, self.at, self.facing, self.path = kind, {}, None, 0, None
        self.steps, self.walked, self.walks = 0, False, False              # how often it was told anew where it is; whether it was on foot before that, and is now
        self.flags, self.when = 0, 0            # its move flags, and when they and its place were told
        self.casting, self.acts = None, []      # (spell, until when); what it did since somebody last took note: ("blow", with the left), ("spell", number) or ("struck", by what spell)
        self.auras = frozenset()                # the spells on it

    def place(self, now):
        """Where it is, and which way it looks, at a time of the stream's clock; on its way that is some way along its path."""
        if not self.path:
            return self.at, self.facing
        begin, long, points = self.path
        steps = [math.dist(a, b) for a, b in zip(points, points[1:])]
        left = sum(steps) * min(1, max(0, (now - begin) / long)) if long else sum(steps)
        for (a, b), step in zip(zip(points, points[1:]), steps):
            if step and left <= step:
                return tuple(p + (q - p) * left / step for p, q in zip(a, b)), math.atan2(b[1] - a[1], b[0] - a[0])
            left -= step
        a, b = points[-2:] if len(points) > 1 else (points[-1],) * 2
        return points[-1], math.atan2(b[1] - a[1], b[0] - a[0]) if a[:2] != b[:2] else self.facing

    def turn(self, now, beings):
        """A creature that stands looks at its target. No packet says so, the client does it by itself: of 160 blows of standing and walking creatures
        159 were struck at the target, and by what was told those that stood were 1.8 to 2.2 radians off it (medians of three streams, 30 Dec 2026)."""
        if self.kind != CREATURE or not self.at or self.path and now < self.path[0] + self.path[1]:
            return
        self.at, self.facing = self.place(now)
        self.path = None                        # arrived
        there = beings.get(self.fields.get(TARGET, 0) | self.fields.get(TARGET + 1, 0) << 32)
        if there and there is not self and there.at and not (self.dead() or self.fields.get(FLAGS, 0) & STUNNED or self.fields.get(FLAGS_2, 0) & NO_TURNING):
            x, y, _ = there.place(now)[0]
            if (x, y) != self.at[:2]:
                self.facing = math.atan2(y - self.at[1], x - self.at[0])

    def way(self, now):
        """Where it is, which way it looks, and what is left of its path from there: the places still to come, and the time."""
        at, facing = self.place(now)
        begin, long, points = self.path or (0, 0, ())
        left = max(0, begin + long - now)
        if not left:
            return at, facing, [], 0
        gone, rest = sum(math.dist(a, b) for a, b in zip(points, points[1:])) * min(1, max(0, (now - begin) / long)), list(points[1:])
        for a, b in zip(points, points[1:]):
            step = math.dist(a, b)
            if gone < step:
                break
            gone -= step
            rest.pop(0)
        return at, facing, [at, *rest], left

    def look(self):
        """(gender, skin, face, hair, its colour, beard), as tools/portraits/dress.py wants it."""
        skin = self.fields.get(SKIN, 0)
        # Not the unit's own gender: a druid in another shape has none.
        return (self.fields.get(GENDER, 0) & 1, *(skin >> k & 255 for k in (0, 8, 16, 24)), self.fields.get(BEARD, 0) & 255)

    def dead(self):
        """Lies there: no health left (what is 0 is not in a snapshot), or it only looks dead."""
        return not self.fields.get(HEALTH) or bool(self.fields.get(STATE, 0) & 0x20)

    def shape(self):
        """The number of a creature's look, also of a player who has taken another shape; None for a player as they are."""
        seen = self.fields.get(DISPLAY)
        return seen if self.kind == CREATURE or seen != self.fields.get(OWN_DISPLAY) else None

    def held(self):
        """What a creature has in its right and its left hand, and what it shoots with."""
        return tuple(self.fields.get(HELD + i, 0) for i in (0, 1, 2))

    def worn(self):
        return {place: item for slot, place in PLACES.items() if (item := self.fields.get(WORN + 2 * slot))}


class View:
    """The stream put together again: a snapshot, then every change."""
    def __init__(self):
        self.beings, self.map, self.now, self.whole, self.next, self.lost = {}, None, 0, False, None, False

    def take(self, datagram):
        magic, kind, _, _, _ = struct.unpack_from("<I2HIQ", datagram)
        if magic != BUS or kind != 48:
            return
        magic, version, flags, number, self.map, _, self.now, _ = struct.unpack_from("<I2H2I3Q", datagram, 20)
        if magic != BATCH:
            return
        if not flags & 1:                       # a gap in the numbers: something was lost, a new snapshot is needed
            self.lost |= self.next is not None and number != self.next
            self.next = number + 1
        elif self.next is None:
            self.next = number
        at = 60
        while at + 24 <= len(datagram):
            kind, _, size, when, guid = struct.unpack_from("<2HI2Q", datagram, at)
            self._record(kind, when, guid, datagram[at + 24:at + size])
            at += size

    def _record(self, kind, when, guid, data):
        if kind in (BEGIN, CLEAR):
            self.beings, self.whole = {}, False if kind == BEGIN else self.whole
        elif kind == END:
            self.whole = True
        elif kind == DESTROY:
            self.beings.pop(guid, None)
        elif kind == ENTITY:
            what, bits, auras, fields, _ = struct.unpack_from("<2B3H", data)
            b = self.beings[guid] = Being(what)
            moves, *at, facing = struct.unpack_from("<I4f", data, 8)
            if bits & 1:
                b.at, b.facing = tuple(at), facing
            b.walks, b.flags, b.when = bool(moves & STEPPING), moves, when
            spell, left = struct.unpack_from("<2I", data, 36)
            b.casting = (spell, when + left) if spell else None
            where = 48
            if bits & 2:
                b.path, where = self._path(data, where, when)
            b.auras = self._auras(data, where, auras)
            where += 24 * auras
            b.fields = {k: v for k, v in struct.iter_unpack("<HI", data[where:where + 6 * fields])}
        elif guid in self.beings:
            b = self.beings[guid]
            if kind == MOVE:
                moves, *at, facing, moving = struct.unpack_from("<I4fB", data)
                b.steps, b.walked, b.walks = b.steps + 1, b.walked or b.walks, bool(moves & STEPPING)
                b.flags, b.when = moves, when
                b.at, b.facing, b.path = tuple(at), facing, self._path(data, 24, when)[0] if moving else None
            elif kind == CAST:
                stage, _, _, spell, long = struct.unpack_from("<2BH2I", data)
                if stage == 0 and long:
                    b.casting = spell, when + long
                elif stage and b.casting and b.casting[0] == spell:
                    b.casting = None
                if stage == 1:
                    b.acts.append(("spell", spell))
            elif kind == AURAS:
                b.auras = self._auras(data, 4, struct.unpack_from("<H", data)[0])
            elif kind == COMBAT:
                what, how, outcome = data[:3]
                target, spell = struct.unpack_from("<QI", data, 4)
                if what == 0:
                    b.acts.append(("blow", bool(how & 16)))
                elif outcome == 0 and not how & 2 and target in self.beings:          # no tick of something that lasts
                    self.beings[target].acts.append(("struck", spell))
            elif kind == VALUES:
                b.fields.update(struct.iter_unpack("<HI", data[4:4 + 6 * struct.unpack_from("<H", data)[0]]))

    @staticmethod
    def _auras(data, at, many):
        return frozenset(struct.unpack_from("<I", data, at + 24 * i + 4)[0] for i in range(many))

    @staticmethod
    def _path(data, at, when):
        _, long, gone, many = struct.unpack_from("<4I", data, at)
        points = list(struct.iter_unpack("<3f", data[at + 16:at + 16 + 12 * many]))
        return (when - gone, long, points) if points else None, at + 16 + 12 * many


class Watch:
    """Listens to one character until closed: `with Watch(name) as w: w.listen(seconds)`, then w.view."""
    def __init__(self, name):
        self.name = name

    def __enter__(self):
        self.folder = tempfile.TemporaryDirectory(prefix="wb-world-")
        self.path = self.folder.name + "/s"
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 1 << 23)
        self.socket.bind(self.path)
        try:
            self.join()
        except BaseException:
            self.__exit__()
            raise
        return self

    def join(self):
        self.view = View()
        ask("ctl", self.name, "spectate", "on", self.path)

    def __exit__(self, *_):
        try:
            ask("ctl", self.name, "spectate", "off", self.path)
        except (OSError, subprocess.CalledProcessError):
            pass                                # it has gone; a character drops a listener it cannot reach
        self.socket.close()
        self.folder.cleanup()

    def listen(self, seconds, until=lambda view: False):
        """Takes what comes for so long, or until it is enough. True when it was."""
        end = time.monotonic() + seconds
        while not until(self.view):
            left = end - time.monotonic()
            if left <= 0:
                return False
            self.socket.settimeout(left)
            try:
                self.view.take(self.socket.recv(65536))
            except TimeoutError:
                return False
        return True


def seen(names, wait=5):
    """{name: (its Being, the clock)} for our characters given as {name: guid}, asking as few of them as see all the others."""
    out, left = {}, dict(names)
    while left:
        name, guid = next(iter(left.items()))
        left.pop(name)
        try:
            with Watch(name) as w:
                w.listen(wait, lambda v: v.whole)
        except (OSError, subprocess.CalledProcessError):
            continue
        for other, number in [(name, guid), *left.items()]:
            if number in w.view.beings and w.view.beings[number].at:
                out[other] = w.view.beings[number], w.view.now
                left.pop(other, None)
    return out
