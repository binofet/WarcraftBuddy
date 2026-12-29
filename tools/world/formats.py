"""The game client's world files (version 3.3.5a) as plain numbers: map tiles (WDT, ADT), buildings (WMO), scenery models (M2),
and the walking mesh the characters use (MMAP over Detour). Bytes in, numbers out: nothing here opens a file or needs the client.

The layouts are the publicly documented ones (wowdev.wiki). Everything comes out in the game's own axes: x north, y west, z up, in yards.
"""
import math
import struct
from types import SimpleNamespace as Thing

TILE = 1600 / 3                                 # yards along a map tile; 64 x 64 of them make a map, with (0, 0) in the middle
SQUARE = TILE / 16                              # a tile has 16 x 16 squares of ground,
STEP = SQUARE / 8                               # and a square 8 x 8 fields
MIDDLE = 32 * TILE


def chunks(data, at=0, end=None):
    """(name, where its content starts, its size) of each piece."""
    end = len(data) if end is None else end
    while at + 8 <= end:
        size = struct.unpack_from("<I", data, at + 4)[0]
        yield data[at:at + 4][::-1].decode("latin-1"), at + 8, size
        at += 8 + size


def pieces(data, at=0, end=None):
    """The first piece of each name."""
    out = {}
    for name, where, size in chunks(data, at, end):
        out.setdefault(name, data[where:where + size])
    return out


def text_at(data, at):
    return data[at:data.index(0, at)].decode("latin-1")


def texts(data):
    return [t.decode("latin-1") for t in data.split(b"\0") if t]


