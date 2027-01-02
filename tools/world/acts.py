"""What somebody is doing, as one of the game's own movements: read from the spectator stream and the client's tables.

The movement of a spell is the one its visual names (Spell, SpellVisual, SpellVisualKit), that of a blow is the weapon's (tools/portraits/dress.py),
and where a model lacks a movement AnimationData says which one stands in for it."""
import math

import live

READY, CAST, CHANNEL = 1, 2, 6                  # columns of SpellVisual: what is seen while a spell is made ready, when it goes off, while it is held
SPELL_VISUAL, SPELL_FLAGS, SHOT = 131, 4, 0x2   # columns of Spell; the flag of what is shot with the weapon for it
KIT_MOVEMENT = 2                                # column of SpellVisualKit
STAND_IN = 5                                    # column of AnimationData
STANDING = 0x4A                                 # an entity's field: how it sits or stands (its lowest byte)
IN_COMBAT = 0x80000                             # of the unit's flags
FORWARD, SWIMMING = 0xF, 0x200000                   # of the move flags
SITS = 1
PACE = .1                                       # a pace that changes by less is not told: by choice
WAYS = "walk", "run", "swim"


class Spells:
    """The name of the movement for a spell."""
    def __init__(self, game):
        self.game, self.known = game, {}
        rows, text = game.raw("AnimationData")
        self.names = {r[0]: text(r[1]).lower() for r in rows}
        self.numbers = {n: k for k, n in self.names.items()}
        self.next = {r[0]: r[STAND_IN] for r in rows}

    def of(self, spell, stage):
        """The movement the game has for a stage of a spell; "shot" for a shot, None where it has none."""
        if (spell, stage) not in self.known:
            try:
                row, _ = self.game.row("Spell", spell)
                kit = self.game.row("SpellVisual", row[SPELL_VISUAL])[0][stage] if row[SPELL_VISUAL] else 0
                number = self.game.row("SpellVisualKit", kit)[0][KIT_MOVEMENT] if kit else 0
                name = self.names.get(number) if number else None
                self.known[spell, stage] = name or ("shot" if stage == CAST and row[SPELL_FLAGS] & SHOT else None)
            except ValueError:                  # a spell the client does not know
                self.known[spell, stage] = None
        return self.known[spell, stage]

    def fit(self, name, clips):
        """This movement, or the one that stands in for it, of those a figure has; None where that would be to stand."""
        number, been = self.numbers.get(name), set()
        while number and number not in been:
            if self.names[number] in clips:
                return self.names[number]
            been.add(number)
            number = self.next.get(number, 0)
        return None


class Doing:
    """One figure's part in it: what it was last told to do. clips: {name: (seconds, yards a second at size 1)}; hands: which of them a blow, one with
    the left, a shot and being ready are."""
    def __init__(self, spells, clips, hands, size):
        self.spells, self.clips, self.hands, self.size = spells, clips, hands, size
        self.line, self.since, self.until, self.fights = None, 0, 0, False

    @staticmethod
    def pace(has, now):
        """Yards a second, as a listener has it; 0: it stands."""
        begin, long, points = has.path or (0, 0, ())
        return 1000 * sum(math.dist(p, q) for p, q in zip(points, points[1:])) / long if long and now < begin + long else 0

    def round(self, b, has, now):
        """(movement, how it is played, rate): what it goes on doing."""
        fit = lambda name: name and self.spells.fit(name, self.clips)
        if b.dead():
            return ("death", "stay", 1) if "death" in self.clips else ("stand", "round", 0)
        if pace := self.pace(has, now):
            ways = {n: self.clips[n][1] * self.size for n in (("swim",) if b.flags & SWIMMING and "swim" in self.clips else ("walk", "run")) if n in self.clips}
            if ways:                            # the one it has to be slowed or hurried for the least
                name = min(ways, key=lambda n: abs(math.log(pace / ways[n])) if ways[n] else math.inf)
                return name, "round", pace / ways[name] if ways[name] else 1
        elif self.line and self.line["clip"] in WAYS and b.kind == live.PLAYER and b.flags & FORWARD:
            return self.line["clip"], "round", self.line["rate"]                  # the next word about them is late
        if b.casting and now < b.casting[1] and (name := fit(self.spells.of(b.casting[0], READY))):
            return name, "round", 1
        if (spell := b.fields.get(live.CHANNELS)) and (name := fit(self.spells.of(spell, CHANNEL))):
            return name, "round", 1
        self.fights &= bool(b.fields.get(live.FLAGS, 0) & IN_COMBAT)
        if self.fights and (name := fit(self.hands.get("ready"))):
            return name, "round", 1
        if b.fields.get(STANDING, 0) & 0xFF == SITS and "sitground" in self.clips:
            return "sitground", "round", 1
        return "stand", "round", 1

    def news(self, b, has, now):
        """The lines to tell, without whom they are about."""
        once = None
        for kind, what in b.acts:
            if kind == "blow":
                self.fights = True
                once = self.spells.fit(self.hands.get("left" if what else "right"), self.clips) or once
            elif kind == "spell":
                name = self.spells.of(what, CAST)
                once = name and self.spells.fit(self.hands.get("shot") if name == "shot" else name, self.clips) or once
        name, play, rate = self.round(b, has, now)
        out, old = [], self.line
        still = name not in WAYS and name != "death"
        waits = now < self.until and still and not b.casting                 # a blow is brought to its end before one only stands again
        if not waits and (not old or (name, play) != (old["clip"], old["play"]) or abs(rate - old["rate"]) > PACE * (old["rate"] or 1)):
            self.line, self.since, self.until = {"clip": name, "play": play, "rate": round(rate, 3)}, now, 0
            out.append(self.line if old or play != "stay" else {**self.line, "from": self.clips[name][0]})         # it has long been lying there
        if once and still and once != self.line["clip"]:                      # who walks goes on walking: one body cannot do both without a glide
            self.until = now + 1000 * self.clips[once][0]
            out.append({"clip": once, "play": "once", "rate": 1})
        return out

    def later(self, now):
        """For who comes later: what it goes on doing, and how far into it is."""
        return {**self.line, "from": round((now - self.since) / 1000, 3)}
