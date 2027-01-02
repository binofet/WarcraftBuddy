#!/usr/bin/env python3
"""Who is on the stream, and in which layout: one picture, split, four, five, or one with a small one in it.

The ranking (camera_rank.py) says who is worth a camera and why; this takes its order as it is and adds what it does
not know: who is in the same fight, who are its sides, and what else is worth a place beside it. It speaks to the
switcher in lines ("prepare", "layout", "status"). Without --socket it only writes down what it would have shown.

  stream_director.py --log <file.jsonl> [--settings tools/stream-director.json] [--socket <path>] [--minutes 60]
                     [--wb build/wb] [--maps Map.dbc] [--tuning camera-tuning.json] [--events events.json]

Every so often comes a segment: one subject under its title, several at it together, then one of them alone. The subjects
are data in the settings.

A click or an agent's order goes first: while one holds the picture, this only looks on.
With --pause <file> it is the backup of somebody else who directs: that one touches the file with every order, and has
the seat until it has been silent for `seat.silence` seconds. Meanwhile this keeps only the page over the picture in
its place, fills a picture that has nobody in it, and writes down for the other what it would do (--hints).
"""
import argparse, collections, gzip, json, math, os, re, socket, struct, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_rank as cr

HERE = os.path.dirname(os.path.abspath(__file__))
HORDE = {"Orc", "Undead", "Tauren", "Troll", "Blood Elf", "BloodElf"}       # the game's own two sides (ChrRaces.dbc)
SETTINGS = {}
DULL = ("group_members", "spectate_socket", "logins")    # not kept: long, and not read here


def read_settings(path, last=None):
    """The settings, if they changed. A file that cannot be read changes nothing and is told once."""
    try:
        at = os.stat(path).st_mtime_ns
        if at == last:
            return last
        new = json.load(open(path))
        for key, old in SETTINGS.items():
            if isinstance(old, dict) and isinstance(new.get(key), dict):
                new[key] = {**old, **new[key]}
        SETTINGS.update(new)
        print(time.strftime("%H:%M:%S"), "settings read", flush=True)
        return at
    except (OSError, ValueError, AttributeError) as e:
        print(time.strftime("%H:%M:%S"), "settings not read:", e, flush=True)
        return at if "at" in dir() else last


# ---- names of places, for people who read the log ----------------------------------------------------------------
class Places:
    def __init__(self, folder):
        self.maps, self.zones = {}, []
        for name in ("Map.dbc", "WorldMapArea.dbc"):
            try:
                b = open(os.path.join(folder, name), "rb").read()
                n, fields, size, _ = struct.unpack_from("<4I", b, 4)
                text = lambda at: b[20 + n * size + at:b.index(b"\0", 20 + n * size + at)].decode("utf8", "replace")
                for i in range(n):
                    r = struct.unpack_from("<%dI" % fields, b, 20 + i * size)
                    if name == "Map.dbc":
                        self.maps[r[0]] = text(r[5])
                    elif r[2]:
                        left, right, top, bottom = struct.unpack_from("<4f", b, 20 + i * size + 16)
                        self.zones.append(((left - right) * (top - bottom), r[1], left, right, top, bottom, text(r[3])))
            except (OSError, struct.error, ValueError):
                pass
        self.zones.sort()

    def name(self, r):
        x, y = r["position"][:2]
        for _, m, left, right, top, bottom, name in self.zones:
            if m == r["map"] and right <= y <= left and bottom <= x <= top:
                return name
        return self.maps.get(r["map"], "map %d" % r["map"])


# ---- what each does in a fight -----------------------------------------------------------------------------------
class Deeds:
    """Damage dealt, healing done and damage taken a second, by each one's own counters; what is past fades."""
    KEYS = ("damage_done", "healing_done", "damage_taken")

    def __init__(self):
        self.last, self.rate, self.speed, self.casts = {}, {}, {}, {}    # casts: how many, and when the last one began

    def learn(self, rows, now):
        for r in rows:
            n, new = r["character"], [cr.number(r, k) for k in self.KEYS]
            old = self.last.get(n)
            many = cr.number(r, "casts_started")
            if many != self.casts.get(n, (many, 0))[0]:
                self.casts[n] = many, now
            else:
                self.casts.setdefault(n, (many, 0))
            self.last[n] = (now, r["session"], new, r["map"], r["position"])
            if not old or old[1] != r["session"]:
                self.rate[n] = [0, 0, 0]
                continue
            dt = max(now - old[0], 0.5)
            went = math.dist(old[4], r["position"]) / dt if old[3] == r["map"] else 0
            if went > 0:                                   # a step just begun or ended is not its pace: the faster of the last two looks
                self.speed[n] = max(went, self.speed.get(n, (0, 0))[1]), went
            keep = 0.5 ** (dt / cr.HALF)
            self.rate[n] = [was * keep + (1 - keep) * max(b - a, 0) / dt for was, a, b in zip(self.rate[n], old[2], new)]

    def of(self, n):
        return self.rate.get(n, [0, 0, 0])


def side(r):
    return r.get("bg_team") or ("horde" if r.get("race") in HORDE else "alliance")


def fighting(r):
    return r.get("in_combat") == "yes" and r.get("dead") != "yes" and r.get("ghost") != "yes" and r["health"] > 1


BOSSES, NAMED, FALLEN = set(), {}, set()    # kinds of creature that are bosses by the game's data; by our dungeon routes; those (guid) that are dead


def route_bosses(path):
    """The bosses our own dungeon routes stop at, with their names: many of them the game's data gives no higher rank
    than the guards at their door (27 and 28 December, Upper Blackrock Spire: only one of its four was seen as one)."""
    try:
        return {int(e): name for e, name in re.findall(r'\{ boss = (\d+), name = "([^"]+)"', open(path, encoding="utf8").read())}
    except OSError as e:
        print(time.strftime("%H:%M:%S"), "no dungeon routes, so only bosses by rank:", e, flush=True)
        return {}


def bosses_seen(rows):
    """`boss` names one boss in sight (rank 3 in the game's creature data), and where several stand not always the one
    who is fought: on 27 December Chromaggus, while Firemaw fell. So every one ever named stays known."""
    BOSSES.update(b for b in (int(cr.number(r, "boss")) for r in rows) if b > 0)
    aims = collections.defaultdict(collections.Counter)
    for r in rows:
        if fighting(r) and int(cr.number(r, "target")) >> 48:
            aims[r["map"], r.get("group") or r["character"]][int(cr.number(r, "target"))] += 1
    for r in rows:                                                 # nobody in the party has a target with more of them on it
        n = aims.get((r["map"], r.get("group") or r["character"]))
        r["together"] = bool(n) and n[int(cr.number(r, "target"))] == max(n.values())


def on_boss(r):
    """The boss it fights: one only in sight, a practice dummy or a king in his hall too, is none, so it must be the target. A
    target stays after his death, so there must be a living boss in sight, and he not be known as fallen;
    for one only the routes name there is no such sight, so the party must go for him together."""
    t = int(cr.number(r, "target"))
    kind = (t >> 24) & 0xFFFFFF if t >> 48 and t not in FALLEN else 0
    return kind if kind in BOSSES and cr.number(r, "boss") > 0 or kind in NAMED and r.get("together") else 0


class Fight:
    def __init__(self, rows):
        self.rows = {r["character"]: r for r in rows}
        self.sides = collections.defaultdict(list)
        for r in rows:
            self.sides[side(r)].append(r["character"])
        self.boss = next((b for b in map(on_boss, rows) if b), 0)

    def pairs(self):
        """Two of ours who go for each other, from the two sides; those who both do first."""
        by = {r["guid"]: r for r in self.rows.values()}
        out = []
        for r in self.rows.values():
            o = by.get(cr.number(r, "target"))
            if o and side(o) != side(r) and math.dist(o["position"], r["position"]) <= SETTINGS["reach"]:
                out.append((cr.number(o, "target") == r["guid"], r["character"], o["character"]))
        return sorted(out, reverse=True)


def fights(rows):
    """Who is in the same fight: they go for the same one, for each other, or one mends the other. The game's own
    targets say it, so no distance has to be made up. A group fighting inside one dungeon or raid is one fight."""
    up = {}

    def root(k):
        up.setdefault(k, k)
        while up[k] != k:
            up[k] = up[up[k]]
            k = up[k]
        return k
    here = [r for r in rows if fighting(r)]
    for r in here:
        where = (r["map"], r.get("bg_instance") or 0)
        me = root((where, r["guid"]))
        if cr.number(r, "target"):
            up[me] = root((where, r["target"]))
        if cr.share_of(r) in ("Dungeons", "Raids") and r.get("group"):
            up[root((where, r["guid"]))] = root((where, r["group"]))
    out = collections.defaultdict(list)
    for r in here:
        out[root(((r["map"], r.get("bg_instance") or 0), r["guid"]))].append(r)
    return [Fight(v) for v in out.values()]


