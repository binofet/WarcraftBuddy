#!/usr/bin/env python3
"""A scene of world.py, or pieces of follow.py, as one round tile for a table: few parts, everything solid.

  flat.py SCENE.glb OUT.glb [--radius 40] [--up YARDS] [--down YARDS] [--at x,y,z] [--detail 256] [--eye x,y,z] [--life]

For a receiver that draws only solid triangles with one picture and colours at the corners, and takes a limited number of them:
- Pictures with holes, and what is half clear, are cut along a grid: a leaf is a leaf with coarse edges. The grid is the finest that fits.
- Glows are left out: solid, they would be slabs. Water is solid, and hides its ground. The lines and the walking mesh are left out.
- Small pictures share a page; one that repeats keeps its own while there is room for it, or is cut where it repeats.
- What lies outside the circle, or too high or low, is cut off, and a dark plate under it holds the middle and the size of the tile.
- Ground is closed with earth at the round edge, down to the plate; what reaches further down (posts, cellars) is cut off there.
- What the game does not draw because one sees it from behind is left out, for a table draws both sides of everything: seen from straight
  above, or from --eye x,y,z (yards from the middle), as a camera that stands still sees it. --life keeps all of it.
Places are the game's own (x north, y west, z up, yards), from the middle of the scene. Nobody's skeleton: make the scene without --moving.
"""
import argparse
import io
import json
import math
from pathlib import Path
import struct
import sys

from formats import SQUARE
import gltf

SECTIONS, POINTS, TRIANGLES, FILE = 128, 250_000, 400_000, 32 << 20    # what the table's reader takes (its CAST-AND-WORLD.md)
UP, DOWN = .75, .5                              # of the radius: together 5/4 of it, as the table's 40 cm of height are to its 32 of radius
PAGE = 2048                                     # a page of pictures, a side; by choice: its reader takes 4096, and opens them between two frames
RIM = 2                                         # pixels round a picture on its page, so that its neighbour does not shine through; by choice
SIDES = 64                                      # corners of the round edge; by choice
GRIDS = 16, 8, 4, 2, 1                          # cells a side a picture with holes is cut into; by choice
SOLID = .4                                      # so much of a cell is there: it stays. By eye: at half, thin twigs and ropes go
PLATE = .02, .017, .015                         # the plate's colour; by eye
EARTH, DEEP = (.05, .032, .02), 1               # the side of the ground at the round edge, and the yards of it under the lowest ground; by eye
NEAR = 1e-3                                     # of a picture: so far over its edge is still on it; by choice
KINDS = {5121: ("B", 255), 5123: ("H", 65535), 5125: ("I", 1), 5126: ("f", 1)}


class TooMuch(ValueError):
    pass


# ---- reading what world.py writes

def turned(n):
    """A node's own matrix: three rows of four."""
    x, y, z, w = n.get("rotation", (0, 0, 0, 1))
    size, at = n.get("scale", (1, 1, 1)), n.get("translation", (0, 0, 0))
    r = ((1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)), (2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)),
         (2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)))
    return tuple((*(c * s for c, s in zip(row, size)), t) for row, t in zip(r, at))


def times(a, b):
    return tuple((*(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)), sum(a[i][k] * b[k][3] for k in range(3)) + a[i][3]) for i in range(3))


SAME = (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 1, 0)


class Shape:
    """Triangles with one look. Corners are (place, normal, place on the picture, colour) in one row of eleven numbers."""
    def __init__(self, picture, both, holes, corners, triangles, water=False, ground=False):
        self.picture, self.both, self.holes, self.corners, self.triangles, self.water, self.ground, self.cut = picture, both, holes, corners, triangles, water, ground, {}

    def solid(self, grid, masks):
        """(corners, triangles) without its holes."""
        if not self.holes:
            return self.corners, self.triangles
        if grid not in self.cut:
            cells = masks(self.picture, self.holes, grid)
            corners, triangles = [], []
            for t in self.triangles:
                for piece in stamped([self.corners[i] for i in t], cells):
                    add(corners, triangles, piece)
            self.cut[grid] = corners, triangles
        return self.cut[grid]


