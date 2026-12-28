#!/usr/bin/env python3
"""Who is worth a camera right now, out of everybody.

Every few seconds this asks every running character for its public row
(`wb discover`), keeps a running picture of what each has done in the last
minute or so, and writes the show list the cameras choose from: a few names in
each airtime share, the busiest first to come in, those shown lately last.

A camera needs three quarters of a minute from choice to picture, so what
counts is action that goes on, not one blow. It chooses names only: it moves no
character and starts no camera.

  camera_rank.py <show.json> [--wb build/wb] [--every 4] [--hours 24]
                 [--program <folder with wanted.json>] [--while-unit <systemd unit>] [--dry <seconds>]
"""
import argparse, collections, glob, json, math, os, struct, subprocess, tempfile, time, zlib

# What each map is comes from the game's own table, Map.dbc (--maps), never from a list here: a list of three
# battlegrounds kept every match of a fourth off the air for days (26 Dec 2026). A map it does not know goes by
# what the character itself says of the scene. Whether a camera can draw a map is found out by trying (no_map).
MAPS = {}                                         # map -> 0 the world, 1 dungeon, 2 raid, 3 battleground, 4 arena
KINDS = {0: "Fights in the world", 1: "Dungeons", 2: "Raids", 3: "Battlegrounds", 4: "Battlegrounds"}
# "At work" is whatever else a policy announces and that is not rare (gathering, a craft, a drink in a tavern). It had
# to stand against everybody on the road and never won: of 14 who announced it in 40 s none was on offer (26 Dec).
# All below are first values: --tuning names a file of {"SHARES": {...}, "FLOOR": {...}, ...} that is read again
# whenever it changes, while this runs.
# Share: airtime weight, names on offer, at most so many of one party or match.
SHARES = {"Raids": (22, 8, 3), "Dungeons": (24, 9, 2), "Battlegrounds": (14, 6, 3),
          "Fights in the world": (20, 9, 2), "Out in the world": (14, 7, 1), "At work": (12, 6, 2)}
PAGE = ("Realm statistics", 6)                    # the statistics page's own share: no character in it
REST = {"Raids": 600, "Dungeons": 900, "Battlegrounds": 1500, "Fights in the world": 7200, "Out in the world": 7200, "At work": 1800}
PLACE_REST = 1500                                 # a place in the world, shown, is not looked for again so soon
HALF = 25.0                                       # seconds in which what was done counts half
OPENS, SHUT = 40, 1800                            # seconds a camera may take to open; how long one that never did is left alone
KEEP = 100                                        # seconds a name stays offered once chosen, while it is worth it
# The best who are not on offer yet, told as "soon": the stream keeps their last seconds ready, and a camera on one of
# them then airs 11 s sooner. Of 24 wishes on 26 Dec, 12 were ready with 0 more names, 16 with 30, 21 with 300.
SOON = 30
# About-turns in ten seconds, by a character's own count (about_turns_10s), from which nobody is shown: no viewer is
# to be made seasick. 26 Dec 2026: two gatherers turning to and fro did about 40; of 140 in play for a minute, a
# battleground among them, the highest was 8 and nine in ten stayed at 3 or less. One that does not count says nothing
# and is shown.
SPIN = 20
FLOOR = {"Raids": 30, "Dungeons": 16, "Battlegrounds": 34, "Fights in the world": 40, "Out in the world": 30, "At work": 30}


# What a policy can announce with wb.show, and what it is worth: a life's beginning and end before all else.
SHOWN = {"birth": 125, "farewell": 130, "fishing": 95, "mining": 80, "herbs": 80, "skinning": 70, "crafting": 70, "journey": 100, "event": 105, "feature": 110}
# Seconds one shot of these lasts, whatever else begins meanwhile. A kind that is not here gets the stream's own length.
HOLD = {"feature": 45}
# An announced event (see announce) comes before the ordinary shares once it is this many seconds since it was last on
# air, so that it is seen again and again and all else is too; "again" in its own entry says otherwise. So many of its
# people are on offer at a time: one for each of the stream's five cameras.
EVENT_AGAIN, EVENT_NAMES = 180, 5
# A segment: every so many seconds, for so many, nobody new is offered but one share's people, so that several of them
# come one after another. Single shots of 20 s, one in six of all takes on 27 Dec, were not noticed as anything of their
# own. Not without so many people for it, and what is rare still comes first. 0 seconds: none.
SEGMENT = {"At work": (1200, 200, 3)}
SHOWN_OTHER = 70                                  # anything else a policy announces: worth a look


