#!/usr/bin/env python3
"""Checks of tools/portraits/portraits.py without a game client and without Blender: who is drawn again, who keeps the last picture, when nothing is drawn.
Run: python3 -B dev/test_portraits.py"""
import json, os, sys, tempfile, time, types
from pathlib import Path

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools', 'portraits'))
sys.modules['dress'] = types.SimpleNamespace(ORDER=('chest', 'main_hand'))
import portraits


def raider(name, chest, ring=1):
    return {'name': name, 'race': 'Human', 'worn': {'chest': {'item': chest}, 'finger1': {'item': ring}}}


def main():
    tmp = Path(tempfile.mkdtemp()); out, log = tmp / 'portraits', tmp / 'portraits.log'
    clock = [time.mktime((2026, 1, 1, 12, 0, 0, 0, 0, -1))]
    broken, drawn = set(), []

    def draw(name, scene, folder, to):
        if name in broken: raise RuntimeError('no such model')
        drawn.append((name, scene)); clock[0] += 200
        (to / (name.lower() + '-full.webp')).write_text(str(scene))
        return {'size': 1, 'turn': [8, 6]}
    go = lambda *team, **k: portraits.run(team, out, log, wardrobe=types.SimpleNamespace(dress=lambda race, worn, *look: worn['chest']), draw=draw, now=lambda: clock[0], **k)
    known = lambda: json.loads((out / 'portraits.json').read_text())['raiders']
    assert go(raider('Ana', 10), raider('Bor', 20)) == (['Ana', 'Bor'], [])
    assert go(raider('Ana', 10), raider('Bor', 20, ring=2)) == ([], [])          # a ring cannot be seen
    assert go(raider('Ana', 11), raider('Bor', 20)) == (['Ana'], [])
    assert go(raider('Ana', 11), raider('Bor', 20), named={'bor'}) == (['Bor'], [])
    # One that fails keeps the last picture, stops nobody else, is named in the log, and is not tried again and again.
    broken.add('Ana'); before = known()['Ana']['gear']
    assert go(raider('Ana', 12), raider('Bor', 21)) == (['Bor'], ['Ana'])
    assert (out / 'ana-full.webp').read_text() == '11' and known()['Ana']['gear'] == before and 'Ana: not drawn' in log.read_text()
    broken.clear()
    assert go(raider('Ana', 12)) == ([], []) and go(raider('Ana', 13)) == (['Ana'], []) and 'failed' not in known()['Ana']
    # Nothing is drawn while the raid is on air, nor begun when it would run into it.
    day = lambda h, m: time.mktime((2026, 1, 1, h, m, 0, 0, 0, -1))
    assert portraits.quiet(day(20, 30)) and portraits.quiet(day(23, 59)) and not portraits.quiet(day(0, 0)) and not portraits.quiet(day(20, 20), 200) and portraits.quiet(day(20, 28), 200)
    clock[0] = day(20, 28)
    assert go(raider('Ana', 14)) == ([], []) and known()['Ana']['gear'] != portraits.gear(raider('Ana', 14))[0]
    (out / 'portraits.json').write_text('{')                                    # a broken list: all are drawn again
    clock[0] = day(12, 0)
    assert go(raider('Ana', 14)) == (['Ana'], [])
    try: from PIL import Image
    except ImportError: print('portraits: no Pillow here, the shadow is not checked')
    else:                                                                         # the shadow runs out at the border, a raider there stays
        image = Image.new('RGBA', (100, 100), (0, 0, 0, 120)); image.paste((200, 90, 40, 255), (40, 0, 60, 100))
        image = portraits.clear(image)
        assert image.getpixel((0, 50))[3] == image.getpixel((20, 99))[3] == 0 and image.getpixel((20, 50))[3] > 100 and image.getpixel((50, 99)) == (200, 90, 40, 255)
    print('portraits: all checks pass')


main()
