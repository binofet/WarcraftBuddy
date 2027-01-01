#!/usr/bin/env python3
"""The real game world round a character or a spot, as one GLB file for Blender or Unreal.

  world.py NAME [options]                       where that character of ours is now
  world.py --map 0 --at -9449,64,56 [options]   any spot, in the game's own coordinates

  --radius 80        yards round the spot (rooms of a building: in every direction, up and down too)
  --mesh             add the walking mesh our characters use (its folder: --mesh-dir or WB_NAV_DIR)
  --lines            and the edges of its triangles, as lines; there are glTF readers that refuse a file with lines in it
  --characters       add every character of ours who is there now, in what they wear; --markers: as plain markers
  --moving           with both: who is alive comes on their bones, with those clips that their model has (CLIPS in tools/portraits/dress.py)
  --creatures        add the creatures the character sees now; at a spot: those the nearest of ours there sees
  --detail 2048      points along a 33-yard square of ground at the spot, fewer further off; 2048 is the textures' own fineness
  --hour 12.5        the hour of the light; default: now, as on the realm
  --out FILE         default: ~/.cache/wb-world/<name or map>.glb

Reads the installed game client's own files (WB_GAME_DATA, as tools/portraits/client_files.py) and asks `wb` (WB, default build/wb).
WHAT IT WRITES HOLDS THE GAME'S OWN MODELS AND TEXTURES: it stays on this machine, and the tool refuses to write into the repository.

The scene: node `world`, and under it `terrain`, `water`, `buildings`, `scenery`, and when asked for `walking mesh`, `characters` and `creatures`.
Everything under `world` is in the game's axes (x north, y west, z up), one unit a yard, counted from the spot; the spot itself is in
the file's asset.extras.origin. `world` turns that into glTF's y-up, so that Blender shows the game's axes unchanged. glTF readers take
a unit for a metre: scale by 0.9144 for life size. The zone's light at that hour is in asset.extras.light (light.py says what is what),
and the fog of the room the spot is in under room_fog: no lamp is put into the file, it would light whatever the scene is put into. Pictures of it: look.py.
"""
import argparse
import base64
import hashlib
import io
import json
import math
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "portraits")]
import formats
from formats import SQUARE, STEP
import gltf
import live
from live import REPO, ask
from light import Light, linear, rgb

TALL = 2.03                                     # a person in yards: the server's own collision height, see src/nav/vmap.h
LIFT = .15                                      # the walking mesh over the ground it lies in; by eye
SHADES = 8                                      # steps of light on what stands in a room; by eye
LAYER = .004                                    # yards between two pictures on one shape of a figure; by eye
WATERS = {0: ("water", None), 1: ("ocean", None),     # these two by the zone and the hour, the others by eye
          2: ("magma", (1, .25, .02, 1)), 3: ("slime", (.15, .4, .03, .9))}
MESHES = {1: ("ground", (.05, .6, 1, .4)), 2: ("magma", (1, .2, 0, .5)), 4: ("slime", (.5, 1, 0, .5)), 8: ("water", (.1, .2, 1, .4))}
CLASSES = {"Warrior": 0xC79C6E, "Paladin": 0xF58CBA, "Hunter": 0xABD473, "Rogue": 0xFFF569, "Priest": 0xFFFFFF, "Death Knight": 0xC41F3B,
           "Shaman": 0x0070DE, "Mage": 0x69CCF0, "Warlock": 0x9482C9, "Druid": 0xFF7D0A}        # the game's own class colours




def unit(v):
    size = math.hypot(*v)
    return tuple(c / size for c in v) if size else (0, 0, 1)


def clear_where(image, alpha):
    image = image.copy()
    image.putalpha(alpha)
    return image