# ---- a thing the stream comes back to ----------------------------------------------------------------------------
class Focus:
    """A named thing with people, from a start to an end: a raid, a party, a gathering. The picture goes to it for a
    while, leaves for the rest of the world and comes back, sooner and longer when something happens there."""
    def __init__(self, title, entry):
        self.title, self.entry = title, entry
        self.members, self.left, self.began = set(), -1e9, None    # left: when the last visit ended
        self.stayed = self.urgent = 0.0                            # how long that visit was; until when something waits for no rest
        self.hot, self.why = 0.0, ""                               # until when something big goes on there, and what
        self.boss, self.fell, self.low, self.down, self.quiet = 0, 0.0, None, None, 0
        self.log_at, self.told = None, set()
        self.name, self.names, self.foe = "the boss", dict(NAMED), 0        # his name, all names learnt, and which one he is (guid)
        self.open = False                                          # the log says that he is being fought
        self.lost = None                                           # since when all of them are down

    def set(self, key):
        """Its own number, or the one all have."""
        return self.entry.get(key, SETTINGS["focus"].get(key))

    def who(self, rows):
        """Every condition the entry names: `who` these people, `with` everybody in this one's group, `place`, `map`."""
        e, out = self.entry, rows
        if "who" in e:
            out = [r for r in out if r["character"] in e["who"]]
        if "with" in e:
            group = next((r.get("group") for r in rows if r["character"] == e["with"]), None)
            out = [r for r in out if group and r.get("group") == group]
        if "map" in e:
            out = [r for r in out if r["map"] == e["map"]]
        if "place" in e:
            p = e["place"]
            out = [r for r in out if r["map"] == p["map"] and math.dist(r["position"][:2], (p["x"], p["y"])) <= p["yards"]]
        return out if {"who", "with", "map", "place"} & set(e) else []

    def heat(self, seconds, why, now, urgent=False):
        """Something big, for so long. urgent: a pull or a fall, which waits for no rest and is named before all else; beside the end of a boss
        nothing else is told, or the title would jump to and fro with every death."""
        if not urgent and self.finale(now) and self.hot > now:
            return
        if urgent or now + seconds >= self.hot:
            self.hot, self.why = max(self.hot, now + seconds), why
        if urgent:
            self.urgent = now + seconds

    def learn(self, rows, holder, now):
        """What happens there at this look."""
        here, big = self.who(rows), self.set("big")
        self.members = {r["character"] for r in here}
        for at in self.entry.get("pulls", ()):                     # a pull whose time somebody knows
            if 0 <= at - now <= big["before"] and at not in self.told:
                self.told.add(at)
                self.heat(at - now + big["pull"], "the pull is at hand", now, True)
        down = sum(r.get("dead") == "yes" or r.get("ghost") == "yes" or r["health"] <= 1 for r in here)
        boss = next((r for r in here if fighting(r) and on_boss(r)), None)
        if not self.boss and down >= len(here) / 2:                # the last ones of a lost try: no new pull
            boss = None
        if boss and not self.boss and not self.open:                                 # he is pulled when most go for him: after a lost try some keep him as target in other fights
            most = collections.Counter(int(cr.number(r, "target")) for r in here if fighting(r) and int(cr.number(r, "target")) >> 48).most_common(1)[0][0]
            boss = next((r for r in here if fighting(r) and on_boss(r) and int(cr.number(r, "target")) == most), None)
        self.names.update((on_boss(r), r["boss_name"]) for r in here if r.get("boss_name") and on_boss(r))
        name = self.names.get(boss and on_boss(boss), "the boss")
        if boss:
            self.quiet = 0
            if not self.boss and not self.open:                    # else the log has said so, with his name
                self.heat(big["pull"], name + " is pulled", now)
            self.boss, self.name, self.foe = on_boss(boss), name, int(cr.number(boss, "target"))
            self.low = next((r["boss_left"] for r in here if isinstance(r.get("boss_left"), (int, float)) and on_boss(r)), self.low)
            if self.low is not None and self.low <= big["near_fall"]:
                self.heat(big["again"], name + " is about to fall", now, True)
            h = next((r for r in here if r["character"] == holder), None)
            if h and h["health"] / max(cr.number(h, "max_health"), 1) <= big["low"]:
                self.heat(big["again"], "%s holds %s and is badly hurt" % (holder, name), now)
        elif self.boss:
            self.quiet += 1
            if self.quiet > 1:                                     # one look without a target is no end
                if down < len(here) / 2 and self.low is not None and self.low <= big["near_fall"]:    # else he is only out of sight, or ran home
                    self.fall(now)
                    self.heat(big["after"], self.name + " has fallen", now, True)
                self.boss, self.low, self.open = 0, None, False
        if self.down is not None and down > self.down and (self.boss or down - self.down > 1):
            self.heat(big["death"], "%d of them have fallen" % down if down > 1 else "one of them has fallen", now)
        self.down = down
        if here and down == len(here):
            self.lost = self.lost or now
        elif down < len(here) / 2:
            self.lost = None

    def fall(self, now):
        self.fell = now
        if self.foe:
            FALLEN.add(self.foe)

    def news(self, now):
        """What there is to say of it now: the big thing, or how the boss stands. In quarters: the page moves with every new title."""
        if self.hot > now:
            return self.why
        if not self.boss:
            return ""
        for part, words in ((0.25, "a quarter"), (0.5, "half"), (0.75, "three quarters")):
            if self.low is not None and self.low < part:
                return "%s is below %s" % (self.name, words)
        return "against " + self.name

    def read(self, now):
        """New lines of the log its entry names, by the signs in the settings: what the raid says of itself beforehand."""
        if not self.entry.get("log"):
            return
        try:
            with open(self.entry["log"], "rb") as f:
                end = f.seek(0, 2)
                start = end if self.log_at is None or self.log_at > end else self.log_at
                f.seek(start)
                text = f.read(end - start)
                cut = text.rfind(b"\n") + 1
                self.log_at = start + cut
        except OSError:
            return
        for line in text[:cut].decode("utf8", "replace").splitlines():
            for sign in SETTINGS["focus"].get("signs", ()):
                m = re.search(sign["match"], line)
                if m:
                    self.heat(sign["for"], m.expand(sign["means"]), now, sign.get("urgent", True))
                    self.open = bool(sign.get("pull")) or self.open and not sign.get("over")
                    if sign.get("over") and not sign.get("fell"):
                        self.lost = self.lost or now
                    if sign.get("fell"):
                        self.fall(now)

    def finale(self, now):
        """The end of a boss is near or just past: one large picture, and nobody leaves."""
        return self.boss and self.low is not None and self.low <= self.set("big")["near_fall"] or now - self.fell <= self.set("big")["after"]

    def due(self, now):
        """Is it time to go there? A boss who is being fought waits for no rest: a party of five has him down in half a minute."""
        rest = 0 if self.boss else self.set("soon") if self.urgent > now else max(self.set("soon"), self.set("rest") * self.stayed) if self.hot > now else self.set("every")
        return bool(self.members) and now - self.left >= rest and self.lost is None and not (self.down or 0) >= len(self.members) / 2    # nobody wants to look at the dead

    def over(self, now):
        ran, (least, most) = now - self.began, self.set("for")
        if self.lost is not None:                                  # said, and away: the owner wants no pictures of the dead
            return now - max(self.lost, self.began) >= SETTINGS["see"]
        return not self.members or not self.finale(now) and (not self.boss and ran >= most or ran >= least and not self.boss and self.hot <= now)


# ---- the choice --------------------------------------------------------------------------------------------------
View = collections.namedtuple("View", "layout names value why roles scenes share kind bonus")


def scene_of(r):
    """What counts as the same place: a match, a dungeon group, or a piece of the world."""
    return r["scene"] if cr.share_of(r) not in ("Fights in the world", "Out in the world") else str(cr.place(r))