def announced(kind):
    return SHOWN.get(kind, SHOWN_OTHER) if kind and isinstance(kind, str) and kind not in ("none", "no") else 0


def read_maps(path):
    """Map.dbc: number and kind of every map. Unreadable: nothing is known, and the characters' own word goes."""
    try:
        b = open(path, "rb").read()
        n, fields, size, _ = struct.unpack_from("<4I", b, 4)
        return {m: kind for m, _, kind in (struct.unpack_from("<3I", b, 20 + i * size) for i in range(n))} if b[:4] == b"WDBC" else {}
    except (OSError, struct.error):
        return {}


TUNABLE = ("SHARES", "PAGE", "REST", "PLACE_REST", "HALF", "OPENS", "SHUT", "KEEP", "SOON", "FLOOR", "SHOWN", "SHOWN_OTHER", "SEGMENT", "RARE", "HOLD", "SPIN", "EVENT_AGAIN", "EVENT_NAMES")


def tune(path, last):
    """Takes over what the file says, if it changed since `last`. A value of another shape is told and left out."""
    try:
        at = os.stat(path).st_mtime_ns if path else None
        if at is None or at == last:
            return last
        doc, here = json.load(open(path)), globals()
        good = lambda new, old: (isinstance(new, (int, float)) and not isinstance(new, bool) and new >= 0) if isinstance(old, (int, float)) else \
            isinstance(new, str) if isinstance(old, str) else \
            isinstance(new, list) and len(new) == len(old) and all(good(x, y) for x, y in zip(new, old)) if isinstance(old, tuple) else False
        for key, new in doc.items():
            old = here.get(key) if key in TUNABLE else None
            if isinstance(old, dict) and isinstance(new, dict):
                like = next(iter(old.values()))
                fits = {k: tuple(v) if isinstance(v, list) else v for k, v in new.items() if good(v, like) and (k in old or key in ("SHOWN", "HOLD"))}
                here[key] = {**old, **fits}
                ok = len(fits) == len(new)
            elif key == "RARE" and isinstance(new, list) and all(isinstance(x, str) for x in new):
                here[key], ok = tuple(new), True
            elif old is not None and good(new, old):
                here[key], ok = tuple(new) if isinstance(new, list) else new, True
            else:
                ok = False
            print(time.strftime("%H:%M:%S"), "tuned" if ok else "NOT all of it fits:", key, json.dumps(new)[:200], flush=True)
        return at
    except (OSError, ValueError, AttributeError) as e:
        print(time.strftime("%H:%M:%S"), "tuning not read:", e, flush=True)
        return at if "at" in dir() else last


class Seen:
    __slots__ = ("at", "pos", "map", "session", "dealt", "events", "fight", "blow", "move", "deaths", "death_at", "still")

    def __init__(self, r, now):
        self.at, self.pos, self.map, self.session = now, r["position"], r["map"], r["session"]
        self.dealt, self.events = number(r, "damage_done") + number(r, "healing_done"), number(r, "seen_combat_events")
        self.fight = 1.0 if r.get("in_combat") == "yes" else 0.0
        self.blow = self.move = 0.0
        self.deaths, self.death_at, self.still = number(r, "seen_player_deaths"), -1e9, now


def number(r, key):
    v = r.get(key)
    return v if type(v) in (int, float) else 0


def usable(r):
    p = r.get("position")
    return (r.get("state") == "in_world" and r.get("spectate_available") == "yes" and r.get("scene") and r.get("guid")
            and type(r.get("map")) is int and isinstance(p, list) and len(p) == 3 and "health" in r and str(r.get("character", "")).isalpha())


def steady(rows, told=print):
    """The rows without those turning to and fro, each of whom is named."""
    out = []
    for r in rows:
        n = r.get("about_turns_10s")
        if isinstance(n, (int, float)) and not isinstance(n, bool) and n >= SPIN:
            told(time.strftime("%H:%M:%S"), "not shown, turning about:", r.get("character"), int(n), "in 10 s", flush=True)
        else:
            out.append(r)
    return out