class World:
    def __init__(self, game, number, at, radius, detail=2048, hour=12, like=None, moving=False):
        """like: another one, whose opened files this one uses too."""
        self.game, self.number, self.at, self.radius, self.detail = game, number, at, radius, detail
        row, text = game.row("Map", number)
        self.name = text(row[1])
        self.scene = gltf.Scene(map=number, map_name=self.name, origin=list(at), radius=radius if math.isfinite(radius) else None, unit="yard", axes="under `world`: x north, y west, z up")
        self.lights = like.lights if like else Light(game)
        self.light = self.lights.at(number, at, hour)
        if self.light:
            self.scene.doc["asset"]["extras"]["light"] = self.light
        self.root = self.scene.node("world", turn=formats.turn(0, -90))
        self.layers, self.images, self.models, self.roots, self.rooms = {}, {}, {}, {}, {}
        self.missing, self.count, self.dresser, self.meshes, self.moving = {}, {}, None, {}, moving
        if like:
            for name in ("images", "models", "roots", "rooms", "missing", "meshes", "dresser", "moving"):
                setattr(self, name, getattr(like, name))

    # ---- small things

    def layer(self, name):
        if name not in self.layers:
            self.layers[name] = self.scene.node(name, self.root)
        return self.layers[name]

    def here(self, p):
        return tuple(a - b for a, b in zip(p, self.at))

    def off(self, x, y):
        return math.hypot(x - self.at[0], y - self.at[1])

    def lacks(self, name, why):
        self.missing[name] = str(why) or type(why).__name__

    def add(self, what, n=1):
        self.count[what] = self.count.get(what, 0) + n

    def image(self, name):
        key = name.lower()
        if key not in self.images:
            try:
                self.images[key] = self.game.image(name)
            except (FileNotFoundError, ValueError, OSError) as e:
                self.lacks(name, e)
                self.images[key] = None
        return self.images[key]

    def surface(self, texture, blend, both, unlit, clamp=(False, False), colour=(1, 1, 1), seen=1, ghost=False):
        """The material for a texture of a building or a model. blend: 0 solid, 1 with holes, 2 clear, more: added to what is behind.
        ghost: one sees through it, whatever its pictures say."""
        def make():
            image, s = self.image(texture), self.scene
            tint = (*(linear(min(1, max(0, c))) for c in colour), seen)
            if image is None:
                return s.material(texture, colour=(.5, .5, .5, 1), both=both, missing=True)
            solid, name = blend == 0, texture.lower()
            if blend > 2:                       # glTF knows no adding: what is dark in a glow is clear
                from PIL import ImageChops
                r, g, b, a = image.split()
                image, name = clear_where(image, ImageChops.multiply(a, ImageChops.lighter(r, ImageChops.lighter(g, b)))), name + " glow"
            picture = s.picture(image.convert("RGB") if solid else image, name, clamp)
            return s.material(texture.rsplit("\\", 1)[-1], picture, tint, "BLEND" if ghost else "OPAQUE" if solid else "MASK" if blend == 1 else "BLEND",
                              .5 if blend == 1 and not ghost else None, both, unlit, blend=blend)
        return self.scene.once(("surface", texture.lower(), blend, both, unlit, clamp, colour, seen, ghost), make)

    # ---- the ground

    def tiles(self):
        c0, r0 = formats.tile_of(self.at[0] + self.radius, self.at[1] + self.radius)
        c1, r1 = formats.tile_of(self.at[0] - self.radius, self.at[1] - self.radius)
        return [(c, r) for r in range(r0, r1 + 1) for c in range(c0, c1 + 1)]

    def build(self):
        folder = f"World\\Maps\\{self.name}\\{self.name}"
        w = formats.world(self.game.read(folder + ".wdt"))
        models, buildings = {}, {b.number: b for b in w.buildings}
        for c, r in self.tiles():
            if (c, r) not in w.tiles:
                continue
            t = formats.tile(self.game.read(f"{folder}_{c}_{r}.adt"), w.fine)
            for square in t.squares:
                x, y, _ = square.corner
                away = self.off(min(max(self.at[0], x - SQUARE), x), min(max(self.at[1], y - SQUARE), y))
                if away <= self.radius:
                    self.square(t, w.fine, square, f"{c}_{r}_{square.column}_{square.row}", away)
            models.update((m.number, m) for m in t.models)          # one that stands on a border is in both tiles
            buildings.update((b.number, b) for b in t.buildings)
        for m in models.values():
            if self.off(*m.at[:2]) <= self.radius:
                self.stand(m, self.layer("scenery"), self.here(m.at))
        for b in buildings.values():
            self.building(b)

    def square(self, tile, fine, square, name, away):
        """A square of ground with its own picture, its textures laid over one another as they are painted."""
        s = self.scene
        points, normals, on, triangles = formats.ground(square)
        if triangles:
            # As fine at the spot as asked for, and twice as far away half as fine: from the spot all look alike.
            size = max(64, self.detail >> max(0, math.floor(math.log2(max(1, away / SQUARE))) + (away > 0)))
            picture = s.picture(self.painted(tile.textures, square, size, fine), "ground " + name, (True, True))
            parts = {"POSITION": s.points(points, True), "NORMAL": s.points(normals), "TEXCOORD_0": s.points(on)}
            mesh = s.mesh("ground " + name, [(parts, s.corners(triangles), s.material("ground " + name, picture))])
            s.node("ground " + name, self.layer("terrain"), mesh, self.here(square.corner))
            self.add("squares of ground")
        for k, water in enumerate(square.water):
            points, triangles = formats.sheet(water, square.corner)
            self.liquid(f"water {name} {k}", water.kind, points, triangles, self.layer("water"), self.at, water.deep)

    def painted(self, textures, square, size, fine):
        from PIL import Image, ImageChops
        cover = lambda alpha: Image.frombytes("L", (64, 64), alpha).resize((size, size), Image.Resampling.BILINEAR)
        whole, left = None, None
        for texture, alpha in square.layers:
            image = self.image(textures[texture])
            if image is None:
                continue
            laid, each = Image.new("RGB", (size, size)), size // 8     # a texture is laid eight times along a square
            small = image.convert("RGB").resize((each, each), Image.Resampling.LANCZOS)
            for i in range(64):
                laid.paste(small, (i % 8 * each, i // 8 * each))
            if whole is None:
                whole = laid
            elif alpha is None:
                whole = laid
            elif fine:                                                 # the shares of all layers make one
                left = left or (Image.new("RGB", (size, size)), Image.new("L", (size, size)))
                share = cover(alpha)
                left = ImageChops.add(left[0], ImageChops.multiply(laid, Image.merge("RGB", (share,) * 3))), ImageChops.add(left[1], share)
            else:                                                      # each covers what is below it
                whole = Image.composite(laid, whole, cover(alpha))
        if whole is None:
            whole = Image.new("RGB", (size, size), (128, 128, 128))
        if left:
            whole = ImageChops.add(ImageChops.multiply(whole, Image.merge("RGB", (ImageChops.invert(left[1]),) * 3)), left[0])
        if square.colours:                                             # 127 leaves the ground as it is
            shade = Image.new("RGB", (9, 9))
            shade.putdata([square.colours[r * 17 + c] for r in range(9) for c in range(9)])
            shade = shade.resize((size, size), Image.Resampling.BILINEAR)
            whole = Image.merge("RGB", [ImageChops.add(p := ImageChops.multiply(a, b), p) for a, b in zip(whole.split(), shade.split())])
        return whole

    def liquid(self, name, kind, points, triangles, under, origin=(0, 0, 0), deep=None):
        if not triangles:
            return
        s = self.scene
        try:
            row, _ = self.game.row("LiquidType", kind)
            what = row[3]
        except ValueError:
            what = 0
        label, colour = WATERS.get(what, WATERS[0])
        points = [tuple(a - b for a, b in zip(p, origin)) for p in points]
        shape = {"POSITION": s.points(points, True), "NORMAL": s.points([(0, 0, 1)] * len(points))}
        if colour is None:                      # the client's water is not lit: its colour is that of the hour, by how deep it is
            near, far = self.light[label] if self.light else ((.2, .4, .4, .7), (.1, .2, .25, 1))
            shape["COLOR_0"] = s.shades([(*(linear(a + (b - a) * d) for a, b in zip(near[:3], far)), near[3] + (far[3] - near[3]) * d) for d in deep or [1] * len(points)])
        look = s.once(("liquid", label), lambda: s.material(label, colour=colour or (1, 1, 1, 1), alpha="OPAQUE" if what == 2 else "BLEND", both=True, unlit=what != 3, liquid=label))
        s.node(name, under, s.mesh(name, [(shape, s.corners(triangles), look)]))
        self.add("sheets of water")

    # ---- scenery

    def load(self, name):
        key = name.lower().rsplit(".", 1)[0]
        if key not in self.models:
            try:
                from client_files import Moves
                m = self.game.read(key + ".m2")
                self.models[key] = formats.model(m, self.game.read(key + "00.skin"), Moves(m).first)
            except (FileNotFoundError, ValueError, IndexError) as e:
                self.lacks(name, e)
                self.models[key] = None
        return key, self.models[key]

    def stand(self, thing, under, at, light=None):
        """A model where it was placed. light: how bright it is in a room, which has no sun."""
        key, model = self.load(thing.name)
        if not model or not model.parts:
            return
        s = self.scene

        def corners():
            normals = [n if any(n) else (0, 0, 1) for n in model.normals]
            return ({"POSITION": s.points(model.points, True), "NORMAL": s.points(normals), "TEXCOORD_0": s.points(model.on)},
                    [s.corners(p.triangles) for p in model.parts])

        def mesh():
            shared, triangles = s.once(("corners", key), corners)
            parts = []
            for p, t in zip(model.parts, triangles):
                colour = p.colour if p.bare or not light else tuple(a * b for a, b in zip(p.colour, light))
                parts.append((shared, t, self.surface(p.texture, p.blend, p.both, p.bare or p.blend > 2 or light is not None, p.clamp, colour, p.seen)))
            return s.mesh(key.rsplit("\\", 1)[-1], parts)
        s.node(key.rsplit("\\", 1)[-1], under, s.once(("model", key, light), mesh), at, thing.turn, thing.scale)
        self.add("models")

    # ---- buildings

    def opened(self, b):
        """A building's name, its root and its rooms by number."""
        key = b.name.lower().rsplit(".", 1)[0]
        if key not in self.roots:
            try:
                self.roots[key] = root = formats.building(self.game.read(b.name))
            except FileNotFoundError as e:
                self.lacks(b.name, e)
                self.roots[key] = None
            for i in range(root.groups if self.roots[key] else 0):
                try:
                    self.rooms.setdefault(key, {})[i] = formats.room(self.game.read(f"{key}_{i:03}.wmo"), root)
                except FileNotFoundError as e:
                    self.lacks(f"{key}_{i:03}.wmo", e)
        return key, self.roots[key], self.rooms.get(key, {})

    def building(self, b, only=None):
        """A building as far as the radius goes; or one room of it, with those of its things no room before it has."""
        key, root, rooms = self.opened(b)
        if not root:
            return
        s = self.scene
        short, node, light, there = key.rsplit("\\", 1)[-1], None, {}, set()
        for i, room in rooms.items():
            if only is not None and i != only or self.away(b, room) > self.radius:
                continue
            node = node if node is not None else s.node(short, self.layer("buildings"), at=self.here(b.at), turn=b.turn)
            there.update(room.doodads if only is None else set(room.doodads).difference(*(rooms[k].doodads for k in rooms if k < i)))
            if room.inside and room.fog < len(root.fogs) and self.away(b, room) == 0:        # the spot is in it
                colour, end, start = root.fogs[room.fog]
                self.scene.doc["asset"]["extras"]["room_fog"] = {"fog": rgb(colour), "fog_end": end, "fog_start": start}
            if room.inside:
                light.update(dict.fromkeys(room.doodads, True))
            if room.parts:
                s.node(f"{short} {i}", node, s.once(("room", key, i), lambda: self.room(f"{short} {i}", root, room)), inside=room.inside)
                self.add("rooms and outer parts")
            if room.water:
                self.liquid(f"{short} {i} water", room.water.kind, room.water.points, room.water.triangles, node)
        wanted = {i for n in {0, b.set} if n < len(root.sets) for i in range(root.sets[n][0], sum(root.sets[n]))}
        under = None
        for i in sorted(there & wanted):
            d = root.doodads[i]
            if math.dist(formats.placed(b, d.at), self.at) > self.radius:
                continue
            under = under if under is not None else s.node(short, self.layer("scenery"), at=self.here(b.at), turn=b.turn)
            # What light the room throws on it, evenly: the client also turns it by where the lamp is.
            # In steps, or every lamp's surroundings would be a material of their own.
            self.stand(d, under, d.at, tuple(min(SHADES, round((c + a) / 255 * SHADES)) / SHADES for c, a in zip(d.colour, root.ambient)) if i in light else None)

    def away(self, b, room):
        """How far the box round a room is."""
        q = tuple(-c for c in b.turn[:3]) + b.turn[3:]
        spot = formats.turned(q, tuple(a - c for a, c in zip(self.at, b.at)))
        return math.dist(spot, [min(max(v, lo), hi) for v, lo, hi in zip(spot, *room.box)])

    def room(self, name, root, room):
        s = self.scene
        shared = {"POSITION": s.points(room.points, True), "NORMAL": s.points([n if any(n) else (0, 0, 1) for n in room.normals]), "TEXCOORD_0": s.points(room.on[:len(room.points)])}
        if room.colours:
            shared["COLOR_0"] = s.shades([tuple(linear(c) for c in v) for v in room.colours[:len(room.points)]])
        parts = []
        for p in room.parts:
            m = root.materials[p.material]
            parts.append((shared, s.corners(room.triangles[p.first:p.first + p.many]), self.surface(m.texture, m.blend, m.both, m.bare or room.inside, m.clamp)))
        return s.mesh(name, parts)

    # ---- ours

    def walking(self, folder, wanted=None, lined=False):
        """wanted(x, y, z): whether the triangle with its middle there is; without it, those within the radius. lined: with their edges."""
        kinds = {}
        wanted = wanted or (lambda *p: math.dist(p, self.at) <= self.radius)
        for c, r in self.tiles():
            file = Path(folder) / f"{self.number:03}{r:02}{c:02}.mmtile"
            if not file.exists():
                self.lacks(file.name, "no walking mesh there")
                continue
            if file not in self.meshes:
                self.meshes[file] = formats.walking(file.read_bytes())
            for points, flags, _ in self.meshes[file]:
                if wanted(*(sum(p[i] for p in points) / 3 for i in range(3))):
                    kinds.setdefault(flags, []).extend(points)
        s = self.scene
        for flags, points in sorted(kinds.items()):
            name, colour = MESHES.get(flags, (f"flags {flags}", (1, 0, 1, .4)))
            own = {}
            corners = [own.setdefault(p, len(own)) for p in points]
            points = [(x, y, z + LIFT) for x, y, z in map(self.here, own)]
            look = s.material("walking mesh " + name, colour=colour, alpha="BLEND", both=True, unlit=True)
            at = {"POSITION": s.points(points, True)}
            mesh = s.mesh("walking mesh " + name, [(at, s.corners(corners), look)])
            if lined:
                edges = {tuple(sorted(e)) for i in range(0, len(corners), 3) for e in zip(corners[i:i + 3], corners[i + 1:i + 3] + corners[i:i + 1])}
                s.doc["meshes"][mesh]["primitives"].append({"attributes": at, "indices": s.corners([v for e in sorted(edges) for v in e]), "mode": 1,
                                                            "material": s.material("walking mesh lines " + name, colour=(*colour[:3], 1), unlit=True)})
            s.node("walking mesh " + name, self.layer("walking mesh"), mesh, flags=flags)
            self.add("triangles of the walking mesh", len(corners) // 3)

    def character(self, c, being=None):
        """One of ours: as they look and in what they wear, standing, when it is known; else a marker as tall as a person whose beak
        is where they look."""
        made = (self.figure(c, being) if being else None) or (self.marker(c), 1)
        self.put(c["character"], self.layer("characters"), made, self.here(c["position"]), formats.turn(2, math.degrees(c["facing"] or 0)),
                 **{k: c.get(k) for k in ("character", "race", "class", "level", "facing", "group")})
        self.add("characters")

    def put(self, name, under, made, at=None, turn=None, clips=None, **extras):
        """What figure() made, somewhere. clips: what the names of its movements begin with; default: its own name."""
        shape, size = made
        if isinstance(shape, tuple):
            self.scene.moving(name, *shape, under, at, turn, size, name + " " if clips is None else clips, **extras)
        else:
            self.scene.node(name, under, shape, at, turn, size, **extras)

    def figure(self, c, being, dead=None):
        """The mesh of a character or a creature and its size, by tools/portraits/dress.py. Who looks the same shares it. With --moving, for
        who is alive: (mesh, its rig) and its size."""
        from PIL import Image
        import dress
        looks = self.looks(c, being, dead)
        real = lambda v: struct.unpack("<f", struct.pack("<I", v))[0]

        def make():
            s, by, own = self.scene, {}, []
            try:
                dressed = self.wardrobe().creature(*looks[1:]) if looks[0] == "creature" else self.wardrobe().dress(looks[1], dict(looks[2]), *looks[3:])
                parts, self.places = dressed["parts"], dressed.get("places", {})
            except (FileNotFoundError, ValueError, KeyError, IndexError, struct.error) as e:
                return self.lacks(c["character"], f"not dressed: {e!r}")
            if not parts:                       # some are there for the realm only
                return self.lacks(c["character"], "nothing to be seen of it")
            last, layer = None, 0
            for p in parts:
                if p["mirror"]:                 # a shine over the part before it: it needs to know where one looks from
                    continue
                text = p["texture"]
                name = "worn " + hashlib.sha256(text.encode()).hexdigest()[:16]
                if name not in self.images:
                    self.images[name] = Image.open(io.BytesIO(base64.b64decode(text.split(",")[1]))).convert("RGBA")
                normals = [unit(n) for n in p["normals"]]
                layer = layer + 1 if p["verts"] == last else 0             # a second picture on the same shape: a hair above it
                last = p["verts"]
                points = [[a + LAYER * layer * b for a, b in zip(v, n)] for v, n in zip(last, normals)]
                shared = {"POSITION": s.points(points, True), "NORMAL": s.points(normals), "TEXCOORD_0": s.points(p["uv"])}
                if "joints" in p:
                    shared |= {"JOINTS_0": s.fours(p["joints"]), "WEIGHTS_0": s.fours(p["weights"], True)}
                own.append((shared, s.corners([i for t in p["tris"] for i in t]), self.surface(name, p["blend"], True, p["blend"] > 2 or p.get("bright", False), colour=tuple(p["colour"]), seen=p["seen"],
                                                                                                    ghost=looks[0] == "creature" and p["seen"] < 1)))
            mesh = s.mesh(c["character"] if looks[0] == "creature" else f"{c['race']} {c['class']}", own)
            return (mesh, dressed["rig"]) if "rig" in dressed else mesh
        mesh = self.scene.once(("figure", looks), make)
        if mesh is None:
            return None
        size = real(being.fields.get(live.SCALE, 0x3F800000))
        try:                                    # a race's own size is in the tables of how beings look
            shape, _ = self.game.row("CreatureDisplayInfo", being.fields.get(live.DISPLAY) or being.fields[live.OWN_DISPLAY])
            size *= real(shape[4]) * real(self.game.row("CreatureModelData", shape[1])[0][4])
        except (KeyError, ValueError):
            pass
        self.add("dressed", looks[0] != "creature")
        return mesh, size

    @staticmethod
    def looks(c, being, dead=None):
        """All that decides how somebody or something looks."""
        dead = being.dead() if dead is None else dead
        if number := being.shape():
            return "creature", number, being.held() if being.kind == live.CREATURE else (), dead
        return "character", c["race"], tuple(sorted(being.worn().items())), being.look(), dead

    def creature(self, being, now):
        """A creature as it stands or lies there; nothing where the client shows nothing either."""
        entry = being.fields.get(live.ENTRY)
        made = self.figure({"character": f"creature {entry}"}, being)
        if made:
            at, facing = being.place(now)
            self.put(f"creature {entry}", self.layer("creatures"), made, self.here(at), formats.turn(2, math.degrees(facing)),
                     entry=entry, level=being.fields.get(live.LEVEL), dead=being.dead())
            self.add("creatures")

    def wardrobe(self):
        if not self.dresser:
            import dress
            self.dresser = dress.Wardrobe(self.moving)
        return self.dresser

    def marker(self, c):
        s = self.scene
        points, normals, triangles = [], [], []

        def face(*p):
            u, v = [b - a for a, b in zip(p[0], p[1])], [b - a for a, b in zip(p[0], p[2])]
            n = u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]
            size = math.hypot(*n) or 1
            triangles.extend(range(len(points), len(points) + 3))
            points.extend(p), normals.extend([tuple(k / size for k in n)] * 3)
        ring = lambda wide, high: [(wide * math.cos(i * math.pi / 4), wide * math.sin(i * math.pi / 4), high) for i in range(8)]
        for (w0, h0), (w1, h1) in (((.12, 0), (.4, TALL * .7)), ((.4, TALL * .7), (.12, TALL * .8)), ((.12, TALL * .8), (.22, TALL * .9)), ((.22, TALL * .9), (0, TALL))):
            low, high = ring(w0, h0), ring(w1, h1)
            for i in range(8):
                face(low[i], low[i - 7], high[i - 7])
                if w1:
                    face(low[i], high[i - 7], high[i])
        a, b, top, tip = (.3, .25, TALL * .55), (.3, -.25, TALL * .55), (.3, 0, TALL * .7), (1.1, 0, TALL * .6)
        face(b, a, tip), face(top, b, tip), face(a, top, tip)
        shape = s.once("marker", lambda: ({"POSITION": s.points(points, True), "NORMAL": s.points(normals)}, s.corners(triangles)))
        value = CLASSES.get(c["class"], 0x808080)
        colour = tuple(linear((value >> k & 255) / 255) for k in (16, 8, 0))
        return s.once(("marker", c["class"]), lambda: s.mesh("marker " + c["class"], [(*shape, s.material("marker " + c["class"], colour=(*colour, 1)))]))


# ---- who is where

def everybody():
    return [c for c in map(json.loads, ask("discover").splitlines()) if c.get("position") and c.get("map") is not None]


def look_at(c):
    """The place and facing a character has this moment; `discover` knows no facing."""
    try:
        m = re.search(r"map=(\d+) at=(\S+) (\S+) (\S+) facing=(\S+)", ask("ctl", c["character"], "obs"))
    except subprocess.CalledProcessError:
        m = None
    return {**c, "facing": float(m[5]), "map": int(m[1]), "position": [float(m[i]) for i in (2, 3, 4)]} if m else {**c, "facing": None}


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("name", nargs="?")
    a.add_argument("--map", type=int)
    a.add_argument("--at", type=lambda t: tuple(float(v) for v in t.split(",")))
    a.add_argument("--radius", type=float, default=80)
    a.add_argument("--detail", type=int, default=2048)
    a.add_argument("--hour", type=float, default=time.localtime().tm_hour + time.localtime().tm_min / 60)
    a.add_argument("--mesh", action="store_true")
    a.add_argument("--lines", action="store_true")
    a.add_argument("--mesh-dir", default=os.environ.get("WB_NAV_DIR"))
    a.add_argument("--characters", action="store_true")
    a.add_argument("--creatures", action="store_true")
    a.add_argument("--markers", action="store_true")
    a.add_argument("--moving", action="store_true")
    a.add_argument("--out", type=Path)
    words = sys.argv[1:]
    if "--at" in words[:-1]:                    # argparse takes a place that begins with a minus for an option
        i = words.index("--at")
        words[i:i + 2] = ["--at=" + words[i + 1]]
    o = a.parse_args(words)
    if bool(o.name) == (o.map is not None and o.at is not None):
        a.error("give a character's name, or --map and --at x,y,z")
    if o.at and len(o.at) != 3:
        a.error("--at takes x,y,z")
    if o.mesh and not o.mesh_dir:
        a.error("--mesh needs --mesh-dir or WB_NAV_DIR")
    began, people = time.time(), everybody() if o.name or o.characters or o.markers or o.creatures else []
    if o.name:
        who = next((c for c in people if c["character"].lower() == o.name.lower()), None)
        if not who:
            sys.exit(f"{o.name} is not in the world")
        who = look_at(who)
        o.map, o.at = who["map"], tuple(who["position"])
    out = (o.out or Path.home() / ".cache/wb-world" / f"{(o.name or f'map{o.map}').lower()}.glb").resolve()
    if out.is_relative_to(REPO):
        sys.exit("not into the repository: the file holds the game's own models and textures")
    from client_files import Game
    w = World(Game(), o.map, o.at, o.radius, o.detail, o.hour, moving=o.moving)
    w.build()
    if o.mesh:
        w.walking(o.mesh_dir, lined=o.lines)
    there = {c["character"]: c for c in people if c["map"] == o.map and math.dist(c["position"], o.at) <= o.radius}
    if o.creatures and there:
        eyes = who["character"] if o.name else min(there, key=lambda n: math.dist(there[n]["position"], o.at))
        with live.Watch(eyes) as watch:
            watch.listen(5, lambda v: v.whole)
        for being in watch.view.beings.values():
            if being.kind == live.CREATURE and being.at and math.dist(being.place(watch.view.now)[0], o.at) <= o.radius:
                w.creature(being, watch.view.now)
    if o.characters or o.markers:
        beings = {} if o.markers else live.seen({n: c["guid"] for n, c in there.items()})
        for name, c in there.items():
            if name in beings:
                being, now = beings[name]
                c["position"], c["facing"] = being.place(now)
                w.character(c, being)
            else:
                w.character(look_at(c))
    out.parent.mkdir(parents=True, exist_ok=True)
    part = out.with_suffix(".part")
    part.write_bytes(w.scene.bytes())
    part.replace(out)                           # whoever reads it never finds half a file
    print(json.dumps({"file": str(out), "megabytes": round(out.stat().st_size / 1e6, 1), "seconds": round(time.time() - began, 1), "map": o.map,
                      "at": o.at, "facing": who["facing"] if o.name else None, **w.count, "missing": w.missing}, indent=1))


if __name__ == "__main__":
    main()
