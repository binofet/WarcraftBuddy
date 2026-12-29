#!/usr/bin/env python3
"""Puts the world round whoever follow.py follows on the map table of the studio's Watch House.

  table.py --studio DIR [--port 7331] [--radius 40] [--every SECONDS] [--yaw 0] [--dry]

DIR is the run whose room is open: tiles go into its Scenes/, its own Source/pack_scene.py makes them ready, and the orders go to its
Work/live/control.sock. Start follow.py first, without --moving, with a radius not smaller than this one.
The table takes a whole tile at a time and fades from one to the next; nothing on it moves. A new tile is made when the followed one has
walked a quarter of the radius from the middle, is somewhere else altogether, or more of what is near has come in; with --every also
after so many seconds, to show where everybody is by then. In a room, what is more than a few yards over or under the followed one is cut off.
It is made for the camera Cam_Watch: walls that one would see from behind are left out.
It never works against the hand at the table: once something else lies there, or it was put away, this program ends.
--dry makes the tiles ready and gives no orders.
"""
import argparse
import json
import math
import os
from pathlib import Path
import secrets
import select
import socket
import subprocess
import sys
import time

import flat
from live import Being, REPO

NAMES = [f"world-round-us-{c}.glb" for c in "abc"]      # one shown, one coming, and one so that a name never means two tiles there
STEP = .25                                      # of the radius the followed one walks before the middle is moved; by choice
ROOM = 8                                        # yards over and under the followed one that are shown in a room; by eye
QUIET = 2                                       # seconds without a new piece: what is near is there; by choice
FADE = .8                                       # seconds, as in the room's own examples
EYE = -.179, -1.89, .69                         # metres from the table's middle to its camera Cam_Watch, by the room's plan (WatchHouse.json, Sockets.json)
TABLE = .32                                     # metres from the middle of a tile to its edge there (CAST-AND-WORLD.md)
ANSWER = 8                                      # seconds to wait for the room, as its own control.py does


class Around:
    """What follow.py has told so far."""
    def __init__(self):
        self.world, self.pieces, self.figures, self.fog, self.news = None, {}, {}, None, 0

    def hear(self, line, now):
        if "world" in line:
            self.__init__()
            self.world, self.news = line, now
        elif "light" in line:
            self.fog = line["room_fog"]
        elif "piece" in line:
            self.pieces[line["piece"]] = line
            self.news = now
        elif "gone" in line:
            self.pieces.pop(line["gone"], None)
        elif "figure" in line:
            being = Being(None)
            self.figures[line["figure"]] = line, being
            self.way(being, line, now)
        elif "move" in line and line["move"] in self.figures:
            self.way(self.figures[line["move"]][1], line, now)
        elif "left" in line:
            self.figures.pop(line["left"], None)

    @staticmethod
    def way(being, line, now):
        being.at, being.facing = line["at"], line["facing"]
        being.path = (now, line["ms"] / 1000, line["path"]) if line["path"] else None

    def middle(self, now):
        """Where the followed one is; None as long as it is not known."""
        return next((b.place(now)[0] for f, b in self.figures.values() if self.world and f.get("name") == self.world["follow"]), None)

    def near(self, spot, radius):
        """The pieces a tile round a spot may show. A building's rooms are put where the building is, so all of them count."""
        ground = radius + math.hypot(flat.SQUARE, flat.SQUARE)
        return {k: p for k, p in self.pieces.items() if p["file"] and p["layer"] != "walking mesh"
                and (p["layer"] == "buildings" or math.dist(p["at"][:2], spot[:2]) <= ground)}

    def things(self, spot, radius, now):
        """[(file, where it goes)] of a tile."""
        out = [(p["file"], put(p["at"])) for p in self.near(spot, radius).values()]
        for f, b in self.figures.values():
            at, facing = b.place(now)
            if f["file"] and math.dist(at[:2], spot[:2]) <= radius:
                out.append((f["file"], put(at, facing, f.get("size", 1))))
        return out


def put(at, facing=0, size=1):
    c, s = math.cos(facing) * size, math.sin(facing) * size
    return (c, -s, 0, at[0]), (s, c, 0, at[1]), (0, 0, size, at[2])


def eye(radius, yaw):
    """Where the table's camera is, in the game's yards from the middle of a tile that was turned."""
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    x, y, z = (v * radius / TABLE for v in EYE)
    return c * x - s * y, c * y + s * x, z      # the room's x and y are the game's; it turns the other way round


