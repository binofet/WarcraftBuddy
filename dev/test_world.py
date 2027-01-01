#!/usr/bin/env python3
"""Checks of tools/world without a game client, without Blender and without a running character, on small made-up files.
Run: python3 -B dev/test_world.py"""
import json, math, os, struct, subprocess, sys, types
from pathlib import Path

TOOLS = Path(__file__).resolve().parent.parent / 'tools'
sys.path[:0] = [str(TOOLS / 'world'), str(TOOLS / 'portraits')]
import formats, gltf, light, live, world
from formats import MIDDLE, SQUARE, STEP

near = lambda a, b, by=1e-3: all(abs(x - y) <= by for x, y in zip(a, b))
piece = lambda name, data: name.encode()[::-1] + struct.pack('<I', len(data)) + data


def square(column=0, row=0, corner=(0, 0, 10), holes=0, layers=((0, 0, 0),), paint=b'', heights=None, colours=None):
    """An MCNK whose normals give their size without the 13 bytes that follow, as the client's own do."""
    parts, at, head = b'', 136, bytearray(128)
    struct.pack_into('<4I', head, 0, 0x40 if colours else 0, column, row, len(layers))
    struct.pack_into('<H', head, 60, holes)
    struct.pack_into('<3f', head, 104, *corner)
    for where, name, data, more in ((20, 'MCVT', struct.pack('<145f', *(heights or [0] * 145)), b''), (24, 'MCNR', struct.pack('435b', *(0, 0, 127) * 145), bytes(13)),
                                    (28, 'MCLY', b''.join(struct.pack('<4I', *l, 0) for l in layers), b''), (36, 'MCAL', paint, b''), (116, 'MCCV', colours or b'', b'')):
        struct.pack_into('<I', head, where, at + len(parts))
        parts += piece(name, data) + more
    return piece('MCNK', bytes(head) + parts)


def tile(squares, models=b'', water=b''):
    return (piece('MTEX', b'grass.blp\0road.blp\0') + piece('MMDX', b'a\\tree.mdx\0') + piece('MMID', struct.pack('<I', 0)) + piece('MWMO', b'') + piece('MWID', b'')
            + piece('MDDF', models) + piece('MODF', b'') + (piece('MH2O', water) if water else b'') + squares)


def check_ground():
    t = formats.tile(tile(square(3, 5, (100, 200, 10), holes=1, heights=list(range(145)))), False)
    s = t.squares[0]
    points, normals, on, triangles = formats.ground(s)
    assert t.textures == ['grass.blp', 'road.blp'] and (s.column, s.row, s.corner) == (3, 5, (100, 200, 10))
    assert len(points) == len(normals) == 145 and normals[0] == (0, 0, 1)
    assert near(points[144], (-SQUARE, -SQUARE, 144)) and near(points[9], (-STEP / 2, -STEP / 2, 9)) and on[144] == (1, 1)
    assert len(triangles) == 3 * 4 * (64 - 4)                                   # one hole takes four fields
    a, b, c = (points[i][:2] for i in triangles[:3])
    assert (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]) > 0    # seen from above


def check_paint():
    runs = bytes([0x80 | 100, 7, 3, 1, 2, 3]) + bytes([0x80 | 127, 9]) * 32
    a = formats._alpha(runs, 0, 0x300, True, False)
    assert len(a) == 4096 and a[:100] == bytes([7]) * 100 and a[100:104] == bytes([1, 2, 3, 9])
    a = formats._alpha(bytes([0x2F] * 2048), 0, 0x100, False, True)
    assert a[:3] == bytes([255, 34, 255]) and a[63] == a[62] and a[63 * 64:] == a[62 * 64:63 * 64]
    assert formats._alpha(bytes(range(256)) * 16, 0, 0x100, True, False)[255] == 255


def check_places():
    assert formats.tile_of(-9449, 64) == (31, 49)
    # Turned by nothing, a model looks the way the map's file has it: half round from ours.
    models = struct.pack('<II3f3f2H', 0, 7, MIDDLE - 200, 30, MIDDLE - 100, 0, 0, 0, 2048, 0)
    m = formats.tile(tile(b'', models), False).models[0]
    assert (m.name, m.number, m.scale) == ('a\\tree.mdx', 7, 2) and near(m.at, (100, 200, 30), .01)
    assert near(formats.placed(m, (1, 0, 5)), (98, 200, 40), .01)
    turned = types.SimpleNamespace(**formats._place((MIDDLE, 0, MIDDLE), (0, 90, 0), 1))
    assert near(formats.placed(turned, (1, 0, 0)), (0, -1, 0))
    assert near(formats._place((0, 5, 0), (0, 0, 0), 1)['at'], (0, 0, 5))        # the one building of a map without ground


def check_water():
    head = struct.pack('<3I', 12 * 256, 1, 0) + bytes(12 * 255)
    data = head + struct.pack('<2H2f4B2I', 14, 0, 3, 3, 2, 1, 2, 1, 3072 + 24, 3072 + 25) + b'\x02' + struct.pack('<6f', *range(6))
    w = formats._water(data)
    assert len(w) == 256 and not w[1] and (w[0][0].kind, w[0][0].there) == (14, [False, True])
    points, triangles = formats.sheet(w[0][0], (0, 0, 0))
    assert near(points[5], (-2 * STEP, -4 * STEP, 5)) and len(triangles) == 6


def check_old_water():
    sheet = struct.pack('<2f', 4, 6) + struct.pack('<If', 0, 3e38) + struct.pack('<If', 0, 5) * 80 + bytes([15] + [4] * 63) + bytes(84)
    head = bytearray(128)
    struct.pack_into('<I', head, 0, 4 | 16)
    struct.pack_into('<2I', head, 96, 136, 8 + 2 * len(sheet))
    data = bytes(8) + bytes(head) + b'QLCM' + bytes(4) + sheet * 2
    river, magma = formats._old_water(data, 8, len(data) - 8)
    assert (river.kind, magma.kind) == (13, 19) and river.heights == [6] + [5] * 80 and river.there == [False] + [True] * 63
    head[96:104] = bytes(8)
    assert formats._old_water(bytes(8) + bytes(head), 8, 128) == []


