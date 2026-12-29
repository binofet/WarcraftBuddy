"""A character with what it wears, standing: every mesh where the pose holds it, with its picture, for render.py."""
import base64
import struct

from PIL import Image

from client_files import Game, Moves

# ChrRaces.dbc: number, folder, and the two letters a helmet's file ends in.
RACES = {"Human": (1, "Human", "Hu"), "Orc": (2, "Orc", "Or"), "Dwarf": (3, "Dwarf", "Dw"), "Night Elf": (4, "NightElf", "Ni"), "Undead": (5, "Scourge", "Sc"),
         "Tauren": (6, "Tauren", "Ta"), "Gnome": (7, "Gnome", "Gn"), "Troll": (8, "Troll", "Tr"), "Blood Elf": (10, "BloodElf", "Be"), "Draenei": (11, "Draenei", "Dr")}
# Where the parts of what is worn lie in a body's picture of 256 x 256, in the order of ItemDisplayInfo.dbc; and what is worn over what.
PARTS = (("ArmUpperTexture", 0, 0, 128, 64), ("ArmLowerTexture", 0, 64, 128, 64), ("HandTexture", 0, 128, 128, 32), ("TorsoUpperTexture", 128, 0, 128, 64),
         ("TorsoLowerTexture", 128, 64, 128, 32), ("LegUpperTexture", 128, 96, 128, 64), ("LegLowerTexture", 128, 160, 128, 64), ("FootTexture", 128, 224, 128, 32))
HEAD, SHOULDERS, CHEST, WAIST, LEGS, FEET, WRISTS, HANDS, ONE, SHIELD, BACK, TWO, TABARD, ROBE, MAIN, OFF, HELD = 1, 3, 5, 6, 7, 8, 9, 10, 13, 14, 16, 17, 19, 20, 21, 22, 23
SHIRT = 4
LAYERS = SHIRT, LEGS, FEET, WRISTS, HANDS, CHEST, ROBE, WAIST, TABARD
ORDER = "chest", "legs", "feet", "wrists", "hands", "waist", "head", "shoulders", "back", "main_hand", "off_hand"      # what can be seen
STAND, DEATH, DEAD, CLOSED = 0, 1, 6, 15        # AnimationData.dbc
RIGHT_FINGERS, LEFT_FINGERS = range(8, 13), range(13, 18)               # a model's key bones
AT_SHIELD, AT_RIGHT, AT_LEFT, AT_SHOULDERS, AT_HEAD = 0, 1, 2, (6, 5), 11      # a model's attachments; the shoulders left, right
SAME = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0]]


def after(a, b):
    return [[sum(a[r][k] * b[k][c] for k in range(3)) + (a[r][3] if c == 3 else 0) for c in range(4)] for r in range(3)]