def rows(form, data):
    return list(struct.iter_unpack("<" + form, data[:len(data) // struct.calcsize("<" + form) * struct.calcsize("<" + form)]))


def tile_of(x, y):
    """The two numbers in a tile's file name: map_<column>_<row>.adt."""
    return math.floor(32 - y / TILE), math.floor(32 - x / TILE)


# ---- turns: quaternions (x, y, z, w)

def turn(axis, degrees):
    half = math.radians(degrees) / 2
    return tuple(math.sin(half) if i == axis else 0.0 for i in range(3)) + (math.cos(half),)


def both(a, b):
    """First b, then a."""
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def turned(q, v):
    x, y, z, w = q
    tx, ty, tz = 2 * (y * v[2] - z * v[1]), 2 * (z * v[0] - x * v[2]), 2 * (x * v[1] - y * v[0])
    return (v[0] + w * tx + y * tz - z * ty, v[1] + w * ty + z * tx - x * tz, v[2] + w * tz + x * ty - y * tx)


def placed(thing, v):
    """A point of a model where the map has put it."""
    return tuple(p + thing.scale * c for p, c in zip(thing.at, turned(thing.turn, v)))


def _place(at, around, scale):
    # The file has y up and counts from the map's corner. Nothing at all stands for the middle: the one building of a map without ground.
    if at[0] == 0 and at[2] == 0:
        at = MIDDLE, at[1], MIDDLE
    return {"at": (MIDDLE - at[2], MIDDLE - at[0], at[1]), "scale": scale,
            "turn": both(turn(2, around[1] + 180), both(turn(1, around[0]), turn(0, around[2])))}


# ---- the map

def world(data):
    """A WDT: whether its tiles' painting is of the fine kind, which tiles there are, and the one building of a map without ground."""
    p = pieces(data)
    flags = struct.unpack_from("<I", p["MPHD"])[0]
    there = {(i % 64, i // 64) for i, (f, _) in enumerate(rows("II", p["MAIN"])) if f & 1}
    return Thing(fine=bool(flags & 0x84), tiles=there, buildings=_buildings(p.get("MODF", b""), texts(p.get("MWMO", b""))))


def _buildings(data, names):
    out = []
    for name, number, x, y, z, a, b, c, *_, flags, doodads, _, _ in rows("II3f3f6f4H", data):
        out.append(Thing(name=names[name], number=number, set=doodads, **_place((x, y, z), (a, b, c), 1.0)))
    return out


def _named(offsets, data):
    return [text_at(data, o) for (o,) in rows("I", offsets)]


def tile(data, fine):
    """An ADT: its squares of ground with their water, and what stands on it."""
    p = pieces(data)
    models, buildings = _named(p["MMID"], p["MMDX"]), _named(p["MWID"], p["MWMO"])
    out = Thing(textures=texts(p["MTEX"]), squares=[], models=[], buildings=_buildings(p["MODF"], buildings))
    for name, number, x, y, z, a, b, c, scale, _ in rows("II3f3f2H", p["MDDF"]):
        out.models.append(Thing(name=models[name], number=number, **_place((x, y, z), (a, b, c), scale / 1024)))
    wet = _water(p.get("MH2O", b""))
    for name, at, size in chunks(data):
        if name == "MCNK":
            out.squares.append(_square(data, at, size, fine))
            out.squares[-1].water = (wet[len(out.squares) - 1] if wet else []) or _old_water(data, at, size)
    return out


def _square(data, at, size, fine):
    flags, column, row, layers = struct.unpack_from("<4I", data, at)
    holes = struct.unpack_from("<H", data, at + 60)[0]
    corner = struct.unpack_from("<3f", data, at + 104)
    # Its parts are found by their places in the head: the sizes some of them give are wrong, the normals' in every file.
    where = {n: at - 8 + struct.unpack_from("<I", data, at + o)[0] for n, o in (("MCVT", 20), ("MCNR", 24), ("MCLY", 28), ("MCAL", 36), ("MCCV", 116))}
    part = lambda n, size: data[where[n] + 8:where[n] + 8 + size]
    paint = where["MCAL"]
    painted = []
    for texture, how, begin, _ in rows("4I", part("MCLY", 16 * layers)):
        painted.append((texture, _alpha(data, paint + 8 + begin, how, fine, not flags & 0x8000) if how & 0x100 else None))
    colours = part("MCCV", 580) if flags & 0x40 else None
    return Thing(column=column, row=row, corner=corner, heights=struct.unpack_from("<145f", part("MCVT", 580)),
                 normals=[tuple(c / 127 for c in n) for n in rows("3b", part("MCNR", 435))], holes=holes, layers=painted,
                 colours=[(r, g, b) for b, g, r, _ in rows("4B", colours)] if colours else None)


def _alpha(data, at, how, fine, mend):
    """How strongly a layer covers the one below: 64 x 64 bytes."""
    if how & 0x200:                             # runs: fill or copy
        out = bytearray()
        while len(out) < 4096:
            n = data[at] & 0x7F
            if data[at] & 0x80:
                out += data[at + 1:at + 2] * n
                at += 2
            else:
                out += data[at + 1:at + 1 + n]
                at += 1 + n
        return bytes(out[:4096])
    if fine:
        return bytes(data[at:at + 4096])
    out = bytearray(v for b in data[at:at + 2048] for v in ((b & 15) * 17, (b >> 4) * 17))
    if mend:                                    # the last row and column are not painted in these: the ones before go for them
        for i in range(64):
            out[i * 64 + 63] = out[i * 64 + 62]
        out[63 * 64:] = out[62 * 64:63 * 64]
    return bytes(out)


def _water(data):
    """For each of the 256 squares its sheets of liquid."""
    out = []
    for i in range(256 if data else 0):
        first, many, _ = struct.unpack_from("<3I", data, 12 * i)
        sheets = []
        for k in range(many):
            kind, form, low, _, x, y, wide, long, there, points = struct.unpack_from("<2H2f4B2I", data, first + 24 * k)
            n = (wide + 1) * (long + 1)
            bits = int.from_bytes(data[there:there + (wide * long + 7) // 8], "little") if there else -1
            heights = struct.unpack_from(f"<{n}f", data, points) if points and form != 2 else (low,) * n
            # How deep it is, 0 to 1, where the file says so; without, it counts as deep.
            deep = data[points + 4 * n * (form == 0):][:n] if points and form in (0, 2) else b""
            sheets.append(Thing(kind=kind, x=x, y=y, wide=wide, long=long, heights=heights, deep=[d / 255 for d in deep] or [1] * n,
                                there=[bool(bits >> j & 1) for j in range(wide * long)]))
        out.append(sheets)
    return out


def _old_water(data, at, size):
    """The sheets of a square as older tiles have them, about one in ten: a whole square each, some of its fields dry."""
    flags = struct.unpack_from("<I", data, at)[0]
    begin, long = struct.unpack_from("<2I", data, at + 96)
    begin, sheets = at + begin, []              # past the name and size of the piece
    for bit, kind in ((4, 13), (8, 14), (16, 19), (32, 20)) if long > 8 else ():
        if flags & bit and begin + 720 <= at + size:
            low, high = struct.unpack_from("<2f", data, begin)
            # A corner with no water has the largest number there is for its height.
            heights = [min(h, high) for _, h in struct.iter_unpack("<If", data[begin + 8:begin + 656])]
            sheets.append(Thing(kind=kind, x=0, y=0, wide=8, long=8, heights=[low] * 81 if kind == 14 else heights,       # the sea is flat
                                there=[f & 15 != 15 for f in data[begin + 656:begin + 720]]))
            sheets[-1].deep = [1] * 81 if kind > 14 else [data[begin + 8 + 8 * i] / 255 for i in range(81)]
            begin += 804
    return sheets


def ground(square):
    """Points, normals, places on the texture and triangles of a square of ground; its corner is the point (0, 0, 0)."""
    points, on = [], []
    for i, h in enumerate(square.heights):
        r, c = divmod(i, 17)                    # nine at the corners of the fields, then eight in their middles
        r, c = (r, c) if c < 9 else (r + .5, c - 8.5)
        points.append((-r * STEP, -c * STEP, h))
        on.append((c / 8, r / 8))
    triangles = []
    for r in range(8):
        for c in range(8):
            if square.holes >> (r // 2 * 4 + c // 2) & 1:
                continue
            a, m = r * 17 + c, r * 17 + c + 9
            for v, w in ((a, a + 17), (a + 17, a + 18), (a + 18, a + 1), (a + 1, a)):
                triangles += m, v, w
    return points, square.normals, on, triangles


def sheet(water, corner):
    """A sheet of liquid on a square: points in the world and triangles."""
    points = [(corner[0] - (water.y + r) * STEP, corner[1] - (water.x + c) * STEP, water.heights[r * (water.wide + 1) + c])
              for r in range(water.long + 1) for c in range(water.wide + 1)]
    return points, _fields(water.wide, water.long, water.there, False)


def _fields(wide, long, there, over):
    out = []
    for r in range(long):
        for c in range(wide):
            if there[r * wide + c]:
                a, d = r * (wide + 1) + c, (r + 1) * (wide + 1) + c
                out += (a, a + 1, d + 1, a, d + 1, d) if over else (a, d, d + 1, a, d + 1, a + 1)
    return out


# ---- buildings

def building(data):
    """The root file of a WMO."""
    p = pieces(data)
    _, groups, _, _, _, _, _, ambient, _, *_, flags, _ = struct.unpack_from("<7I4sI6f2H", p["MOHD"])
    materials = []
    for how, _, blend, picture, *_ in rows("16I", p["MOMT"]):
        materials.append(Thing(texture=text_at(p["MOTX"], picture), blend=blend, bare=bool(how & 1), both=bool(how & 4),
                               clamp=(bool(how & 0x40), bool(how & 0x80))))
    doodads = []
    for name, x, y, z, a, b, c, d, scale, blue, green, red, _ in rows("I3f4ff4B", p.get("MODD", b"")):
        doodads.append(Thing(name=text_at(p["MODN"], name & 0xFFFFFF), at=(x, y, z), turn=(a, b, c, d), scale=scale, colour=(red, green, blue)))
    return Thing(groups=groups, ambient=(ambient[2], ambient[1], ambient[0]), flags=flags, materials=materials, doodads=doodads,
                 sets=[(first, many) for _, first, many, _ in rows("20s3I", p.get("MODS", b""))],
                 fogs=[(colour, end, end * start) for _, _, _, _, _, _, end, start, colour, *_ in rows("I3f2f2fI2fI", p.get("MFOG", b""))])


def room(data, root):
    """One group of a WMO: a room or an outer part."""
    at = next(where for name, where, _ in chunks(data) if name == "MOGP")
    _, _, flags, *box = struct.unpack_from("<3I6f", data, at)
    outer = struct.unpack_from("<H", data, at + 40)[0]              # the pieces before the ones that are wholly inside
    liquid = struct.unpack_from("<I", data, at + 52)[0]
    fog = data[at + 48]                                            # the first of up to four
    p = pieces(data, at + 68)
    parts = [Thing(first=first, many=many, last=last, material=material)
             for *_, first, many, _, last, _, material in rows("6hI3H2B", p.get("MOBA", b""))]
    inside = bool(flags & 0x2000) and not flags & 0x48
    colours = None
    if inside and "MOCV" in p:
        begin = parts[outer - 1].last + 1 if 0 < outer <= len(parts) else 0
        colours = [_light(r, g, b, a, i < begin) for i, (b, g, r, a) in enumerate(rows("4B", p["MOCV"]))]
    return Thing(inside=inside, fog=fog, box=(tuple(box[:3]), tuple(box[3:])), points=rows("3f", p.get("MOVT", b"")), normals=rows("3f", p.get("MONR", b"")),
                 on=rows("2f", p.get("MOTV", b"")), triangles=[i for i, in rows("H", p.get("MOVI", b""))], parts=parts, colours=colours,
                 doodads=[i for i, in rows("H", p.get("MODR", b""))], water=_pool(p["MLIQ"], liquid, root.flags, flags) if "MLIQ" in p else None)


def _light(r, g, b, a, outer):
    """The light painted on a corner of a room, 1 for the texture as it is. The fourth number says how far daylight takes over near
    a door (there the painted light fades), and elsewhere how much brighter it is still. The client doubles what is painted: measured on
    29 December 2026 in a film of the real client in the Stockade, where walls painted (28, 28, 34) and (35, 35, 56) on a texture of
    (155, 154, 143) came out as (33, 29, 37) and (42, 38, 56); doubled they are (34, 34, 38) and (43, 42, 63), as painted half that.
    Above 1 is cut off, so what is right beside a lamp is a little duller than in the game."""
    by = 2 * (1 - a / 255 if outer else 1 + a / 64) / 255
    return min(1, r * by), min(1, g * by), min(1, b * by)


def _pool(data, liquid, root, flags):
    wide1, long1, wide, long, x, y, z, _ = struct.unpack_from("<4I3fH", data)
    heights = [h for _, h in rows("If", data[30:30 + 8 * wide1 * long1])]
    fields = data[30 + 8 * wide1 * long1:][:wide * long]
    points = [(x + c * STEP, y + r * STEP, heights[r * wide1 + c]) for r in range(long1) for c in range(wide1)]
    number = liquid - 1 if root & 4 else liquid                     # in the older ones: water, ocean, magma, slime, over and over
    if number >= 20:
        kind = number + 1
    else:
        kind = (14 if flags & 0x80000 else 13, 14, 19, 20)[number & 3]
    return Thing(kind=kind, points=points, triangles=_fields(wide, long, [f & 15 != 15 for f in fields], True))


# ---- scenery

def model(m, skin, first=None):
    """A model as it stands in its file. `first(track, form, by)` gives the first value of a moving number; without it all is visible."""
    many = lambda at, data=m: struct.unpack_from("<II", data, at)
    shorts = lambda at, form="H", data=m: (lambda n, a: struct.unpack_from(f"<{n}{form}", data, a))(*many(at, data))
    n, at = many(0x3C)
    corners = [struct.unpack_from("<3f8x3f2f", m, at + 48 * i) for i in range(n)]
    n, at = many(0x50)
    textures = []
    for i in range(n):
        kind, wraps, size, where = struct.unpack_from("<4I", m, at + 16 * i)
        textures.append((m[where:where + size].rstrip(b"\0").decode("latin-1") if kind == 0 else None, (not wraps & 1, not wraps & 2)))
    n, at = many(0x70)
    looks = [struct.unpack_from("<HH", m, at + 4 * i) for i in range(n)]
    lookup, weights = shorts(0x80), shorts(0x90)
    local, triangles = shorts(4, data=skin), shorts(12, data=skin)
    n, at = many(28, skin)
    meshes = [struct.unpack_from("<10H", skin, at + 48 * i) for i in range(n)]
    n, at = many(36, skin)
    parts = []
    for i in range(n):
        _, _, _, mesh, _, tint, look, _, _, texture, _, weight, _ = struct.unpack_from("<BbHHHhHHHHHHH", skin, at + 24 * i)
        _, high, _, _, begin, much = meshes[mesh][:6]
        how, blend = looks[look]
        name, clamp = textures[lookup[texture]]
        seen, colour = 1, (1, 1, 1)
        if first and weight < len(weights) and weights[weight] < many(0x58)[0]:
            seen = first(many(0x58)[1] + 20 * weights[weight], "h", 32767)
        if first and 0 <= tint < many(0x48)[0]:
            colour = tuple(first(many(0x48)[1] + 40 * tint, "3f", 1))
            seen *= first(many(0x48)[1] + 40 * tint + 20, "h", 32767)
        begin += high << 16
        if name and seen > 0:
            parts.append(Thing(texture=name, clamp=clamp, blend=blend, bare=bool(how & 1), both=bool(how & 4), seen=min(1, seen), colour=colour,
                               triangles=[local[t] for t in triangles[begin:begin + much]]))
    return Thing(points=[c[:3] for c in corners], normals=[c[3:6] for c in corners], on=[c[6:] for c in corners], parts=parts)


# ---- the walking mesh

def walking(data):
    """A tile of the walking mesh: triangles in game coordinates, each with what its polygon is (Detour's flags and area)."""
    magic, detour, _, size = struct.unpack_from("<4I", data)
    if magic != 0x4D4D4150 or detour != 7 or size != len(data) - 56:       # the same bounds as src/nav/nav.cpp
        raise ValueError("no walking mesh tile of the kind known here")
    at = 56
    _, _, _, _, _, _, polygons, corners, links, details, extra, triangles = struct.unpack_from("<12i", data, at)
    at += 100
    points = rows("3f", data[at:at + 12 * corners])
    at += 12 * corners
    polys = [struct.unpack_from("<I6H6HHBB", data, at + 32 * i) for i in range(polygons)]
    at += 32 * polygons + 16 * links                                # links with 64 bit references, as the realm builds them
    parts = [struct.unpack_from("<2I2B2x", data, at + 12 * i) for i in range(details)]
    at += 12 * details
    more = rows("3f", data[at:at + 12 * extra])
    at += 12 * extra
    small = rows("4B", data[at:at + 4 * triangles])
    out = []
    for poly, (base, begin, _, n) in zip(polys, parts):
        flags, corner, kind = poly[13:]
        for a, b, c, _ in small[begin:begin + n]:
            # Detour's (x, y, z) is the game's (y, z, x)
            out.append((tuple((p[2], p[0], p[1]) for p in (points[poly[1 + v]] if v < corner else more[base + v - corner] for v in (a, b, c))),
                        flags, kind & 63))
    return out