def check_rooms():
    assert near(formats._light(28, 28, 34, 0, False), (.22, .22, .267)) and formats._light(200, 0, 0, 0, False)[0] == 1
    assert formats._light(100, 100, 100, 255, True) == (0, 0, 0)                 # by the door daylight takes over
    root = piece('MOHD', struct.pack('<7I4BI6f2H', 1, 1, 0, 0, 1, 1, 1, 1, 2, 3, 0, 5, *[0] * 6, 0, 0)) + piece('MOTX', b'\0wall.blp\0')
    root += piece('MOMT', struct.pack('<16I', 4, 0, 1, 1, *[0] * 12)) + piece('MODN', b'lamp.mdx\0') + piece('MODS', struct.pack('<20s3I', b'x', 0, 1, 0))
    root = formats.building(root + piece('MODD', struct.pack('<I3f4ff4B', 0, 1, 2, 3, 0, 0, 0, 1, 1, 10, 20, 30, 0)))
    assert root.ambient == (3, 2, 1) and root.sets == [(0, 1)] and vars(root.materials[0])['texture'] == 'wall.blp' and root.materials[0].both
    assert (root.doodads[0].name, root.doodads[0].colour) == ('lamp.mdx', (30, 20, 10))
    head = bytearray(68)
    struct.pack_into('<3I6f', head, 0, 0, 0, 0x2000, 0, 0, 0, 1, 1, 0)
    data = piece('MOGP', bytes(head) + piece('MOVI', struct.pack('<3H', 0, 1, 2)) + piece('MOVT', struct.pack('<9f', 0, 0, 0, 1, 0, 0, 0, 1, 0))
                 + piece('MONR', struct.pack('<9f', *(0, 0, 1) * 3)) + piece('MOTV', bytes(24)) + piece('MOBA', struct.pack('<6hI3H2B', *[0] * 6, 0, 3, 0, 2, 0, 0))
                 + piece('MOCV', bytes((34, 28, 28, 0)) * 3) + piece('MODR', struct.pack('<H', 0)))
    r = formats.room(piece('MVER', bytes(4)) + data, root)
    assert r.inside and r.doodads == [0] and r.triangles == [0, 1, 2] and near(r.colours[0], (.22, .22, .267)) and r.parts[0].many == 3


def walking_tile():
    head = struct.pack('<4i2i', 0x444E4156, 7, 0, 0, 0, 0) + struct.pack('<9i', 1, 3, 0, 1, 1, 2, 0, 0, 0) + bytes(40)
    assert len(head) == 100
    data = head + struct.pack('<9f', 0, 5, 0, 0, 5, 10, 10, 5, 0) + struct.pack('<I6H6HHBB', 0, 0, 1, 2, 0, 0, 0, *[0] * 6, 8, 3, 0x40 | 9)
    data += struct.pack('<2I2B2x', 0, 0, 1, 2) + struct.pack('<3f', 3, 6, 3) + struct.pack('<8B', 0, 1, 3, 0, 1, 2, 3, 0)
    return struct.pack('<4I', 0x4D4D4150, 7, 20, len(data)) + bytes(40) + data


def check_walking():
    (points, flags, area), other = formats.walking(walking_tile())
    assert (flags, area) == (8, 9) and points == ((0, 0, 5), (10, 0, 5), (3, 3, 6)) and other[0][1] == (0, 10, 5)
    for wrong in (walking_tile() + b'x', b'\0' * 200):
        try: formats.walking(wrong)
        except ValueError: pass
        else: raise AssertionError('took a broken tile')


def opened(blob):
    """A GLB read back: every view in its place, every number a node or a mesh names there."""
    magic, version, size = struct.unpack_from('<3I', blob)
    assert (magic, version, size) == (0x46546C67, 2, len(blob)) and not len(blob) % 4
    n = struct.unpack_from('<I', blob, 12)[0]
    doc, data = json.loads(blob[20:20 + n]), blob[28 + n:]
    assert len(data) == doc['buffers'][0]['byteLength']
    for v in doc['bufferViews']: assert v['byteOffset'] % 4 == 0 and v['byteOffset'] + v['byteLength'] <= len(data)
    for m in doc['meshes']:
        for p in m['primitives']:
            count = {doc['accessors'][i]['count'] for i in p['attributes'].values()}
            a = doc['accessors'][p['indices']]
            at = doc['bufferViews'][a['bufferView']]['byteOffset']
            assert len(count) == 1 and max(struct.unpack_from(f"<{a['count']}{'I' if a['componentType'] == 5125 else 'H'}", data, at)) < count.pop()
            assert p['material'] < len(doc['materials']) and 'min' in doc['accessors'][p['attributes']['POSITION']]
    seen = [i for n in doc['nodes'] for i in n.get('children', [])] + doc['scenes'][0]['nodes']
    assert sorted(seen) == list(range(len(doc['nodes'])))
    return doc


class Game:
    """A client with two squares of ground and a pond."""
    def __init__(self):
        from PIL import Image
        there = bytearray(32768)
        struct.pack_into('<I', there, 8 * (32 * 64 + 32), 1)
        self.files = {'World\\Maps\\Test\\Test.wdt': piece('MPHD', bytes(32)) + piece('MAIN', bytes(there))}
        layers, paint = ((0, 0, 0), (1, 0x100, 0)), bytes([0xFF] * 2048)
        water = struct.pack('<3I', 3072, 1, 0) + bytes(3060) + struct.pack('<2H2f4B2I', 13, 0, 9, 9, 0, 0, 1, 1, 0, 0)
        self.files['World\\Maps\\Test\\Test_32_32.adt'] = tile(square(0, 0, (0, 0, 10), layers=layers, paint=paint) + square(15, 15, (-500, -500, 0)), water=water)
        self.pictures = {'grass.blp': Image.new('RGBA', (8, 8), (0, 200, 0, 255)), 'road.blp': Image.new('RGBA', (8, 8), (200, 100, 50, 0))}

    def row(self, table, number): return ((number, 0), lambda at: 'Test') if table == 'Map' else ((number, 1, 0, 0, 0x3F800000), None)
    def raw(self, table): return [], None
    def image(self, name): return self.pictures[name]
    def read(self, name):
        if name not in self.files: raise FileNotFoundError(name)
        return self.files[name]


def batch(number, *records, snapshot=False, now=5000):
    out = struct.pack('<I2HIQ', live.BUS, 48, 0, 0, 1) + struct.pack('<I2H2I3Q', live.BATCH, 1, int(snapshot), number, 0, 1, now, 0)
    return out + b''.join(struct.pack('<2HI2Q', kind, 0, 24 + len(data), now, guid) + data for kind, guid, data in records)


