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


def on_boss(r):
    """The boss it fights: `boss` is one in sight, a practice dummy or a king in his hall too, so it must be the target."""
    t = int(cr.number(r, "target"))
    return (t >> 24) & 0xFFFFFF if t >> 48 and (t >> 24) & 0xFFFFFF == cr.number(r, "boss") and cr.number(r, "boss") > 0 else 0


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


# ---- the choice --------------------------------------------------------------------------------------------------
View = collections.namedtuple("View", "layout names value why roles scenes share kind bonus")


def scene_of(r):
    """What counts as the same place: a match, a dungeon group, or a piece of the world."""
    return r["scene"] if cr.share_of(r) not in ("Fights in the world", "Out in the world") else str(cr.place(r))


class Director:
    def __init__(self, places):
        self.places, self.deeds, self.rank = places, Deeds(), cr.Rank()
        self.on = None                                     # the View on air
        self.since = self.look = 0.0
        self.next = None
        self.layouts, self.scenes = {}, {}                 # when each was last on air
        self.air = collections.Counter()                   # share -> seconds, fading
        self.began, self.breath, self.big = {}, None, None
        self.segment, self.segment_at, self.subject = None, None, -1    # the one running, when the last ended, which subject it had
        self.stay = {}                                     # scene -> on air since

    # what is there
    def learn(self, rows, now):
        self.now = now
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

    def alive(self, n):
        r = self.rows.get(n)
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

    def left(self, n):
        return self.rows[n]["health"] / max(cr.number(self.rows[n], "max_health"), 1)

    def cast(self, f, many, first=None):
        """The people of one fight worth seeing: who holds, who mends, who is about to fall, who strikes hardest."""
        names = [n for n in f.rows if self.alive(n)]
        out, roles = [], {}

        def take(n, role):
            if n and n not in out and len(out) < many:
                out.append(n)
                roles[n] = role
        best = lambda key: max((n for n in names if n not in out), key=key, default=None)
        took = best(lambda n: self.deeds.of(n)[2])
        if took and self.deeds.of(took)[2] > 0:
            take(took, "holds it, takes %d a second" % self.deeds.of(took)[2])
        mends = best(lambda n: self.deeds.of(n)[1])
        if mends and self.deeds.of(mends)[1] > self.deeds.of(mends)[0]:
            take(mends, "mends, %d a second" % self.deeds.of(mends)[1])
        low = min((n for n in names if n not in out), key=self.left, default=None)
        if low and self.left(low) < 1:
            take(low, "the worst hurt, %d%% left" % (100 * self.left(low)))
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
        for n in set(names) - set(self.on.names if self.on else ()):    # who was on not long ago rests, as in the ranking
            value -= w["same_face"] * self.tired(n) / len(names)
        if any(on_boss(self.rows[n]) for n in names):
            value += w["boss"]
        return View(layout, tuple(names), round(value, 1), why, roles or {}, tuple(scenes), share, kind, bonus)

    def views(self):
        """Everything that could be shown next."""
        w, room, out = SETTINGS["weights"], SETTINGS["places"], []
        now = set(self.on.names) if self.on else set()
        offered = [n for names in self.lists.values() for n in names if self.alive(n)]
        special = [n for n in self.first if self.alive(n)]
        for n in special:
            out.append(self.view("one", [n], "rare", "rare, and not yet shown", bonus=w["breath"] * (1 - self.tired(n))))
        ranked = sorted(filter(self.busy, offered), key=lambda n: -self.worth(n))
        several = self.on and self.on.layout in ("four", "five", "split") and len(self.on.names) > 1
        for n in ranked:                                   # one
            if self.on and self.on.names == (n,):
                continue
            r, bonus, why = self.rows[n], 0.0, "the best of " + self.by[n][2]
            if several and n in now and (n in self.fights or self.at(r)):    # not into one who is only walking by now
                bonus, why = w["into"], "into the best of what was just seen together"
            quiet = not self.fights.get(n)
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
            elif len(f.sides) == 1 and f.boss:             # companions side by side give the same picture twice: only at a boss does each show another part
                for layout in ("four", "split"):
                    names, roles = self.cast(f, room[layout])
                    if len(names) == room[layout] and (layout == "four" or len(f.rows) < room["four"]):
                        out.append(self.view(layout, names, "team", "one fight, several of its people", roles, w["team"] + closer))
        apart, seen, shares = [], set(), collections.Counter()
        for n in sorted(ranked, key=lambda n: w["same_face"] * self.tired(n) - self.worth(n)):    # good things in several places at once
            s = scene_of(self.rows[n])
            if n not in self.fights and not self.at(self.rows[n]) or s in seen or shares[self.by[n][2]] >= 2 or self.fade(self.rank.shown.get(n)) > 0:
                continue
            seen.add(s)
            shares[self.by[n][2]] += 1
            apart.append(n)
        for layout in ("five", "four"):
            if len(apart) >= room[layout]:
                out.append(self.view(layout, apart[:room[layout]], "around", "so much at once, each in another place", bonus=w["around"]))
        if self.on and self.on.layout == "one" and self.now - self.since >= SETTINGS["running"] and self.alive(self.on.names[0]):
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
        free = SETTINGS["clients"] - len(now)              # who is not loaded can only come on a client that is not on air
        def again(v):                                      # the same people, or others of the same fight in the same layout: no cut worth making
            on = self.on
            return on and v.layout == on.layout and v.kind != "swap" and (set(v.names) & now if len(v.names) > 1 else v.names == on.names)
        return sorted((v for v in out if len(set(v.names) - now) <= free and not again(v)),
                      key=lambda v: -v.value)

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

    # when
    def spoiled(self):
        """Somebody on air has fallen, gone or stopped: the reason, or nothing."""
        for n in self.on.names:
            r = self.rows.get(n)
            if not r:
                return n + " is gone"
            if r.get("dead") == "yes" or r["health"] <= 1:
                return n + " has fallen"
            if self.worth(n) <= 5:
                return n + " has nothing more to show"
            if self.quiet(r):
                return n + "'s match is over"
        return ""

    def step(self):
        """What to do now: ("prepare", View), ("cut", View, why the old one ended), or nothing."""
        if not self.on:
            v = self.views()
            return ("cut", v[0], "the first") if v else None
        if not self.segment:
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
        if ran < (SETTINGS["see"] if ends else short - lead):   # a fall is worth seeing, and several pictures take a while to read
            return None
        found = self.views()
        if not found:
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

    def held(self):
        """Somebody's click or order has the picture. The layouts there are, and how many places each has, are its word."""
        s = self.say("status")
        if isinstance(s.get("layouts"), dict):
            SETTINGS["places"].update({k: len(v) for k, v in s["layouts"].items() if isinstance(v, list)})
        return s.get("by") not in (None, "", "director")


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


