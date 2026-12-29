#!/usr/bin/env python3
"""Pictures of the raid team in what they wear now, for the raid page: a whole one, head and shoulders, and one to turn.

  portraits.py [NAME ...] [--out DIR]     draws whoever's worn gear has changed since their last picture, or who is named; then ends

Reads local/stats/raidteam.json and the installed game client's files, and draws with Blender on the processor. It asks nothing of the
realm, of a running client or of the graphics card. Into local/stats/portraits/, each only once it is complete:

  maldan-full.webp, maldan-bust.webp      with a clear ground
  maldan-turn.webp                        FRAMES views in COLUMNS columns, row by row, each a turn of 360 / FRAMES degrees further
  portraits.json                          {"turn": {"frames", "columns"}, "raiders": {name: {"gear", "drawn_at", "seconds", "size", "turn": [w, h] of one view}}}

Who cannot be drawn keeps the last picture and is named in local/stats/portraits.log; they are tried again when their gear or STYLE changes.
"""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get("WB_ROOT") or HERE.parents[1])
BLENDER = os.environ.get("BLENDER") or str(Path.home() / "dev/meme_machine_exploration/toolkit/blender/blender")
FRAMES, COLUMNS = 24, 6
STYLE = 1                                       # one more when all are to be drawn anew: they look different, or a mistake is mended
QUIET = "20:30", "24:00"                        # the raid is on air (the owner's bound, 29 December 2026)
VIEWS = "full", "bust", "turn"


def gear(raider):
    """What a picture depends on, as a short text: who, the worn items that can be seen, and how it is drawn."""
    from dress import ORDER
    worn = {place: raider["worn"][place]["item"] for place in ORDER if raider["worn"].get(place)}
    return hashlib.sha256(json.dumps([raider["race"], raider.get("look"), worn, FRAMES, STYLE], sort_keys=True).encode()).hexdigest()[:16], worn


def quiet(now, takes=0):
    """Whether work that takes so many seconds would run into the time when nothing may be drawn."""
    at = lambda text: int(text[:2]) * 60 + int(text[3:])
    t = time.localtime(now)
    minute = t.tm_hour * 60 + t.tm_min
    return minute < at(QUIET[1]) and minute + takes / 60 >= at(QUIET[0])


def clear(image):
    """The shadow on the ground runs out before the border, where it would show as an edge on another ground. The raider stays as drawn."""
    from PIL import Image, ImageChops
    image = image.convert("RGBA")
    r, g, b, alpha = image.split()
    w, h = image.size
    wide = h * .08                              # chosen by eye, 29 December 2026
    ramp = [[round(255 * min(1, min(i, n - 1 - i) / wide)) for i in range(n)] for n in (w, h)]
    across, down = Image.new("L", (w, 1)), Image.new("L", (1, h))
    across.putdata(ramp[0])
    down.putdata(ramp[1])
    fade = ImageChops.multiply(across.resize((w, h)), down.resize((w, h)))
    dark = ImageChops.lighter(ImageChops.lighter(r, g), b).point([255 if v < 24 else 0 for v in range(256)])
    thin = alpha.point([255 if v < 230 else 0 for v in range(256)])
    shadow = ImageChops.multiply(dark, thin)    # clear and black: the shadow is, a raider is not
    alpha = Image.composite(ImageChops.multiply(alpha, fade), alpha, shadow)
    image.putalpha(alpha.point([max(0, round((a - 6) * 255 / 249)) for a in range(256)]))
    return image


