"""The installed game client's own files, read only: archives (MPQ), tables (DBC), pictures (BLP) and models (M2).

The same reader as dev/switcher/models.py of the owner's stream repository. What it reads belongs to the game's maker: none of it
is written into the repository or onto the site, only finished pictures are.
"""
import base64
import bz2
import io
import os
from pathlib import Path
import struct
import zlib

CLIENT = Path(os.environ.get("WB_GAME_DATA") or Path.home() / "Games/ChromieCraft_3.3.5a/Data")
# The client's own order: what comes first wins.
ARCHIVES = ("enUS/patch-enUS-3", "patch-3", "enUS/patch-enUS-2", "patch-2", "enUS/patch-enUS", "patch", "enUS/lichking-locale-enUS", "lichking",
            "enUS/expansion-locale-enUS", "expansion", "enUS/locale-enUS", "enUS/base-enUS", "common-2", "common")


def _table():
    seed, out = 0x100001, [0] * 1280
    for i in range(256):
        for k in range(5):
            seed = (seed * 125 + 3) % 0x2AAAAB
            high = (seed & 0xFFFF) << 16
            seed = (seed * 125 + 3) % 0x2AAAAB
            out[i + k * 256] = high | seed & 0xFFFF
    return out


CRYPT = _table()


def _hash(text, kind):
    a, b = 0x7FED7FED, 0xEEEEEEEE
    for c in text.upper().replace("/", "\\").encode("latin-1"):
        a = (CRYPT[kind * 256 + c] ^ (a + b)) & 0xFFFFFFFF
        b = (c + a + b + (b << 5) + 3) & 0xFFFFFFFF
    return a