def share_of(r):
    kind = MAPS.get(r["map"], {"battleground": 3, "instance": 1, "dungeon": 1, "raid": 2}.get(r.get("scene_kind"), 0))
    return KINDS.get(kind, KINDS[0])


def place(r):
    return r["map"], round(r["position"][0] / 700), round(r["position"][1] / 700)


class Rank:
    def __init__(self):
        self.seen, self.chosen, self.shown, self.places = {}, {}, {}, {}
        self.asked, self.no_name, self.no_map = {}, {}, {}   # asked for and never opened: left alone for a while
        self.filmed = set()
        self.events = {}                          # announced event -> when it was last on air or being prepared

    def learn(self, rows, now):
        for r in rows:
            n = r["character"]
            s = self.seen.get(n)
            if s is None or s.session != r["session"] or s.map != r["map"]:
                self.seen[n] = Seen(r, now)
                continue
            dt = max(now - s.at, 0.5)
            old = 0.5 ** (dt / HALF)
            walked = math.dist(s.pos[:2], r["position"][:2])
            dealt = number(r, "damage_done") + number(r, "healing_done")
            events = number(r, "seen_combat_events")
            fighting = r.get("in_combat") == "yes" or 0 <= r.get("combat_ago_ms", -1) <= 5000
            s.fight = s.fight * old + (1 - old) * fighting
            s.blow = s.blow * old + (1 - old) * (min(max(events - s.events, 0) / dt, 12) / 12 if fighting else 0)
            s.move = s.move * old + (1 - old) * (2 < walked / dt < 60)
            if walked > 1.5 or fighting:
                s.still = now
            deaths = number(r, "seen_player_deaths")
            if deaths > s.deaths:
                s.death_at = now
            s.at, s.pos, s.dealt, s.events, s.deaths = now, r["position"], dealt, events, deaths
        if len(self.seen) > 6000:
            self.seen = {n: s for n, s in self.seen.items() if now - s.at < 600}

    def worth(self, r, now):
        """0 to about 130, and the share it is for. What goes on leads; one who stands about is worth nothing."""
        s, share = self.seen[r["character"]], share_of(r)
        if self.no_name.get(r["character"], 0) > now or self.no_map.get(r["map"], (0, 0))[1] > now \
                or r["character"].lower() in self.filmed:
            return 0, share
        if share is None or r.get("dead") == "yes" or r.get("ghost") == "yes" or r["health"] <= 1:
            return 0, share
        fighting = r.get("in_combat") == "yes"
        if r.get("show") == "feature":
            return announced("feature"), share             # a person asked for this one: in a dungeon and in a fight too
        if r.get("event"):
            return announced("event"), "Out in the world"  # fighting or standing: it is what they came for
        score = 55 * s.fight + 30 * s.blow + 12 * fighting + 14 * s.move
        if now - s.death_at < 45:
            score += 12                                    # somebody fell near by: it is a real one
        if number(r, "boss") > 0:
            score += 25
        if share == "Fights in the world":
            score += min(number(r, "players_in_view"), 6) * 3 if s.fight > 0.2 else 0
            if s.fight < 0.35:                             # no fight: one on the way, seeing the land
                share, score = "Out in the world", 60 * s.move + min(number(r, "units_in_view") + 2 * number(r, "players_in_view"), 25)
        if announced(r.get("show")) and not fighting and share in ("Fights in the world", "Out in the world"):
            return announced(r["show"]), "Out in the world" if r["show"] in RARE else "At work"    # its policy says ahead of time what is about to happen (wb.show)
        if r.get("fishing") == "yes" and not fighting and share in ("Fights in the world", "Out in the world"):
            return 95, "Out in the world"                  # the owner's wish: a line in the water is worth watching, standing still or not
        if r.get("bg_queue") in ("queued", "invited") and not fighting and s.move < 0.3 or now - s.still > 20:
            score = min(score, 5)
        return score, share

    def on_program(self, names, rows, now):
        """Who is on air or being prepared: a turn taken."""
        self.asked = {n: t for n, t in self.asked.items() if n in names}
        for r in rows:
            if str(r["guid"]) in names:
                self.shown[r["character"]] = now
                if r.get("event"):
                    self.events[r["event"]] = now
                if number(r, "spectate_subscribers") > 0:
                    self.asked[str(r["guid"])] = now           # it opens
                    self.no_map.pop(r["map"], None)
                elif now - self.asked.setdefault(str(r["guid"]), now) > OPENS and self.no_name.get(r["character"], 0) < now:
                    m, others = r["map"], self.no_map.get(r["map"], (set(), 0))[0] | {r["character"]}
                    self.no_name[r["character"]] = now + SHUT
                    self.no_map[m] = others, now + SHUT if len(others) > 1 else 0
                    print(time.strftime("%H:%M:%S"), "no camera opens on", r["character"], "map", m,
                          "- the map is left alone" if len(others) > 1 else "", flush=True)
                if share_of(r) == "Fights in the world":
                    self.places[place(r)] = now

    def guests(self, rows, now):
        """Of each event's people the few on offer: who fights first, then who was not on air for longest."""
        at = collections.defaultdict(list)
        for r in rows:
            if r.get("event") and self.worth(r, now)[0] > 0:
                n = r["character"]
                at[r["event"]].append((-round(4 * self.seen[n].fight), self.shown.get(n, 0), zlib.crc32(n.encode()), n))
        return {row[-1] for people in at.values() for row in sorted(people)[:int(EVENT_NAMES)]}

    def choose(self, rows, now, held=()):
        pool = collections.defaultdict(list)
        by = {}
        guests = self.guests(rows, now)
        for r in rows:
            score, share = self.worth(r, now)
            n = r["character"]
            if r.get("event") and n not in guests and n not in held:
                score = 0                                  # a hundred at a party do not fill every share
            by[n] = r, score, share
            if share is None or score < FLOOR[share] or n in held:
                continue
            ago = now - self.shown.get(n, -1e9)
            if ago < REST[share] and n not in self.chosen:
                score -= 60 * (1 - ago / REST[share])
            if share in ("Fights in the world", "Out in the world") and n not in self.chosen:
                there = now - self.places.get(place(r), -1e9)
                if there < PLACE_REST:
                    score -= 35 * (1 - there / PLACE_REST)
            score += zlib.crc32(b"%d%s" % (now // 600, n.encode())) % 13   # equals take turns, not the alphabet
            pool[share].append((score, n))
        lists, chosen = {}, {}
        for share, (_, most, each) in SHARES.items():
            crowd, take = collections.Counter(), []

            def add(n, since):
                r = by[n][0]
                key = r["scene"] if share not in ("Out in the world", "At work") else place(r) if share != "At work" else r.get("show")
                if len(take) < most and crowd[key] < each and n not in chosen:
                    crowd[key] += 1
                    take.append(n)
                    chosen[n] = since
            for n in held:                                 # on air or half prepared: never pulled away for a better one
                if n in by and by[n][1] > 5 and (by[n][2] == share or self.chosen.get(n, (0, None))[1] == share):
                    add(n, self.chosen.get(n, (now, share)))
            scored = sorted(pool[share], reverse=True)
            for score, n in scored:
                since = self.chosen.get(n)
                if since and since[1] == share and now - since[0] < KEEP and n not in take and now - self.shown.get(n, -1e9) > 60:
                    add(n, since)
            for score, n in scored:
                if n not in take and score > 0:
                    add(n, (now, share))
            lists[share] = take
        self.chosen = chosen
        self.soon = [n for _, n in sorted((x for p in pool.values() for x in p if x[1] not in chosen), reverse=True)[:int(SOON)]]
        return lists, by


# Scenes too rare to wait for their share's turn, the most pressing first: until one who has not been shown
# yet has a camera, nobody new is offered but these. Each scene jumps the queue once; how often is in the log.
RARE = ("farewell", "birth", "feature", "event", "fishing", "journey")


def scenes(rows, since, now):
    """When each one's announced scene began, by name: `since` as it was a round ago, None at the first. A new
    trip to the water is a new scene. One who did not answer this time keeps what was known."""
    out = dict(since or {})
    for r in rows:
        n, kind = r["character"], r.get("show")
        if kind not in RARE:
            out.pop(n, None)
        elif n not in out or out[n][0] != kind:
            out[n] = (kind, 0 if since is None else now)      # on already as this program began: not new
    return out


def rare(by, shown, since={}, events={}, now=0):
    """The names of what is rare, on now, and not shown since it began; the most pressing kind only. An announced
    event is one scene for all its people, and is due again after a while: `events` tells when each was on last."""
    def due(n, r, kind):
        if r.get("event"):
            return r["event"] not in events or now - events[r["event"]] >= r.get("event_again", EVENT_AGAIN)
        return n not in shown or shown[n] < since.get(n, (kind, 0))[1]
    for kind in RARE:
        fresh = [n for n, (r, score, share) in by.items() if r.get("show") == kind and score >= announced(kind) and due(n, r, kind)]
        if fresh:
            return fresh
    return []


def segment(lists, now):
    """The share whose segment is on now, or None."""
    for share, (every, lasts, least) in SEGMENT.items():
        if every > 0 and now % every < lasts and len(lists.get(share, ())) >= least:
            return share
    return None


def show(lists, first=(), held=(), by=None, soon=(), only=None):
    """The list the stream reads. What is rare has a share of its own, which the stream lets in level with the one
    that has waited longest; who has a camera for it keeps that place until the camera moves on."""
    rows = [dict(name=s, weight=SHARES[s][0], names=lists.get(s, [])) for s in SHARES]
    if only and not first:
        for r in rows:
            if r["name"] != only:
                r["names"] = [n for n in r["names"] if n in held]
    special = list(first) + [n for n in held if n not in first and by and n in by and by[n][0].get("show") in RARE]
    if special:
        for r in rows:
            r["names"] = [n for n in r["names"] if n not in special and (n in held or not first)]
        hold = {n: HOLD[by[n][0]["show"]] for n in special if by and n in by and HOLD.get(by[n][0].get("show"))}
        rows.insert(0, dict(name="Rare moments", weight=SHARES["Out in the world"][0], names=special, **({"hold": hold} if hold else {})))
    return dict(shares=rows + [dict(name=PAGE[0], weight=PAGE[1], names=[])], soon=list(soon))


def write(path, doc):
    text = json.dumps(doc, indent=1)
    try:
        if open(path).read() == text:
            return
    except OSError:
        pass
    with tempfile.NamedTemporaryFile("w", dir=os.path.dirname(os.path.abspath(path)), delete=False) as f:
        f.write(text)
    os.chmod(f.name, 0o644)
    os.replace(f.name, path)


def discover(wb):
    out = subprocess.run([wb, "discover"], capture_output=True, text=True, timeout=15).stdout
    rows = []
    for line in out.splitlines():
        try:
            r = json.loads(line)
        except ValueError:
            continue                                       # one odd row costs only itself
        if isinstance(r, dict) and usable(r):
            rows.append(r)
    return rows


def announce(rows, path, now, told=set()):
    """What a person announces, as a policy does with wb.show: a file of {name: {"show": kind, "from": s, "until": s}}
    (unix seconds). For what no policy can know of itself: a road nobody of ours has walked before. Of this
    and what the character's own policy says the stronger counts: a wish to see somebody who had an unlucky turn
    already is a new scene.

    An entry with a place, people or both is an event under a name of its own:
      {"New Year party": {"from": s, "until": s, "place": {"map": 0, "x": -13204, "y": 272, "yards": 80},
                          "who": ["Ann", "Bob"], "again": 180}}
    A place alone means everybody who is there, people alone wherever they are, both those people once they are there.
    "again" is optional: seconds from one turn on air to the next.
    A missing file changes nothing. An odd entry costs only itself and is told once."""
    try:
        with open(path) as f:
            notes = json.load(f)
        entries = list(notes.items())
    except (OSError, ValueError, AttributeError):
        return
    here = {r["character"]: r for r in rows}
    for name, note in entries:
        try:
            if not float(note.get("from", 0)) <= now < float(note.get("until", 0)):
                continue
            if "place" not in note and "who" not in note:
                found, kind, extra = [here[name]] if name in here else [], note.get("show"), {}
            else:
                found, kind, extra = rows, "event", {"event": name}
                if "again" in note:
                    extra["event_again"] = float(note["again"])
                if "who" in note:
                    if not isinstance(note["who"], list):
                        raise ValueError("who is a list of names")
                    found = [here[n] for n in note["who"] if n in here]
                if "place" in note:
                    m, x, y, yards = (note["place"][k] for k in ("map", "x", "y", "yards"))
                    found = [r for r in found if r["map"] == m and math.dist(r["position"][:2], (x, y)) <= yards]
            for r in found:
                if announced(kind) > announced(r.get("show")):
                    r.update(extra, show=kind)
        except (ValueError, TypeError, AttributeError, KeyError) as e:
            if (name, str(e)) not in told:
                told.add((name, str(e)))
                print(time.strftime("%H:%M:%S"), "announcement not read:", name, type(e).__name__, e, flush=True)


def filmed(pattern, now):
    """Names whose own recording is being written: a camera of an older build does not open on them."""
    out = set()
    for f in glob.glob(pattern) if pattern else ():
        try:
            if now - os.stat(f).st_mtime < 40:
                out.add(os.path.basename(f).split(".")[0].lower())
        except OSError:
            pass
    return out


def requested(folder):
    try:
        doc = json.load(open(os.path.join(folder, "wanted.json")))
        return [str(v.get("camera")) for v in doc["slots"].values() if v.get("producer") == "wow"]
    except (OSError, ValueError, KeyError, AttributeError, TypeError):
        return []


def main():
    a = argparse.ArgumentParser()
    a.add_argument("show"); a.add_argument("--wb", default="build/wb"); a.add_argument("--every", type=float, default=4)
    a.add_argument("--hours", type=float, default=24); a.add_argument("--program", default=""); a.add_argument("--while-unit", default="")
    a.add_argument("--filmed", default="", help="recordings (a glob, name.spc): those being written are left alone")
    a.add_argument("--events", default="", help="what a person announces (see announce)")
    a.add_argument("--dry", type=float, default=0); a.add_argument("--memory", default="")
    a.add_argument("--maps", default="", help="the client's Map.dbc"); a.add_argument("--tuning", default="", help="a file of priorities, read again when it changes")
    a = a.parse_args()
    MAPS.update(read_maps(a.maps))
    tuned = tune(a.tuning, None)
    rank, start, told, away = Rank(), time.time(), 0, 0
    jumped, since, segment_on = [], None, None
    if a.memory:                                           # who was shown outlives a restart of this program
        try:
            kept = json.load(open(a.memory))
            rank.shown = {str(k): float(v) for k, v in kept.items()}
        except (OSError, ValueError, TypeError, AttributeError):
            pass
    while time.time() - start < (a.dry or a.hours * 3600):
        began = time.time()
        tuned = tune(a.tuning, tuned)
        try:
            rows = steady(discover(a.wb))
        except (OSError, subprocess.SubprocessError):
            rows = []
        if len(rows) >= 20:                                # a failed scan changes nothing
            announce(rows, a.events, began)
            rank.filmed = filmed(a.filmed, began)
            rank.learn(rows, began)
            since = scenes(rows, since, began)
            air = requested(a.program) if a.program else []
            rank.on_program(air, rows, began)
            held = [r["character"] for r in rows if str(r["guid"]) in air]
            lists, by = rank.choose(rows, began, held)
            if began - start > 12 and any(lists.values()):
                if not a.dry:
                    first = rare(by, rank.shown, since, rank.events, began)
                    if first and first != jumped:
                        print(time.strftime("%H:%M:%S"), "before all others:", by[first[0]][0]["show"], *first, flush=True)
                    jumped = first
                    only = segment(lists, began)
                    if only != segment_on:
                        print(time.strftime("%H:%M:%S"), "segment:", only or "over", *lists.get(only, ()), flush=True)
                    segment_on = only
                    write(a.show, show(lists, first, held, by, rank.soon, only))
                if began - told > 60:
                    told = began
                    print(time.strftime("%H:%M:%S"), len(rows), "asked in %.1f s;" % (time.time() - began),
                          "; ".join(s + ": " + " ".join("%s %d" % (n, by[n][1]) for n in names) for s, names in lists.items()), flush=True)
                    if a.memory and not a.dry:
                        rank.shown = {n: t for n, t in rank.shown.items() if began - t < 7200}
                        write(a.memory, rank.shown)
        if a.while_unit:                                   # ends with the broadcast, half an hour after it at most
            on = subprocess.run(["systemctl", "--user", "is-active", "--quiet", a.while_unit]).returncode == 0
            away = 0 if on else away + a.every
            if away > 1800:
                break
        time.sleep(max(0.5, a.every - (time.time() - began)))


if __name__ == "__main__":
    main()
