#!/usr/bin/env python3
"""Stays with a character and tells whoever listens what the world round it consists of, piece by piece, as it moves.

  follow.py NAME [--radius 80] [--port 7331] [--detail 512] [--mesh-dir DIR] [--moving] [--effects]

Each 33-yard square of ground with what stands on it, each room of a building and each dressed figure is a GLB file of its own, made
once and kept in ~/.cache/wb-world/pieces (they hold the game's own models and textures: they stay on this machine). A program such as
Unreal connects to the port on this machine and gets one JSON object a line: first everything that is there now, then every change.

  {"world": map, "name": .., "follow": name, "radius": ..}      forget everything: a new map, or somebody else is followed
  {"light": {..}, "room_fog": {..} or null}                     see light.py
  {"piece": id, "layer": "terrain" | "water" | "buildings" | "walking mesh", "file": path, "at": [x, y, z]}
  {"gone": id}
  {"figure": guid, "name": .. or "creature": its number, "dead": .., "file": path, "size": .., "at": [x, y, z], "facing": radians, "path": [[x, y, z], ..] from there on, "ms": time left on it}
  {"move": guid, "at": .., "facing": .., "path": .., "ms": ..}  goes from there along the path in that time; no path: stands there, looking that way
  {"left": guid}

On a path one looks where it leads. Whoever has arrived and looks elsewhere, or turns where they stand, is told by a move without a path;
a creature that stands turns to its target, as the client shows it. All of this comes within a twentieth of a second.

With --moving a figure's file holds a skeleton and the game's own movements as clips, and one more line says which to play:

  {"act": guid, "clip": name, "play": "round" | "once" | "stay", "rate": 1.0, "from": seconds}

It takes the place of what was played before, `rate` times as fast as it was made, and begins `from` seconds into it (not there: at its beginning).
`round`: again and again until the next line. `once`: to its end, and then what was last played round goes on. `stay`: to its end, and it keeps
lying there. What is played is chosen as the client does it: standing, walking or running at the pace of the way it goes (without gliding), a blow
by the weapon, a spell by its visual, death. Fading over from one clip to the next is the listener's. A dead one whose model has no such clip
comes lying, without a skeleton, as everybody does without --moving.

With --effects what spells show is told too; the files are of their own kind, see effects.py:

  {"effect": number, "file": path, "play": "round" | "once", "seconds": of a round or until it is gone, "size": .., and where:
      "on": guid, "place": [ahead, left, up] on a figure, in yards at its size 1; it goes and turns with it
      "at": [x, y, z], "facing": radians       on the ground
      "at": .., "to": [x, y, z], "ms": ..      flies there in that time, and is gone}
  {"over": number}                              one that goes round begins no more particles; those there are live to their end

Who leaves takes along what is on them. Somebody who comes later is told what goes round.

Places are the game's own (x north, y west, z up, in yards): put a file's root at `at`. A line sent back, {"follow": "Name"}, changes who
is followed. Only what our characters see is known; it listens to one of them, as the stream's cameras do, and presses nothing.
"""
import argparse
import asyncio
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import sys
import time

import formats
from formats import SQUARE
import live
from light import rgb
from acts import Doing, Spells
from world import HERE, World, everybody
import effects
from live import REPO

MIDDLE = 32 * 16                                # squares from the map's corner to its middle
LOOK = .5                                       # seconds between looks at where the followed one is; by choice
SILENCE = 10                                    # seconds without a word from the stream until it is asked anew; by choice
TICK = .05                                      # seconds between looks at who moved: the stream comes that often (kFlushMs in src/spectator/spectator.cpp)
STEP = 330                                      # ms somebody walking is shown late: of a hundred words about them ninety come within that after the last (four
                                                # streams, 30 Dec 2026), and so they need not stop and wait for the next
TURN = .11                                      # radians nobody is turned for: our own stand that far off whom they strike (median of 162 blows, 30 Dec 2026)
QUEUE = 1 << 24                                 # bytes a listener may be behind before it is let go; by choice