def _open(data, key):
    b, out = 0xEEEEEEEE, []
    for v in struct.unpack(f"<{len(data) // 4}I", data[:len(data) // 4 * 4]):
        b = (b + CRYPT[0x400 + (key & 0xFF)]) & 0xFFFFFFFF
        v ^= (key + b) & 0xFFFFFFFF
        key = ((~key << 21) + 0x11111111 | key >> 11) & 0xFFFFFFFF
        b = (v + b + (b << 5) + 3) & 0xFFFFFFFF
        out.append(v)
    return struct.pack(f"<{len(out)}I", *out) + data[len(data) // 4 * 4:]


class Archive:
    """An MPQ, as far as the client's own need it."""
    def __init__(self, path):
        self.file = open(path, "rb")
        head = self.file.read(44)
        if head[:4] != b"MPQ\x1a":
            raise ValueError(f"{path} is no archive")
        version, shift, hashes, blocks, many, self.count = struct.unpack("<HHIIII", head[12:32])
        top = struct.unpack("<QHH", head[32:44]) if version else (0, 0, 0)
        self.sector = 512 << shift
        self.names = {}
        raw = _open(self._at(hashes + (top[1] << 32), many * 16), _hash("(hash table)", 3))
        for i in range(many):
            a, b, _, block = struct.unpack_from("<IIII", raw, i * 16)
            if block < self.count:
                self.names[a, b] = block
        self.blocks = _open(self._at(blocks + (top[2] << 32), self.count * 16), _hash("(block table)", 3))
        self.high = self._at(top[0], self.count * 2) if top[0] else bytes(self.count * 2)

    def _at(self, where, size):
        self.file.seek(where)
        return self.file.read(size)

    def read(self, name):
        block = self.names.get((_hash(name, 1), _hash(name, 2)))
        if block is None:
            return None
        where, packed, size, flags = struct.unpack_from("<IIII", self.blocks, block * 16)
        where += struct.unpack_from("<H", self.high, block * 2)[0] << 32
        if not flags & 0x80000000 or flags & 0x02000000:
            return None
        key = None
        if flags & 0x10000:
            key = _hash(name.replace("/", "\\").split("\\")[-1], 3)
            if flags & 0x20000:
                key = ((key + (where & 0xFFFFFFFF)) & 0xFFFFFFFF) ^ size
        raw = self._at(where, packed)
        if flags & 0x01000000:                                   # in one piece
            return self._unpack(_open(raw, key) if key is not None else raw, size, flags)
        if not flags & 0x300:
            return raw if key is None else b"".join(_open(raw[i:i + self.sector], key + i // self.sector) for i in range(0, size, self.sector))
        n = -(-size // self.sector)
        offsets = raw[:4 * (n + 1)]
        offsets = struct.unpack(f"<{n + 1}I", _open(offsets, (key - 1) & 0xFFFFFFFF) if key is not None else offsets)
        out = []
        for i in range(n):
            part = raw[offsets[i]:offsets[i + 1]]
            out.append(self._unpack(_open(part, (key + i) & 0xFFFFFFFF) if key is not None else part, min(self.sector, size - i * self.sector), flags))
        return b"".join(out)

    @staticmethod
    def _unpack(part, size, flags):
        if len(part) >= size or not flags & 0x200:
            return part[:size]
        how, part = part[0], part[1:]
        if how == 2:
            return zlib.decompress(part)
        if how == 0x10:
            return bz2.decompress(part)
        raise ValueError(f"packed in a way not known here: {how:#x}")


RATE = 10                                    # frames a second of a movement; the page fills in between


class Moves:
    """How a model's bones stand and what moves in its textures."""
    def __init__(self, m):
        self.m = m
        self.many = lambda at: struct.unpack_from("<II", m, at)
        n, at = self.many(0x14)
        self.rounds = struct.unpack_from(f"<{n}I", m, at)
        n, at = self.many(0x1C)
        rows = [struct.unpack_from("<HHI", m, at + 64 * i) + struct.unpack_from("<I", m, at + 64 * i + 12) + struct.unpack_from("<H", m, at + 64 * i + 62) for i in range(n)]
        self.which = next((i for i, r in enumerate(rows) if r[0] == 0), 0)             # 0: stands
        for _ in rows:
            if not rows[self.which][3] & 0x40:                                         # the same as another
                break
            self.which = rows[self.which][4]
        self.long = rows[self.which][2] if rows else 0

    def keys(self, at, form):
        """(length of its round or 0, times, values) of a track while the model stands."""
        size, (_, turn), (n, times), (k, values) = struct.calcsize("<" + form), struct.unpack_from("<Hh", self.m, at), self.many(at + 4), self.many(at + 12)
        which = 0 if turn >= 0 else self.which
        if which >= min(n, k):
            return 0, (), ()
        n, times = self.many(times + 8 * which)
        k, values = self.many(values + 8 * which)
        if not n or max(times + 4 * n, values + size * k) > len(self.m):               # those of a rare movement lie in a file of their own
            return 0, (), ()
        return self.rounds[turn] if turn >= 0 else 0, struct.unpack_from(f"<{n}I", self.m, times), [struct.unpack_from("<" + form, self.m, values + size * i) for i in range(k)]

    def first(self, at, form, by):
        values = self.keys(at, form)[2]
        if not values:
            return 1 if len(form) == 1 else [1, 1, 1]
        return values[0][0] / by if len(form) == 1 else list(values[0])

    def slide(self, at):
        """How far a texture runs in a second."""
        _, times, values = self.keys(at, "3f")
        long = times[-1] - times[0] if times else 0
        return [(values[-1][i] - values[0][i]) * 1000 / long for i in (0, 1)] if long else [0, 0]

    def at(self, track, t, none):
        turn, times, values = track
        if not values:
            return none
        t = t % turn if turn else t
        i = next((i for i, v in enumerate(times) if v > t), len(times))
        if i in (0, len(times)):
            return values[max(0, i - 1)]
        a, b, f = values[i - 1], values[i], (t - times[i - 1]) / (times[i] - times[i - 1])
        if len(a) == 4 and sum(x * y for x, y in zip(a, b)) < 0:
            b = [-v for v in b]
        return [x + (y - x) * f for x, y in zip(a, b)]

    def stand(self):
        """For each frame the 3 x 4 matrix of every bone, row by row."""
        n, at = self.many(0x2C)
        bones = []
        for i in range(n):
            o = at + 88 * i
            turn, times, values = self.keys(o + 36, "4h")
            whole = [[(v + 32768 if v < 0 else v - 32767) / 32767 for v in q] for q in values]
            bones.append((struct.unpack_from("<h", self.m, o + 8)[0], self.keys(o + 16, "3f"), (turn, times, whole), self.keys(o + 56, "3f"), struct.unpack_from("<3f", self.m, o + 76)))
        still = not any(len(t[1]) > 1 for b in bones for t in b[1:4])
        frames = []
        for f in range(1 if still else max(1, round(self.long / 1000 * RATE))):
            t, done = f * 1000 / RATE, []
            for parent, move, turn, size, (px, py, pz) in bones:
                (x, y, z, w), s, d = self.at(turn, t, (0, 0, 0, 1)), self.at(size, t, (1, 1, 1)), self.at(move, t, (0, 0, 0))
                k = (x * x + y * y + z * z + w * w) ** .5 or 1
                x, y, z, w = x / k, y / k, z / k, w / k
                r = [[(1 - 2 * (y * y + z * z)) * s[0], 2 * (x * y - z * w) * s[1], 2 * (x * z + y * w) * s[2]],
                     [2 * (x * y + z * w) * s[0], (1 - 2 * (x * x + z * z)) * s[1], 2 * (y * z - x * w) * s[2]],
                     [2 * (x * z - y * w) * s[0], 2 * (y * z + x * w) * s[1], (1 - 2 * (x * x + y * y)) * s[2]]]
                own = [[*row, p + v - row[0] * px - row[1] * py - row[2] * pz] for row, p, v in zip(r, (px, py, pz), d)]
                if 0 <= parent < len(done):
                    a = [done[parent][i:i + 4] for i in (0, 4, 8)]
                    own = [[sum(row[k] * own[k][c] for k in range(3)) + (row[3] if c == 3 else 0) for c in range(4)] for row in a]
                done.append([v for row in own for v in row])
            frames.append(done)
        return frames, n


class Game:
    def __init__(self, folder=CLIENT):
        self.archives = [Archive(p) for a in ARCHIVES if (p := folder / (a + ".MPQ")).exists()]
        if not self.archives:
            raise FileNotFoundError(f"no archives in {folder}")
        self.tables = {}

    def read(self, name):
        for a in self.archives:
            if (data := a.read(name)) is not None:
                return data
        raise FileNotFoundError(name)

    def has(self, name):
        return any((_hash(name, 1), _hash(name, 2)) in a.names for a in self.archives)

    def rows(self, table):
        self.row(table, None)
        return (self.row(table, n) for n in self.tables[table][2])

    def raw(self, table):
        """Every row of a table, also of one without numbers, and what turns a field into text."""
        data = self.read(f"DBFilesClient\\{table}.dbc")
        many, fields, size, _ = struct.unpack("<4I", data[4:20])
        texts = 20 + many * size
        return [struct.unpack_from(f"<{fields}I", data, 20 + i * size) for i in range(many)], lambda at: data[texts + at:data.index(0, texts + at)].decode()

    def row(self, table, number):
        """A row of a table as whole numbers, and what turns one of them into text."""
        if table not in self.tables:
            data = self.read(f"DBFilesClient\\{table}.dbc")
            many, fields, size, _ = struct.unpack("<4I", data[4:20])
            rows = {struct.unpack_from("<I", data, 20 + i * size)[0]: 20 + i * size for i in range(many)}
            self.tables[table] = data, fields, rows, 20 + many * size
        data, fields, rows, texts = self.tables[table]
        if number is None:
            return None
        if number not in rows:
            raise ValueError(f"{table} has no {number}")
        return struct.unpack_from(f"<{fields}I", data, rows[number]), lambda at: data[texts + at:data.index(0, texts + at)].decode()

    def image(self, name):
        from PIL import Image
        raw = self.read(name)
        if raw[:4] == b"BLP2" and raw[8] == 1:                   # with a palette: Pillow 12.1 takes the palette's fourth byte for the alpha
            w, h, at = struct.unpack_from("<3I", raw, 12)
            many, depth, colours = w * h, raw[9], raw[148:1172]
            image = Image.frombytes("P", (w, h), raw[at:at + many])
            image.putpalette(colours, "BGRX")
            image, bits = image.convert("RGB").convert("RGBA"), raw[at + many:at + many + many * depth // 8]
            if depth:
                top = (1 << depth) - 1
                image.putalpha(Image.frombytes("L", (w, h), bits if depth == 8 else bytes((b >> k & top) * 255 // top for b in bits for k in range(0, 8, depth))))
            return image
        with Image.open(io.BytesIO(raw)) as image:
            return image.convert("RGBA")

    def picture(self, name, most=4096):
        image = self.image(name) if isinstance(name, str) else name
        image.thumbnail((most, most))
        to = io.BytesIO()
        image.save(to, "PNG")
        return "data:image/png;base64," + base64.b64encode(to.getvalue()).decode()

    def model(self, name, skins=(), only=None):
        """An M2 of version 264, standing. skins: {kind of texture: its file or image} for those the model
        leaves open. only: which of its looks are on, by their numbers; without it the first of each."""
        name = name.rsplit(".", 1)[0]
        m, skin = self.read(name + ".m2"), self.read(name + "00.skin")
        many = lambda at: struct.unpack_from("<II", m, at)
        pack = lambda form, values: base64.b64encode(struct.pack(f"<{len(values)}{form}", *values)).decode()
        count, at = many(0x3C)
        points = [struct.unpack_from("<3f8B3f2f", m, at + 48 * i) for i in range(count)]
        n, at = many(0x50)
        textures = []
        for i in range(n):
            kind, _, size, where = struct.unpack_from("<4I", m, at + 16 * i)
            file = m[where:where + size].rstrip(b"\0").decode() if kind == 0 else skins.get(kind)
            textures.append(self.picture(file) if file else None)
        n, at = many(0x70)
        looks = [struct.unpack_from("<HH", m, at + 4 * i) for i in range(n)]
        shorts = lambda at, form="H": (lambda n, a: struct.unpack_from(f"<{n}{form}", m, a))(*many(at))
        lookup, wraps, weights, slides = shorts(0x80), shorts(0x88, "h"), shorts(0x90), shorts(0x98)
        some = lambda at, form: (lambda n, a: struct.unpack_from(f"<{n}{form}", skin, a))(*struct.unpack_from("<II", skin, at))
        local, triangles = some(4, "H"), some(12, "H")
        n, at = struct.unpack_from("<II", skin, 28)
        meshes = [struct.unpack_from("<10H", skin, at + 48 * i) for i in range(n)]
        moves = Moves(m)
        n, at = struct.unpack_from("<II", skin, 36)
        parts = []
        for i in range(n):
            _, _, _, mesh, _, tint, look, _, _, texture, wrap, weight, slide = struct.unpack_from("<BbHHHhHHHHHHH", skin, at + 24 * i)
            kind, _, _, _, first, much = meshes[mesh][:6]
            flags, blend = looks[look]
            image = textures[lookup[texture]]
            seen = moves.first(many(0x58)[1] + 20 * weights[weight], "h", 32767) if weight < len(weights) and weights[weight] < many(0x58)[0] else 1
            colour = [1, 1, 1]
            if 0 <= tint < many(0x48)[0]:
                colour, seen = moves.first(many(0x48)[1] + 40 * tint, "3f", 1), seen * moves.first(many(0x48)[1] + 40 * tint + 20, "h", 32767)
            if image is None or seen <= 0 or (kind not in only if only else kind and kind % 100 != 1):
                continue
            used = [local[t] for t in triangles[first:first + much]]
            order = {v: k for k, v in enumerate(dict.fromkeys(used))}
            parts.append({"blend": blend, "both": bool(flags & 4), "bright": bool(flags & 1), "texture": image, "seen": seen, "colour": colour,
                          "mirror": wrap < len(wraps) and wraps[wrap] < 0,
                          "slide": moves.slide(many(0x60)[1] + 60 * slides[slide]) if slide < len(slides) and slides[slide] < many(0x60)[0] else [0, 0],
                          "points": pack("f", [c for v in order for c in points[v][:3]]), "normals": pack("f", [c for v in order for c in points[v][11:14]]),
                          "bones": pack("B", [c for v in order for c in points[v][7:11]]), "weights": pack("B", [c for v in order for c in points[v][3:7]]),
                          "on": pack("f", [c for v in order for c in points[v][14:16]]), "triangles": pack("H", [order[v] for v in used])})
        frames, bones = moves.stand()
        return {"parts": parts, "bones": bones, "rate": RATE, "frames": pack("f", [v for f in frames for b in f for v in b])}
