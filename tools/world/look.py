"""Run by Blender, off the graphics card: pictures of a scene that world.py wrote.

  blender -b --python look.py -- SCENE.glb OUT [above[=yards]] [eye[=degrees[,x,y,z]]] [hide=walking mesh,characters]

OUT-above.png looks down on the whole, or on so many yards round the spot; OUT-eye.png is what a person sees who stands at the spot, or
at x,y,z in the game's coordinates, and looks `degrees` round from north by way of west, as the game counts. SIZE=1600x900, SAMPLES=48
and THREADS=8 may be set. The sun and the sky are ours, not the game's.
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
SKY, SUN = (.42, .62, .9), (3.2, (1, .93, .8), (50, 8, 35))     # by eye: the sky's colour; the sun's strength, colour and place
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

scene.world = bpy.data.worlds.new("sky")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (*SKY, 1)
strength, colour, place = SUN
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.rotation_euler = strength, colour, [math.radians(d) for d in place]
scene.collection.objects.link(sun)
scene.render.engine, scene.cycles.device, scene.cycles.samples = "CYCLES", "CPU", int(os.environ.get("SAMPLES", 48))
scene.cycles.use_denoising, scene.cycles.transparent_max_bounces, scene.cycles.max_bounces = True, 64, 4
scene.render.threads_mode, scene.render.threads = "FIXED", int(os.environ.get("THREADS", 8))
scene.render.resolution_x, scene.render.resolution_y = wide, high
scene.view_settings.view_transform = "Standard"
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.clip_start, camera.data.clip_end = .1, 10000
scene.collection.objects.link(camera)
scene.camera = camera


def shoot(name, at, to):
    camera.location, camera.rotation_euler = at, (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = f"{out}-{name}.png"
    bpy.ops.render.render(write_still=True)


for w in wanted:
    what, _, more = w.partition("=")
    more = [float(v) for v in more.split(",")] if more and what != "hide" else []
    if what == "above":
        camera.data.angle = math.radians(35)
        far = (more[0] if more else about["radius"]) / math.tan(camera.data.angle / 2) * wide / high * .8
        shoot("above", (-far * .55, 0, far * .8), (0, 0, 0))
    elif what == "eye":
        camera.data.angle = math.radians(80)
        x, y, z = (a - b for a, b in zip(more[1:] or about["origin"], about["origin"]))
        turn = math.radians(more[0] if more else 0)
        shoot("eye", (x, y, z + EYE), (x + math.cos(turn), y + math.sin(turn), z + EYE))