def being(at, fields, path=None, auras=0):
    data = struct.pack('<2B3H', 4, 3 if path else 1, auras, len(fields), 0) + struct.pack('<I4f2f3I', 0, *at, 1.5, 7, 2.5, 0, 0, 0)
    return data + (path or b'') + bytes(24 * auras) + b''.join(struct.pack('<HI', *f) for f in fields.items())


def check_live():
    """The spectator stream as src/spectator/spectator.cpp writes it: a snapshot in two parts, then changes, then one that got lost."""
    way = struct.pack('<4I', 0, 4000, 1000, 3) + struct.pack('<9f', 0, 0, 0, 10, 0, 0, 10, 10, 0)
    worn = {live.RACE_CLASS: 0x00020106, live.GENDER: 0x101, live.SKIN: 0x04030201, live.BEARD: 0x01020005, live.WORN: 22267, live.WORN + 30: 24069, live.WORN + 4: 0}
    v = live.View()
    v.take(batch(7, (live.BEGIN, 1, struct.pack('<I', 2)), (live.ENTITY, 1, being((1, 2, 3), worn, auras=2)), snapshot=True))
    assert not v.whole
    v.take(batch(7, (live.ENTITY, 2, being((0, 0, 0), {}, way)), (live.END, 1, struct.pack('<I', 2)), snapshot=True))
    ana, bor = v.beings[1], v.beings[2]
    assert v.whole and ana.place(v.now) == ((1, 2, 3), 1.5)
    assert ana.look() == (1, 1, 2, 3, 4, 5) and ana.worn() == {'head': 22267, 'main_hand': 24069}      # a druid in another shape too
    assert bor.place(5000) == ((5, 0, 0), 0) and near(bor.place(7000)[0], (10, 5, 0)) and near((bor.place(9999)[1],), (math.pi / 2,))
    at, _, rest, left = bor.way(5000); assert (at, rest[0], len(rest), rest[-1][:2], left) == ((5, 0, 0), (5, 0, 0), 3, bor.path[2][-1][:2], bor.path[0] + bor.path[1] - 5000)
    at, _, rest, left = bor.way(7000); assert len(rest) == 2 and rest[0] == at and near(at, (10, 5, 0)) and bor.way(99999)[2:] == ([], 0)     # what lies behind is not told
    assert ana.way(v.now) == ((1, 2, 3), 1.5, [], 0)
    v.take(batch(7, (live.VALUES, 1, struct.pack('<2HHI', 1, 0, live.WORN, 5)), (live.MOVE, 2, struct.pack('<I4fB3x', 0, 4, 5, 6, .5, 0)), (live.DESTROY, 9, b'')))
    assert ana.worn()['head'] == 5 and bor.place(6000) == ((4, 5, 6), .5) and not v.lost
    v.take(batch(9, (live.DESTROY, 1, b'')))
    assert v.lost and list(v.beings) == [2]
    v.take(batch(10, (live.CAST, 2, struct.pack('<2BH2I', 0, 0, 0, 133, 3000)), (live.CAST, 2, struct.pack('<2BH2I', 1, 0, 0, 9, 0)))); assert bor.casting == (133, 8000) and bor.acts == [('spell', 9)]
    v.take(batch(11, (live.CAST, 2, struct.pack('<2BH2I', 1, 0, 0, 133, 0)), (live.COMBAT, 2, struct.pack('<4BQ3I', 0, 16, 0, 1, 1, 0, 5, 0)), (live.COMBAT, 2, struct.pack('<4BQ3I', 1, 0, 0, 4, 1, 133, 5, 0))))
    assert bor.casting is None and bor.acts[1:] == [('spell', 133), ('blow', True)]
    v.take(batch(12, (live.COMBAT, 2, struct.pack('<4BQ3I', 1, 0, 0, 4, 2, 133, 5, 0)), (live.COMBAT, 2, struct.pack('<4BQ3I', 1, 2, 0, 4, 2, 133, 5, 0)), (live.COMBAT, 2, struct.pack('<4BQ3I', 1, 0, 7, 4, 2, 133, 5, 0)),
                     (live.AURAS, 2, struct.pack('<2H', 2, 0) + b''.join(struct.pack('<4BIQ2I', 0, 0, 1, 9, n, 1, 0, 0) for n in (17, 139)))))
    assert bor.acts[3:] == [('struck', 133)] and bor.auras == {17, 139}         # no tick, and nothing that was resisted
    # a creature that has arrived looks at its target, wherever that goes; one that is stunned, dead or without a target stays as it is
    v = live.View(); foe = lambda at, *more: bytes([live.CREATURE]) + being(at, {live.HEALTH: 9, live.TARGET: 1, live.TARGET + 1: 0, **dict(more)}, way if more == ((9, 9),) else None)[1:]
    v.take(batch(7, (live.ENTITY, 1, being((10, 9, 0), {})), (live.ENTITY, 2, foe((0, 0, 0), (9, 9))), (live.ENTITY, 3, foe((10, 0, 0), (live.FLAGS, live.STUNNED))),
                    (live.ENTITY, 4, foe((10, 0, 0), (live.TARGET, 77))), (live.ENTITY, 5, foe((10, 0, 0), (live.HEALTH, 0))), snapshot=True))
    def turned(now):
        for b in v.beings.values(): b.turn(now, v.beings)
        return [round(b.place(now)[1], 2) for b in v.beings.values()]
    end = v.beings[2].path[0] + v.beings[2].path[1]; last = v.beings[2].path[2][-1]
    assert turned(end - 1)[1:] == [1.57, 1.5, 1.5, 1.5] and v.beings[2].path
    assert near(turned(end), (1.5, math.atan2(9 - last[1], 10 - last[0]), 1.5, 1.5, 1.5), .01) and not v.beings[2].path
    v.beings[1].at = (last[0] - 5, last[1], 0); assert near((turned(end + 1)[1],), (math.pi,), .01)


class Tables:
    """Light of a map (its own, 1) and of a place in it (2): the first black, the second white; and a sun that changes between 6 and 18."""
    def raw(self, table):
        word = lambda v: struct.unpack('<I', struct.pack('<f', v))[0]
        place = [word(36 * v) for v in (MIDDLE - 200, 50, MIDDLE - 100, 10, 30)]
        return [(1, 7, 0, 0, 0, 0, 0, 1), (2, 7, *place, 2)], None

    def row(self, table, number):
        word = lambda v: struct.unpack('<I', struct.pack('<f', v))[0]
        if table == 'LightParams': return (number, 0, 0, 0, *[word(.5)] * 4), None
        if table == 'LightFloatBand': return (number, 1, *[0] * 16, word((3600, .25)[(number - 1) % 6 % 2]), *[0] * 15), None
        if number == 1: return (1, 2, 720, 2160, *[0] * 14, 0x000000, 0xFF0000, *[0] * 14), None
        return (number, 1, *[0] * 16, 0xFFFFFF if number > 18 else 0, *[0] * 15), None