def viewers(path):
    try:
        return int(open(path).read().split()[-1])
    except (OSError, ValueError, IndexError):
        return None


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--log", required=True); a.add_argument("--settings", default=os.path.join(HERE, "stream-director.json"))
    a.add_argument("--socket", default=""); a.add_argument("--minutes", type=float, default=0, help="0: until it is stopped")
    a.add_argument("--wb", default="build/wb"); a.add_argument("--maps", default=""); a.add_argument("--tuning", default="")
    a.add_argument("--events", default=""); a.add_argument("--viewers", default="", help="a file whose last word is the number of viewers")
    a.add_argument("--keep", default="", help="keep every look at the world in this .gz file"); a.add_argument("--replay", default="", help="go through such a file instead, at once")
    a = a.parse_args()
    cr.MAPS.update(cr.read_maps(a.maps))
    read, tuned = read_settings(a.settings), cr.tune(a.tuning, None)
    d, switcher = Director(Places(os.path.dirname(a.maps))), Switcher(a.socket) if a.socket else None
    start, looks = time.time(), 0
    kept = gzip.open(a.keep, "at", 4) if a.keep else None
    past = looks_of(a.replay) if a.replay else None

    def say(line):
        if switcher:
            switcher.say(line)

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
                rows = look["rows"] if past else cr.steady(cr.discover(a.wb), told=lambda *_, **__: None)
            except Exception as e:                         # nothing here may end the show
                print(time.strftime("%H:%M:%S"), "no look at the world:", e, flush=True)
                rows = []
            if len(rows) >= 20:
                looks += 1
                cr.announce(rows, a.events, began)
                if not past:
                    walks(rows, d.watched(rows), a.wb)
                if kept:
                    kept.write(json.dumps(dict(at=began, rows=[{k: v for k, v in r.items() if k not in DULL} for r in rows])) + "\n")
                try:
                    d.learn(rows, began)
                    if looks > 4 and not (switcher and switcher.held()):    # four looks: before that nobody has a past
                        had = d.segment
                        does = d.step()
                        if had and not d.segment:
                            say("caption")
                        if does and does[0] == "prepare":
                            say("prepare " + " ".join(does[1].names))
                        elif does:
                            old, v = d.on, does[1]
                            others = [dict(layout=o.layout, names=o.names, value=o.value, kind=o.kind) for o in d.views()[:4] if o.names != v.names]
                            log.write(json.dumps(dict(
                                at=round(began, 1), clock=time.strftime("%H:%M:%S", time.localtime(began)), layout=v.layout, names=v.names, kind=v.kind, why=v.why, sentence=d.sentence(v), value=v.value,
                                loaded=bool(d.next and set(v.names) <= set(d.next.names) | set(old.names if old else ())),
                                share=v.share, before=does[2], lasted=round(began - d.since, 1) if old else None, viewers=viewers(a.viewers),
                                where=[d.places.name(d.rows[n]) for n in v.names], says=[d.says(n) for n in v.names], roles=v.roles,
                                worth=[round(d.worth(n)) for n in v.names], others=others)) + "\n")
                            d.cut(v)
                            say("layout %s %s" % (v.layout, " ".join(v.names)))
                            say("why " + d.sentence(v))
                            if v.kind == "segment":
                                say("caption " + (d.segment["subject"]["title"] if len(v.names) > 1 else d.sentence(v)))
                except Exception as e:
                    print(time.strftime("%H:%M:%S"), "a look went wrong:", type(e).__name__, e, "line", e.__traceback__.tb_next and e.__traceback__.tb_next.tb_lineno, flush=True)
            if not past:
                again = (SETTINGS["segments"] if d.segment else SETTINGS)["again"]
                time.sleep(max(0.2, again - (time.time() - began)))
    if kept:
        kept.close()


if __name__ == "__main__":
    main()