class Pose:
    """Where each bone of a model is at the beginning of standing, or as it lies dead; the fingers named are closed round what they hold."""
    def __init__(self, model, fingers=(), dead=False):
        self.model, self.moves = model, Moves(model)
        n, at = self.moves.many(0x1C)
        rows = [struct.unpack_from("<HHI", model, at + 64 * i) + struct.unpack_from("<I", model, at + 64 * i + 12) + struct.unpack_from("<H", model, at + 64 * i + 62) for i in range(n)]

        def find(number):
            which = next((i for i, r in enumerate(rows) if r[0] == number), None)
            for _ in rows:
                if which is None or not rows[which][3] & 0x40:           # the same as another
                    break
                which = rows[which][4]
            return which
        stand, closed, t = find(STAND) or 0, find(CLOSED), 0
        if dead:                                                         # 0x20: its keys are in this file; at the end of dying it lies too
            stand, t = next(((k, t) for k, t in ((find(DEAD), 0), (find(DEATH), 1 << 31)) if k is not None and rows[k][3] & 0x20), (stand, 0))
        n, at = self.moves.many(0x2C)
        self.bones, grip = [], set()
        for i in range(n):
            o = at + 88 * i
            key, parent = struct.unpack_from("<i", model, o)[0], struct.unpack_from("<h", model, o + 8)[0]
            if key in fingers or parent in grip:
                grip.add(i)
            self.moves.which = closed if i in grip and closed is not None else stand
            turn = self.moves.keys(o + 36, "4h")
            turn = turn[0], turn[1], [[(v + 32768 if v < 0 else v - 32767) / 32767 for v in q] for q in turn[2]]
            (x, y, z, w), d = self.moves.at(turn, t, (0, 0, 0, 1)), self.moves.at(self.moves.keys(o + 16, "3f"), t, (0, 0, 0))
            s, p = self.moves.at(self.moves.keys(o + 56, "3f"), t, (1, 1, 1)), struct.unpack_from("<3f", model, o + 76)
            k = (x * x + y * y + z * z + w * w) ** .5 or 1
            x, y, z, w = x / k, y / k, z / k, w / k
            r = [[(1 - 2 * (y * y + z * z)) * s[0], 2 * (x * y - z * w) * s[1], 2 * (x * z + y * w) * s[2]],
                 [2 * (x * y + z * w) * s[0], (1 - 2 * (x * x + z * z)) * s[1], 2 * (y * z - x * w) * s[2]],
                 [2 * (x * z - y * w) * s[0], 2 * (y * z + x * w) * s[1], (1 - 2 * (x * x + y * y)) * s[2]]]
            own = [[*row, a + b - row[0] * p[0] - row[1] * p[1] - row[2] * p[2]] for row, a, b in zip(r, p, d)]
            self.bones.append(after(self.bones[parent], own) if 0 <= parent < i else own)

    def hook(self, kind):
        """Where a thing of this kind is fastened; None where the model has no such place."""
        n, at = self.moves.many(0xF0)
        for i in range(n):
            number, bone = struct.unpack_from("<IH", self.model, at + 40 * i)
            if number == kind:
                x, y, z = struct.unpack_from("<3f", self.model, at + 40 * i + 8)
                return after(self.bones[bone], [[1, 0, 0, x], [0, 1, 0, y], [0, 0, 1, z]])
        return None