def check_light():
    l = light.Light(Tables())
    far, half, inside = (l.at(7, (100 + d, 200, 50), 18) for d in (40, 20, 5))
    assert far['sun'] == (1, 0, 0) and far['ambient'] == (0, 0, 0) and near((far['fog_end'], far['fog_start']), (100, 25))
    assert near(half['ambient'], (.5,) * 3, .01) and near(inside['ambient'], (1,) * 3) and inside['linear']['sun'] == [0, 0, 0]
    assert near(l.at(7, (0, 0, 0), 12)['sun'], (.5, 0, 0)) and near(l.at(7, (0, 0, 0), 0)['sun'], (.5, 0, 0))     # over midnight too
    assert near(far['water'][0], (0, 0, 0, .5)) and all(light.sun_way(h)[2] < 0 for h in range(24))
    assert near(light.sun_way(5.999), light.sun_way(6)) and near(light.sun_way(11.999), light.sun_way(12))


def check_scene(folder):
    w = world.World(Game(), 0, (-10.0, -10.0, 10.0), 30, 64)
    w.build()
    (folder / '0003232.mmtile').write_bytes(walking_tile())
    w.walking(folder)
    who = {'character': 'Ana', 'race': 'Human', 'class': 'Mage', 'level': 60, 'position': [-5, -6, 10], 'facing': math.pi / 2}
    w.character(who); w.character({**who, 'character': 'Bor', 'facing': None})
    from PIL import Image
    import base64, io
    to = io.BytesIO(); Image.new('RGB', (4, 4), (9, 9, 9)).save(to, 'PNG')
    part = {'name': 'body', 'verts': [[0, 0, 0], [1, 0, 0], [0, 1, 0]], 'normals': [[0, 0, 2]] * 3, 'uv': [[0, 0]] * 3, 'tris': [[0, 1, 2]], 'blend': 0, 'mirror': False,
            'seen': 1, 'colour': [1, 1, 1], 'texture': 'data:image/png;base64,' + base64.b64encode(to.getvalue()).decode()}
    asked = []
    beasts = {7: {'parts': [{**part, 'seen': .5, 'bright': True}]}, 8: {'parts': []}}
    w.dresser = types.SimpleNamespace(dress=lambda *a: asked.append(a) or {'parts': [part, {**part, 'mirror': True}, {**part, 'blend': 2}]},
                                      creature=lambda *a: asked.append(a) or beasts[a[0]])
    sys.modules['dress'] = types.SimpleNamespace()
    cid = live.Being(live.PLAYER); cid.fields = {live.WORN: 22267, live.SCALE: 0x40000000, live.HEALTH: 9}
    w.character({**who, 'character': 'Cid'}, cid); w.character({**who, 'character': 'Dag'}, cid)
    fields = {live.ENTRY: 5, live.DISPLAY: 7, live.OWN_DISPLAY: 7, live.HELD + 1: 33, live.HEALTH: 1}
    for more in ({}, {live.ENTRY: 6}, {live.HEALTH: 0}, {live.DISPLAY: 8}):                  # the same look twice, a dead one, one with nothing to see
        b = live.Being(live.CREATURE); b.at, b.fields = (-5, -6, 10), {**fields, **more}
        w.creature(b, 0)
    bear = live.Being(live.PLAYER); bear.fields = {live.DISPLAY: 7, live.OWN_DISPLAY: 1, live.HEALTH: 1}
    assert w.looks(who, bear) == ('creature', 7, (), False) and w.looks(who, cid)[0] == 'character'
    doc = opened(w.scene.bytes())
    pond = next(m for m in doc['meshes'] if m['name'].startswith('water'))
    assert 'COLOR_0' in pond['primitives'][0]['attributes']
    assert all(p.get('mode', 4) == 4 for m in doc['meshes'] for p in m['primitives'])       # lines only when asked for
    lined = world.World(w.game, w.number, w.at, w.radius, like=w); lined.walking(folder, lined=True)
    assert sum(p.get('mode') == 1 for m in opened(lined.scene.bytes())['meshes'] for p in m['primitives']) == 1
    names = {n['name']: n for n in doc['nodes']}
    assert doc['asset']['extras']['origin'] == [-10, -10, 10] and doc['nodes'][0]['name'] == 'world'
    assert [doc['nodes'][i]['name'] for i in doc['nodes'][0]['children']] == ['terrain', 'water', 'walking mesh', 'characters', 'creatures']
    assert w.count['squares of ground'] == 1 and w.count['characters'] == 4      # the far square is left out
    assert names['Ana']['translation'] == [5, 4, 0] and near(names['Ana']['rotation'], (0, 0, .7071, .7071)) and names['Ana']['mesh'] == names['Bor']['mesh']
    assert w.count['creatures'] == 3 and asked[1:] == [(7, (0, 33, 0), False), (7, (0, 33, 0), True), (8, (0, 33, 0), False)]
    glass = doc['materials'][doc['meshes'][names['creature 6']['mesh']]['primitives'][0]['material']]
    assert glass['alphaMode'] == 'BLEND' and glass['pbrMetallicRoughness']['baseColorFactor'][3] == .5 and 'KHR_materials_unlit' in glass['extensions']
    assert asked[0] == ('Human', {'head': 22267}, (0,) * 6, False) and names['Cid']['mesh'] == names['Dag']['mesh'] and names['Cid']['scale'] == [2] * 3
    assert len(doc['meshes'][names['Cid']['mesh']]['primitives']) == 2
    assert near(formats.turned(doc['nodes'][0]['rotation'], (1, 2, 3)), (1, 3, -2))
    square_ = formats.tile(w.game.read('World\\Maps\\Test\\Test_32_32.adt'), False)
    colour = w.painted(square_.textures, square_.squares[0], 64, False).getpixel((30, 30))
    assert colour == (200, 100, 50)                                             # the road covers the grass, whatever its own fourth channel says