class Scene:
    """The shapes of a file, in the game's axes, with their pictures; and what had to be left out."""
    def __init__(self, data):
        magic, _, size = struct.unpack_from("<3I", data)
        if magic != 0x46546C67 or size != len(data):
            raise ValueError("not a whole GLB file")
        long = struct.unpack_from("<I", data, 12)[0]
        self.doc, self.blob = json.loads(data[20:20 + long]), data[28 + long:]
        self.shapes, self.lost, self.read = [], {}, {}
        for root in self.doc["scenes"][self.doc.get("scene", 0)]["nodes"]:
            self.walk(root, ((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0)))        # the file's y is up; the game's is z
        del self.read

    def lose(self, what, n=1):
        self.lost[what] = self.lost.get(what, 0) + n

    def numbers(self, i):
        if i not in self.read:
            a = self.doc["accessors"][i]
            v = self.doc["bufferViews"][a["bufferView"]]
            kind, top = KINDS[a["componentType"]]
            wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
            flat = struct.unpack_from(f"<{wide * a['count']}{kind}", self.blob, v.get("byteOffset", 0) + a.get("byteOffset", 0))
            if a.get("normalized"):
                flat = [c / top for c in flat]
            self.read[i] = flat if wide == 1 else list(zip(*(flat[k::wide] for k in range(wide))))
        return self.read[i]

    def look(self, number):
        """(picture and whether it stops at its edge, both sides, share that must be there or None, colour, whether water); None: left out."""
        m = self.doc["materials"][number]
        extras, pbr, way = m.get("extras", {}), m["pbrMetallicRoughness"], m.get("alphaMode", "OPAQUE")
        colour, texture, picture = pbr.get("baseColorFactor", (1, 1, 1, 1)), pbr.get("baseColorTexture"), None
        if texture:
            t = self.doc["textures"][texture["index"]]
            v = self.doc["bufferViews"][self.doc["images"][t["source"]]["bufferView"]]
            s = self.doc["samplers"][t["sampler"]] if "sampler" in t else {}
            picture = self.blob[v["byteOffset"]:v["byteOffset"] + v["byteLength"]], (s.get("wrapS") == 33071, s.get("wrapT") == 33071)
        if extras.get("blend", 0) > 2:
            return self.lose("glows")
        if way != "OPAQUE" and not texture and "liquid" not in extras and colour[3] < .5:
            return self.lose("half clear without a picture")
        if way == "BLEND":
            self.lose("waters made solid" if "liquid" in extras else "half clear made solid or cut")
        elif way == "MASK":
            self.lose("with holes, cut out")
        return picture, m.get("doubleSided", False), colour[3] if way == "BLEND" else 1 if way == "MASK" else None, colour[:3], "liquid" in extras

    def walk(self, i, above):
        n = self.doc["nodes"][i]
        if "skin" in n:
            raise ValueError("a scene with skeletons: make it without --moving")
        m = times(above, turned(n))
        for p in self.doc["meshes"][n["mesh"]]["primitives"] if "mesh" in n else ():
            if p.get("mode", 4) != 4:
                self.lose("lines")
            elif look := self.look(p["material"]):
                picture, both, holes, colour, water = look
                a, corners, new, triangles = p["attributes"], [], {}, []
                places, normals = self.numbers(a["POSITION"]), self.numbers(a["NORMAL"])
                on = self.numbers(a["TEXCOORD_0"]) if picture else None
                shades = self.numbers(a["COLOR_0"]) if "COLOR_0" in a else None
                order = self.numbers(p["indices"]) if "indices" in p else range(len(places))
                for c in order:
                    if c not in new:
                        new[c] = len(corners)
                        shade = [x * y for x, y in zip(colour, shades[c])] if shades else colour
                        corners.append(placed(m, (*places[c], *normals[c], *(on[c] if on else (0, 0)), *shade)))
                for t in range(0, len(order), 3):
                    triangles.append(tuple(new[c] for c in order[t:t + 3]))
                self.shapes.append(Shape(picture, both, holes if picture else None, corners, triangles, water, n.get("name", "").startswith("ground ")))
        for child in n.get("children", ()):
            self.walk(child, m)