class Director:
    def __init__(self, places):
        self.places, self.deeds, self.rank = places, Deeds(), cr.Rank()
        self.on = None                                     # the View on air
        self.set_piece = False                             # while another directs: the studio is on air, a picture with no character of ours in it
        self.since = self.look = 0.0
        self.next = None
        self.layouts, self.scenes = {}, {}                 # when each was last on air
        self.air = collections.Counter()                   # share -> seconds, fading
        self.began, self.breath, self.big = {}, None, None
        self.segment, self.segment_at, self.subject = None, None, -1    # the one running, when the last ended, which subject it had
        self.here = None                                   # the place the picture is at, and since when
        self.lost = ()                                     # whom the switcher could not load: the next one is taken
        self.focuses, self.visit, self.back = {}, None, ""         # by title; the one the picture is at; why it went there

    # what is there
    def learn(self, rows, now):
        self.now = now
        bosses_seen(rows)
        self.rank.learn(rows, now)
        self.deeds.learn(rows, now)
        self.told = cr.scenes(rows, getattr(self, "told", None), now)
        on = set(self.on.names) if self.on else set()
        for r in rows:
            if r["character"] in on:
                self.rank.shown[r["character"]] = now
                if r.get("event"):
                    self.rank.events[r["event"]] = now
                if cr.share_of(r) == "Fights in the world":
                    self.rank.places[cr.place(r)] = now
                self.scenes[scene_of(r)] = now
        self.lists, self.by = self.rank.choose(rows, now, [n for n in on])
        self.rows = {r["character"]: r for r in rows}
        self.first = cr.rare(self.by, self.rank.shown, self.told, self.rank.events, now)
        self.loud = {r["scene"] for r in rows if fighting(r)}
        self.fights = {}
        for f in fights(rows):
            for n in f.rows:
                self.fights[n] = f
        for n in list(self.began):
            if n not in self.rows or self.worth(n) < self.floor(n):
                del self.began[n]
        for n in self.rows:
            if n not in self.began and self.worth(n) >= self.floor(n):
                self.began[n] = now
        if SETTINGS.get("focus"):
            for f in self.focuses.values():
                holder = max((n for n in f.members if n in self.rows and fighting(self.rows[n])), key=lambda n: self.deeds.of(n)[2], default=None)
                f.learn(rows, holder, now)
                f.read(now)
        if self.on:                                        # a big moment on air has ended: a breath after it
            f = self.fights.get(self.on.names[0])
            boss = f.boss if f else 0
            r = self.rows.get(self.on.names[0])
            if self.big and (not r or r["scene"] != self.big[0] or (not boss and not fighting(r))):
                self.breath = self.big[1]
                self.big = None
            elif boss and r:
                self.big = r["scene"], "the boss fight of %s" % self.on.names[0]

    def worth(self, n):
        return self.by[n][1] if n in self.by else 0

    def busy(self, n):
        """It does something at this very look: the ranking's worth remembers half a minute."""
        r = self.rows[n]
        return not self.quiet(r) and (n in self.fights or bool(r.get("show")) or r.get("fishing") == "yes" or cr.number(r, "still_ms") < 1000 * SETTINGS["again"])

    def quiet(self, r):
        """A match in which nobody fights: over, with the scoreboard before every picture, or not begun."""
        return bool(r.get("bg_instance")) and r["scene"] not in self.loud

    def floor(self, n):
        return cr.FLOOR.get(self.by[n][2], 1e9)

    def announce(self, notes, now):
        """The focuses that are on now, from the file of announcements: every entry with people or a place."""
        on = {t: e for t, e in notes.items() if isinstance(e, dict) and {"who", "with", "map", "place"} & set(e)
              and float(e.get("from", 0)) <= now < float(e.get("until", 1e12))}
        for t, e in on.items():
            e = {**e, **SETTINGS["focus"].get("entries", {}).get(t, {})}    # what the settings add to an entry of this title
            if t in self.focuses:
                self.focuses[t].entry = e
            else:
                self.focuses[t] = Focus(t, e)
        for t in set(self.focuses) - set(on):
            if self.visit is self.focuses.pop(t):
                self.visit = None

    def alive(self, n):
        r = self.rows.get(n)
        if n in self.lost and not (self.on and n in self.on.names):
            return False
        if r and self.visit and n in self.visit.members:   # there, whoever stands and waits belongs to it too
            return r.get("dead") != "yes" and r.get("ghost") != "yes" and r["health"] > 1
        return bool(r) and self.worth(n) > 5

    def says(self, n):
        """What it does, in a few words."""
        r, f = self.rows[n], self.fights.get(n)
        what = "%s, %s %s" % (n, r.get("level", "?"), str(r.get("class", "")).lower())
        if r.get("event"):
            return what + ", at " + r["event"]
        if r.get("show"):
            return what + ", " + r["show"]
        if f:
            foe = f.boss and "a boss (%d)" % f.boss
            foe = foe or ("players" if any(p[1] == n or p[2] == n for p in f.pairs()) else "creatures")
            return "%s, fights %s%s" % (what, foe, " with %d more of ours" % (len(f.rows) - 1) if len(f.rows) > 1 else "")
        return what + (", fishing" if r.get("fishing") == "yes" else ", on the way" if self.busy(n) else ", stands")

    def sentence(self, v):
        """For the people who watch: what they see, short."""
        at = [re.sub("(?<=[a-z])(?=[A-Z])", " ", self.places.name(self.rows[n])) for n in v.names]
        a, b, where = v.names[0], v.names[-1], at[0]
        f = self.fights.get(a)
        if self.visit and a in self.visit.members:
            what = self.visit.news(self.now)
            return ": ".join(filter(None, (self.visit.title, " and ".join([", ".join(v.names[:-1]), b] if len(v.names) > 1 else [a]) + (", " + what if what else ""))))
        if v.kind == "aside" or v.kind == "swap":
            return "%s in %s, and meanwhile %s in %s" % (a, where, b, at[1])
        if v.kind == "around":
            return "All at once: " + ", ".join(dict.fromkeys(at))
        if v.kind == "sides":
            return "%s against %s in %s" % (a, b, where) if len(v.names) == 2 else "Both sides of one fight in %s" % where
        if v.kind == "team":
            return "%s together in %s" % (" and ".join(v.names) if len(v.names) == 2 else "One group fights", where) + (", against a boss" if f and f.boss else "")
        words = SETTINGS.get("words", {})
        if v.kind == "segment" and len(v.names) > 1:
            what = list(dict.fromkeys(words.get(self.at(self.rows[n]), self.at(self.rows[n])) for n in v.names if self.at(self.rows[n])))
            return self.segment["subject"]["title"] + ": " + ", ".join(what if len(what) > 1 else dict.fromkeys(at))
        r = self.rows[a]
        does = words[self.at(r)] if self.at(r) in words else "at " + r["event"] if r.get("event") else r["show"] if r.get("show") and r["show"] != "feature" else \
            "fishing" if r.get("fishing") == "yes" else "in a fight" if f else "on the way"
        return "%s, level %s %s, %s in %s" % (a, r.get("level", "?"), str(r.get("class", "")).lower(), does, where)

    def spot(self, n):
        return re.sub("(?<=[a-z])(?=[A-Z])", " ", self.places.name(self.rows[n]))

    def title(self, v):
        """The same in capitals for the head of the picture: what and where, no names (every picture has its own plate)."""
        a, r = v.names[0], self.rows[v.names[0]]
        where = self.spot(a)
        if self.visit and set(v.names) & self.visit.members:
            news = self.visit.news(self.now)
            text = self.visit.title + (": " + news if news else "")
        elif v.kind == "segment" and len(v.names) > 1 or v.kind == "roll":
            text = v.why
        elif v.kind == "sides":
            text = ("Horde against Alliance: " if self.against(v) else "One against the other: ") + where
        elif v.kind == "around":
            many = {2: "two", 3: "three", 4: "four", 5: "five"}
            spots = collections.Counter((self.spot(n), bool(self.rows[n].get("bg_instance"))) for n in v.names)
            twice = ["%s matches of %s" % (many[k], spot) for (spot, match), k in spots.items() if k > 1 and match]    # two of one battleground look like one
            text = "Round-up: %s %s" % (many.get(len(v.names), "several"), "scenes, " + ", ".join(twice) if twice else "different places" if len(spots) == len(v.names) else "different scenes")
        elif v.kind in ("aside", "swap"):
            other = self.spot(v.names[1])
            text = where + ", and meanwhile " + (other if other != where else "another match" if r.get("bg_instance") else "elsewhere there")
        elif v.kind == "team":
            text = "%s: %s" % (where, "tank and healer" if len(v.names) == 2 and "mends" in v.roles.get(v.names[1], "") else "one fight, %s cameras" % {2: "two", 4: "four", 5: "five"}.get(len(v.names), "several"))
        else:
            words = SETTINGS.get("words", {})
            does = words.get(self.at(r)) or ("at " + r["event"] if r.get("event") else "")
            text = (does + ": " if does else "") + where
        return text.upper()

    def against(self, v):
        """Horde in one half, Alliance in the other (an arena may set two of one side against each other)."""
        return v.kind == "sides" and {r.get("race") in HORDE for r in map(self.rows.get, v.names) if r} == {True, False}

    def left(self, n):
        return self.rows[n]["health"] / max(cr.number(self.rows[n], "max_health"), 1)

    def cast(self, f, many, order=("holds", "mends", "hurt", "strikes")):
        """The people of one fight worth seeing: who holds, who mends, who is about to fall, who strikes hardest."""
        names = [n for n in f.rows if self.alive(n)]
        out, roles = [], {}

        def take(n, role):
            if n and n not in out and len(out) < many:
                out.append(n)
                roles[n] = role
        best = lambda key: max((n for n in names if n not in out), key=key, default=None)
        def holds():
            n = best(lambda n: self.deeds.of(n)[2])
            if n and self.deeds.of(n)[2] > 0:
                take(n, "holds it, takes %d a second" % self.deeds.of(n)[2])

        def mends():
            n = best(lambda n: self.deeds.of(n)[1])
            if n and self.deeds.of(n)[1] > self.deeds.of(n)[0]:
                take(n, "mends, %d a second" % self.deeds.of(n)[1])

        def hurt():
            n = min((n for n in names if n not in out), key=self.left, default=None)
            if n and self.left(n) < 1:
                take(n, "the worst hurt, %d%% left" % (100 * self.left(n)))

        def strikes():
            n = best(lambda n: self.deeds.of(n)[0])
            take(n, "strikes, %d a second" % self.deeds.of(n)[0] if n else "")
        for role in order:
            {"holds": holds, "mends": mends, "hurt": hurt, "strikes": strikes}.get(role, strikes)()
        while len(out) < many and len(out) < len(names):
            n = best(lambda n: self.deeds.of(n)[0])
            take(n, "strikes, %d a second" % self.deeds.of(n)[0])
        return out, roles

    def fade(self, at):
        return max(0.0, 1 - (self.now - at) / SETTINGS["fade"]) if at is not None else 0.0

    def tired(self, n):
        """1: just been on; 0: rested, by the ranking's own rest for its share."""
        return max(0.0, 1 - (self.now - self.rank.shown.get(n, -1e9)) / (cr.REST[self.by[n][2]] or 1))

    def view(self, layout, names, kind, why, roles=None, bonus=0.0):
        """A picture and what it is worth: the ranking's own worth of its people, and what this program adds."""
        w = SETTINGS["weights"]
        share = self.by[names[0]][2]
        seen = names[:1] if layout == "pip" else names     # the small one takes nothing from the large one
        value = sum(min(self.worth(n), 130) for n in seen) / len(seen) + bonus
        total = sum(s[0] for s in cr.SHARES.values()) or 1
        aired = sum(self.air.values())
        owed = cr.SHARES[share][0] / total - (self.air[share] / aired if aired else 0)
        scenes = list(dict.fromkeys(scene_of(self.rows[n]) for n in names))
        goes_on = lambda n: self.on and any(n == m or n in self.fights and self.fights.get(m) is self.fights[n] for m in self.on.names)
        fresh = {scene_of(self.rows[n]) for n in names if not goes_on(n)}
        value += w["share"] * owed
        value -= w["same_layout"] * self.fade(self.layouts.get(layout))
        value -= w["same_scene"] * sum(self.fade(self.scenes.get(s)) for s in fresh) / len(scenes)
        if not self.visit and self.here and self.here[0] in scenes and not any(on_boss(self.rows[n]) for n in names):    # long enough in one place: elsewhere is worth more by the minute
            value -= w["stay"] * (self.now - self.here[1]) / 60
        for n in set(names) - set(self.on.names if self.on else ()):    # who was on not long ago rests, as in the ranking
            value -= w["same_face"] * self.tired(n) / len(names)
        if any(on_boss(self.rows[n]) for n in names):
            value += w["boss"]
        return View(layout, tuple(names), round(value, 1), why, roles or {}, tuple(scenes), share, kind, bonus)

    def views(self, wish=False):
        """Everything that could be shown next. wish: also what no client is free for now."""
        w, room, out = SETTINGS["weights"], SETTINGS["places"], []
        now = set(self.on.names) if self.on else set()
        free = SETTINGS["clients"] - (0 if wish else len(now))    # who is not loaded can only come on a client that is not on air
        at = self.visit
        offered = [n for names in self.lists.values() for n in names if self.alive(n)]
        special = [n for n in self.first if self.alive(n)]
        kept = set().union(*(f.members for f in self.focuses.values())) if self.focuses else set()
        if at:                                             # there: all of its people, and nobody else
            offered, special = [n for n in at.members if self.alive(n)], []
        elif kept:                                         # its people have their own turns
            offered, special = [n for n in offered if n not in kept or n in now] or offered, [n for n in special if n not in kept]
        for n in special:
            out.append(self.view("one", [n], "rare", "rare, and not yet shown", bonus=w["breath"] * (1 - self.tired(n))))
        ranked = sorted(list(filter(self.busy, offered)) or (offered if at else []), key=lambda n: -self.worth(n))
        several = self.on and self.on.layout in ("four", "five", "split") and len(self.on.names) > 1
        for n in ranked:                                   # one
            if self.on and self.on.names == (n,):
                continue
            r, bonus, why = self.rows[n], 0.0, "the best of " + self.by[n][2]
            if several and n in now and (n in self.fights or self.at(r)):    # not into one who is only walking by now
                bonus, why = w["into"], "into the best of what was just seen together"
            quiet = not self.fights.get(n) and not at
            if at and at.finale(self.now):
                bonus, why = w["fall"] if fighting(r) or n in now else 0.0, at.why
            if self.breath and quiet and not r.get("show") == "event":
                bonus, why = w["breath"], "a breath after " + self.breath
            out.append(self.view("one", [n], "breath" if self.breath and quiet else "one", why, bonus=bonus))
        done = set()
        for n in ranked:                                   # one fight, several of its people
            f = self.fights.get(n)
            if not f or id(f) in done:
                continue
            done.add(id(f))
            closer = w["closer"] if self.on and len(self.on.names) == 1 and self.on.names[0] in f.rows else 0
            pairs = [(a, b) for _, a, b in f.pairs() if self.alive(a) and self.alive(b)]
            if pairs:
                a, b = max(pairs, key=lambda p: (n in p, min(map(self.left, p))))
                a, b = sorted((a, b), key=lambda n: side(self.rows[n]) != "horde")    # the Horde on the left, always
                out.append(self.view("split", [a, b], "sides", "the two sides of one fight, against each other", bonus=w["sides"] + closer))
            both = [s for s in f.sides.values() if sum(map(self.alive, s)) >= 2]
            if len(both) == 2:
                names, roles = [], {}
                for s in both:
                    c, how = self.cast(Fight([f.rows[m] for m in s]), room["four"] // 2)
                    names += c
                    roles.update(how)
                if len(names) == room["four"]:
                    out.append(self.view("four", names, "sides", "two from each side of one fight", roles, w["sides"] + closer))
            elif at:                                       # its own cameras: the first layout there are people and clients for
                for layout in at.set("layouts"):
                    many = room.get(layout, 99)
                    names, roles = self.cast(Fight([r for r in f.rows.values() if r["character"] in at.members]), many, at.set("cast"))
                    if len(names) == many and len(set(names) - now) <= free:
                        out.append(self.view(layout, names, "team", at.title + ": who holds, who mends, who strikes", roles, w["team"] + closer))
                        break
            elif len(f.sides) == 1 and not f.boss and self.by[n][2] == "Dungeons":    # one party on its way through a dungeon
                for layout in ("five", "split"):
                    names, roles = self.cast(f, room[layout], ("holds", "mends", "strikes"))
                    if len(names) == room[layout] and len(set(names) - now) <= free:
                        out.append(self.view(layout, names, "team", "one party, several of its people", roles, w["party"] + closer))
            elif len(f.sides) == 1 and f.boss:             # companions side by side give the same picture twice: only at a boss does each show another part
                for layout in ("four", "split"):
                    names, roles = self.cast(f, room[layout])
                    if len(names) == room[layout] and (layout == "four" or len(f.rows) < room["four"]):
                        out.append(self.view(layout, names, "team", "one fight, several of its people", roles, w["team"] + closer))
        if at and not at.hot > self.now and not any(n in self.fights for n in at.members):    # a gathering: several of its people, those not yet seen first
            names = sorted(ranked, key=lambda n: (self.rank.shown.get(n, 0), -self.worth(n)))[:room["four"]]
            if len(names) == room["four"]:
                out.append(self.view("four", names, "crowd", at.title + ": several of its people", bonus=w["crowd"]))
        apart, seen, shares = [], set(), collections.Counter()
        for n in sorted(ranked, key=lambda n: w["same_face"] * self.tired(n) - self.worth(n)):    # good things in several places at once
            s = scene_of(self.rows[n])
            if n not in self.fights and not self.at(self.rows[n]) or s in seen or shares[self.by[n][2]] >= 2 or self.fade(self.rank.shown.get(n)) > 0:
                continue
            seen.add(s)
            shares[self.by[n][2]] += 1
            apart.append(n)
        for layout in ("five", "four") if not at else ():
            if len(apart) >= room[layout]:
                out.append(self.view(layout, apart[:room[layout]], "around", "so much at once, each in another place", bonus=w["around"]))
        if self.on and not at and self.on.layout == "one" and self.now - self.since >= SETTINGS["running"] and self.alive(self.on.names[0]):
            main = self.on.names[0]
            for n in ranked:                               # something else begins while this runs
                if self.fade(self.rank.shown.get(n)) > 0:
                    continue
                news = n in self.fights or self.rows[n].get("show") or self.rows[n].get("fishing") == "yes"
                if news and scene_of(self.rows[n]) not in self.on.scenes and self.now - self.began.get(n, 0) <= SETTINGS["new"]:
                    names = [main, n]
                    out.append(self.view("pip", names, "aside", "%s goes on; meanwhile %s" % (main, self.says(n)), bonus=w["aside"]))
                    break
        if self.on and self.on.layout == "pip" and self.on.kind != "swap" and all(map(self.alive, self.on.names)) and self.worth(self.on.names[1]) > self.worth(self.on.names[0]):
            out.append(self.view("pip", self.on.names[::-1], "swap", "the small one has become the better one", bonus=w["aside"] + w["into"]))
        f = self.on and self.fights.get(self.on.names[0])
        if f and f.boss and not self.spoiled() and self.by.get(self.on.names[0], ("", 0, ""))[2] in SETTINGS.get("stay_with_boss", ()):    # to the end of him: others of the same fight, nobody else
            out = [v for v in out if set(v.names) <= set(f.rows)]
        def again(v):                                      # the same people, or others of the same fight in the same layout: no cut worth making
            on = self.on
            return on and v.layout == on.layout and v.kind != "swap" and (set(v.names) & now if len(v.names) > 1 else v.names == on.names)
        out = [v for v in out if len(set(v.names) - now) <= free and not again(v)]
        if not out and not free:                           # every client is on air: first one of these alone, then others can be loaded
            out = [self.view("one", [n], "one", "alone, so that others can be loaded") for n in self.on.names if self.alive(n) and n in self.by]
        return sorted(out, key=lambda v: -v.value)

    def holds(self, v):
        """What a picture was chosen for still goes on: its people live, and those of one fight fight on in one place."""
        return all(map(self.alive, v.names)) and (v.kind not in ("sides", "team")
               or all(n in self.fights and scene_of(self.rows[n]) == scene_of(self.rows[v.names[0]]) for n in v.names))

    # segments: one subject for a while, several at it together, then the one whose moment comes, alone
    def eta(self, n):
        """Seconds until it is where it walks to; 0: it stands there. Nothing: unknown."""
        yards, pace = cr.number(self.rows[n], "yards_left"), self.deeds.speed.get(n, (0, 0))[0]
        return 0.0 if self.stands(n) else yards / pace if yards > 0 and pace > 0 else None

    def at_it(self, n):
        """Stands at its work: its last cast is not long ago, or its policy says it sits there (no cast at a tavern's table)."""
        return self.stands(n) and (self.now - self.deeds.casts.get(n, (0, 0))[1] <= cr.HALF or self.at(self.rows[n]) not in SETTINGS["by_cast"])

    def stands(self, n):
        r = self.rows.get(n, {})
        return not cr.number(r, "yards_left") > 0 and cr.number(r, "still_ms") > SETTINGS["standing"]

    def fits(self, n, subject):
        """`show`: what its policy announces. `where`: fields of its public row, each a list of values or {"from", "to"}."""
        r = self.rows.get(n)
        if not r or r.get("in_combat") == "yes" or not self.alive(n) or "show" in subject and self.at(r) not in subject["show"]:
            return False
        for key, want in subject.get("where", {}).items():
            have = r.get(key)
            if isinstance(want, dict):
                if not isinstance(have, (int, float)) or not want.get("from", have) <= have <= want.get("to", have):
                    return False
            elif have not in want:
                return False
        return True

    @staticmethod
    def at(r):
        return r.get("show") or ("fishing" if r.get("fishing") == "yes" else "")

    def people(self, subject):
        """One of each kind first, then a second of each; who is at it or will be before the segment ends;
        who was on longest ago before others."""
        far = lambda n: self.eta(n) is None or self.eta(n) > subject.get("for", SETTINGS["segments"]["for"])
        kinds, out = collections.Counter(), []
        left = [n for n in self.rows if self.fits(n, subject)]    # each place once: two at one table are the same picture twice
        while left and len(out) < max(SETTINGS["places"].get(l, 1) for l in subject.get("layouts", ["four"])):
            n = min(left, key=lambda n: (kinds[self.at(self.rows[n])], far(n), self.rank.shown.get(n, 0), n))
            out.append(n)
            kinds[self.at(self.rows[n])] += 1
            left = [m for m in left if scene_of(self.rows[m]) != scene_of(self.rows[n])]
        return out

    def open_segment(self):
        """The next subject there are people for, once it is time and nothing great is on."""
        g = SETTINGS.get("segments") or {}
        subjects = g.get("subjects") or []
        if self.segment_at is None:
            self.segment_at = self.now - g.get("every", 0) + g.get("first", g.get("every", 0))
        if not subjects or self.now - self.segment_at < g["every"] or any(n in self.rows and on_boss(self.rows[n]) for n in self.on.names):
            return None
        for i in range(1, len(subjects) + 1):
            k = (self.subject + i) % len(subjects)
            subject = subjects[k]
            if subject.get("roll"):                        # a roll call: many, each for a moment
                names, places = [], set()
                for n in sorted((n for names in self.lists.values() for n in names if self.alive(n) and self.busy(n)), key=lambda n: self.rank.shown.get(n, 0) - self.worth(n)):
                    if scene_of(self.rows[n]) not in places and len(names) < subject.get("many", 10):
                        names.append(n)
                        places.add(scene_of(self.rows[n]))
                if len(names) >= subject.get("least", 5):
                    v = self.view("one", names[:1], "roll", subject["title"])
                    return dict(subject=subject, index=k, view=v._replace(names=tuple(names[:SETTINGS["clients"] - 1])), roll=names, first=v, ready=self.now + SETTINGS["lead"], stage="loading", done=set())
                continue
            names = self.people(subject)
            for layout in sorted(subject.get("layouts", ["four"]), key=lambda l: -SETTINGS["places"].get(l, 99)):
                many = SETTINGS["places"].get(layout, 99)
                if len(names) >= max(many, subject.get("least", 1)):
                    return dict(subject=subject, index=k, view=self.view(layout, names[:many], "segment", subject["title"]), ready=self.now + SETTINGS["lead"], stage="loading", done=set())
        return None

    def watched(self, rows):
        """Whose way to go is worth asking for now: those of the segment that runs; before one, everybody it could have."""
        if self.segment:
            return self.segment["view"].names
        g = SETTINGS.get("segments") or {}
        if self.segment_at is None or not g.get("subjects") or time.time() - self.segment_at < g["every"] - SETTINGS["again"]:
            return ()
        kinds = {k for s in g["subjects"] for k in s.get("show", ())}
        return [r["character"] for r in rows if r.get("show") in kinds]

    def in_segment(self):
        """What to do within the segment that runs."""
        g, s = {**SETTINGS["segments"], **self.segment["subject"]}, self.segment
        ran = self.now - self.since
        if s.get("roll"):
            if s["stage"] == "loading":
                if self.now < s["ready"] or ran < SETTINGS["see"]:
                    return None
                s["stage"] = "rolling"
                return "cut", s["first"], "time for a segment"
            for n in s["roll"]:
                self.rank.shown[n] = self.now
            if ran >= s["subject"]["roll"] * len(s["roll"]):
                self.segment, self.segment_at, self.subject = None, self.now, s["index"]
            return None
        if s["stage"] == "loading":
            if self.now < s["ready"] or ran < SETTINGS["see"]:
                return None
            if not all(self.fits(n, s["subject"]) for n in s["view"].names):   # somebody went on to something else meanwhile
                self.segment = self.open_segment()
                return ("prepare", self.segment["view"]) if self.segment else None
            s.update(stage="together", began=self.now)
            return "cut", s["view"], "time for a segment"
        here = [n for n in s["view"].names if self.fits(n, s["subject"])]
        over = self.now - s["began"] >= g["for"]
        soon = {n: self.eta(n) for n in here if n not in self.on.names or len(self.on.names) > 1}
        coming = sorted((t, n) for n, t in soon.items() if t is not None and 0 < t <= g["before"])
        alone = len(self.on.names) == 1
        if alone:
            n = self.on.names[0]
            stood = self.stands(n)
            s["stood"] = s.get("stood") or stood
            gone = n not in here or s["stood"] and not stood      # its moment is over: it walks on
            if ran < g["alone"][0] or not gone and ran < g["alone"][1]:
                return None
        elif ran < g["together"][0] and here:
            return None
        idle = alone and ran >= g["alone"][1] and not coming and len(here) < len(s["view"].names) and not any(self.at_it(n) and n not in s["done"] for n in soon)
        if over or not here or idle:
            self.segment, self.segment_at, self.subject = None, self.now, s["index"]
            return None
        fresh = [x for x in coming if x[1] not in s["done"]] or coming
        if not fresh and (alone or ran >= g["together"][1]):       # nobody about to begin: one who is at it
            fresh = [(0, n) for n in soon if self.at_it(n) and n not in s["done"]]
        if fresh:
            t, n = fresh[0]
            s["done"].add(n)
            s["stood"] = False
            return "cut", self.view("one", [n], "segment", "%s: %s" % (g["title"], "at the place in %.0f s" % t if t else "is at it")), "its moment comes" if t else "it is at it"
        if alone and len(here) == len(s["view"].names):
            return "cut", self.view(s["view"].layout, s["view"].names, "segment", g["title"]), "back to all of them"
        return None

    # visits
    def leave(self):
        f = self.visit
        f.left, f.stayed, f.began, self.visit, self.next = self.now, self.now - f.began, None, None, None

    def turn(self):
        """Goes to a focus, or leaves it."""
        f = self.visit
        if f and f.over(self.now):
            self.leave()
            return
        if f or not SETTINGS.get("focus"):
            return
        due = [f for f in self.focuses.values() if f.due(self.now) and (f.hot > self.now or not self.segment)]
        for f in sorted(due, key=lambda f: (f.hot <= self.now, f.left)):
            self.visit, f.began = f, self.now
            if self.views():
                self.back = "%s: %s" % (f.title, f.why if f.hot > self.now else "its turn again" if f.left > 0 else "it has begun")
                if self.segment:                           # something big does not wait for a segment to end
                    self.segment_at, self.segment = self.now, None
                self.next = None
                return
            self.visit, f.began = None, None               # nothing to see there now: the world goes on

    # while somebody else directs
    def look_on(self, names, fixed=()):
        """What is on air by another's choice: this counts it as shown and goes on from it when the seat is free.
        fixed: the switcher's sources that are no characters, as the studio."""
        self.set_piece = any(n in fixed for n in names)
        names = tuple(n for n in dict.fromkeys(names) if n in self.by)
        if self.visit:
            self.leave()
        self.segment, self.next = None, None
        if not names:
            self.on = None
        elif not self.on or self.on.names != names:
            layout = next((l for l in ("one", "split", "four", "five") if SETTINGS["places"].get(l) == len(names)), "one")
            self.cut(self.view(layout, names, "other", "the other one's choice"))

    def hints(self):
        """For the one who directs: who on air is over, and what this would show next, the best first. first: with every client
        on air nobody else can be loaded, so one of those alone comes before the rest."""
        full = bool(self.on) and len(self.on.names) >= SETTINGS["clients"]
        alone = self.views() if full else []
        v = [x for x in self.views(full) if not full or not set(x.names) <= set(self.on.names)][:SETTINGS.get("seat", {}).get("hints", 3)]
        return dict(first=dict(layout="one", names=alone[0].names, why="everybody else can only be loaded once fewer are on air") if alone else None,
                    at=round(self.now, 1), on=list(self.on.names) if self.on else [], over=self.spoiled() if self.on else "" if self.set_piece else "nobody is in the picture",
                    next=[dict(layout=SETTINGS.get("stage", {}).get("layouts", {}).get(x.kind + " " + x.layout) or SETTINGS.get("stage", {}).get("layouts", {}).get(x.layout, x.layout),
                               names=x.names, header=self.title(x), why=self.sentence(x)) for x in v],
                    focus=[dict(title=f.title, why=f.why, seconds=round(f.hot - self.now)) for f in self.focuses.values() if f.members and f.hot > self.now])

    # when
    def spoiled(self):
        """Somebody on air has fallen, gone or stopped: the reason, or nothing."""
        gone = [why for why in map(self.over, self.on.names) if why]
        first = self.over(self.on.names[0])
        if len(self.on.names) > 2 and (len(gone) * 2 < len(self.on.names) and not (first and self.on.kind == "team")):
            return ""                                      # one of four falls: the other three go on
        return first or (gone[0] if gone else "")

    def over(self, n):
        r = self.rows.get(n)
        if not r:
            return n + " is gone"
        if r.get("dead") == "yes" or r["health"] <= 1:
            return n + " has fallen"
        if self.worth(n) <= 5 and not (self.visit and n in self.visit.members):
            return n + " has nothing more to show"
        if self.quiet(r):
            return n + "'s match is over"
        return ""

    def step(self):
        """What to do now: ("prepare", View), ("cut", View, why the old one ended), or nothing."""
        if not self.on:
            v = self.views()
            return ("cut", v[0], "the first") if v else None
        self.turn()
        if self.visit and self.visit.lost is not None and set(self.on.names) & self.visit.members:
            return None                                    # all are down: no other of the dead, the visit ends by itself
        if not self.segment and not self.visit:
            self.segment = self.open_segment()
            if self.segment:
                return "prepare", self.segment["view"]
        if self.segment:
            does = self.in_segment()
            if self.segment:
                return does
        short, long = SETTINGS["seconds"][self.on.layout]
        if self.first and self.on.kind == "rare":
            short = max(short, cr.HOLD.get(self.rows.get(self.on.names[0], {}).get("show"), short))
        ran, lead, ends = self.now - self.since, SETTINGS["lead"], self.spoiled()
        away = self.visit and not set(self.on.names) & self.visit.members    # on the way there: its picture comes as soon as it is loaded
        if away and not ends and self.now - self.visit.began >= lead:
            ends = self.back
        if self.visit and not away and not ends and self.visit.finale(self.now) and self.on.layout == "one":
            return None                                    # the fall in full
        if ran < (SETTINGS["see"] if ends or away else short - lead):   # a fall is worth seeing, and several pictures take a while to read
            return None
        found = self.views()
        if not found:
            if self.visit and (ends or ran >= long):       # nothing more to see there
                self.leave()
            return None
        best = found[0]
        if self.next and self.holds(self.next):            # those loaded stay the next ones while what they show goes on
            again = self.view(self.next.layout, self.next.names, self.next.kind, self.next.why, self.next.roles, self.next.bonus)
            if ends or ran >= long - lead or best.kind != "rare" and again.value >= best.value - SETTINGS["weights"]["keep"]:
                best = again
        if ends or ran >= long and (not self.next or (best.layout, best.names) != (self.next.layout, self.next.names)):
            return "cut", best, ends or "it had its time"
        if not self.next or (best.layout, best.names) != (self.next.layout, self.next.names):
            self.next, self.ready = best, self.now + lead
            return "prepare", best
        self.next = best
        if self.now < max(self.ready, self.since + short):
            return None
        stays = self.view(self.on.layout, self.on.names, self.on.kind, "", bonus=self.on.bonus if len(self.on.names) > 1 else 0).value - SETTINGS["weights"]["tired"] * (ran - short)
        if ran >= long:
            return "cut", best, "it had its time"
        if best.value > stays:
            return "cut", best, "something better"

    def cut(self, v):
        if self.on:
            keep = 0.5 ** ((self.now - self.since) / (SETTINGS["memory"] / 2))
            for s in self.air:
                self.air[s] *= keep
            self.air[self.on.share] += self.now - self.since
            self.layouts[self.on.layout] = self.now
        if v.kind in ("breath", "rare"):
            self.breath = None
        if not self.here or self.here[0] not in v.scenes:
            self.here = v.scenes[0], self.now
        self.on, self.since, self.next = v, self.now, None
        for n in v.names:
            self.rank.shown[n] = self.now


# ---- the switcher ------------------------------------------------------------------------------------------------
class Switcher:
    """Lines over a socket, each answered by one line of JSON: how things stand after it. It never waits for a yes:
    what is refused is written down, and the show goes on."""
    def __init__(self, path):
        self.path, self.at, self.state = path, None, {}

    def say(self, line):
        for _ in range(2):                                 # a switcher started anew is spoken to anew
            try:
                if not self.at:
                    s = socket.socket(socket.AF_UNIX)
                    s.settimeout(2)
                    s.connect(self.path)
                    self.at = s.makefile("rw", encoding="utf8")
                    if line != "as director":
                        self.say("as director")
                self.at.write(line + "\n")
                self.at.flush()
                self.state = json.loads(self.at.readline())
                if self.state.get("error"):
                    print(time.strftime("%H:%M:%S"), line, "->", self.state["error"], flush=True)
                return self.state
            except (OSError, ValueError, AttributeError) as e:
                self.at, self.state = None, {"error": str(e)}
        print(time.strftime("%H:%M:%S"), line, "->", self.state["error"], flush=True)
        return self.state

    def status(self):
        """How it stands. The layouts there are, and how many places each has, are the switcher's word."""
        s = self.say("status")
        if isinstance(s.get("layouts"), dict):
            SETTINGS["places"].update({k: len(v) for k, v in s["layouts"].items() if isinstance(v, list)})
        return s

    def names(self):
        return [p["name"] for p in self.state.get("places") or () if p.get("name")]

    def held(self):
        """Somebody's click or order has the picture."""
        s = self.status()
        return not s["auto"] if isinstance(s.get("auto"), bool) else s.get("by") not in (None, "", "director")


class Seat:
    """Who directs. Without a pause file: this program, unless a click or an order has the picture. With one: whoever
    touches it, until so many seconds after the last time; a click on the page holds as long."""
    def __init__(self, switcher, pause=""):
        self.switcher, self.pause, self.mine, self.last, self.since, self.empty = switcher, pause, False, None, 0.0, 0

    def silent(self):
        """Seconds since the other one's last order."""
        try:
            return time.time() - os.stat(self.pause).st_mtime
        except OSError:
            return float("inf")

    def taken(self):
        return bool(self.pause) and self.silent() < SETTINGS.get("seat", {}).get("silence", 600)

    def look(self):
        """"mine", "taken", or "empty": taken, but nobody is in the picture at two looks in a row (after a restart)."""
        held, sw = self.switcher.held(), self.switcher
        if not self.pause:
            self.mine = not held
            return "mine" if self.mine else "taken"
        if sw.state.get("error") and "places" not in sw.state:    # no switcher there: nobody has a picture to give
            self.mine = False
            return "taken"
        self.empty = 0 if sw.names() or any(p.get("next") for p in sw.state.get("places") or ()) or sw.state.get("scene") else self.empty + 1
        what = sw.names() and (sw.state.get("layout"), sw.names())
        if what and what != self.last:                     # an order that touched no file, a click on the page: it holds as long. What stood there when we came, or is put back after a restart, is none
            self.since, self.last = time.time() if held and self.last else self.since, what
        if self.taken() or held and time.time() - self.since < SETTINGS.get("seat", {}).get("silence", 600):
            self.mine = False
            if self.empty > 1:
                sw.say("auto on")
                return "empty"
            return "taken"
        if held:
            sw.say("auto on")                              # its orders have ended: from here on the director's count again
        if not self.mine:
            print(time.strftime("%H:%M:%S"), "the seat is ours", flush=True)
        self.mine = True
        return "mine"


class Stage:
    """How a choice looks on air: which of the switcher's layouts it takes, the cut, and the words and frames of the
    page that lies over the picture. All by the settings (stage); without a page only layout and names are said."""
    def __init__(self, switcher, pages, seat=None):
        self.switcher, self.pages, self.at, self.cut_now, self.seat = switcher, pages, None, None, seat
        self.kept = self.asked = 0.0
        self.title = None                                  # what the page says over the picture
        self.line = self.said = None                       # the running line, and the one the page has

    def keep(self):
        """The page lies over the picture whoever directs: laid again when it is gone after a restart, and its running line kept fresh."""
        g, now = SETTINGS.get("stage", {}), time.time()
        if not self.pages or not g.get("page") or now - self.kept < g.get("keep", 5):
            return
        self.kept = now
        if g.get("text_command") and now - self.asked >= g.get("text_every", 60):
            self.asked = now
            try:                                           # read when it is done, so that no look waits for it
                self.asking = subprocess.Popen(g["text_command"], shell=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            except OSError as e:
                print(time.strftime("%H:%M:%S"), "the running line:", e, flush=True)
        if getattr(self, "asking", None) and self.asking.poll() is not None:
            self.line = "|".join(l.strip() for l in self.asking.stdout.read().splitlines() if l.strip()) or self.line
            self.asking = None
        text = self.line or g.get("text") or ""
        there = self.data(**({"text": text} if text and text != self.said else {}))
        if there is not None and g["page"] not in there.get("overlays", {g["page"]: 1}) or there and there.get("error"):
            if g.get("page_file"):
                by = g.get("by_other", "") if self.seat and not self.seat.mine else g.get("by", "")
                print(time.strftime("%H:%M:%S"), "the page is gone: laid again", flush=True)
                self.tell(do="overlay", name=g["page"], file=os.path.expanduser(g["page_file"]), place=[0, 0, 1, 1], json=dict(header=True, by=by, text=text))
        self.said = text

    def data(self, **what):
        name = SETTINGS.get("stage", {}).get("page")
        if self.pages and name:
            return self.tell(do="data", name=name, json=what)

    def renew(self, d):
        """What a focus has to say changes while its picture stands: the boss falls, and the title says so at once."""
        v = d.on
        if not v or not d.visit or not set(v.names) & d.visit.members or v.names[0] not in d.rows or v.kind == "other":
            return
        title = d.title(v)
        if title != self.title and not (self.seat and self.seat.pause and self.seat.taken()):
            self.title = title
            self.data(mode=title)

    def tell(self, **order):
        for _ in range(2):
            try:
                if not self.at:
                    c = socket.socket(socket.AF_UNIX)
                    c.settimeout(2)
                    c.connect(self.pages)
                    self.at = c.makefile("rw", encoding="utf8")
                self.at.write(json.dumps(order) + "\n")
                self.at.flush()
                got = json.loads(self.at.readline())
                if got.get("error"):
                    print(time.strftime("%H:%M:%S"), "the page:", got["error"], flush=True)
                return got
            except (OSError, ValueError, AttributeError) as e:
                self.at, why = None, e
        print(time.strftime("%H:%M:%S"), "the page:", why, flush=True)

    def layout(self, v):
        has, g = self.switcher.state.get("layouts") or {}, SETTINGS.get("stage", {}).get("layouts", {})
        return next((l for l in (g.get(v.kind + " " + v.layout), g.get(v.layout)) if l in has), v.layout)

    def show(self, v, d, big):
        g, sw = SETTINGS.get("stage", {}), self.switcher
        if self.seat and self.seat.pause and self.seat.taken() and not self.seat.empty > 1:    # the other one is back since the look: not a word more
            return False
        cut = g.get("great_cut") if big and g.get("great_cut") else "cut 0"
        if cut != self.cut_now:
            sw.say("transition " + cut)
            self.cut_now = cut
        if v.kind == "roll":
            if sw.state.get("layout") != "one":            # in a split each half would show the same one
                sw.say("layout one " + d.segment["roll"][0])
            sw.say("roll %g %s" % (d.segment["subject"]["roll"], " ".join(d.segment["roll"])))
            names = None
        else:
            layout, names = self.layout(v), list(v.names)
            sw.say("layout %s %s" % (layout, " ".join(names)))
        sw.say("why " + (d.sentence(v) if names else v.why))
        until = time.time() + 2.5                          # the words change with the picture: the switcher cuts at the latest after 2 s (latest_ms)
        while names and time.time() < until:
            s = sw.say("status")
            if not s.get("scene") and [p.get("name") for p in s.get("places") or ()] == names and not any(p.get("next") for p in s["places"]):
                break
            time.sleep(0.05)
        if cut != "cut 0":                                 # the switcher keeps it: whoever orders next gets a plain cut again
            sw.say("transition cut 0")
            self.cut_now = "cut 0"
        boxes = (sw.state.get("layouts") or {}).get(layout, []) if names else []
        self.title = d.title(v)
        self.data(mode=self.title, vs=d.against(v) and len(v.names) == 2, frames=[b for b in boxes if b[2] < 1 and b[3] < 1] if g.get("frames") else [], big="", header=True,
                  **({"by": g["by"]} if g.get("by") else {}))
        return True


def looks_of(path):
    """A file kept earlier, look by look; one still being written ends where it ends."""
    try:
        for line in gzip.open(path, "rt"):
            yield json.loads(line)
    except (EOFError, ValueError):
        pass


def walks(rows, names, wb):
    """How far each of these still has to walk (`wb ctl <name> status`): what tells the moment before a pick falls."""
    for r in rows:
        if r["character"] in names:
            try:
                out = subprocess.run([wb, "ctl", r["character"].lower(), "status"], capture_output=True, text=True, timeout=2).stdout
                m = re.search(r"^remaining_yards=([\d.]+)", out, re.M)
                r["yards_left"] = float(m[1]) if m else None
            except (OSError, subprocess.SubprocessError):
                pass


def bosses(rows, focuses, wb):
    """How much health the boss a focus fights has left (`wb ctl <name> near`), asked of one who fights it."""
    bosses_seen(rows)
    for f in focuses:
        r = next((r for r in rows if r["character"] in f.members and fighting(r) and on_boss(r)), None)
        try:
            out = r and subprocess.run([wb, "ctl", r["character"].lower(), "near", str(SETTINGS["reach"] + 20)], capture_output=True, text=True, timeout=2).stdout
            m = out and re.search(r"%016x\s+(.+?)\s+level \S+ hp (\d+)/(\d+)" % int(r["target"]), out)
            if m:
                r["boss_name"], r["boss_left"] = m[1].strip(), int(m[2]) / max(int(m[3]), 1)
        except (OSError, subprocess.SubprocessError):
            pass


def viewers(path):
    try:
        return int(open(path).read().split()[-1])
    except (OSError, ValueError, IndexError):
        return None


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--log", required=True); a.add_argument("--settings", default=os.path.join(HERE, "stream-director.json"))
    a.add_argument("--socket", default=""); a.add_argument("--minutes", type=float, default=0, help="0: until it is stopped")
    a.add_argument("--pages", default="", help="the socket of the pages over the picture (overlays.py)")
    a.add_argument("--pause", default="", help="the file that whoever else directs touches with every order")
    a.add_argument("--hints", default="", help="while somebody else directs, write here what this would do (JSON, replaced whole)")
    a.add_argument("--bosses", default=os.path.join(HERE, "..", "examples", "brains", "dungeon", "instances.lua"), help="our dungeon routes: they name the bosses")
    a.add_argument("--wb", default="build/wb"); a.add_argument("--maps", default=""); a.add_argument("--tuning", default="")
    a.add_argument("--events", default=""); a.add_argument("--viewers", default="", help="a file whose last word is the number of viewers")
    a.add_argument("--keep", default="", help="keep every look at the world in this .gz file"); a.add_argument("--replay", default="", help="go through such a file instead, at once")
    a = a.parse_args()
    cr.MAPS.update(cr.read_maps(a.maps))
    NAMED.update(route_bosses(a.bosses))
    read, tuned = read_settings(a.settings), cr.tune(a.tuning, None)
    d, switcher = Director(Places(os.path.dirname(a.maps))), Switcher(a.socket) if a.socket else None
    seat = Seat(switcher, a.pause) if switcher else None
    stage = Stage(switcher, a.pages, seat) if switcher else None
    start, looks = time.time(), 0
    kept = gzip.open(a.keep, "at", 4) if a.keep else None
    past = looks_of(a.replay) if a.replay else None

    def say(line):
        if switcher:
            switcher.say(line)

    def there(v):
        return d.visit and bool(set(v.names) & d.visit.members)

    with open(a.log, "a", buffering=1) as log:
        while not a.minutes or time.time() - start < a.minutes * 60:
            began = time.time()
            if past:
                look = next(past, None)
                if not look:
                    break
                began = look["at"]
            read, tuned = read_settings(a.settings, read), cr.tune(a.tuning, tuned)
            try:
                cr.SPIN = SETTINGS.get("spin", cr.SPIN)
                rows = cr.steady(look["rows"] if past else cr.discover(a.wb), told=lambda *_, **__: None)
            except Exception as e:                         # nothing here may end the show
                print(time.strftime("%H:%M:%S"), "no look at the world:", e, flush=True)
                rows = []
            if len(rows) >= 20:
                looks += 1
                said = {r["character"]: r.get("show") for r in rows}
                cr.announce(rows, a.events, began)
                if SETTINGS.get("focus"):                  # a gathering is a focus here, not a rare scene of each of its people
                    for r in rows:
                        if r.pop("event", None):
                            r["show"] = said[r["character"]]
                    try:
                        d.announce(json.load(open(a.events)), began)
                    except (OSError, ValueError, TypeError, AttributeError):
                        pass
                if not past:
                    bosses(rows, d.focuses.values(), a.wb)
                    walks(rows, d.watched(rows), a.wb)
                if kept:
                    kept.write(json.dumps(dict(at=began, rows=[{k: v for k, v in r.items() if k not in DULL} for r in rows])) + "\n")
                try:
                    d.learn(rows, began)
                    has = seat.look() if seat else "mine"
                    d.lost = set((switcher.state.get("lost") or {}) if switcher else ())
                    if seat and seat.empty > 1:
                        d.on = None
                    if stage:
                        stage.keep()
                    if has != "mine" and stage:
                        stage.cut_now = None               # whoever has the picture may have set another transition: ours is told anew
                    if has == "taken":
                        d.look_on(switcher.names(), switcher.state.get("fixed") or ())
                        if a.hints and looks > 4:
                            with open(a.hints + ".new", "w") as f:
                                json.dump(d.hints(), f)
                            os.replace(a.hints + ".new", a.hints)
                    elif seat and not d.on and switcher.names():    # just sat down: what stands there stands until something better is loaded
                        d.look_on(switcher.names())
                    if has != "taken" and (looks > 4 or seat and not switcher.names()):    # an empty picture does not wait for that    # four looks: before that nobody has a past
                        does = d.step()
                        if does and does[0] == "prepare":
                            if not seat or not seat.pause or not seat.taken():
                                say("prepare " + " ".join(does[1].names))
                        elif not does:
                            if stage:
                                stage.renew(d)
                        else:
                            old, v = d.on, does[1]
                            others = [dict(layout=o.layout, names=o.names, value=o.value, kind=o.kind) for o in d.views()[:4] if o.names != v.names]
                            line = json.dumps(dict(
                                at=round(began, 1), clock=time.strftime("%H:%M:%S", time.localtime(began)), layout=v.layout, names=v.names, kind=v.kind, why=v.why, sentence=d.sentence(v), title=d.title(v), focus=d.visit.title if there(v) else None, value=v.value,
                                loaded=bool(d.next and set(v.names) <= set(d.next.names) | set(old.names if old else ())),
                                share=v.share, before=does[2], lasted=round(began - d.since, 1) if old else None, viewers=viewers(a.viewers),
                                where=[d.places.name(d.rows[n]) for n in v.names], says=[d.says(n) for n in v.names], roles=v.roles,
                                worth=[round(d.worth(n)) for n in v.names], others=others))
                            if not stage or stage.show(v, d, does[2] == d.back and there(v)):
                                log.write(line + "\n")
                                d.cut(v)
                except Exception as e:
                    print(time.strftime("%H:%M:%S"), "a look went wrong:", type(e).__name__, e, "line", e.__traceback__.tb_next and e.__traceback__.tb_next.tb_lineno, flush=True)
            if not past:
                again = (SETTINGS["segments"] if d.segment else SETTINGS["focus"] if d.visit else SETTINGS)["again"]
                time.sleep(max(0.2, again - (time.time() - began)))
    if kept:
        kept.close()


if __name__ == "__main__":
    main()