def check_following(folder):
    """A made-up stream in, a listener at the port: what is there, what moves, what goes, somebody else to follow."""
    import asyncio, socket
    import follow
    near_ = follow.squares_near(-1, -1, 5)
    assert set(near_) == {(511, 511), (511, 512), (512, 511), (512, 512)} and near_[512, 512] == 0 and near(near_.values(), near_.values())
    pieces = follow.Pieces(Game(), folder / 'pieces', 64, folder)
    wanted, fog = pieces.wanted(0, (-5, -5, 10), 10, 13.5)
    assert fog is None and {k: v[0] for k, v in wanted.items()} == {'0-ground-512-512': 'terrain', '0-water-512-512-h13': 'water', '0-mesh-512-512': 'walking mesh'}
    files = {k: pieces.piece(k, v[2], 13) for k, v in wanted.items()}
    ground = opened(Path(files['0-ground-512-512']).read_bytes())
    assert 'translation' not in ground['nodes'][2] or ground['nodes'][2]['translation'] == [0, 0, 0]       # its corner is its root
    assert pieces.made == 3 and pieces.piece('0-ground-512-512', (0, 0, 10), 13) == files['0-ground-512-512'] and pieces.made == 3
    bare, _ = pieces.wanted(0, (-50, -5, 10), 5, 13)                              # a dungeon has places without ground, and one walks there all the same
    assert {k: (v[0], v[2]) for k, v in bare.items()} == {'0-mesh-512-513': ('walking mesh', (-SQUARE, 0, 0))}
    assert Path(pieces.piece('0-mesh-512-513', (-SQUARE, 0, 0), 13)).exists()
    pieces.figure = lambda who, b: (who['character'] + '.glb', 1.5)

    class Stream:
        """In place of live.Watch: the test writes into the other end."""
        ends = {}
        def __init__(self, name): self.name = name
        def __enter__(self):
            self.socket, self.ends[self.name] = socket.socketpair(socket.AF_UNIX, socket.SOCK_DGRAM)
            self.view = live.View()
            at = (-5, -5, 10) if self.name == 'Ana' else (-9, -9, 10)
            self.ends[self.name].send(batch(1, (live.BEGIN, 1, b''), (live.ENTITY, 1, being(at, {})), (live.ENTITY, 2, being((-6, -5, 10), {})),
                                            (live.ENTITY, 3, being((-6, -6, 10), {})), (live.ENTITY, 4, bytes([live.CREATURE]) + being((-6, -7, 10), {live.ENTRY: 77, live.DISPLAY: 7})[1:]), (live.END, 1, b''), snapshot=True))
            return self
        def join(self): pass
        def __exit__(self, *_): self.socket.close()

    async def play():
        people = lambda: [{'character': n, 'guid': g, 'race': 'Human'} for n, g in (('Ana', 1), ('Bor', 2))]     # 3 is not one of ours
        f = follow.Follower(pieces, 10, people, Stream)
        server = await asyncio.start_server(f.greet, '127.0.0.1', 0)
        run = asyncio.create_task(f.run('ana'))
        reader, writer = await asyncio.open_connection(*server.sockets[0].getsockname())
        async def until(kind):
            lines = []
            while not lines or kind not in lines[-1]: lines.append(json.loads(await asyncio.wait_for(reader.readline(), 20)))
            return lines
        got = await until('piece')
        while sum('piece' in l for l in got) < 3 or sum('figure' in l for l in got) < 3: got.append(json.loads(await asyncio.wait_for(reader.readline(), 20)))
        assert got[0] == {'world': 0, 'name': 'Ana', 'follow': 'Ana', 'radius': 10} and {l['figure']: l['file'] for l in got if 'figure' in l} == {1: 'Ana.glb', 2: 'Bor.glb', 4: 'creature 77.glb'}
        beast = next(l for l in got if l.get('figure') == 4); assert beast['creature'] == 77 and beast['dead'] and 'name' not in beast
        way = struct.pack('<4I', 0, 4000, 0, 2) + struct.pack('<6f', -6, -5, 10, -2, -5, 10)
        Stream.ends['Ana'].send(batch(1, (live.MOVE, 2, struct.pack('<I4fB3x', 0, -6, -5, 10, 0, 1) + way)))
        move = (await until('move'))[-1]
        assert (move['move'], move['facing'], move['path'][1:]) == (2, 0, [[-2, -5, 10]]) and move['at'] == move['path'][0] and -6 <= move['at'][0] < -5 and 3000 < move['ms'] <= 4000
        # one who walks by themselves is told to us place by place: they walk there, and then look where they look
        Stream.ends['Ana'].send(batch(2, (live.MOVE, 2, struct.pack('<I4fB3x', 1, -4, -5, 10, 2, 0)), now=5100))
        move = (await until('move'))[-1]
        assert move['path'][1:] == [[-4, -5, 10]] and move['at'] == move['path'][0] and near((move['facing'],), (0,)) and 0 < move['ms'] <= follow.STEP
        assert (await until('move'))[-1] == {'move': 2, 'at': [-4, -5, 10], 'facing': 2, 'path': [], 'ms': 0}
        Stream.ends['Ana'].send(batch(3, (live.MOVE, 2, struct.pack('<I4fB3x', 0, -4, -5, 10, 2, 0)), now=5200)); await asyncio.sleep(4 * follow.TICK)
        Stream.ends['Ana'].send(batch(4, (live.MOVE, 2, struct.pack('<I4fB3x', 0, -9, -5, 10, 1, 0)), now=5400))
        assert (await until('move'))[-1] == {'move': 2, 'at': [-9, -5, 10], 'facing': 1, 'path': [], 'ms': 0}         # set there: no walk
        late, other = await asyncio.open_connection(*server.sockets[0].getsockname())
        assert 'world' in json.loads(await late.readline()); other.close()
        Stream.ends['Ana'].send(batch(5, (live.DESTROY, 2, b''))); assert (await until('left'))[-1] == {'left': 2}
        writer.write(b'nonsense\n{"follow": 5}\n{"follow": "Bor"}\n')
        assert (await until('world'))[-1]['follow'] == 'Bor'
        run.cancel(); server.close(); writer.close()
    asyncio.run(play())