def placed(m, c):
    """A corner somewhere else. The turns here keep angles, so its normal goes the same way."""
    x, y, z, a, b, d = c[:6]
    n = [r[0] * a + r[1] * b + r[2] * d for r in m]
    long = math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]) or 1
    return (*(r[0] * x + r[1] * y + r[2] * z + r[3] for r in m), n[0] / long, n[1] / long, n[2] / long, *c[6:])


# ---- cutting

def kept(piece, away):
    """The part of a flat piece where away(corner) is not above 0."""
    far = [away(c) for c in piece]
    if max(far) <= 0:
        return piece
    if min(far) >= 0:
        return []
    out = []
    for i, c in enumerate(piece):
        d, before, b = far[i], far[i - 1], piece[i - 1]
        if (d > 0) != (before > 0):
            s = before / (before - d)
            out.append(tuple(p + (q - p) * s for p, q in zip(b, c)))
        if d <= 0:
            out.append(c)
    return out


def add(corners, triangles, piece):
    if len(piece) > 2:
        first = len(corners)
        corners.extend(piece)
        triangles.extend((first, first + i, first + i + 1) for i in range(1, len(piece) - 1))


def stamped(piece, cells):
    """The parts of a triangle that lie on cells (left, top, right, bottom, of a picture that repeats), moved into the picture itself."""
    u, v = [c[6] for c in piece], [c[7] for c in piece]
    left, right, top, bottom = min(u), max(u), min(v), max(v)
    for i in range(math.floor(left + NEAR), max(math.floor(left + NEAR) + 1, math.ceil(right - NEAR))):
        for k in range(math.floor(top + NEAR), max(math.floor(top + NEAR) + 1, math.ceil(bottom - NEAR))):
            for a, b, c, d in cells:
                # The outermost cells take what is a hair over the edge.
                a, b, c, d = i + a - NEAR * (a == 0), k + b - NEAR * (b == 0), i + c + NEAR * (c == 1), k + d + NEAR * (d == 1)
                if a >= right > left or c <= left < right or b >= bottom > top or d <= top < bottom:
                    continue
                part = piece
                for away in (lambda p: a - p[6], lambda p: p[6] - c, lambda p: b - p[7], lambda p: p[7] - d):
                    part = kept(part, away)
                    if len(part) < 3:
                        break
                else:
                    yield [(*p[:6], min(1, max(0, p[6] - i)), min(1, max(0, p[7] - k)), *p[8:]) for p in part]


def blocks(there):
    """Few rectangles that cover the true cells of a square grid, as shares of its side."""
    many, left, out = len(there), {(x, y) for y, row in enumerate(there) for x, on in enumerate(row) if on}, []
    while left:
        x, y = min(left, key=lambda c: (c[1], c[0]))
        wide = 1
        while (x + wide, y) in left:
            wide += 1
        high = 1
        while all((x + i, y + high) in left for i in range(wide)):
            high += 1
        left -= {(x + i, y + k) for i in range(wide) for k in range(high)}
        out.append((x / many, y / many, (x + wide) / many, (y + high) / many))
    return out


# ---- the tile

def behind(a, b, c, eye):
    """Whether an eye sees the back of a triangle; one at an endless height looks straight down."""
    u, v = [q - p for p, q in zip(a[:3], b)], [q - p for p, q in zip(a[:3], c)]
    up = u[0] * v[1] - u[1] * v[0]
    if eye[2] == math.inf:
        return up < 0
    return (u[1] * v[2] - u[2] * v[1]) * (eye[0] - a[0]) + (u[2] * v[0] - u[0] * v[2]) * (eye[1] - a[1]) + up * (eye[2] - a[2]) < 0