class Room:
    """The Watch House: its folder and its socket."""
    def __init__(self, folder, dry=False):
        self.folder, self.dry = Path(folder).resolve(), dry
        self.packer, self.scenes = self.folder / "Source/pack_scene.py", self.folder / "Scenes"
        if not self.packer.is_file() or not self.scenes.is_dir():
            sys.exit(f"{self.folder}: no Source/pack_scene.py or Scenes/ there")
        if self.scenes.is_relative_to(REPO):
            sys.exit("not into the repository: the tiles hold the game's own models and textures")

    def ready(self, name, data):
        """Writes a tile and has the room's own program read it; that one says what is wrong with it."""
        part = self.scenes / (name + ".part")
        part.write_bytes(data)
        part.replace(self.scenes / name)
        r = subprocess.run([sys.executable, "-B", str(self.packer), name], capture_output=True, text=True)
        if r.returncode:
            raise ValueError(f"the room cannot read {name}: {(r.stderr.strip().splitlines() or ['?'])[-1]}")

    def order(self, **d):
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
            s.bind(b"\0wh-" + secrets.token_hex(8).encode())
            s.settimeout(ANSWER)
            s.sendto(json.dumps(d).encode(), str(self.folder / "Work/live/control.sock"))
            r = json.loads(s.recv(65536))
        if not r.get("ok"):
            raise ValueError(f"the room refuses {d}: {r.get('error')}")
        return r["result"]

    def table(self):
        """(name of what lies there or None, whether the last change is over)"""
        f = self.order(order="status")["field"]
        if f == "relief":                       # nobody has put anything there yet
            return None, True
        now = f["current"]
        name = f["scenes"][str(now)]["asset"]["name"] if now is not None else None
        return name, f["levels"][str(-1 if now is None else now)] >= .9999


class Table:
    def __init__(self, room, radius, every=None, yaw=0, detail=256):
        self.room, self.radius, self.every, self.yaw = room, radius, every, yaw
        self.around, self.maker, self.files = Around(), flat.Maker(detail), {}
        self.shown, self.count = None, 0        # shown: (world, middle, pieces, when, in a room)

    def wanted(self, now):
        """Why a new tile is due; None: it is not."""
        a, spot = self.around, self.around.middle(now)
        if not spot or now - a.news < QUIET or not a.near(spot, self.radius):
            return None
        if not self.shown or self.shown[0] is not a.world:
            return "a new place"
        _, middle, pieces, when, inside = self.shown
        if math.dist(spot, middle) > STEP * self.radius:
            return "walked on"
        if inside != bool(a.fog):
            return "in or out of a room"
        if set(a.near(middle, self.radius)) - pieces:
            return "more has come in"
        return "time" if self.every and now - when >= self.every else None

    def scene(self, file):
        if file not in self.files:
            self.files[file] = flat.Scene(Path(file).read_bytes())
        return self.files[file]

    def make(self, now):
        """(name, what is in it) of a tile that lies ready."""
        a = self.around
        spot, inside = a.middle(now), bool(a.fog)
        things = a.things(spot, self.radius, now)
        self.files = {f: s for f, s in self.files.items() if f in {t[0] for t in things}}
        data, told = self.maker.tile([(self.scene(f), m) for f, m in things], self.radius, *(ROOM, ROOM) if inside else (None, None), spot, eye=eye(self.radius, self.yaw))
        name = NAMES[self.count % len(NAMES)]
        self.count += 1
        self.room.ready(name, data)
        self.shown = a.world, spot, set(a.near(spot, self.radius)), now, inside
        return name, told

    def show(self, name, before):
        """False: somebody else has the table."""
        if self.room.dry:
            return True
        while True:
            there, settled = self.room.table()
            if before and there != before:
                return False
            if settled:
                break
            time.sleep(.2)
        self.room.order(order="table", name=name, prepare=True, yaw=self.yaw)
        self.room.order(order="table", name=name, seconds=FADE, yaw=self.yaw)
        return True


def listen(port, table):
    """Hears follow.py and keeps the table as it should be, until either of them ends."""
    before = None
    with socket.create_connection(("127.0.0.1", port)) as s:
        rest = b""
        while True:
            if select.select([s], [], [], .2)[0]:
                data = s.recv(1 << 20)
                if not data:
                    return "follow.py has ended"
                *lines, rest = (rest + data).split(b"\n")
                for line in lines:
                    table.around.hear(json.loads(line), time.monotonic())
                if len(data) == 1 << 20:
                    continue                    # there is more already
            why = table.wanted(time.monotonic())
            if why:
                began = time.monotonic()
                name, told = table.make(began)
                print(json.dumps({"tile": name, "why": why, "seconds": round(time.monotonic() - began, 1), **told}), flush=True)
                if not table.show(name, before):
                    return "something else lies on the table: it is left alone"
                before = name


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--studio", type=Path, required=True)
    a.add_argument("--port", type=int, default=7331)
    a.add_argument("--radius", type=float, default=40)
    a.add_argument("--every", type=float)
    a.add_argument("--yaw", type=float, default=0)
    a.add_argument("--detail", type=int, default=256)
    a.add_argument("--dry", action="store_true")
    o = a.parse_args()
    os.nice(19)
    try:
        print(listen(o.port, Table(Room(o.studio, o.dry), o.radius, o.every, o.yaw, o.detail)), file=sys.stderr)
    except (OSError, ValueError) as e:
        sys.exit(f"table.py: {e}")
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