def tiny_model():
    """Two bones: the first rises half a yard and is back in a second while it walks, the second turns a quarter while it stands and has a round of its own when it stretches."""
    m = bytearray(0x130)
    def put(data): at = len(m); m.extend(data); return at
    def many(at, n, data): struct.pack_into('<II', m, at, n, put(data))
    def track(kind, turn, keys, form):                                          # keys: for each movement its times and values
        rows = [(len(t), put(struct.pack(f'<{len(t)}I', *t)), put(b''.join(struct.pack('<' + form, *v) for v in vs))) for t, vs in keys]
        return struct.pack('<Hh', kind, turn) + b''.join(struct.pack('<II', len(rows), put(b''.join(struct.pack('<II', r[0], r[k]) for r in rows))) for k in (1, 2))
    many(0x14, 1, struct.pack('<I', 400))
    row = lambda number, long, speed, flags, same: struct.pack('<HHIfI', number, 0, long, speed, flags) + bytes(44) + struct.pack('<hH', -1, same)
    many(0x1C, 4, row(0, 2000, 0, 0x20, 0) + row(4, 1000, 2.5, 0x20, 1) + row(5, 700, 7, 0x60, 1) + row(15, 1, 0, 0, 3))      # runs as it walks
    none = [((), ())] * 2
    half = 32767, 32767, -9598, -9598                                           # a quarter turn round z, as the file packs it
    bones = [struct.pack('<iIhHI', -1, 0, -1, 0, 0) + track(1, -1, [((), ()), ((0, 500, 1000), ((0, 0, 0), (0, 0, .5), (0, 0, 0)))], '3f') + track(0, -1, none, '4h') + track(0, -1, none, '3f') + struct.pack('<3f', 0, 0, 1),
             struct.pack('<iIhHI', 9, 0, 0, 0, 0) + track(0, -1, none, '3f') + track(1, -1, [((0, 2000), ((32767, 32767, 32767, -2), half)), ((), ())], '4h')
             + track(1, 0, [((0, 200), ((1, 1, 1), (2, 1, 1)))], '3f') + struct.pack('<3f', 0, 0, 2)]
    many(0x2C, 2, b''.join(bones)); many(0xF0, 1, struct.pack('<IHH3f', 1, 1, 0, 0, 1, 2) + bytes(20))
    return bytes(m)


def check_acts():
    """What somebody does, from what the stream says of them: made-up tables, and their own words for it."""
    import acts
    names = {0: ('Stand', 147), 4: ('Walk', 0), 5: ('Run', 0), 1: ('Death', 0), 16: ('AttackUnarmed', 0), 17: ('Attack1H', 16), 26: ('Ready1H', 25), 25: ('ReadyUnarmed', 0), 87: ('AttackOff', 88), 88: ('AttackOffPierce', 16),
             51: ('ReadySpellDirected', 52), 52: ('ReadySpellOmni', 0), 53: ('SpellCastDirected', 54), 54: ('SpellCastOmni', 0), 124: ('ChannelCastDirected', 52), 126: ('Whirlwind', 0), 46: ('AttackBow', 0), 147: ('Closed', 0)}
    class Tables:
        def raw(self, table): return [(k, k, 0, 0, 0, to) for k, (_, to) in names.items()], lambda at: names[at][0]
        def row(self, table, k):
            if table == 'Spell':
                if k not in (1, 2, 3, 4, 5): raise ValueError
                return [2 if at == acts.SPELL_FLAGS and k == 3 else {1: 10, 2: 20, 4: 30}.get(k, 0) if at == acts.SPELL_VISUAL else 0 for at in range(140)], None
            if table == 'SpellVisual': return {10: (10, 1, 2, 0, 0, 0, 0), 20: (20, 0, 0, 0, 0, 0, 3), 30: (30, 0, 4, 0, 0, 0, 0)}[k], None
            return (k, 2 ** 32 - 1, {1: 51, 2: 53, 3: 124, 4: 126}[k]), None
    spells = acts.Spells(Tables())
    assert [spells.of(*a) for a in ((1, acts.READY), (1, acts.CAST), (2, acts.CHANNEL), (2, acts.CAST), (3, acts.CAST), (5, acts.CAST), (99, acts.CAST))] == ['readyspelldirected', 'spellcastdirected', 'channelcastdirected', None, 'shot', None, None]
    clips = {n: (1, {'walk': 2.5, 'run': 7}.get(n, 0)) for n in ('stand', 'walk', 'run', 'death', 'attackunarmed', 'attack1h', 'ready1h', 'readyspellomni', 'spellcastdirected', 'attackbow')}
    assert spells.fit('readyspelldirected', clips) == 'readyspellomni' and spells.fit('attackoff', clips) == 'attackunarmed' and spells.fit('whirlwind', clips) is None      # who lacks it does what stands in for it
    d = acts.Doing(spells, clips, {'right': 'attack1h', 'left': 'attackoff', 'ready': 'ready1h', 'shot': 'attackbow'}, 2)
    b, has = live.Being(live.PLAYER), live.Being(live.PLAYER); b.fields = {live.HEALTH: 5}
    def news(now, *deeds):
        b.acts = list(deeds); return [(l['clip'], l['play'], l['rate']) for l in d.news(b, has, now)]
    assert news(0) == [('stand', 'round', 1)] and news(50) == []
    has.path = (100, 1000, [(0, 0, 0), (15.4, 0, 0)]); assert news(100) == [('run', 'round', 1.1)] and news(150, ('blow', False)) == []         # its feet keep the pace of its way, for its size; no blow on the way
    has.path = (1000, 1000, [(0, 0, 0), (4, 0, 0)]); assert news(1000) == [('walk', 'round', .8)]
    b.flags = 1; assert news(2100) == [] and d.line['clip'] == 'walk'; b.flags = 0                                                                  # the next word is late: it does not stop for that
    b.fields[live.FLAGS] = acts.IN_COMBAT; assert news(2200, ('blow', False)) == [('ready1h', 'round', 1), ('attack1h', 'once', 1)] and news(2250, ('blow', True)) == [('attackunarmed', 'once', 1)]
    b.fields[live.FLAGS] = 0; assert news(2300) == [] and news(3250) == [('stand', 'round', 1)]                                                 # the blow first, then it stands easy
    b.casting = (1, 5000); assert news(3300) == [('readyspellomni', 'round', 1)]
    b.casting = None; assert news(4800, ('spell', 1)) == [('stand', 'round', 1), ('spellcastdirected', 'once', 1)] and news(4850, ('spell', 3)) == [('attackbow', 'once', 1)] and news(4900, ('spell', 5)) == []
    b.fields[live.CHANNELS] = 2; assert news(6000) == [('readyspellomni', 'round', 1)]; del b.fields[live.CHANNELS]
    b.fields[live.HEALTH] = 0; assert news(6100) == [('death', 'stay', 1)] and d.later(6600)['from'] == .5
    b.fields[live.HEALTH] = 1; assert news(7000) == [('stand', 'round', 1)]
    late = acts.Doing(spells, clips, {}, 1); b.fields[live.HEALTH] = 0; b.acts = []; assert late.news(b, has, 0) == [{'clip': 'death', 'play': 'stay', 'rate': 1, 'from': 1}]     # has long been dead


