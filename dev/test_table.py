#!/usr/bin/env python3
"""tools/world/flat.py and table.py on a made-up scene, a made-up room and made-up lines of follow.py. Needs no client and no Unreal."""
import json, math, socket, struct, sys, tempfile, threading
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(HERE / "tools/world"), str(HERE / "tools/portraits")]
sys.dont_write_bytecode = True
import flat, gltf, table
try: from PIL import Image
except ImportError: Image = None


def near(a, b, by=1e-4):
    return len(a) == len(b) and all(abs(x - y) <= by for x, y in zip(a, b))


def sheet(s, under, name, look, size=1, z=0, many=1, up=True, at=(0, 0, 0), **more):
    """A square lying flat, its picture `many` times on it."""
    points = [(-size, -size, z), (size, -size, z), (size, size, z), (-size, size, z)]
    shape = {"POSITION": s.points(points, True), "NORMAL": s.points([(0, 0, 1 if up else -1)] * 4), "TEXCOORD_0": s.points([(0, 0), (many, 0), (many, many), (0, many)])}
    s.node(name, under, s.mesh(name, [(shape, s.corners([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]), look)]), at, **more)


def scene(*sheets):
    s = gltf.Scene()
    world = s.node("world", turn=(-math.sin(math.pi / 4), 0, 0, math.cos(math.pi / 4)))
    for make in sheets:
        make(s, world)
    return flat.Scene(s.bytes())


def opened(data):
    long = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + long])