def squares_near(x, y, radius):
    """{(column, row) counted over the whole map: how far} of the squares a circle touches."""
    out = {}
    middle = MIDDLE
    column, row = (math.floor(middle - v / SQUARE) for v in (y, x))
    many = math.ceil(radius / SQUARE)
    for r in range(row - many, row + many + 1):
        for c in range(column - many, column + many + 1):
            north, west = (middle - r) * SQUARE, (middle - c) * SQUARE
            away = math.hypot(x - min(max(x, north - SQUARE), north), y - min(max(y, west - SQUARE), west))
            if away <= radius:
                out[c, r] = away
    return out


class Pieces:
    """Makes the files. Everything here runs in one thread of its own."""
    def __init__(self, game, folder, detail, mesh_dir=None, moving=False, sparks=False):
        self.sparks = sparks
        self.game, self.detail, self.mesh_dir, self.moving = game, detail, mesh_dir, moving
        code = b"".join((HERE / f"{n}.py").read_bytes() for n in ("formats", "gltf", "light", "live", "world", "effects", "../portraits/dress", "../portraits/client_files"))
        self.folder = Path(folder) / f"{hashlib.sha256(code).hexdigest()[:12]}-{detail}{'-moving' * moving}"          # made another way, they are other files
        self.folder.mkdir(parents=True, exist_ok=True)
        self.first, self.maps, self.tiles, self.meshes, self.made, self.seconds = None, {}, {}, {}, 0, 0.0

    def world(self, number, at, hour=12, radius=math.inf):
        w = World(self.game, number, at, radius, self.detail, hour, like=self.first, moving=self.moving)
        self.first = self.first or w
        return w

    def map(self, number):
        if number not in self.maps:
            name = self.world(number, (0, 0, 0)).name
            self.maps[number] = f"World\\Maps\\{name}\\{name}", formats.world(self.game.read(f"World\\Maps\\{name}\\{name}.wdt"))
        return self.maps[number]

    def tile(self, number, column, row):
        key = number, column, row
        if key not in self.tiles:
            folder, w = self.map(number)
            self.tiles[key] = formats.tile(self.game.read(f"{folder}_{column}_{row}.adt"), w.fine) if (column, row) in w.tiles else None
        return self.tiles[key]

    def square(self, number, c, r):
        """(its tile, itself) of a square counted over the whole map; None where the map has none."""
        tile = self.tile(number, c // 16, r // 16)
        square = next((s for s in tile.squares if (s.column, s.row) == (c % 16, r % 16)), None) if tile else None
        return square and (tile, square)

    def meshed(self, number, c, r):
        """The corner of a square with walking mesh, also where a dungeon has no ground; None: no mesh there."""
        file = Path(self.mesh_dir) / f"{number:03}{r // 16:02}{c // 16:02}.mmtile"
        if file not in self.meshes:
            self.meshes[file] = file.exists()
        found = self.meshes[file] and self.square(number, c, r)
        return self.meshes[file] and (found[1].corner if found else ((MIDDLE - r) * SQUARE, (MIDDLE - c) * SQUARE, 0.0))

    def wanted(self, number, at, radius, hour):
        """{piece: (layer, how far, where its root goes)} round a spot, and the fog of the room it is in."""
        out, buildings, fog = {}, {b.number: b for b in self.map(number)[1].buildings}, None
        for (c, r), away in squares_near(*at[:2], radius).items():
            if self.mesh_dir and (corner := self.meshed(number, c, r)):
                out[f"{number}-mesh-{c}-{r}"] = "walking mesh", away, corner
            if not (found := self.square(number, c, r)):
                continue
            tile, square = found
            buildings.update((b.number, b) for b in tile.buildings)
            out[f"{number}-ground-{c}-{r}"] = "terrain", away, square.corner
            if square.water:                    # its colour is the hour's
                out[f"{number}-water-{c}-{r}-h{int(hour)}"] = "water", away, square.corner
        w = self.world(number, at)
        for b in buildings.values():
            key, root, rooms = w.opened(b)
            for i, room in rooms.items():
                away = w.away(b, room)
                if away <= radius:
                    out[f"{number}-room-{b.number}-{i}"] = "buildings", away, b.at
                if away == 0 and room.inside and room.fog < len(root.fogs):
                    colour, end, start = root.fogs[room.fog]
                    fog = {"fog": rgb(colour), "fog_end": end, "fog_start": start}
        self.buildings = buildings
        return out, fog

    def keep(self, name, make):
        """The file of a piece; made when it is not there yet."""
        file = self.folder / f"{name}.glb"
        if not file.exists():
            began = time.monotonic()
            w = make()
            part = file.with_suffix(".part")
            part.write_bytes(w.scene.bytes())
            part.replace(file)
            self.made, self.seconds = self.made + 1, self.seconds + time.monotonic() - began
        return str(file)

    def piece(self, name, at, hour):
        number, kind, *more = name.split("-")
        number = int(number)

        def make():
            w = self.world(number, at, hour)
            if kind == "room":
                w.building(self.buildings[int(more[0])], int(more[1]))
                return w
            c, r = int(more[0]), int(more[1])
            tile, square = self.square(number, c, r) or (None, None)
            mine = lambda x, y, *_: at[0] - SQUARE < x <= at[0] and at[1] - SQUARE < y <= at[1]
            if kind == "mesh":
                w.radius = 0                    # only the tile of the walking mesh the square is in
                w.at = at[0] - SQUARE / 2, at[1] - SQUARE / 2, at[2]
                inside = w.at
                w.scene.doc["nodes"][w.root]["translation"] = [inside[0] - at[0], 0, -(inside[1] - at[1])]
                w.walking(self.mesh_dir, mine)
            elif kind == "water":
                for k, water in enumerate(square.water):
                    points, triangles = formats.sheet(water, square.corner)
                    w.liquid(f"water {k}", water.kind, points, triangles, w.layer("water"), at, water.deep)
            else:
                dry = square.water
                square.water = []
                w.square(tile, self.map(number)[1].fine, square, f"{c}_{r}", 0)
                square.water = dry
                for m in tile.models:
                    if mine(*m.at):
                        w.stand(m, w.layer("scenery"), w.here(m.at))
            return w
        return self.keep(name, make)

    def figure(self, who, being):
        """(file, size, clips, hands, places) of a dressed character or a creature, clips and hands as acts.Doing wants them, places as effects.Sparks does; None where it cannot be made or
        there is nothing to see."""
        dead = being.dead()
        if self.moving and (not (out := self.dressed(who, being, False)) or not dead or "death" in out[2]):
            return out                          # it can lie down by itself
        return self.dressed(who, being, dead)

    def dressed(self, who, being, dead):
        w = self.world(0, (0, 0, 0))
        look = json.dumps([w.looks(who, being, dead), being.fields.get(live.SCALE), being.fields.get(live.DISPLAY)])
        name = "figure-" + hashlib.sha256(look.encode()).hexdigest()[:16]
        file, note = self.folder / f"{name}.glb", self.folder / f"{name}.size"
        if not (file.exists() and note.exists()):
            made = w.figure(who, being, dead)
            self.first.dresser = w.dresser      # opening the wardrobe takes a second, once
            if not made:
                return None
            w.put(who.get("race") or who["character"], w.root, (made[0], 1), clips="")
            rig = made[0][1] if isinstance(made[0], tuple) else None
            note.write_text(json.dumps([made[1], {n: c[:2] for n, c in rig.clips.items()} if rig else {}, rig.hands if rig else {}, w.places]))
            self.keep(name, lambda: w)
        return str(file), *json.loads(note.read_text())

    def effect(self, model, again):
        """(file, seconds) of an effect; None where there is nothing of it to see."""
        name = "effect-" + hashlib.sha256(f"{model.lower()} {again}".encode()).hexdigest()[:16]
        file, note = self.folder / f"{name}.glb", self.folder / f"{name}.seconds"
        if not note.exists():
            try:
                made = effects.make(self.game, model, again)
            except (FileNotFoundError, ValueError, KeyError, IndexError, struct.error) as e:
                print(f"{model}: {e!r}", file=sys.stderr, flush=True)
                made = None
            if made:
                part = file.with_suffix(".part")
                part.write_bytes(made[0].bytes())
                part.replace(file)
            note.write_text(json.dumps(made and made[1]))
        seconds = json.loads(note.read_text())
        return (str(file), seconds) if seconds else None


class Follower:
    def __init__(self, pieces, radius, people=everybody, watch=live.Watch):
        self.pieces, self.radius, self.people, self.watch = pieces, radius, people, watch
        self.worker, self.listeners, self.state, self.want = ThreadPoolExecutor(1), set(), {}, None
        self.told = {}                          # {guid: a Being as a listener has it, the real one, and how many of its steps that holds}
        self.doing, self.spells = {}, Spells(pieces.game) if pieces.moving else None         # {guid: what it does}, of those on their bones
        self.sparks, self.shown, self.places = effects.Sparks(effects.Visuals(pieces.game), self.show, self.spark) if pieces.sparks else None, {}, {}
        self.round = {}                         # {number: line} of the effects that go on
        self.view, self.names, self.hour = None, {}, lambda: time.localtime().tm_hour + time.localtime().tm_min / 60

    # ---- telling

    def say(self, key, line):
        """Tells everybody, and remembers it for those who come later: what is under one key replaces what was."""
        if key[0] == "world":
            self.state, self.told, self.doing, self.places, self.round = {}, {}, {}, {}, {}
            if self.sparks:
                self.sparks.on = {}
        if line is None:
            old = self.state.pop(key, None)
            if old is None:
                return
            line = {"gone": key[1]} if key[0] == "piece" else {"left": key[1]}
        else:
            self.state[key] = line
        self.send(line)

    def send(self, line):
        data = json.dumps(line, separators=(",", ":")).encode() + b"\n"
        for writer in list(self.listeners):
            if writer.transport.get_write_buffer_size() > QUEUE:
                self.listeners.discard(writer)
                writer.close()
            else:
                writer.write(data)

    async def greet(self, reader, writer):
        for key, line in self.state.items():
            if key[0] == "figure" and self.view and key[1] in self.view.beings:
                line = {**line, **self.way(self.view.beings[key[1]], self.view.now)}       # where they are by now
            writer.write(json.dumps(line, separators=(",", ":")).encode() + b"\n")
        for guid, d in self.doing.items():
            if d.line and self.view:
                writer.write(json.dumps({"act": guid, **d.later(self.view.now)}, separators=(",", ":")).encode() + b"\n")
        for line in self.round.values():
            writer.write(json.dumps(line, separators=(",", ":")).encode() + b"\n")
        self.listeners.add(writer)
        try:
            while line := await reader.readline():
                try:
                    name = json.loads(line)["follow"]
                    if isinstance(name, str):
                        self.want = name
                except (ValueError, KeyError, TypeError):
                    pass
        except (ConnectionError, ValueError):
            pass
        self.listeners.discard(writer)
        writer.close()

    def show(self, model, again):
        """The file of an effect, if it is there; else it is made, and seen the next time."""
        key = model, again
        if key not in self.shown:
            self.shown[key] = None
            self.worker.submit(lambda: self.shown.__setitem__(key, self.pieces.effect(model, again)))
        return self.shown[key]

    def spark(self, line):
        if "over" in line:
            self.round.pop(line["over"], None)
        elif line["play"] == "round" and "ms" not in line:
            self.round[line["effect"]] = line
        self.send(line)

    # ---- following

    async def run(self, name):
        self.want = name
        while True:
            who = next((c for c in await asyncio.to_thread(self.people) if c["character"].lower() == self.want.lower()), None)
            if who:
                try:
                    await self.stay(who)
                except (OSError, subprocess.CalledProcessError) as e:
                    print(f"{who['character']}: {e}", file=sys.stderr, flush=True)
            self.want = who["character"] if who and self.want.lower() == who["character"].lower() else self.want
            await asyncio.sleep(LOOK)

    async def stay(self, who):
        """Listens to one character until somebody else is wanted or it has gone."""
        loop, heard = asyncio.get_running_loop(), [time.monotonic()]
        with await asyncio.to_thread(self.watch(who["character"]).__enter__) as w:
            w.socket.setblocking(False)

            def take():
                try:
                    while True:
                        w.view.take(w.socket.recv(65536))
                        heard[0] = time.monotonic()
                except BlockingIOError:
                    pass
            loop.add_reader(w.socket, take)
            moves = asyncio.create_task(self.moves(w, heard))
            try:
                number = None
                while self.want.lower() == who["character"].lower():
                    if moves.done():
                        moves.result()          # it only ends by a fault: let that be seen
                    view = self.view = w.view
                    if view.lost or time.monotonic() - heard[0] > SILENCE:
                        await asyncio.to_thread(w.join)            # raises when the character has gone
                        heard[0] = time.monotonic()
                    elif view.whole and who["guid"] in view.beings:
                        if number != view.map:
                            number = view.map
                            self.say(("world",), {"world": number, "name": who["character"], "follow": who["character"], "radius": self.radius})
                        await self.look(number, view, who["guid"])
                    await asyncio.sleep(LOOK)
            finally:
                moves.cancel()
                loop.remove_reader(w.socket)

    async def moves(self, w, heard):
        """Tells who has moved or turned as soon as the stream says so."""
        while True:
            view, now = w.view, w.view.now + round((time.monotonic() - heard[0]) * 1000)
            for b in view.beings.values() if view.whole else ():
                b.turn(now, view.beings)
            for guid in self.told.keys() & view.beings.keys() if view.whole else ():
                self.move(guid, view.beings[guid], now)
                self.act(guid, view.beings[guid], now)
            if self.sparks and view.whole:
                self.sparks.news(now, view.beings, {g: p for g, p in self.places.items() if g in view.beings})
            for b in view.beings.values():
                b.acts.clear()
            await asyncio.sleep(TICK)

    def move(self, guid, b, now):
        """One figure's news, if it has any. Who walks by themselves is told to us as places: they go from where the listener has them by the places heard
        of, and are at each a STEP after it was heard: so they keep their pace."""
        has, real, steps = self.told[guid]
        at, facing = has.place(now)
        way = self.way(b, now)
        if b is not real or b.steps != steps:
            gone = math.dist(at, way["at"])
            if not way["path"] and gone > .01 and (b.walked or b.walks):          # else it was set there: a portal, a summons
                path = [*(has.walks and has.way(now)[2] or [at]), b.at]
                on = next((p for p in path[1:] if p[:2] != at[:2]), None)
                way.update(at=at, facing=math.atan2(on[1] - at[1], on[0] - at[0]) if on else b.facing, path=path, ms=max(1, b.when + STEP - now))
            elif not way["path"] and not has.path and (at, facing) == (way["at"], way["facing"]):
                self.tell(guid, b, way, now)    # a word that changes nothing
                return
        elif has.path and now < has.path[0] + has.path[1] + 1000 * TICK:          # one look later than it arrives: the listener's clock is a little behind
            return
        elif abs((facing - way["facing"] + math.pi) % (2 * math.pi) - math.pi) <= TURN:
            return
        self.tell(guid, b, way, now)
        self.send({"move": guid, **way})

    def act(self, guid, b, now):
        """What one on their bones begins to do."""
        if guid in self.doing:
            for line in self.doing[guid].news(b, self.told[guid][0], now):
                self.send({"act": guid, **line})

    def tell(self, guid, b, way, now):
        has = live.Being(b.kind)
        has.at, has.facing, has.path = way["at"], way["facing"], (now, way["ms"], way["path"]) if way["path"] else None
        has.walks = not b.path                  # by themselves, not led by the realm
        self.told[guid], b.walked = (has, b, b.steps), False

    async def look(self, number, view, guid):
        """One look round: what is new is made and told, the nearest first; what is far is told gone."""
        work = lambda *a: asyncio.get_running_loop().run_in_executor(self.worker, *a)
        now = view.now
        spot, _ = view.beings[guid].place(now)
        await self.beings(view, spot, work)
        hour = self.hour()
        wanted, fog = await work(self.pieces.wanted, number, spot, self.radius + SQUARE, hour)
        light = (await work(self.pieces.world, number, spot, hour)).light
        line = {"light": light, "room_fog": fog}
        if self.state.get(("light",)) != line:
            self.say(("light",), line)
        for key in [k for k in self.state if k[0] == "piece" and k[1] not in wanted]:    # a square's width further out than they come in
            self.say(key, None)
        for piece, (layer, away, at) in sorted(wanted.items(), key=lambda p: p[1][1]):
            if away > self.radius or ("piece", piece) in self.state:
                continue
            try:
                file = await work(self.pieces.piece, piece, at, hour)
            except Exception as e:              # one that cannot be made is told without a file, and stops nothing else
                print(f"{piece}: {e!r}", file=sys.stderr, flush=True)
                file = None
            self.say(("piece", piece), {"piece": piece, "layer": layer, "file": file, "at": at})
            if view.lost or guid not in view.beings or math.dist(view.beings[guid].place(view.now)[0], spot) > SQUARE:
                return                          # it has moved on: look again what is near now
            await self.beings(view, spot, work)
        while not view.lost and await self.beings(view, spot, work):
            if guid not in view.beings or math.dist(view.beings[guid].place(view.now)[0], spot) > SQUARE:
                return

    async def beings(self, view, spot, work):
        """Our characters and the creatures in view: who left, and one of those who came, the nearest: dressing takes half a second, and the
        ground and the others' ways are not to wait for a crowd. True while there are more."""
        there = {}
        for guid, b in list(view.beings.items()):
            if b.kind in (live.PLAYER, live.CREATURE) and b.at and math.dist(b.place(view.now)[0], spot) <= self.radius:
                there[guid] = b
        if any(b.kind == live.PLAYER and g not in self.names for g, b in there.items()):
            self.names.update({c["guid"]: c for c in await asyncio.to_thread(self.people)})
        for guid in [k[1] for k in self.state if k[0] == "figure" and k[1] not in there]:
            self.say(("figure", guid), None)
            self.told.pop(guid, None)
            self.doing.pop(guid, None)
            self.places.pop(guid, None)
        dressed = False
        for guid, b in sorted(there.items(), key=lambda t: (('figure', t[0]) not in self.state, math.dist(t[1].at, spot))):
            if b.kind == live.CREATURE:
                who = {"character": f"creature {b.fields.get(live.ENTRY)}"}
                called = {"creature": b.fields.get(live.ENTRY)}
            elif guid in self.names:
                who = self.names[guid]
                called = {"name": who["character"]}
            else:                               # not one of ours
                continue
            before, lies = self.state.get(("figure", guid)), lambda: b.dead() and not (guid in self.doing and "death" in self.doing[guid].clips)
            looks = World.looks(who, b, lies())
            if before:
                before["dead"] = b.dead()        # for who comes later
            if not before or before["looks"] != looks:
                if dressed:
                    return True
                dressed = True
                made = await work(self.pieces.figure, who, b)
                way = self.way(b, view.now)
                self.tell(guid, b, way, view.now)
                self.doing.pop(guid, None)
                if made and any(made[2:3]):
                    self.doing[guid] = Doing(self.spells, made[2], made[3], made[1])
                    looks = World.looks(who, b, lies())
                self.say(("figure", guid), {"figure": guid, **called, "dead": b.dead(), "file": made and made[0], "size": made[1] if made else 1,
                                            "looks": looks, **way})
                self.places.pop(guid, None)
                if made and made[4:]:
                    self.places[guid] = made[4]
                self.act(guid, b, view.now)

    @staticmethod
    def way(b, now):
        return dict(zip(("at", "facing", "path", "ms"), b.way(now)))


async def serve(o, pieces):
    f = Follower(pieces, o.radius)
    server = await asyncio.start_server(f.greet, "127.0.0.1", o.port)
    print(f"on 127.0.0.1:{server.sockets[0].getsockname()[1]}, pieces in {pieces.folder}", file=sys.stderr, flush=True)
    async with server:
        await f.run(o.name)


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("name")
    a.add_argument("--radius", type=float, default=80)
    a.add_argument("--port", type=int, default=7331)
    a.add_argument("--detail", type=int, default=512)
    a.add_argument("--mesh-dir", default=os.environ.get("WB_NAV_DIR"))
    a.add_argument("--moving", action="store_true")
    a.add_argument("--effects", action="store_true")
    a.add_argument("--folder", type=Path, default=Path.home() / ".cache/wb-world/pieces")
    o = a.parse_args()
    if o.folder.resolve().is_relative_to(REPO):
        sys.exit("not into the repository: the files hold the game's own models and textures")
    os.nice(19)
    from client_files import Game
    try:
        asyncio.run(serve(o, Pieces(Game(), o.folder.resolve(), o.detail, o.mesh_dir, o.moving, o.effects)))
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