def check_bones():
    """A made-up model on its bones: its clips, what is fastened to it, and the file."""
    sys.modules.pop('dress', None)
    import base64, dress
    pack = lambda form, *v: base64.b64encode(struct.pack(f'<{len(v)}{form}', *v)).decode()
    part = {'points': pack('f', 0, 0, 3, 1, 0, 2, 0, 0, 1), 'normals': pack('f', *(0, 0, 1) * 3), 'bones': pack('B', 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0), 'weights': pack('B', 255, 0, 0, 0, 127, 127, 0, 0, 255, 0, 0, 0),
            'on': pack('f', *[0] * 6), 'triangles': pack('H', 0, 1, 2), 'texture': 'x', 'blend': 0, 'bright': False, 'mirror': False, 'seen': 1, 'colour': [1, 1, 1]}
    pose, rig = dress.Pose(tiny_model()), dress.Rig()
    assert rig.add(pose) == 0 and pose.clips == {'stand': (0, 2, 0), 'walk': (1, 1, 2.5), 'run': (1, 1, 2.5)}
    hand = pose.place(1); assert hand == (1, (0, 1, 2)) and pose.place(2) is None
    assert rig.add(dress.Pose(tiny_model()), *hand) == 2 and [j[:2] for j in rig.joints] == [(None, (0, 0, 1)), (0, (0, 0, 2)), (1, (0, 1, 3)), (2, (0, 1, 4))]
    seconds, speed, tracks = rig.clips['walk']
    moved = next(t for t in tracks if t[:2] == (0, 0)); assert moved[2:] == (False, [0, .5, 1], [[0, 0, 0], [0, 0, .5], [0, 0, 0]])
    round_ = next(t for t in tracks if t[:2] == (1, 2)); assert round_[3] == [0, .2, .4, .6, .8, 1] and near([v[0] for v in round_[4]], (1, 2, 1, 2, 1, 2))
    turned = next(t for t in rig.clips['stand'][2] if t[:2] == (1, 1)); assert near(turned[4][0], (0, 0, 0, 1), .001) and near(turned[4][1], (0, 0, .7071, .7071), .001)
    assert all(t[0] < 2 for c in rig.clips.values() for t in c[2])              # what is held keeps still in the hand
    body, held = (next(dress.boned(n, {'parts': [part]}, first, at)) for n, first, at in (('body', 0, (0, 0, 0)), ('weapon', 2, hand[1])))
    assert body['weights'][1] == [128, 127, 0, 0] and body['joints'] == [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 0]] and held['joints'][0] == [3, 0, 0, 0] and held['verts'][0] == [0, 1, 5]
    fixed = list(dress.meshes('body', {'parts': [part]}, pose, dress.SAME))[0]; assert all(near(a, b, .001) for a, b in zip((fixed['verts'][0], fixed['verts'][2]), (body['verts'][0], body['verts'][2])))
    s = gltf.Scene(); at = {'POSITION': s.points(body['verts'], True), 'JOINTS_0': s.fours(body['joints']), 'WEIGHTS_0': s.fours(body['weights'], True)}
    mesh = s.mesh('m', [(at, s.corners([0, 1, 2]), s.material('m'))])
    for name in 'AB': s.moving(name, mesh, rig, at=(5, 0, 0), scale=2, clips=name + ' ', who=name)
    doc = opened(s.bytes()); a, b = doc['skins']
    assert [x['name'] for x in doc['animations']] == ['A stand', 'A walk', 'A run', 'B stand', 'B walk', 'B run'] and doc['animations'][1]['extras'] == {'seconds': 1, 'speed': 2.5} and doc['animations'][0]['extras'] == {'seconds': 2}
    assert a['inverseBindMatrices'] == b['inverseBindMatrices'] and not set(a['joints']) & set(b['joints'])           # each its own bones
    assert doc['nodes'][a['joints'][1]]['translation'] == [0, 0, 1] and doc['nodes'][a['skeleton']]['scale'] == [2] * 3 and doc['nodes'][a['joints'][3]]['name'] == 'bone 3'
    first = next(c for c in doc['animations'][4]['channels'] if c['target']['path'] == 'translation'); assert first['target']['node'] == b['joints'][0]
    sys.modules.pop('dress', None)


try: import effects
except ImportError: effects = None      # no Pillow here: main() says so


def spark_model():
    """An effect: one emitter on a still bone, ten particles a second for the first half of its second, each there for half a second."""
    m = bytearray(0x130)
    def put(data): at = len(m); m.extend(data); return at
    def many(at, n, data): struct.pack_into('<II', m, at, n, put(data))
    def track(form, *keys):                                                     # (time, value), or nothing
        t, v = (put(b''.join(struct.pack('<' + k, *x) for x in xs)) for k, xs in (('I', [(k[0],) for k in keys]), (form, [k[1] for k in keys])))
        return struct.pack('<HhIIII', 1, -1, 1, put(struct.pack('<II', len(keys), t)), 1, put(struct.pack('<II', len(keys), v)))
    one = lambda v: track('f', (0, (v,)))
    def steps(form, *values):
        return struct.pack('<4I', len(values), put(b''.join(struct.pack('<h', round(32767 * k / max(1, len(values) - 1))) for k in range(len(values)))), len(values), put(b''.join(struct.pack('<' + form, *v) for v in values)))
    many(0x1C, 1, struct.pack('<HHIfI', 0, 0, 1000, 0, 0x20) + bytes(44) + struct.pack('<hH', -1, 0))
    none = struct.pack('<Hh4I', 0, -1, 0, 0, 0, 0)
    many(0x2C, 1, struct.pack('<iIhHI', -1, 0, -1, 0, 0) + none * 3 + bytes(12))
    name = put(b'fire.blp\0'); many(0x50, 1, struct.pack('<4I', 0, 0, 9, name))
    e = struct.pack('<iI3fhH', 0, 0x10, 1, 0, 2, 0, 0) + bytes(16) + struct.pack('<BBHBBHHH', 4, 1, 0, 0, 0, 0, 2, 2)
    e += one(3) + one(0) + one(0) + one(0) + one(4) + one(.5) + bytes(4) + track('f', (0, (10,)), (499, (10,)), (500, (0,))) + bytes(4) + one(0) + one(0) + one(0)
    e += steps('3f', (255, 0, 0), (0, 0, 255)) + steps('H', (32767,), (0,)) + steps('2f', (1, 1), (3, 3)) + bytes(8) + steps('H', (0,), (3,)) + bytes(16) + bytes(60) + bytes(48) + none
    assert len(e) == effects.EMITTER, len(e)
    many(0x128, 1, e)
    return bytes(m)


