"""Run by Blender, off the graphics card: pictures of a scene that world.py wrote.

  blender -b --python look.py -- SCENE.glb OUT [above[=yards]] [eye[=degrees[,x,y,z]]] [hide=walking mesh,characters] [clip=run[,seconds]]

OUT-above.png looks down on the whole, or on so many yards round the spot; OUT-eye.png is what a person sees who stands at the spot, or
at x,y,z in the game's coordinates, and looks `degrees` round from north by way of west, as the game counts. SIZE=1600x900, SAMPLES=16
and THREADS=8 may be set. clip: how all who can move look so far into that movement; without it, as they stand. Sun, sky and fog are the game's own of that hour, where the
scene has them; seen from above there is no fog.
"""
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Vector

file, out, *wanted = sys.argv[sys.argv.index("--") + 1:]
EYE = 1.8                                       # yards: a little under the server's 2.03 for a person's whole height
# How high the bands of the sky stand, in degrees, from the horizon up; by eye.
BANDS = 0, 5, 12, 25, 90
wide, high = map(int, os.environ.get("SIZE", "1600x900").split("x"))
with open(file, "rb") as f:
    about = json.loads(f.read(struct.unpack("<5I", f.read(20))[3]))["asset"]["extras"]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=file)
scene = bpy.context.scene


def behind(material):
    """One-sided walls are clear from behind, as in the game: so one looks into the rooms from above."""
    nodes, link = material.node_tree.nodes, material.node_tree.links.new
    end = next(n for n in nodes if n.type == "OUTPUT_MATERIAL").inputs[0]
    way, clear, mix = (nodes.new("ShaderNode" + k) for k in ("NewGeometry", "BsdfTransparent", "MixShader"))
    link(way.outputs["Backfacing"], mix.inputs[0]), link(end.links[0].from_socket, mix.inputs[1])
    link(clear.outputs[0], mix.inputs[2]), link(mix.outputs[0], end)


for m in bpy.data.materials:                    # the light painted on rooms is already in it, by the importer
    if m.use_nodes and m.use_backface_culling:
        behind(m)
for name in next((w[5:].split(",") for w in wanted if w.startswith("hide=")), []):
    for o in (bpy.data.objects[name], *bpy.data.objects[name].children_recursive):
        o.hide_render = True

clip, _, when = next((w[5:] for w in wanted if w.startswith("clip=")), "").partition(",")
for o in [o for o in bpy.data.objects if o.type == "ARMATURE"]:
    tracks = o.animation_data.nla_tracks if o.animation_data else []
    if o.animation_data:
        o.animation_data.action = None
    for t in tracks:                            # the importer makes one of each clip
        t.is_solo, t.mute = False, not clip or t.name.rsplit(" ", 1)[-1] != clip
scene.frame_set(int(at := float(when or 0) * scene.render.fps), subframe=at % 1)

light, fog = about.get("light"), about.get("room_fog") or about.get("light")
linear = lambda c: c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4
light = light or {"sky": [(.6, .75, .95)] * 5, "sun_way": (-.6, -.6, -.6), "sun": (.6, .6, .55), "ambient": (.4, .4, .45)}
scene.world = bpy.data.worlds.new("sky")
scene.world.use_nodes = True
nodes, link = scene.world.node_tree.nodes, scene.world.node_tree.links.new
seen, end = nodes["Background"], nodes["World Output"]
place, apart, angle, part, ramp = (nodes.new("ShaderNode" + k) for k in ("TexCoord", "SeparateXYZ", "Math", "Math", "ValToRGB"))
angle.operation, part.operation, part.inputs[1].default_value = "ARCSINE", "DIVIDE", math.pi / 2
steps = ramp.color_ramp.elements
while len(steps) < len(BANDS):
    steps.new(.5)
for step, degrees in zip(steps, BANDS):
    step.position = degrees / 90
for step, colour in zip(steps, reversed(light["sky"])):
    step.color = (*map(linear, colour), 1)
link(place.outputs["Generated"], apart.inputs[0]), link(apart.outputs[2], angle.inputs[0]), link(angle.outputs[0], part.inputs[0])
link(part.outputs[0], ramp.inputs[0]), link(ramp.outputs[0], seen.inputs[0])


