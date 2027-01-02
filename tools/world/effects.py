"""Spell effects: what the client's tables show for a spell and where, and the models they name as files a listener can draw.

An effect of the game is a model of particles, often with a few flat shapes. Its file is a GLB with one mesh: four corners for each particle there
will be, and all that is needed to say where it is at any time, so that a graphics card can move them and nobody has to count them along:

  POSITION            where it begins (the corner itself, for a shape)
  TEXCOORD_0          which corner it is, -1 or 1 each way (the place in the picture, for a shape)
  _SPEED              yards a second
  _SPAN               when it begins, how long it is there (seconds), which of the emitters in the material's extras is its own, a number 0 to 1 by chance

The material's extras: {"seconds": of one round, or until the last is gone when played once, "emitters": [..]}, each of them
  "picture"           [left, top, width, height] in the texture, 0 to 1; "tiles": [down, across], the pictures in it
  "add"               true: it only lights up what is behind it. false: it covers it, as solid as the picture's fourth number says
  "fall", "drag"      with age t a particle is at POSITION + _SPEED * way - (0, 0, fall * t * t / 2), way being (1 - exp(-drag * t)) / drag, or t without drag
  "spin"              [turn at the beginning, turn a second], radians, in the picture's plane
  "tail"              seconds: it is drawn from where it is back to where it was so long ago; 0: it faces the camera
  "flat"              it lies on the ground
  "stays"             what moves the effect leaves it behind
  "shape"             not particles: corners that stay; "slide": how far the picture runs in a second
  "steps"             STEPS times [red, green, blue, how solid, half its width in yards (a shape: times as large), which tile], evenly over its life

Places are the game's own: x ahead, y to the left, z up. Ribbons are left out."""
import math
import random
import struct

from PIL import Image

from client_files import Moves
import formats
import gltf
import live

STEPS = 16                                      # of a particle's life: by choice; the game's own tables have two to four
TILE = 64                                       # pixels of one picture at most: by choice; on a table of 60 yards in a 1080p picture a yard is 20
WIDEST = 512
RANDOM = 7                                      # the same particles every time it is made

EMITTER = 476                                   # bytes of one in a model
ADDS, DARKENS, SOLID = (3, 4), (5, 6), 0        # blending: these only light up; these multiply what is behind them, which is left out; no holes
BALL = 2                                        # kind of emitter
WITH_IT, LIES = 0x10, 0x1000                    # of an emitter's flags: its particles go where the model goes; they lie flat

# Columns of SpellVisual: the kits while it is made ready, when it goes off, where it strikes, while it lasts, while it is held; the thing that flies; what lies on the ground.
READY, CAST, STRIKE, LASTS, HELD, FLIES, THING, GROUND = 1, 2, 3, 4, 6, 7, 8, (25, 24)
VISUAL, SPEED = 131, 47                         # of Spell
# Columns of SpellVisualKit and where on somebody each is seen (tools/portraits/dress.py knows the places; base: the ground they stand on).
PLACES = {3: "head", 4: "chest", 5: "base", 6: "left hand", 7: "right hand", 8: "breath", 14: "base"}
SIZE = 4                                        # of SpellVisualEffectName
GROUND_SPELL, OBJECT = 9, 6                     # a field of what lies on the ground; its kind in the stream
NOTHING = 0xFFFFFFFF