def check_effects():
    """An effect's file, which of them a spell shows, and what is told of it."""
    from PIL import Image
    class Tables:
        """Spell 1 is thrown and strikes, 2 lasts on somebody, 3 lies on the ground."""
        def raw(self, table): return [(k, 0, k, 0, struct.unpack('<I', struct.pack('<f', k / 2))[0]) for k in range(1, 9)], lambda at: f'Spells\\{at}.mdx'
        def row(self, table, k):
            if table == 'Spell':
                if k not in (1, 2, 3): raise ValueError
                return [{effects.VISUAL: k, effects.SPEED: struct.unpack('<I', struct.pack('<f', 10))[0] if k == 1 else 0}.get(at, 0) for at in range(140)], None
            if table == 'SpellVisual': return [{1: {1: 11, 2: 12, 3: 13, 7: 1, 8: 5}, 2: {4: 14}, 3: {25: 15}}[k].get(at, 0) for at in range(32)], None
            return [{11: {6: 1, 7: 1}, 12: {7: 2}, 13: {4: 3}, 14: {5: 4, 3: effects.NOTHING}, 15: {14: 6}}[k].get(at, 0) for at in range(38)], None
        def read(self, name): return spark_model() if name.endswith('.m2') else b''
        def has(self, name): return True
        def image(self, name): return Image.new('RGBA', (256, 256), (255, 255, 255, 128))
    s, seconds, many = effects.make(Tables(), 'x', False)
    doc = opened(s.bytes()); m, = doc['materials']; e, = m['extras']['emitters']
    assert 4 <= many <= 6 and 1 <= seconds < 1.1 and doc['accessors'][0]['count'] == 4 * many and doc['asset']['extras'] == {'effect': 'x'}
    assert e['add'] and e['tiles'] == [2, 2] and e['fall'] == 4 and not e['stays'] and e['tail'] == 0 and len(e['steps']) == effects.STEPS and e['steps'][0] == [1, 0, 0, 1, 1, 0] and e['steps'][-1] == [0, 0, 1, 0, 3, 3]
    assert set(doc['meshes'][0]['primitives'][0]['attributes']) == {'POSITION', 'TEXCOORD_0', '_SPEED', '_SPAN'} and doc['accessors'][0]['min'] == [1, 0, 2]
    assert near(formats.turned(doc['nodes'][0]['rotation'], (1, 2, 3)), (1, 3, -2))                         # lies as every other file does
    assert effects.make(Tables(), 'x', False)[0].bytes() == s.bytes()
    v = effects.Visuals(Tables())
    assert v.of(1, effects.READY) == [('Spells\\1', .5, 'left hand'), ('Spells\\1', .5, 'right hand')] and v.of(9, effects.CAST) == [] and v.ground(3) == [('Spells\\6', 3, 'base')] and v.ground(1) == []
    assert v.flies(1) == ('Spells\\5', 2.5, 10) and v.flies(2) is None
    said, ready = [], True
    sparks = effects.Sparks(v, lambda model, again: (model[-1] + 'r' * again, 1) if ready else None, said.append)
    ana, bor, fire = live.Being(live.PLAYER), live.Being(live.CREATURE), live.Being(effects.OBJECT)
    ana.at, bor.at, fire.at, fire.fields, ana.fields = (0, 0, 0), (20, 0, 0), (5, 5, 0), {effects.GROUND_SPELL: 3}, {live.TARGET: 2}
    who = {1: ana, 2: bor}; figures = {1: {'right hand': [1, 0, 1]}, 2: {}}
    def news(now): said.clear(); sparks.news(now, who, figures); ana.acts, bor.acts = [], []; return [l.get('file', l.get('over')) for l in said]
    ana.casting = 1, 1000
    assert news(0) == ['1r', '1r'] and said[1]['on'] == 1 and said[1]['place'] == [1, 0, 1] and said[0]['place'] == (0, 0, 0) and news(50) == []
    first = [1, 2]; ana.casting = None; ana.acts = [('spell', 1)]
    assert news(100) == ['2', '5r', *first] and said[1]['at'] == (1, 0, 1) and said[1]['to'] == (20, 0, 1) and said[1]['ms'] == 1900          # goes off, flies there, and the hands are bare again
    bor.acts = [('struck', 1)]; bor.auras = frozenset((2, 99)); who[3] = fire
    assert news(2000) == ['3', '4r', '6r'] and said[0]['on'] == 2 and said[2]['at'] == (5, 5, 0)
    del who[3], figures[2]; assert len(news(3000)) == 2 and not sparks.on                                     # who leaves takes it along
    figures[2] = {}; ready = False; assert news(4000) == []; ready = True; assert news(4050) == ['4r']         # one whose file is still being made comes as soon as it is there


def check_refusals():
    run = lambda *a: subprocess.run([sys.executable, '-B', TOOLS / 'world/world.py', *a], capture_output=True, text=True)
    r = run('--map', '0', '--at', '-1,2,3', '--out', str(TOOLS / 'x.glb'))
    assert r.returncode and 'not into the repository' in r.stderr and not (TOOLS / 'x.glb').exists()
    assert run().returncode == 2 and run('--map', '0', '--at', '1,2').returncode == 2


def main():
    import tempfile
    for check in (check_ground, check_paint, check_places, check_water, check_old_water, check_rooms, check_walking, check_live, check_light, check_acts, check_refusals): check()
    try: import PIL
    except ImportError: print('world: no Pillow here, the whole scene is not checked')
    else:
        with tempfile.TemporaryDirectory() as folder: check_effects(); check_bones(); check_scene(Path(folder)); check_following(Path(folder))
    print('world: all checks pass')


main()
