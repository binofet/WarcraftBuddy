"""A scene as one GLB file (glTF 2.0), which Blender and Unreal both open. Only what the world needs of it."""
import io
import json
import struct


class Scene:
    def __init__(self, **extras):
        self.doc = {"asset": {"version": "2.0", "generator": "WarcraftBuddy tools/world", "extras": extras}, "scene": 0, "scenes": [{"nodes": []}],
                    "nodes": [], "meshes": [], "materials": [], "textures": [], "images": [], "samplers": [], "skins": [], "animations": [], "accessors": [], "bufferViews": []}
        self.blob = bytearray()
        self.known = {}

    def _add(self, what, thing):
        self.doc[what].append(thing)
        return len(self.doc[what]) - 1

    def once(self, key, make):
        if key not in self.known:
            self.known[key] = make()
        return self.known[key]

    def view(self, data, target=None):
        self.blob += bytes(-len(self.blob) % 4)
        self.blob += data
        return self._add("bufferViews", {"buffer": 0, "byteOffset": len(self.blob) - len(data), "byteLength": len(data), **({"target": target} if target else {})})

    def points(self, values, bounds=False):
        """A list of equally long tuples of numbers."""
        wide = len(values[0])
        flat = [c for v in values for c in v]
        more = {"min": [min(flat[i::wide]) for i in range(wide)], "max": [max(flat[i::wide]) for i in range(wide)]} if bounds else {}
        data = struct.pack(f"<{len(flat)}f", *flat)
        if bounds:                              # as they are in the file, or a checker finds them wrong in the last place
            more = {k: list(struct.unpack(f"<{wide}f", struct.pack(f"<{wide}f", *v))) for k, v in more.items()}
        return self._add("accessors", {"bufferView": self.view(data, 34962), "componentType": 5126, "count": len(values), "type": f"VEC{wide}", **more})

    def track(self, values, bounds=False):
        """Numbers nobody draws: times (with their bounds, as glTF asks), places, turns, matrices."""
        wide = len(values[0])
        data = struct.pack(f"<{wide * len(values)}f", *(c for v in values for c in v))
        whole = struct.unpack(f"<{wide * len(values)}f", data)
        return self._add("accessors", {"bufferView": self.view(data), "componentType": 5126, "count": len(values), "type": {1: "SCALAR", 16: "MAT4"}.get(wide, f"VEC{wide}"),
                                       **({"min": [min(whole)], "max": [max(whole)]} if bounds else {})})

    def fours(self, values, shares=False):
        """The joints that hold each corner; or their shares, 0 to 255."""
        data = struct.pack(f"<{4 * len(values)}{'B' if shares else 'H'}", *(c for v in values for c in v))
        return self._add("accessors", {"bufferView": self.view(data, 34962), "componentType": 5121 if shares else 5123, **({"normalized": True} if shares else {}), "count": len(values), "type": "VEC4"})

    def moving(self, name, mesh, rig, under=None, at=None, turn=None, scale=None, clips="", **extras):
        """A mesh on its bones, with bones and clips of its own; rig as in tools/portraits/dress.py. clips: what their names begin with."""
        top = self.node(name, under, None, at, turn, scale, **extras)
        first = len(self.doc["nodes"])
        for i, (parent, pivot, (d, q, s)) in enumerate(rig.joints):
            base = (0, 0, 0) if parent is None else rig.joints[parent][1]
            self.node(f"bone {i}", top if parent is None else first + parent, None, [p - b + v for p, b, v in zip(pivot, base, d)], q)
            if any(c != 1 for c in s):
                self.doc["nodes"][-1]["scale"] = list(s)
        binds = self.once(("binds", id(rig)), lambda: self.track([(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, *(-c for c in pivot), 1) for _, pivot, _ in rig.joints]))
        skin = self._add("skins", {"joints": list(range(first, first + len(rig.joints))), "inverseBindMatrices": binds, "skeleton": top})
        self.doc["nodes"][self.node(name + " shape", top, mesh)]["skin"] = skin
        for clip, (seconds, speed, tracks) in rig.clips.items():
            samplers, channels = [], []
            for joint, path, jumps, times, values in tracks:
                def keys():
                    parent, pivot, _ = rig.joints[joint]
                    base = (0, 0, 0) if parent is None else rig.joints[parent][1]
                    return self.track([[p - b + v for p, b, v in zip(pivot, base, d)] for d in values] if path == 0 else values)
                samplers.append({"input": self.once(("times", tuple(times)), lambda: self.track([(t,) for t in times], True)),
                                 "output": self.once(("keys", id(rig), clip, joint, path), keys), "interpolation": "STEP" if jumps else "LINEAR"})
                channels.append({"sampler": len(channels), "target": {"node": first + joint, "path": ("translation", "rotation", "scale")[path]}})
            if channels:
                self._add("animations", {"name": clips + clip, "samplers": samplers, "channels": channels, "extras": {"seconds": seconds, **({"speed": speed} if speed else {})}})
        return top

    def shades(self, values):
        """Light on the corners, 0 to 1, linear; a fourth number is how solid it is."""
        data = struct.pack(f"<{4 * len(values)}H", *(round(c * 65535) for v in values for c in (*v, 1)[:4]))
        return self._add("accessors", {"bufferView": self.view(data, 34962), "componentType": 5123, "normalized": True, "count": len(values), "type": "VEC4"})

    def corners(self, values):
        big = max(values) > 65534
        data = struct.pack(f"<{len(values)}{'I' if big else 'H'}", *values)
        return self._add("accessors", {"bufferView": self.view(data, 34963), "componentType": 5125 if big else 5123, "count": len(values), "type": "SCALAR"})

    def picture(self, image, name, clamp=(False, False)):
        """A Pillow image as a texture: JPEG, or PNG where it has holes."""
        def store():
            to, clear = io.BytesIO(), image.mode == "RGBA"
            image.save(to, "PNG") if clear else image.save(to, "JPEG", quality=90)
            return self._add("images", {"name": name, "mimeType": "image/png" if clear else "image/jpeg", "bufferView": self.view(to.getvalue())})
        source = self.once(("image", name, image.mode), store)
        sampler = self.once(("sampler", clamp), lambda: self._add("samplers", {"magFilter": 9729, "minFilter": 9987,
                            "wrapS": 33071 if clamp[0] else 10497, "wrapT": 33071 if clamp[1] else 10497}))
        return self.once(("texture", source, sampler), lambda: self._add("textures", {"source": source, "sampler": sampler}))

    def material(self, name, texture=None, colour=(1, 1, 1, 1), alpha="OPAQUE", cut=None, both=False, unlit=False, **extras):
        m = {"name": name, "pbrMetallicRoughness": {"baseColorFactor": list(colour), "metallicFactor": 0, "roughnessFactor": 1}}
        if texture is not None:
            m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": texture}
        if alpha != "OPAQUE":
            m["alphaMode"] = alpha
        if cut is not None:
            m["alphaCutoff"] = cut
        if both:
            m["doubleSided"] = True
        if unlit:
            m["extensions"] = {"KHR_materials_unlit": {}}
            self.doc["extensionsUsed"] = ["KHR_materials_unlit"]
        if extras:
            m["extras"] = extras
        return self._add("materials", m)

    def mesh(self, name, parts):
        """parts: (attributes, corners, material)"""
        return self._add("meshes", {"name": name, "primitives": [{"attributes": a, "indices": i, "material": m} for a, i, m in parts]})

    def node(self, name, under=None, mesh=None, at=None, turn=None, scale=None, **extras):
        n = {"name": name}
        if mesh is not None:
            n["mesh"] = mesh
        if at:
            n["translation"] = list(at)
        if turn:
            size = sum(c * c for c in turn) ** .5 or 1
            n["rotation"] = [c / size for c in turn]
        if scale not in (None, 1):
            n["scale"] = [scale] * 3
        if extras:
            n["extras"] = extras
        number = self._add("nodes", n)
        (self.doc["scenes"][0]["nodes"] if under is None else self.doc["nodes"][under].setdefault("children", [])).append(number)
        return number

    def bytes(self):
        doc = {k: v for k, v in self.doc.items() if v != []}
        blob = bytes(self.blob) + bytes(-len(self.blob) % 4)
        if blob:
            doc["buffers"] = [{"byteLength": len(blob)}]
        text = json.dumps(doc, separators=(",", ":"), allow_nan=False).encode()
        text += b" " * (-len(text) % 4)
        parts = struct.pack("<2I", len(text), 0x4E4F534A) + text + (struct.pack("<2I", len(blob), 0x004E4942) + blob if blob else b"")
        return struct.pack("<3I", 0x46546C67, 2, 12 + len(parts)) + parts