def area(shape_or_groups):
    total = 0
    for corners, faces in shape_or_groups:
        for f in faces:
            a, b, c = (corners[i] for i in f)
            total += ((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) / 2
    return total


red = lambda: Image.new("RGB", (8, 8), (200, 0, 0))


def holed():
    i = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    i.paste((0, 200, 0, 255), (0, 0, 8, 16))                                    # the left half is there
    return i


def check_edges():
    assert sorted(flat.blocks([[1, 1, 0], [1, 1, 0], [0, 0, 1]])) == [(0, 0, 2 / 3, 2 / 3), (2 / 3, 2 / 3, 1, 1)]
    piece = flat.Maker.rounded([(-99, -99, 0), (99, -99, 0), (0, 99, 0)], 10, 5, 5)
    assert all(math.hypot(*c[:2]) <= 10.001 for c in piece) and near([area([(piece, [(0, i, i + 1) for i in range(1, len(piece) - 1)])])], [math.pi * 100], 1)
    assert flat.Maker.rounded([(0, 0, 6), (1, 0, 6), (0, 1, 7)], 10, 5, 5) == []


def check_cutting():
    leaf = scene(lambda s, w: sheet(s, w, "leaf", s.material("leaf", s.picture(holed(), "leaf"), alpha="MASK", cut=.5, both=True), many=2))
    m = flat.Maker()
    corners, faces = leaf.shapes[0].solid(16, m.cells)
    assert near([area([(corners, faces)])], [2], .02) and leaf.lost == {"with holes, cut out": 1}               # half of 2 by 2
    assert all(0 <= c[6] <= .5 + 1e-6 and 0 <= c[7] <= 1 for c in corners) and all(c[0] <= -.499 or -.002 <= c[0] <= .501 for c in corners)
    assert m.paint(leaf.shapes[0].picture[0]).getpixel((15, 3))[1] > 190        # no dark edge from what was clear


def check_looks():
    """What a table cannot show is left out or made solid, and said."""
    def all_(s, w):
        p = s.picture(red(), "red")
        sheet(s, w, "glow", s.material("glow", p, alpha="BLEND", blend=4))
        sheet(s, w, "mesh", s.material("mesh", colour=(0, 0, 1, .4), alpha="BLEND"))
        sheet(s, w, "water", s.material("water", colour=(0, 0, 1, .4), alpha="BLEND", both=True, liquid="water"), z=-1)
        sheet(s, w, "floor", s.material("floor", p, colour=(.5, 1, 1, 1)), at=(3, 0, 0), scale=2)
        sheet(s, w, "ceiling", s.material("ceiling", p), z=3, up=False)
    f = scene(all_)
    assert f.lost == {"glows": 1, "half clear without a picture": 1, "waters made solid": 1} and len(f.shapes) == 3
    floor = f.shapes[1]; assert near(floor.corners[0][:6], (1, -2, 0, 0, 0, 1)) and near(floor.corners[0][8:], (.5, 1, 1))
    data, told = flat.Maker().tile([(f, flat.SAME)], 10)
    assert told["triangles"] == 2 + 2 + flat.SIDES - 2 and told["parts"] == 2, told                             # no ceiling
    doc = opened(data); low = [doc["accessors"][p["attributes"]["POSITION"]]["min"][2] for p in doc["meshes"][0]["primitives"]]
    assert near(low, (-1, 0)) and not any("alphaMode" in m for m in doc["materials"]) and "extensionsUsed" not in doc
    assert near(doc["accessors"][doc["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]["max"][:2], (10, 10))
    assert flat.Maker().tile([(f, flat.SAME)], 10, life=True)[1]["triangles"] == 6                              # with it, and no plate
    try: scene(lambda s, w: s.doc["nodes"][w].update(skin=0)); assert False
    except ValueError as e: assert "--moving" in str(e)


def check_ground():
    """Ground is closed at its round edge down to a plate, and what is under that is gone; what an eye sees from behind is left out."""
    def land(s, w):
        sheet(s, w, "ground a", s.material("g", s.picture(red(), "red"), both=False), size=30, z=-2)
        sheet(s, w, "cellar", s.material("c", s.picture(red(), "red")), z=-6)
    data, told = flat.Maker().tile([(scene(land), flat.SAME)], 10)
    doc = opened(data); low = min(doc["accessors"][p["attributes"]["POSITION"]]["min"][2] for p in doc["meshes"][0]["primitives"])
    assert abs(low + 2 + flat.DEEP) < 1e-4, low
    square = [(x, y, -2, 0, 0, 1, 0, 0, 1, 1, 1) for x, y in ((-30, -30), (30, -30), (30, 30), (-30, 30))]
    new, faces = [], []
    for f in ((0, 1, 2), (0, 2, 3)):
        flat.add(new, faces, flat.Maker.rounded([square[i] for i in f], 10, 5, 5))
    side, quads = flat.Maker.edge(new, faces, 10, -3)
    around = sum(math.dist(side[a][:2], side[b][:2]) for a, b, c in quads[::2])
    assert abs(around - 2 * math.pi * 10) < .2 and {round(c[2], 4) for c in side} == {-2, -3}                 # all the way round, and no edge within
    wall = (0, 0, 0), (0, 1, 0), (0, 0, 1)                                      # looks to +x
    assert not flat.behind(*wall, (5, 0, 1)) and flat.behind(*wall, (-5, 0, 1))
    floor = (0, 0, 0), (1, 0, 0), (0, 1, 0); assert not flat.behind(*floor, (0, 0, math.inf)) and flat.behind(*floor[::-1], (0, 0, math.inf))
    f = scene(lambda s, w: sheet(s, w, "floor", s.material("f", s.picture(red(), "red"))))
    count = lambda **o: flat.Maker().tile([(f, flat.SAME)], 10, **o)[1]["triangles"] - (flat.SIDES - 2)
    assert count(eye=(0, -20, 5)) == 2 and count(eye=(0, -20, -5)) == 0


def check_pages():
    """Small pictures share a page; one that repeats keeps its own, or is cut when there are too many."""
    def many(n):
        def make(s, w):
            for i in range(n):
                sheet(s, w, f"r{i}", s.material("r", s.picture(Image.new("RGBA", (8, 8), (i, 9, 9, 255)), f"r{i}")), many=3, z=-i / 100)
            sheet(s, w, "one", s.material("one", s.picture(red(), "red")))
        return scene(make)
    data, told = flat.Maker().tile([(many(2), flat.SAME)], 10)
    assert (told["parts"], told["pages"]) == (4, 1), told
    data, told = flat.Maker().tile([(many(140), flat.SAME)], 10)
    assert told["parts"] <= flat.SECTIONS and told["pages"] == 1 and len(opened(data)["meshes"][0]["primitives"]) == told["parts"], told
    assert told["triangles"] > 141 * 2 + flat.SIDES - 2
    before, flat.POINTS = flat.POINTS, 100
    try: flat.Maker().tile([(many(140), flat.SAME)], 10); assert False
    except flat.TooMuch as e: assert "smaller radius" in str(e)
    finally: flat.POINTS = before


def check_around():
    a = table.Around()
    for line in ({"world": 1, "follow": "Ann", "radius": 60}, {"light": {}, "room_fog": None},
                 {"piece": "g", "layer": "terrain", "file": "g.glb", "at": [0, 0, 0]}, {"piece": "far", "layer": "terrain", "file": "f.glb", "at": [200, 0, 0]},
                 {"piece": "m", "layer": "walking mesh", "file": "m.glb", "at": [0, 0, 0]}, {"piece": "none", "layer": "terrain", "file": None, "at": [0, 0, 0]},
                 {"figure": 7, "name": "Ann", "file": "ann.glb", "size": 2, "at": [1, 0, 0], "facing": 0, "path": [], "ms": 0},
                 {"figure": 8, "creature": 5, "file": "c.glb", "at": [90, 0, 0], "facing": 0, "path": [], "ms": 0}):
        a.hear(line, 10)
    assert a.middle(10) == [1, 0, 0] and [f for f, _ in a.things((1, 0, 0), 30, 10)] == ["g.glb", "ann.glb"]
    a.hear({"move": 7, "at": [1, 0, 0], "facing": 0, "path": [[1, 0, 0], [1, 10, 0]], "ms": 2000}, 20)
    assert near(a.middle(21), (1, 5, 0))
    m = dict(a.things((1, 0, 0), 30, 21))["ann.glb"]                            # looks west, twice as large
    assert near(flat.placed(m, (1, 0, 0, 1, 0, 0)), (1, 7, 0, 0, 1, 0))
    room = type("R", (), {"dry": True})()
    t = table.Table(room, 30, every=50); t.around = a
    assert t.wanted(11) is None and t.wanted(21) == "a new place"
    t.shown = a.world, (1, 5, 0), {"g"}, 21, False
    assert t.wanted(21) is None and t.wanted(80) == "time" and table.Table.wanted(t, 21) is None
    a.fog = {"fog": 1}; assert t.wanted(21) == "in or out of a room"; a.fog = None
    a.hear({"piece": "h", "layer": "terrain", "file": "h.glb", "at": [0, 0, 0]}, 21); assert t.wanted(22) is None and t.wanted(23.1) == "more has come in"
    a.hear({"gone": "h"}, 23); a.hear({"left": 7}, 23); assert a.middle(23) is None and t.wanted(30) is None
    a.hear({"world": 2, "follow": "Bob"}, 24); assert not a.pieces and not a.figures


def check_eye():
    """The room turns a tile as Unreal turns: its x is the game's y, and back."""
    away = math.hypot(*table.EYE[:2]) / table.TABLE * 30
    for yaw in (0, 90, 160, -30):
        x, y, z = table.eye(30, yaw)
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        across, along = c * y - s * x, s * y + c * x                            # what the room makes of the game's (y, x)
        assert near((along, across, z), [v / table.TABLE * 30 for v in table.EYE], 1e-9) and abs(math.hypot(x, y) - away) < 1e-9


def check_room(folder):
    """The orders, their order, and hands off when somebody else uses the table."""
    (folder / "Source").mkdir(); (folder / "Scenes").mkdir(); (folder / "Work/live").mkdir(parents=True)
    (folder / "Source/pack_scene.py").write_text("import sys, pathlib\nb = (pathlib.Path(__file__).parents[1] / 'Scenes' / sys.argv[1]).read_bytes()\nif b != b'good': raise ValueError('bad tile')\n")
    room, heard, lies = table.Room(folder), [], {"name": None}
    room.ready("a.glb", b"good")
    try: room.ready("a.glb", b"no"); assert False
    except ValueError as e: assert "bad tile" in str(e)
    s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM); s.bind(str(folder / "Work/live/control.sock"))

    def answer():
        while True:
            data, who = s.recvfrom(4096)
            d = json.loads(data); heard.append(d)
            if d["order"] == "stop":
                return
            if d["order"] == "table" and not d.get("prepare"):
                lies["name"] = d["name"]
            field = {"current": 0, "levels": {"-1": 0, "0": 1, "1": 0}, "scenes": {"0": {"asset": {"name": lies["name"]}}}} if lies["name"] else "relief"
            s.sendto(json.dumps({"ok": d.get("name") != "bad", "error": "no such", "result": {"field": field}}).encode(), who)
    t = threading.Thread(target=answer, daemon=True); t.start()
    b = table.Table(room, 30)
    assert b.show("a.glb", None) and [h.get("prepare") for h in heard] == [None, True, None] and heard[2]["seconds"] == table.FADE
    lies["name"] = "Snowbridge.glb"; n = len(heard)
    assert not b.show("b.glb", "a.glb") and [h["order"] for h in heard[n:]] == ["status"]
    try: room.order(order="table", name="bad"); assert False
    except ValueError as e: assert "no such" in str(e)
    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as x: x.sendto(b'{"order":"stop"}', str(folder / "Work/live/control.sock"))
    t.join(5)


if __name__ == "__main__":
    check_edges(); check_around(); check_eye()
    if Image: check_cutting(); check_looks(); check_ground(); check_pages()
    else: print("table: no Pillow here, the pictures are not checked")
    with tempfile.TemporaryDirectory() as folder:
        check_room(Path(folder))
    print("table: all checks pass")