class Maker:
    """Keeps opened pictures, for the next tile shows mostly the same things."""
    def __init__(self, detail=256):
        self.detail, self.pictures, self.masks, self.small = detail, {}, {}, {}

    def picture(self, data):
        if data not in self.pictures:
            from PIL import Image
            image = Image.open(io.BytesIO(data))
            image.load()
            self.pictures[data] = image if image.mode in ("RGB", "RGBA") else image.convert("RGBA")
        return self.pictures[data]

    def cells(self, picture, share, grid):
        """The rectangles of a picture where something is; share: how solid all of it is."""
        key = picture[0], share, grid
        if key not in self.masks:
            from PIL import Image
            image = self.picture(picture[0])
            if image.mode == "RGB":
                there = [[share >= SOLID] * grid] * grid
            else:
                row = image.getchannel("A").resize((grid, grid), Image.Resampling.BOX).tobytes()
                there = [[a / 255 * share >= SOLID for a in row[k:k + grid]] for k in range(0, grid * grid, grid)]
            self.masks[key] = blocks(there)
        return self.masks[key]

    def paint(self, data):
        """A picture as it goes on the tile: small, solid, and where it had a hole the colour of the rest."""
        if data not in self.small:
            from PIL import Image, ImageStat
            image = self.picture(data)
            if image.mode == "RGBA":
                there = image.getchannel("A").point(lambda a: 255 * (a >= 64))
                mean = ImageStat.Stat(image.convert("RGB"), there).mean if there.getbbox() else (0, 0, 0)
                whole = Image.new("RGB", image.size, tuple(round(c) for c in mean))
                whole.paste(image.convert("RGB"), mask=there)
                image = whole
            share = min(1, self.detail / max(image.size))
            self.small[data] = image.resize([max(1, round(s * share)) for s in image.size], Image.Resampling.BOX if share < 1 else Image.Resampling.NEAREST)
        return self.small[data]

    def tile(self, scenes, radius=40, up=None, down=None, at=(0, 0, 0), life=False, eye=None):
        """(the GLB file, what is in it). scenes: [(Scene, where it goes: three rows of four)]"""
        up, down = UP * radius if up is None else up, DOWN * radius if down is None else down
        scenes = [(scene, tuple((*r[:3], r[3] - a) for r, a in zip(m, at))) for scene, m in scenes]
        rim, sight = [], None if life else (eye or (0, 0, math.inf))
        if not life:
            ground = [self.cropped(shape, m, 1, radius, up, down, None) for scene, m in scenes for shape in scene.shapes if shape.ground]
            if any(faces for _, faces in ground):
                down = min(down, DEEP - min(0, *(c[2] for corners, _ in ground for c in corners)))
                rim = [self.edge(corners, faces, radius, -down) for corners, faces in ground]
        for grid in GRIDS:
            looks, points, triangles = {None: [g for g in rim if g[1]]} if any(g[1] for g in rim) else {}, 0, 0
            try:
                for scene, m in scenes:
                    for shape in scene.shapes:
                        corners, faces = self.cropped(shape, m, grid, radius, up, down, sight)
                        points, triangles = points + len(corners), triangles + len(faces)
                        if points > POINTS or triangles > TRIANGLES:
                            raise TooMuch(f"over {POINTS} corners or {TRIANGLES} triangles, even with coarse holes: take a smaller radius")
                        if faces:
                            looks.setdefault(shape.picture, []).append((corners, faces))
                return self.write(looks, radius, life, grid)
            except TooMuch:
                if grid == GRIDS[-1]:
                    raise

    def cropped(self, shape, m, grid, radius, up, down, eye):
        corners, faces = shape.solid(grid, self.cells)
        corners = [placed(m, c) for c in corners]
        inner = (radius * math.cos(math.pi / SIDES)) ** 2
        fine = [c[0] * c[0] + c[1] * c[1] <= inner and -down <= c[2] <= up for c in corners]
        new, out, order = [], [], {}
        for f in faces:
            a, b, c = (corners[i] for i in f)
            if eye and not (shape.both or shape.water) and behind(a, b, c, eye):
                continue
            if fine[f[0]] and fine[f[1]] and fine[f[2]]:
                for i in f:
                    if i not in order:
                        order[i] = len(new)
                        new.append(corners[i])
                out.append(tuple(order[i] for i in f))
            else:
                add(new, out, self.rounded([a, b, c], radius, up, down))
        return new, out

    @staticmethod
    def edge(corners, faces, radius, low):
        """The side of the ground where it was cut round, from its edge down to the plate."""
        inner, out, order = radius * math.cos(math.pi / SIDES), [], []
        for f in faces:
            for i, k in zip(f, (*f[1:], f[0])):
                a, b = corners[i], corners[k]
                x, y = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
                n = (2 * math.floor(math.atan2(y, x) * SIDES / (2 * math.pi)) + 1) * math.pi / SIDES
                n = math.cos(n), math.sin(n), 0
                if all(abs(c[0] * n[0] + c[1] * n[1] - inner) < 1e-4 * radius for c in (a, b)):
                    add(out, order, [(*p, *n, 0, 0, *EARTH) for p in ((*a[:2], low), (*b[:2], low), b[:3], a[:3])])
        return out, order

    @staticmethod
    def rounded(piece, radius, up, down):
        for away in (lambda c: c[2] - up, lambda c: -down - c[2]):
            piece = kept(piece, away)
            if len(piece) < 3:
                return []
        inner = radius * math.cos(math.pi / SIDES)
        for i in range(SIDES):
            x, y = math.cos((2 * i + 1) * math.pi / SIDES), math.sin((2 * i + 1) * math.pi / SIDES)
            piece = kept(piece, lambda c: c[0] * x + c[1] * y - inner)
            if len(piece) < 3:
                return []
        return piece

    def write(self, looks, radius, life, grid):
        plain = [p for g in ([looks.pop(None)] if None in looks else []) for p in g]
        fits, own = {}, []
        for picture, groups in looks.items():
            if all(picture[1]) or all(self.once(corners, f) for corners, faces in groups for f in faces):
                fits[picture] = [self.moved(corners, faces, all(picture[1])) for corners, faces in groups]
            else:
                pieces = [self.divided(*g) for g in groups]
                own.append((sum(len(f) for _, f in pieces) - sum(len(f) for _, f in groups), picture, groups, pieces))
        own.sort(key=lambda o: o[0])
        room = SECTIONS - 1 - 1                 # one for what has no picture, and pages, which are counted when they are full
        while True:
            alone = own[max(0, len(own) - room):]
            shared = {**fits, **{p: pieces for _, p, _, pieces in own[:len(own) - len(alone)]}}
            pages = self.pages(shared)
            if len(alone) + len(pages) + 1 <= SECTIONS:
                break
            room -= len(alone) + len(pages) + 1 - SECTIONS
            if room < 0:
                raise TooMuch("more pictures than there are parts")
        s = gltf.Scene(yards=radius)
        parts = []
        low = min((c[2] for g in [plain, *looks.values()] for corners, _ in g for c in corners), default=0)
        if not life:
            plain.append(plate(radius, low))
        if plain:
            parts.append((None, plain))
        parts += [(self.paint(p[0]), groups) for _, p, groups, _ in alone] + pages
        points = triangles = 0
        ready = []
        for i, (image, groups) in enumerate(parts):
            corners, order, new = [], [], {}
            for cs, faces in groups:
                for f in faces:
                    for k in f:
                        if (c := cs[k]) not in new:
                            new[c] = len(corners)
                            corners.append(c)
                        order.append(new[c])
            points, triangles = points + len(corners), triangles + len(order) // 3
            columns = [[c[a:b] for c in corners] for a, b in ((0, 3), (3, 6), (6, 8), (8, 11))]
            shape = {"POSITION": s.points(columns[0], True), "NORMAL": s.points(columns[1]), "COLOR_0": s.shades([[min(1, max(0, v)) for v in c] for c in columns[3]])}
            if image:
                shape["TEXCOORD_0"] = s.points(columns[2])
            ready.append((shape, s.corners(order), s.material(f"part {i}", s.picture(image, f"part {i}") if image else None)))
        s.node("tile", s.node("world", turn=(-math.sin(math.pi / 4), 0, 0, math.cos(math.pi / 4))), s.mesh("tile", ready))
        data = s.bytes()
        if len(data) > FILE:
            raise TooMuch(f"a file of {len(data) >> 20} MiB: take smaller pictures")
        return data, {"parts": len(parts), "pages": len(pages), "corners": points, "triangles": triangles, "holes cut into": grid, "megabytes": round(len(data) / 1e6, 1)}

    @staticmethod
    def once(corners, f):
        """Whether a triangle lies within one copy of its picture."""
        return all(max(v) - math.floor(min(v) + NEAR) <= 1 + NEAR for v in ([corners[i][k] for i in f] for k in (6, 7)))

    @staticmethod
    def moved(corners, faces, stops):
        out, order, new = [], [], {}
        for f in faces:
            u, v = (0, 0) if stops else (math.floor(min(corners[i][k] for i in f) + NEAR) for k in (6, 7))
            for i in f:
                if (i, u, v) not in new:
                    new[i, u, v] = len(out)
                    c = corners[i]
                    out.append((*c[:6], min(1, max(0, c[6] - u)), min(1, max(0, c[7] - v)), *c[8:]))
            order.append(tuple(new[i, u, v] for i in f))
        return out, order

    @staticmethod
    def divided(corners, faces):
        out, order = [], []
        for f in faces:
            for piece in stamped([corners[i] for i in f], [(0, 0, 1, 1)]):
                add(out, order, piece)
        return out, order

    def pages(self, shared):
        """[(page, its triangles)]: the pictures in rows, the highest first."""
        from PIL import Image
        out, x, y, high = [], PAGE, PAGE, 0
        for picture, groups in sorted(shared.items(), key=lambda p: (-self.paint(p[0][0]).height, -self.paint(p[0][0]).width)):
            image = self.paint(picture[0])
            wide, tall = image.width + 2 * RIM, image.height + 2 * RIM
            if x + wide > PAGE:
                x, y = 0, y + high
                high = tall
            if y + tall > PAGE:
                out.append((Image.new("RGB", (PAGE, PAGE)), []))
                x, y, high = 0, 0, tall
            page, mine = out[-1]
            page.paste(image.resize((wide, tall), Image.Resampling.NEAREST), (x, y))        # its edge, drawn out
            page.paste(image, (x + RIM, y + RIM))
            # A pixel's middle to a pixel's middle, so that no neighbour is touched.
            left, top, across, along = x + RIM + .5, y + RIM + .5, image.width - 1, image.height - 1
            mine += [([(*c[:6], (left + c[6] * across) / PAGE, (top + c[7] * along) / PAGE, *c[8:]) for c in corners], faces) for corners, faces in groups]
            x += wide
        if out and len(out) == 1:
            page, mine = out[0]
            tall = next(h for h in (256, 512, 1024, PAGE) if h >= min(PAGE, y + high))
            if tall < PAGE:
                out[0] = page.crop((0, 0, PAGE, tall)), [([(*c[:7], c[7] * PAGE / tall, *c[8:]) for c in corners], faces) for corners, faces in mine]
        return out


