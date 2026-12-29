"""What light the game has at a place and an hour: sun, daylight all round, sky, fog and the colours of water, from the client's tables.

Light.dbc says which light rules where, LightParams, LightIntBand and LightFloatBand what it is like through the day (wowdev.wiki).
Colours are as the client has them, 0 to 1, meant to be multiplied as they are on the screen; `linear` is the same for a renderer.
"""
import math
import struct

from formats import MIDDLE

INCH = 36                                       # these tables count in thirty-sixths of a yard
DAY = 2880                                      # and a day in half minutes
SUN, ROUND, SKY, FOG, OCEAN, RIVER = 0, 1, range(2, 7), 7, (14, 15), (16, 17)       # rows of LightIntBand; sky from the top down
FAR, NEAR = 0, 1                                # rows of LightFloatBand: where the fog is full, and at what part of that it begins

real = lambda v: struct.unpack("<f", struct.pack("<I", v))[0]
rgb = lambda v: tuple((v >> k & 255) / 255 for k in (16, 8, 0))
mix = lambda a, b, t: tuple(x + (y - x) * t for x, y in zip(a, b))
linear = lambda c: c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4


def through_the_day(times, values, now):
    """The value at a time between those given; after the last comes the first again."""
    if len(times) < 2:
        return values[0] if values else None
    i = next((i for i, t in enumerate(times) if t > now), 0)
    long = (times[i] - times[i - 1]) % DAY or DAY
    return mix(values[i - 1], values[i], (now - times[i - 1]) % DAY / long)


def sun_way(hour):
    """Which way the sunlight goes: the client swings the sun a little through the day and never lets it set."""
    a, b = (2.2165682, 1.9198623) if hour % 12 < 6 else (1.9198623, 2.2165682)
    down, round_ = a + (b - a) * (hour % 6) / 6, 3.926991
    return math.sin(down) * math.cos(round_), math.sin(down) * math.sin(round_), math.cos(down)


class Light:
    def __init__(self, game):
        self.game, self.places = game, game.raw("Light")[0]

    def one(self, params, now):
        """A light of LightParams at a time."""
        def band(table, many, k, read):
            try:
                row, _ = self.game.row(table, (params - 1) * many + k + 1)
            except ValueError:
                return None
            return through_the_day(row[2:2 + row[1]], [read(v) for v in row[18:18 + row[1]]], now)
        colour = lambda k: band("LightIntBand", 18, k, rgb) or (0, 0, 0)
        number = lambda k: (band("LightFloatBand", 6, k, lambda v: (real(v),)) or (0,))[0]
        clear = [real(v) for v in self.game.row("LightParams", params)[0][4:8]]
        return {"sun": colour(SUN), "ambient": colour(ROUND), "sky": [colour(k) for k in SKY], "fog": colour(FOG), "fog_end": number(FAR) / INCH,
                "fog_start": number(FAR) / INCH * number(NEAR), "water": [(*colour(k), a) for k, a in zip(RIVER, clear[:2])],
                "ocean": [(*colour(k), a) for k, a in zip(OCEAN, clear[2:])]}

    def at(self, number, spot, hour):
        """The light at a spot: that of the whole map, and over it those of the places one is in, the widest first."""
        here, whole = [], None
        for row in self.places:
            if row[1] != number:
                continue
            x, y, z, full, end = (real(v) / INCH for v in row[2:7])
            if not (x or y or z):
                whole = whole or row[7]
            elif (away := math.dist((MIDDLE - z, MIDDLE - x, y), spot)) < end:
                here.append((end, 1 if away <= full else (end - away) / (end - full), row[7]))
        whole = whole or next((r[7] for r in self.places if r[1] == 0 and not any(r[2:5])), None)     # a map with none of its own
        now, out = hour % 24 * 120, None
        for _, share, params in [(0, 1, whole)] * bool(whole) + sorted(here, reverse=True):
            new = self.one(params, now)
            out = blend(out, new, share) if out else new
        if out:
            shade = [linear(c) for c in out["ambient"]]             # the client adds both before it turns them into light
            out.update(hour=round(hour, 2), sun_way=sun_way(hour), linear={"ambient": shade, "sun": [max(0, linear(min(1, a + b)) - s) for a, b, s in zip(out["ambient"], out["sun"], shade)]})
        return out


def blend(a, b, share):
    if isinstance(a, dict):
        return {k: blend(a[k], b[k], share) for k in a}
    if isinstance(a, list):
        return [blend(x, y, share) for x, y in zip(a, b)]
    return mix(a, b, share) if isinstance(a, tuple) else a + (b - a) * share
