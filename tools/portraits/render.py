"""Run by Blender, off the graphics card: a dressed character as pictures with a clear ground.

  blender -b --python render.py -- SCENE.json OUT [full] [bust] [turn]

OUT-full.png, OUT-bust.png and OUT-turn-00.png, -01.png ... The light stays with the camera, so it is the same for all and on every side.
"""
import base64
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

scene_file, out, *wanted = sys.argv[sys.argv.index("--") + 1:]
FRAMES = int(os.environ.get("FRAMES", 24))
THREADS = 8                                     # the owner's bound, 29 December 2026
# Looks, chosen by eye on 29 December 2026: height in points and samples for each point.
FULL, BUST, TURN = (1400, 64), (1000, 64), (int(os.environ.get("TURN", 640)), int(os.environ.get("SAMPLES", 24)))
WIDE = 1.25                                     # of the full picture and the turning one, for its height
SHINE = {"helm": .5, "shoulder": .3, "weapon": .25, "shield": .35}      # how much of it is like metal
YAW = math.radians(32)

data = json.load(open(scene_file))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
stand = bpy.data.objects.new("stand", None)
scene.collection.objects.link(stand)
pictures, solid = {}, []


def picture(text):
    if text not in pictures:
        file = f"{out}-skin-{len(pictures)}.png"
        with open(file, "wb") as f:
            f.write(base64.b64decode(text.split(",")[1]))
        pictures[text] = bpy.data.images.load(file)
        pictures[text].alpha_mode = "CHANNEL_PACKED"
        pictures[text].pack()
        os.remove(file)
    return pictures[text]


def surface(part, doubled):
    m = bpy.data.materials.new(part["name"])
    m.use_nodes = True
    tree, link = m.node_tree.nodes, m.node_tree.links.new
    tree.clear()

    def node(kind, **values):
        n = tree.new("ShaderNode" + kind)
        for k, v in values.items():
            setattr(n, k, v)
        return n

    def math_(what, a, b):
        n = node("Math", operation=what)
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                link(v, n.inputs[i])
        return n.outputs[0]
    image, end, clear = node("TexImage", image=picture(part["texture"]), interpolation="Cubic"), node("OutputMaterial"), node("BsdfTransparent")
    colour, alpha = image.outputs[0], image.outputs[1]
    if part["mirror"]:                          # its picture is what it reflects
        way, turn, to = node("NewGeometry"), node("VectorTransform", vector_type="NORMAL", convert_from="WORLD", convert_to="CAMERA"), node("Mapping")
        to.inputs[1].default_value, to.inputs[3].default_value = (.5, .5, 0), (.5, .5, .5)
        link(way.outputs["Normal"], turn.inputs[0]), link(turn.outputs[0], to.inputs[0]), link(to.outputs[0], image.inputs[0])
    if part["blend"] >= 3:                      # a glow: added to what is behind it
        glow, both, tint = node("Emission"), node("AddShader"), node("VectorMath", operation="MULTIPLY")
        tint.inputs[1].default_value = part["colour"]
        link(colour, tint.inputs[0]), link(tint.outputs[0], glow.inputs[0])
        link(math_("MULTIPLY", alpha if part["blend"] == 4 else 1, part["seen"]), glow.inputs[1])
        link(glow.outputs[0], both.inputs[0]), link(clear.outputs[0], both.inputs[1]), link(both.outputs[0], end.inputs[0])
        return m
    skin, grey, bump, mix = node("BsdfPrincipled"), node("RGBToBW"), node("Bump"), node("MixShader")
    body = part["name"] == "body"
    link(colour, skin.inputs["Base Color"])
    for name, value in (("Roughness", .68 if body else .5), ("Metallic", SHINE.get(part["name"], 0)), ("Specular IOR Level", .25 if body else .4), ("Emission Strength", .12)):
        skin.inputs[name].default_value = value
    link(colour, skin.inputs["Emission Color"])                              # what the painter put into the shade stays readable
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = .25, .01
    link(colour, grey.inputs[0]), link(grey.outputs[0], bump.inputs["Height"]), link(bump.outputs[0], skin.inputs["Normal"])
    if part["blend"] == 0 and not doubled:
        link(skin.outputs[0], end.inputs[0])
        return m
    # doubled: the same shape lies above it once more with its alpha. Where the picture is black and clear there is nothing: the corners round a blade.
    there = math_("MAXIMUM", math_("GREATER_THAN", alpha, .02), math_("GREATER_THAN", grey.outputs[0], .02)) if part["blend"] == 0 else math_("GREATER_THAN", alpha, .5) if part["blend"] == 1 else alpha
    link(there, mix.inputs[0]), link(clear.outputs[0], mix.inputs[1]), link(skin.outputs[0], mix.inputs[2]), link(mix.outputs[0], end.inputs[0])
    return m


shapes = {}
for part in data["parts"]:
    shapes.setdefault(json.dumps(part["verts"][:9]), []).append(part)