class Emitter:
    """One emitter as the model has it."""
    def __init__(self, m, at, moves):
        self.flags, *where = struct.unpack_from("<I3f", m, at + 4)
        self.at = tuple(where)
        self.bone, self.texture = struct.unpack_from("<hH", m, at + 20)
        self.blend, self.kind, _, _, self.tails = struct.unpack_from("<BBHBB", m, at + 40)
        self.tiles = tuple(max(1, n) for n in struct.unpack_from("<2H", m, at + 48))
        track = lambda o, form="f": moves.keys(at + o, form)
        self.tracks = {n: track(o) for n, o in (("speed", 52), ("vary", 72), ("up", 92), ("round", 112), ("fall", 132), ("life", 152), ("rate", 176),
                                                ("long", 200), ("wide", 220), ("from", 240))}
        self.on = track(456, "B")
        self.moves = moves

        def steps(o, form):
            (n, a), (k, b) = struct.unpack_from("<2I", m, at + o), struct.unpack_from("<2I", m, at + o + 8)
            size = struct.calcsize("<" + form)
            return [struct.unpack_from("<h", m, a + 2 * i)[0] / 32767 for i in range(n)], [struct.unpack_from("<" + form, m, b + size * i) for i in range(min(n, k))]
        self.colour, self.solid, self.size, self.tile = (steps(o, f) for o, f in ((260, "3f"), (276, "H"), (292, "2f"), (316, "H")))
        self.tail, self.drag, self.spin0, self.spin = (struct.unpack_from("<f", m, at + o)[0] for o in (348, 372, 376, 384))

    def value(self, name, t):
        return self.moves.at(self.tracks[name], t, (0,))[0]

    def works(self, t):
        turn, times, values = self.on
        t = t % turn if turn else t
        return not values or bool(values[max(0, sum(v <= t for v in times) - 1)][0])

    @staticmethod
    def along(track, f, none):
        """A value at a part of the life."""
        times, values = track
        if not values:
            return none
        i = next((i for i, t in enumerate(times) if t > f), len(values))
        if i in (0, len(values)):
            return values[max(0, i - 1)]
        g = (f - times[i - 1]) / (times[i] - times[i - 1] or 1)
        return tuple(a + (b - a) * g for a, b in zip(values[i - 1], values[i]))

    def steps(self):
        out = []
        for i in range(STEPS):
            f = i / (STEPS - 1)
            out.append([*(round(c / 255, 4) for c in self.along(self.colour, f, (255, 255, 255))), round(self.along(self.solid, f, (32767,))[0] / 32767, 4),
                        round(self.along(self.size, f, (1, 1))[0], 4), int(self.along(self.tile, f, (0,))[0]) % (self.tiles[0] * self.tiles[1])])
        return out

    def born(self, seconds, chance, bones):
        """Every particle of so many seconds: (when, how long, where, its speed)."""
        out, owed, step = [], chance.random(), .01           # a hundredth of a second: by choice
        for i in range(round(seconds / step)):
            t = i * step * 1000
            owed += step * max(0, self.value("rate", t)) * self.works(t)
            while owed >= 1:
                owed -= 1
                life, speed = self.value("life", t), self.value("speed", t) * (1 + self.value("vary", t) * chance.uniform(-1, 1))
                if life <= 0:
                    continue
                up, turn = self.value("up", t) * chance.uniform(-1, 1), self.value("round", t) * chance.uniform(-.5, .5) * (1 if self.kind != BALL else 2)
                long, wide = self.value("long", t), self.value("wide", t)
                if self.kind == BALL:                        # from a ball, away from its middle
                    way = math.cos(up) * math.cos(turn), math.cos(up) * math.sin(turn), math.sin(up)
                    far = long + (wide - long) * chance.random()
                    at = [far * c for c in way]
                else:                                        # from a field, upward within a cone
                    way = math.sin(up) * math.cos(turn), math.sin(up) * math.sin(turn), math.cos(up)
                    at = [long * chance.uniform(-.5, .5), wide * chance.uniform(-.5, .5), 0]
                if (z := self.value("from", t)) > 0:
                    away = [at[0], at[1], at[2] - z]
                    k = math.hypot(*away) or 1
                    way = [c / k for c in away]
                bone = bones(t, self.bone)
                put = lambda v, w: [sum(bone[4 * r + c] * v[c] for c in range(3)) + w * bone[4 * r + 3] for r in range(3)]
                out.append((t / 1000, life, put([a + b for a, b in zip(self.at, at)], 1), put([speed * c for c in way], 0)))
        return out