def meshes(name, model, pose, base):
    """The model's parts as they stand, base being where the whole of it is."""
    def numbers(text, form):
        data = base64.b64decode(text)
        return struct.unpack(f"<{len(data) // struct.calcsize(form)}{form}", data)
    for part in model["parts"]:
        points, normals, bones, weights = (numbers(part[k], f) for k, f in (("points", "f"), ("normals", "f"), ("bones", "B"), ("weights", "B")))
        on, corners, where, away = numbers(part["on"], "f"), numbers(part["triangles"], "H"), [], []
        for i in range(len(points) // 3):
            m = [[0] * 4 for _ in range(3)]
            for k in range(4):
                if w := weights[4 * i + k] / 255:
                    for r in range(3):
                        for c in range(4):
                            m[r][c] += w * pose.bones[bones[4 * i + k]][r][c]
            m, p, n = after(base, m), points[3 * i:3 * i + 3], normals[3 * i:3 * i + 3]
            where.append([sum(m[r][c] * p[c] for c in range(3)) + m[r][3] for r in range(3)])
            away.append([sum(m[r][c] * n[c] for c in range(3)) for r in range(3)])
        yield {"name": name, "verts": where, "normals": away, "uv": [on[i:i + 2] for i in range(0, len(on), 2)],
               "tris": [corners[i:i + 3] for i in range(0, len(corners), 3)], **{k: part[k] for k in ("texture", "blend", "bright", "mirror", "seen", "colour")}}


class Wardrobe:
    def __init__(self):
        self.game = Game()
        self.sections, self.text = self.game.raw("CharSections")
        self.hair, self.beards, self.hides = (self.game.raw(t)[0] for t in ("CharHairGeosets", "CharacterFacialHairStyles", "HelmetGeosetVisData"))

    def body(self, number, look, worn, baked=None):
        """The body's picture and which of its shapes are on. number: of the race. look: gender, skin, face, hair, hair colour, beard, as at
        its creation. baked: the picture, where the client has it ready."""
        gender, skin, face, hair, colour, beard = look

        def section(kind, style, shade):
            row = next((r for r in self.sections if (*r[1:4], *r[8:10]) == (number, gender, kind, style, shade)), None)
            return [self.text(v) for v in row[4:7]] if row else ["", "", ""]
        picture = self.game.image(baked or section(0, 0, skin)[0])
        big = picture.width // 256

        def lay(file, x, y, w, h, needed=True):
            if baked or not needed and not self.game.has(file):               # some tables name a picture the client does not have
                return
            picture.alpha_composite(self.game.image(file).resize((w * big, h * big), Image.LANCZOS), (x * big, y * big))
        lower, upper = (0, 192, 128, 64), (0, 160, 128, 32)              # of the face
        strands = section(3, hair, colour)
        for files, places in ((section(1, face, skin), (lower, upper)), (section(2, beard, colour), (lower, upper)), (strands[1:], (lower, upper)),
                              (section(4, 0, skin), ((128, 96, 128, 64), (128, 0, 128, 64)))):
            for file, place in zip(files, places):
                if file:
                    lay(file, *place, needed=False)
        shown = {0: next((r[4] for r in self.hair if r[1:4] == (number, gender, hair)), 0) or 1, 7: 2, **{g: 1 for g in (1, 2, 3, 4, 5, 8, 9, 10, 11, 12, 13, 15, 16, 17, 18)}}
        for r in self.beards:
            if r[:3] == (number, gender, beard):
                shown.update({g: max(1, v) for g, v in zip((1, 3, 2, 16, 17), r[3:8])})
        for slot, (info, text) in sorted(worn.items(), key=lambda w: LAYERS.index(w[0]) if w[0] in LAYERS else -1):
            a, b, c = info[7:10]
            if slot in LAYERS:
                for k, (part, *place) in enumerate(PARTS):
                    if text(info[15 + k]):
                        for end in ("_U", "_F" if gender else "_M"):     # for both, or for one of them
                            try:
                                lay(f"Item\\TextureComponents\\{part}\\{text(info[15 + k])}{end}.blp", *place)
                                break
                            except FileNotFoundError:
                                continue
            if slot in (CHEST, ROBE):
                shown.update({8: 1 + a, 10: 1 + b} | ({13: 1 + c} if c else {}))
            elif slot == LEGS:
                shown.update({11: 1 + a, 9: 1 + b} | ({13: 1 + c} if c else {}))
            elif slot in (HANDS, FEET, WAIST, BACK):
                shown[{HANDS: 4, FEET: 5, WAIST: 18, BACK: 15}[slot]] = 1 + a
            elif slot == TABARD:
                shown[12] = 2
            elif slot == HEAD:
                row = next((r for r in self.hides if r[0] == info[13 + gender]), None)
                for group, races in zip((0, 1, 2, 3, 7), row[1:6] if row else ()):
                    if races >> number & 1:
                        shown[group] = 1
        if shown[4] > 1:                                                 # a glove's cuff goes over the sleeve
            shown[8] = 1
        if shown[13] > 1:                                                # a skirt hides what is below it
            for group in (5, 9, 11):
                shown.pop(group)
        return picture, strands[0], {0} | {group * 100 + which for group, which in shown.items()}

    def dress(self, race, items, look=(0, 0, 0, 0, 0, 0), dead=False):
        """items: {place on the body: item number}, as the raid team's file names the places."""
        number, folder, ending = RACES[race]
        worn, held = {}, []
        for place in ORDER:
            if place in items and (it := self.item(items[place])):
                if place in ("main_hand", "off_hand"):
                    held.append((place, *it))
                else:
                    worn[it[0]] = it[1]
        name = f"Character\\{folder}\\{('Male', 'Female')[look[0]]}\\{folder}{('Male', 'Female')[look[0]]}"
        return {"race": race, **self.stand(name, ending, look[0], *self.body(number, look, worn), worn, held, dead)}

    def item(self, number):
        """(where it is worn, how it looks) of an item; None where nothing of it is seen."""
        it, _ = self.game.row("Item", number)
        return (it[6], self.game.row("ItemDisplayInfo", it[5])) if it[5] else None

    def creature(self, display, held=(), dead=False):
        """A creature by its number in CreatureDisplayInfo.dbc, with the items it holds in its right and its left hand."""
        shape, text = self.game.row("CreatureDisplayInfo", display)
        kind, words = self.game.row("CreatureModelData", shape[1])
        name, seen = words(kind[2]).rsplit(".", 1)[0], shape[5] / 255
        held = [(place, *it) for place, number in zip(("main_hand", "off_hand"), held) if number and (it := self.item(number))]
        if shape[3]:                                                     # looks and is dressed like a character
            (_, race, gender, skin, face, hair, colour, beard, *items, _, baked), own = self.game.row("CreatureDisplayInfoExtra", shape[3])
            worn = {}
            for slot, info in zip((HEAD, SHOULDERS, SHIRT, CHEST, WAIST, LEGS, FEET, WRISTS, HANDS, TABARD, BACK), items):
                try:
                    if info:
                        worn[slot] = self.game.row("ItemDisplayInfo", info)
                except ValueError:                                       # some name one the client does not have
                    pass
            baked = "Textures\\BakedNpcTextures\\" + own(baked)
            kin, letters = self.game.row("ChrRaces", race)
            out = self.stand(name, letters(kin[6]), gender, *self.body(race, (gender, skin, face, hair, colour, beard), worn, baked if self.game.has(baked) else None),
                             worn, held, dead)
        else:
            folder = name.rsplit("\\", 1)[0]
            skins = {11 + i: f"{folder}\\{file}.blp" for i in range(3) if (file := text(shape[6 + i]))}
            shapes = {0} | {100 * (i + 1) + (shape[14] >> 4 * i & 15 or 1) for i in range(8)} if shape[14] else None
            out = self.stand(name, "", 0, None, None, shapes, {}, held, dead, skins)
        for part in out["parts"]:
            part["seen"] *= seen
        return out

    def stand(self, name, ending, gender, picture, strands, shapes, worn, held, dead=False, skins=None):
        """A model with everything fastened to it. ending: of a helmet's file, for its race."""
        skins = skins or {1: picture, 6: strands or None}
        if BACK in worn:
            info, text = worn[BACK]
            skins[2] = "Item\\ObjectComponents\\Cape\\" + text(info[3]) + ".blp"
        fingers = [f for place, slot, _ in held if slot != SHIELD for f in (RIGHT_FINGERS if place == "main_hand" else LEFT_FINGERS)]
        pose = Pose(self.game.read(name + ".m2"), fingers, dead)
        out = list(meshes("body", self.game.model(name, skins, shapes), pose, SAME))

        def fasten(what, folder, file, skin, kind):
            if (at := pose.hook(kind)) is None:
                return
            file = f"Item\\ObjectComponents\\{folder}\\{file}"
            model = self.game.model(file, {2: f"Item\\ObjectComponents\\{folder}\\{skin}.blp"})
            out.extend(meshes(what, model, Pose(self.game.read(file + ".m2")), at))
        stem = lambda text: text.rsplit(".", 1)[0]
        if HEAD in worn and (file := stem(worn[HEAD][1](worn[HEAD][0][1]))):
            fasten("helm", "Head", f"{file}_{ending}{'MF'[gender]}", worn[HEAD][1](worn[HEAD][0][3]), AT_HEAD)
        if SHOULDERS in worn:
            info, text = worn[SHOULDERS]
            for side, kind in enumerate(AT_SHOULDERS):
                if text(info[1 + side]):
                    fasten("shoulder", "Shoulder", stem(text(info[1 + side])), text(info[3 + side]) or text(info[3]), kind)
        for place, slot, (info, text) in held:
            if text(info[1]):
                fasten("shield" if slot == SHIELD else "weapon", "Shield" if slot == SHIELD else "Weapon", stem(text(info[1])), text(info[3]),
                       AT_SHIELD if slot == SHIELD else AT_RIGHT if place == "main_hand" else AT_LEFT)
        return {"parts": out, "head": [r[3] for r in pose.hook(AT_HEAD) or SAME]}