for same in shapes.values():
    layers = [p for p in same if p["blend"] < 5]            # 5 and 6 darken or brighten for the game's own light; here the light is real
    for i, part in enumerate(layers):
        verts = [[a + b * .0015 * i for a, b in zip(v, n)] for v, n in zip(part["verts"], part["normals"])]
        mesh = bpy.data.meshes.new(part["name"])
        mesh.from_pydata(verts, [], part["tris"])
        uv = mesh.uv_layers.new()
        for loop in mesh.loops:
            u, v = part["uv"][loop.vertex_index]
            uv.data[loop.index].uv = u, 1 - v
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        b = bmesh.new()                                     # rounder than the game's few triangles; sharp edges stay
        b.from_mesh(mesh)
        bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-4)
        b.normal_update()
        crease = b.edges.layers.float.new("crease_edge")
        for e in b.edges:
            e[crease] = 1 if len(e.link_faces) != 2 else 0 if part["name"] == "body" else min(1, max(0, (e.calc_face_angle(0) - .7) / .5))
        b.to_mesh(mesh)
        b.free()
        thing = bpy.data.objects.new(part["name"], mesh)
        scene.collection.objects.link(thing)
        thing.parent = stand
        round_ = thing.modifiers.new("round", "SUBSURF")
        round_.levels = round_.render_levels = 2
        round_.uv_smooth = "PRESERVE_BOUNDARIES"
        thing.visible_shadow = part["blend"] < 3
        mesh.materials.append(surface(part, i == 0 and len({p["blend"] for p in layers} & {1, 2}) > 0))
        if part["blend"] < 3:
            solid += [(part["name"], v) for v in part["verts"]]

tall = data["head"][2]
top, reach = max(v[2] for _, v in solid), max(math.hypot(v[0], v[1]) for _, v in solid)
size = tall / 2                                             # the light goes with how tall they are: 2 is a human


def light(at, aim, power, wide, colour):
    lamp = bpy.data.lights.new("lamp", "AREA")
    lamp.energy, lamp.size, lamp.color = power * size ** 2, wide * size, colour
    o = bpy.data.objects.new("lamp", lamp)
    scene.collection.objects.link(o)
    at, aim = Vector(at) * size, Vector(aim) * size
    o.location, o.rotation_euler = at, (aim - at).to_track_quat("-Z", "Y").to_euler()


light((3.2, 2.6, 3.6), (0, 0, 1.2), 230, 1.6, (1, .94, .85))
light((2.6, -3.4, 1.5), (.3, -.3, 1), 190, 2.5, (.75, .85, 1))
light((-2.6, -2.0, 3.0), (0, 0, 1.3), 330, 1.0, (.7, .82, 1))
light((-2.6, 2.4, 2.4), (0, 0, 1.3), 200, 1.0, (1, .8, .6))
light((3.5, -1.2, .5), (.8, -.4, .9), 60, 2, (.8, .88, 1))
world = scene.world = bpy.data.worlds.new("world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = .10, .12, .16, 1
world.node_tree.nodes["Background"].inputs[1].default_value = .8
bpy.ops.mesh.primitive_plane_add(size=8)
ground = bpy.context.object
ground.is_shadow_catcher = True

r = scene.render
r.engine, r.film_transparent, r.threads_mode, r.threads, r.use_persistent_data = "CYCLES", True, "FIXED", THREADS, True
scene.cycles.device, scene.cycles.use_denoising, scene.cycles.transparent_max_bounces = "CPU", True, 16
r.image_settings.file_format, r.image_settings.color_mode, r.image_settings.compression = "PNG", "RGBA", 15
scene.view_settings.view_transform, scene.view_settings.look, scene.view_settings.exposure = "AgX", "AgX - Medium High Contrast", .35
camera = bpy.data.cameras.new("camera")
eye = scene.camera = bpy.data.objects.new("camera", camera)
scene.collection.objects.link(eye)
camera.lens, camera.sensor_fit, camera.sensor_height = 85, "VERTICAL", 24


def take(name, middle, high, wide, looks):
    away = high / 2 / math.tan(math.atan(12 / 85))
    eye.location = middle + Vector((math.cos(YAW), math.sin(YAW), .06)) * away
    eye.rotation_euler = (middle - eye.location).to_track_quat("-Z", "Y").to_euler()
    r.resolution_x, r.resolution_y, scene.cycles.samples = round(looks[0] * wide), looks[0], looks[1]
    r.filepath = f"{out}-{name}.png"
    bpy.ops.render.render(write_still=True)


# All of it stays in the picture on every side: as high as they are, or as wide as what they hold reaches.
high = max(1.12 * max(top, tall), 2.06 * reach / WIDE)
middle = Vector((0, 0, max(top, tall) / 2 - .01 * high))
if "full" in wanted:
    take("full", middle, high, WIDE, FULL)
if "bust" in wanted:
    head = Vector(data["head"])
    low, up = head.z - .67 * size, head.z + .41 * size
    if data["race"] == "Gnome":                             # nearly all head: from below the shoulders to the top of what is on it
        low, up = head.z - 1.0 * size, max(up, max(v[2] for n, v in solid if n in ("body", "helm")) + .08 * size)
    take("bust", Vector((head.x, head.y + .06 * size, (low + up) / 2)), up - low, 1, BUST)
if "turn" in wanted:
    for i in range(FRAMES):
        stand.rotation_euler[2] = 2 * math.pi * i / FRAMES
        take(f"turn-{i:02d}", middle, high, WIDE, TURN)