def draw(name, scene, folder, out):
    """The pictures of one raider; an error when anything is missing, and then nothing has been replaced."""
    from PIL import Image
    file, stem = folder / "scene.json", folder / name.lower()
    file.write_text(json.dumps(scene))
    r = subprocess.run(["nice", "-n", "19", BLENDER, "-b", "--python-exit-code", "1", "--python", HERE / "render.py", "--", file, stem, *VIEWS],
                       env={**os.environ, "CUDA_VISIBLE_DEVICES": "", "FRAMES": str(FRAMES)}, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if r.returncode:
        raise RuntimeError("Blender: " + " / ".join(r.stdout.strip().splitlines()[-3:]))
    views = {}
    for view in ("full", "bust"):
        with Image.open(f"{stem}-{view}.png") as image:
            views[view] = clear(image)
    turns = []
    for i in range(FRAMES):
        with Image.open(f"{stem}-turn-{i:02d}.png") as image:
            turns.append(clear(image))
    w, h = turns[0].size
    sheet = views["turn"] = Image.new("RGBA", (w * COLUMNS, h * -(-FRAMES // COLUMNS)))
    for i, image in enumerate(turns):
        sheet.paste(image, (i % COLUMNS * w, i // COLUMNS * h))
    for view, image in views.items():
        image.save(folder / f"{view}.webp", quality=82 if view == "turn" else 90, method=4)
    size = sum((folder / f"{view}.webp").stat().st_size for view in views)
    for view in views:
        part = out / f".{name.lower()}-{view}.part"
        part.write_bytes((folder / f"{view}.webp").read_bytes())
        part.replace(out / f"{name.lower()}-{view}.webp")
    return {"size": size, "turn": [w, h]}


def run(raiders, out, log, named=(), wardrobe=None, draw=draw, now=time.time):
    """Draws who has changed. raiders: as in raidteam.json. Returns the names drawn, and of those that could not be."""
    out.mkdir(parents=True, exist_ok=True)
    index = out / "portraits.json"
    try:
        known = json.loads(index.read_text())["raiders"]
    except (OSError, ValueError, KeyError):
        known = {}

    def keep():
        part = out / ".portraits.part"
        part.write_text(json.dumps({"turn": {"frames": FRAMES, "columns": COLUMNS}, "raiders": known}, indent=1, sort_keys=True))
        part.replace(index)

    def say(text):
        with open(log, "a") as f:
            f.write(time.strftime("%Y-%m-%d %H:%M:%S ", time.localtime(now())) + text + "\n")
        print(text, flush=True)
    done, failed, longest = [], [], max((k.get("seconds", 0) for k in known.values()), default=0)
    for raider in raiders:
        name = raider["name"]
        if named and name.lower() not in named:
            continue
        mark = None
        try:
            mark, worn = gear(raider)
            before = known.get(name, {})
            if not named and mark in (before.get("gear"), before.get("failed")):
                continue
            if quiet(now(), longest):
                say(f"stops: nothing is drawn from {QUIET[0]} to {QUIET[1]}")
                break
            since = now()
            wardrobe = wardrobe or __import__("dress").Wardrobe()
            with tempfile.TemporaryDirectory(prefix="portrait-") as folder:
                new = draw(name, wardrobe.dress(raider["race"], worn, *([raider["look"]] if raider.get("look") else [])), Path(folder), out)
            known[name] = {"gear": mark, "drawn_at": int(now()), "seconds": round(now() - since), **new}
            longest = max(longest, known[name]["seconds"])
            done.append(name)
            say(f"{name}: drawn in {known[name]['seconds']} s, {new['size'] // 1024} KB")
        except Exception as e:                  # one that fails stops nobody else and keeps the last picture
            failed.append(name)
            known[name] = {**known.get(name, {}), "failed": mark}
            say(f"{name}: not drawn, the last picture stays: {type(e).__name__}: {e}")
        keep()
    return done, failed


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("names", nargs="*")
    a.add_argument("--team", type=Path, default=ROOT / "local/stats/raidteam.json")
    a.add_argument("--out", type=Path, default=ROOT / "local/stats/portraits")
    o = a.parse_args()
    os.nice(19)
    lock = open(o.team.parent / "portraits.lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("another run is drawing")
    done, failed = run(json.loads(o.team.read_text())["raiders"], o.out, o.team.parent / "portraits.log", {n.lower() for n in o.names})
    print(f"{len(done)} drawn, {len(failed)} not" + (": " + ", ".join(failed) if failed else ""))


if __name__ == "__main__":
    main()