def shone(material):
    """The game's own light in place of Blender's: texture x (daylight all round + sun by the slope), with no shadows, as in its caves too."""
    nodes, link = material.node_tree.nodes, material.node_tree.links.new
    for n in [n for n in nodes if n.type == "BSDF_PRINCIPLED"]:
        way, slope, only, add, most, bright, both, glow, clear, thin = (nodes.new("ShaderNode" + k) for k in (
            "NewGeometry", "VectorMath", "VectorMath", "VectorMath", "VectorMath", "Gamma", "VectorMath", "Emission", "BsdfTransparent", "MixShader"))
        slope.operation, slope.inputs[1].default_value = "DOT_PRODUCT", [-c for c in light["sun_way"]]
        high_ = nodes.new("ShaderNodeMath")
        high_.operation, high_.inputs[1].default_value = "MAXIMUM", 0
        only.operation, only.inputs[0].default_value = "SCALE", light["sun"]
        add.operation, add.inputs[1].default_value = "ADD", light["ambient"]
        most.operation, most.inputs[1].default_value = "MINIMUM", (1, 1, 1)
        bright.inputs[1].default_value, both.operation = 2.2, "MULTIPLY"         # its sums are made in the screen's numbers
        both.inputs[0].default_value = n.inputs["Base Color"].default_value[:3]
        thin.inputs[0].default_value = n.inputs["Alpha"].default_value
        link(way.outputs["Normal"], slope.inputs[0]), link(slope.outputs["Value"], high_.inputs[0]), link(high_.outputs[0], only.inputs["Scale"])
        link(only.outputs[0], add.inputs[0]), link(add.outputs[0], most.inputs[0]), link(most.outputs[0], bright.inputs[0]), link(bright.outputs[0], both.inputs[1])
        for name, socket in (("Base Color", both.inputs[0]), ("Alpha", thin.inputs[0])):
            if n.inputs[name].links:
                link(n.inputs[name].links[0].from_socket, socket)
        link(both.outputs[0], glow.inputs[0]), link(clear.outputs[0], thin.inputs[1]), link(glow.outputs[0], thin.inputs[2])
        for socket in [l.to_socket for l in n.outputs[0].links]:
            link(thin.outputs[0], socket)


thick = []


def misty(material):
    """What is far fades into the fog; what is clear in a picture stays clear."""
    nodes, link = material.node_tree.nodes, material.node_tree.links.new
    for n in [n for n in nodes if n.type == "EMISSION"]:
        to = [l.to_socket for l in n.outputs[0].links]
        far, part, ray, only, haze, mix = (nodes.new("ShaderNode" + k) for k in ("CameraData", "MapRange", "LightPath", "Math", "Emission", "MixShader"))
        part.inputs[1].default_value, part.inputs[2].default_value, only.operation = fog["fog_start"], fog["fog_end"], "MULTIPLY"
        haze.inputs[0].default_value = (*map(linear, fog["fog"]), 1)
        strength = nodes.new("ShaderNodeMath")
        strength.operation, strength.inputs[1].default_value = "MULTIPLY", 0
        thick.append(strength.inputs[1])
        link(far.outputs["View Distance"], part.inputs[0]), link(part.outputs[0], only.inputs[0]), link(ray.outputs["Is Camera Ray"], only.inputs[1])
        link(only.outputs[0], strength.inputs[0]), link(strength.outputs[0], mix.inputs[0]), link(n.outputs[0], mix.inputs[1]), link(haze.outputs[0], mix.inputs[2])
        for socket in to:
            link(mix.outputs[0], socket)


for m in bpy.data.materials:
    if m.use_nodes:
        shone(m)
if fog and fog["fog_end"] > fog["fog_start"]:
    for m in bpy.data.materials:
        if m.use_nodes and not m.name.startswith("walking mesh"):
            misty(m)
scene.render.engine, scene.cycles.device, scene.cycles.samples = "CYCLES", "CPU", int(os.environ.get("SAMPLES", 16))
scene.cycles.use_denoising, scene.cycles.transparent_max_bounces, scene.cycles.max_bounces = True, 64, 0
scene.render.threads_mode, scene.render.threads = "FIXED", int(os.environ.get("THREADS", 8))
scene.render.resolution_x, scene.render.resolution_y = wide, high
scene.view_settings.view_transform = "Standard"
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.clip_start, camera.data.clip_end = .1, 10000
scene.collection.objects.link(camera)
scene.camera = camera


def shoot(name, at, to):
    for socket in thick:
        socket.default_value = name != "above"
    camera.location, camera.rotation_euler = at, (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = f"{out}-{name}.png"
    bpy.ops.render.render(write_still=True)


for w in wanted:
    what, _, more = w.partition("=")
    more = [float(v) for v in more.split(",")] if more and what not in ("hide", "clip") else []
    if what == "above":
        camera.data.angle = math.radians(35)
        far = (more[0] if more else about["radius"]) / math.tan(camera.data.angle / 2) * wide / high * .8
        shoot("above", (-far * .55, 0, far * .8), (0, 0, 0))
    elif what == "eye":
        camera.data.angle = math.radians(80)
        x, y, z = (a - b for a, b in zip(more[1:] or about["origin"], about["origin"]))
        turn = math.radians(more[0] if more else 0)
        shoot("eye", (x, y, z + EYE), (x + math.cos(turn), y + math.sin(turn), z + EYE))