def shapes(m, skin, moves, bones, seconds):
    """The flat parts of an effect's model: (texture's number, blending, corners, triangles, steps, slide)."""
    many = lambda at: struct.unpack_from("<II", m, at)
    shorts = lambda at, form="H": (lambda n, a: struct.unpack_from(f"<{n}{form}", m, a))(*many(at))
    some = lambda at, form: (lambda n, a: struct.unpack_from(f"<{n}{form}", skin, a))(*struct.unpack_from("<II", skin, at))
    lookup, wraps, weights, slides = shorts(0x80), shorts(0x88, "h"), shorts(0x90), shorts(0x98)
    local, triangles, (_, meshes), (n, at) = some(4, "H"), some(12, "H"), struct.unpack_from("<II", skin, 28), struct.unpack_from("<II", skin, 36)
    points, middle = many(0x3C)[1], seconds * 500
    for i in range(n):
        _, _, _, mesh, _, tint, look, _, _, texture, wrap, weight, slide = struct.unpack_from("<BbHHHhHHHHHHH", skin, at + 24 * i)
        _, _, _, _, first, much = struct.unpack_from("<6H", skin, meshes + 48 * mesh)
        blend = struct.unpack_from("<HH", m, many(0x70)[1] + 4 * look)[1]
        used = [local[t] for t in triangles[first:first + much]]
        order = list(dict.fromkeys(used))
        if not order or lookup[texture] >= many(0x50)[0] or blend in DARKENS or wrap < len(wraps) and wraps[wrap] < 0:      # the last: a shine that depends on where one looks from
            continue
        corners = [struct.unpack_from("<3f8B3f2f", m, points + 48 * v) for v in order]

        def stand(t):
            out = []
            for c in corners:
                share = [(w / 255, bones(t, b)) for w, b in zip(c[3:7], c[7:11]) if w]
                out.append([sum(w * (b[4 * r] * c[0] + b[4 * r + 1] * c[1] + b[4 * r + 2] * c[2] + b[4 * r + 3]) for w, b in share) for r in range(3)])
            return out
        there = [stand(seconds * 1000 * k / (STEPS - 1)) for k in range(STEPS)]
        far = [max(math.hypot(*p) for p in s) for s in there]
        big = max(range(STEPS), key=lambda k: far[k])
        steps = []
        for k in range(STEPS):
            t, seen, colour = seconds * 1000 * k / (STEPS - 1), 1, (1, 1, 1)
            if weight < len(weights) and weights[weight] < many(0x58)[0]:
                seen = moves.at(moves.keys(many(0x58)[1] + 20 * weights[weight], "h"), t, (32767,))[0] / 32767
            if 0 <= tint < many(0x48)[0]:
                colour = moves.at(moves.keys(many(0x48)[1] + 40 * tint, "3f"), t, (1, 1, 1))
                seen *= moves.at(moves.keys(many(0x48)[1] + 40 * tint + 20, "h"), t, (32767,))[0] / 32767
            steps.append([*(round(c, 4) for c in colour), round(seen, 4), round(far[k] / far[big], 4) if far[big] else 1, 0])
        runs = moves.slide(many(0x60)[1] + 60 * slides[slide]) if slide < len(slides) and slides[slide] < many(0x60)[0] else [0, 0]
        place = {v: k for k, v in enumerate(order)}
        yield lookup[texture], blend, [(p, c[14:16]) for p, c in zip(there[big], corners)], [place[v] for v in used], steps, runs


def atlas(pictures):
    """One picture of several, one below the other, and where each lies in it: a dark line between them, so that none shines into the next."""
    wide, high, out = max(p.width for p in pictures), sum(p.height + 2 for p in pictures), []
    sheet, y = Image.new("RGBA", (wide, high)), 1
    for p in pictures:
        sheet.paste(p, (0, y))
        out.append([0, y / high, p.width / wide, p.height / high])
        y += p.height + 2
    return sheet, out