def plate(radius, low):
    rim = [(radius * math.cos(2 * math.pi * i / SIDES), radius * math.sin(2 * math.pi * i / SIDES), low, 0, 0, 1, 0, 0, *PLATE) for i in range(SIDES)]
    return rim, [(0, i, i + 1) for i in range(1, SIDES - 1)]


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("scene", type=Path)
    a.add_argument("out", type=Path)
    a.add_argument("--radius", type=float, default=40)
    a.add_argument("--up", type=float)
    a.add_argument("--down", type=float)
    a.add_argument("--at", type=lambda t: tuple(float(v) for v in t.split(",")), default=(0, 0, 0))
    a.add_argument("--detail", type=int, default=256)
    a.add_argument("--eye", type=lambda t: tuple(float(v) for v in t.split(",")))
    a.add_argument("--life", action="store_true")
    o = a.parse_args()
    if o.out.resolve().is_relative_to(Path(__file__).resolve().parents[2]):
        sys.exit("not into the repository: the file holds the game's own models and textures")
    scene = Scene(o.scene.read_bytes())
    data, told = Maker(o.detail).tile([(scene, SAME)], o.radius, o.up, o.down, o.at, o.life, o.eye)
    part = o.out.with_suffix(".part")
    part.write_bytes(data)
    part.replace(o.out)
    print(json.dumps({"file": str(o.out), **told, "looks": scene.lost}, indent=1))


if __name__ == "__main__":
    main()