def make(game, name, again):
    """(the file's scene, how many particles) of an effect's model; None where there is nothing of it to see. again: it is played round and round."""
    m = game.read(name + ".m2")
    moves, chance = Moves(m), random.Random(RANDOM)
    frames, count = moves.stand()
    still = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]

    def bones(t, number):
        return frames[min(len(frames) - 1, int(t / 1000 * 10))][number] if frames and 0 <= number < count else still
    n, at = moves.many(0x128)
    emitters = [Emitter(m, at + EMITTER * i, moves) for i in range(n)]
    seconds = moves.long / 1000
    born = [(e, e.born(seconds, chance, bones)) for e in emitters]
    lives = [b[1] for _, all_ in born for b in all_]
    seconds = max([seconds, *lives]) if again else max([seconds, *(b[0] + b[1] for _, all_ in born for b in all_)])
    if again and seconds > moves.long / 1000:              # those who live longer than the model's round: as many as will be there at once
        born = [(e, e.born(seconds, chance, bones)) for e in emitters]
    flat = list(shapes(m, game.read(name + "00.skin"), moves, bones, moves.long / 1000)) if moves.many(0x3C)[0] and moves.long else []
    flat = [f for f in flat if any(s[3] > 0 for s in f[4])]
    born = [(e, all_) for e, all_ in born if all_]
    n, at = moves.many(0x50)
    files = []
    for i in range(n):
        kind, _, size, where = struct.unpack_from("<4I", m, at + 16 * i)
        files.append(m[where:where + size].rstrip(b"\0").decode() if kind == 0 else None)
    pictures, known = [], {}

    def picture(number, tiles=(1, 1), solid=False):
        if not files[number] or not game.has(files[number]):
            return None
        if (number, tiles, solid) not in known:
            p = game.image(files[number]).convert("RGBA")
            if solid:
                p.putalpha(255)
            k = min(1, TILE * tiles[1] / p.width, TILE * tiles[0] / p.height, WIDEST / p.width, WIDEST / p.height)
            known[number, tiles, solid] = len(pictures)
            pictures.append(p if k == 1 else p.resize((max(1, round(p.width * k)), max(1, round(p.height * k))), Image.BOX))
        return known[number, tiles, solid]
    points, corner, speeds, spans, triangles, rows = [], [], [], [], [], []
    for e, all_ in born:
        if e.texture >= n or (p := picture(e.texture, e.tiles, e.blend == SOLID)) is None:
            continue
        for t, life, where, way in all_:
            k = len(points)
            points += [where] * 4
            speeds += [way] * 4
            spans += [(t, life, len(rows), chance.random())] * 4
            corner += [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            triangles += [k, k + 1, k + 2, k, k + 2, k + 3]
        rows.append({"picture": p, "tiles": list(e.tiles), "add": e.blend in ADDS, "fall": round(e.value("fall", 0), 4), "drag": round(e.drag, 4), "spin": [round(e.spin0, 4), round(e.spin, 4)],
                     "tail": round(e.tail, 4) if e.tails else 0, "flat": bool(e.flags & LIES), "stays": not e.flags & WITH_IT, "steps": e.steps()})
    for texture, blend, corners, used, steps, runs in flat:
        if (p := picture(texture, solid=blend == SOLID)) is None:
            continue
        k = len(points)
        points += [c[0] for c in corners]
        corner += [c[1] for c in corners]
        speeds += [(0, 0, 0)] * len(corners)
        spans += [(0, moves.long / 1000, len(rows), 0)] * len(corners)
        triangles += [k + v for v in used]
        rows.append({"picture": p, "tiles": [1, 1], "add": blend in ADDS, "fall": 0, "drag": 0, "spin": [0, 0], "tail": 0, "flat": False, "stays": False, "shape": True,
                     "slide": [round(r, 4) for r in runs], "steps": steps})
    if not points:
        return None
    sheet, where = atlas(pictures)
    for r in rows:
        r["picture"] = [round(c, 6) for c in where[r["picture"]]]
    s = gltf.Scene(effect=name)
    paint = s.material("particles", s.picture(sheet, name, (True, True)), alpha="BLEND", both=True, unlit=True, seconds=round(seconds, 4), emitters=rows)
    mesh = s.mesh("particles", [({"POSITION": s.points(points, True), "TEXCOORD_0": s.points(corner), "_SPEED": s.points(speeds), "_SPAN": s.points(spans)}, s.corners(triangles), paint)])
    s.node("effect", None, mesh, turn=formats.turn(0, -90))          # as all files here: north or ahead is x, up is y
    return s, seconds, sum(len(a) for _, a in born)


class Visuals:
    """What the tables show for a spell: [(model, where on them, size)] of a stage, and what flies and lies on the ground."""
    def __init__(self, game):
        self.game, self.known = game, {}
        rows, text = game.raw("SpellVisualEffectName")
        size = lambda v: struct.unpack("<f", struct.pack("<I", v))[0]
        self.models = {r[0]: (text(r[2]).rsplit(".", 1)[0], size(r[SIZE])) for r in rows}

    def once(self, key, find):
        if key not in self.known:
            try:
                self.known[key] = find()
            except ValueError:                  # a number the client does not know
                self.known[key] = None
        return self.known[key]

    def row(self, spell):
        def find():
            row = self.game.row("Spell", spell)[0]
            return (self.game.row("SpellVisual", row[VISUAL])[0], struct.unpack("<f", struct.pack("<I", row[SPEED]))[0]) if row[VISUAL] else None
        return self.once(("spell", spell), find)

    def kit(self, number):
        def find():
            row = self.game.row("SpellVisualKit", number)[0]
            return [(*self.models[row[c]], place) for c, place in PLACES.items() if row[c] not in (0, NOTHING) and row[c] in self.models]
        return self.once(("kit", number), find) or [] if number else []

    def of(self, spell, stage):
        return self.kit(found[0][stage]) if (found := self.row(spell)) else []

    def ground(self, spell):
        found = self.row(spell)
        return next((k for c in GROUND if (k := self.kit(found[0][c]))), []) if found else []

    def flies(self, spell):
        """(model, size, yards a second) of what goes from who casts to whom; None: nothing does."""
        found = self.row(spell)
        return (*self.models[found[0][THING]], found[1]) if found and found[0][FLIES] and found[1] > 0 and found[0][THING] in self.models else None


class Sparks:
    """Which effects are to be seen: told once what begins, and when what goes on is over. show: (model, whether it goes on) to its file and seconds, or None
    while it is not there yet; say: tells a line."""
    def __init__(self, visuals, show, say):
        self.visuals, self.show, self.say, self.number, self.on = visuals, show, say, 0, {}

    def begin(self, key, kit, again, line):
        """All models of a kit; those that go on are kept under the key until it is over."""
        for model, size, place in kit:
            if found := self.show(model, again):
                self.number += 1
                self.say({"effect": self.number, "file": found[0], "play": "round" if again else "once", "seconds": found[1], "size": round(size, 3), **line(place)})
                if again:
                    self.on.setdefault(key, []).append(self.number)

    def over(self, key):
        for number in self.on.pop(key, ()):
            self.say({"over": number})

    def news(self, now, beings, figures):
        """figures: {guid: {place: where it is on them}} of those the listener has."""
        want = {}
        for guid, places in figures.items():
            b = beings[guid]
            on = lambda place, guid=guid, places=places: {"on": guid, "place": places.get(place, (0, 0, 0))}
            if b.casting and now < b.casting[1]:
                want["cast", guid, b.casting[0]] = self.visuals.of(b.casting[0], READY), on
            if held := b.fields.get(live.CHANNELS):
                want["held", guid, held] = self.visuals.of(held, HELD), on
            for spell in b.auras:
                want["lasts", guid, spell] = self.visuals.of(spell, LASTS), on
            for kind, what in b.acts:
                if kind == "spell":
                    self.begin(None, self.visuals.of(what, CAST), False, on)
                    self.fly(what, b, guid, now, beings, places)
                elif kind == "struck":
                    self.begin(None, self.visuals.of(what, STRIKE), False, on)
        for guid, b in beings.items():
            if b.kind == OBJECT and b.at and (spell := b.fields.get(GROUND_SPELL)):
                want["ground", guid, spell] = self.visuals.ground(spell), lambda _, b=b: {"at": b.at, "facing": b.facing}
        for key in [k for k in self.on if k not in want]:
            self.over(key)
        for key, (kit, line) in want.items():
            if kit and key not in self.on:
                self.begin(key, kit, True, line)

    def fly(self, spell, b, guid, now, beings, places):
        """What is thrown or shot, at whom they have as their target."""
        there = beings.get(b.fields.get(live.TARGET, 0) | b.fields.get(live.TARGET + 1, 0) << 32)
        if not (thing := self.visuals.flies(spell)) or not there or there is b or not there.at:
            return
        model, size, speed = thing
        (x, y, z), facing = b.place(now)
        ahead, left, up = places.get("right hand", (0, 0, 0))
        start = x + ahead * math.cos(facing) - left * math.sin(facing), y + ahead * math.sin(facing) + left * math.cos(facing), z + up
        goal = there.place(now)[0]
        goal = goal[0], goal[1], goal[2] + up                       # as high as it left
        if found := self.show(model, True):
            self.number += 1
            self.say({"effect": self.number, "file": found[0], "play": "round", "seconds": found[1], "size": round(size, 3), "at": start, "to": goal,
                      "ms": round(1000 * math.dist(start, goal) / speed)})
