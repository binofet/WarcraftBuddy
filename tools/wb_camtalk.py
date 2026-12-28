#!/usr/bin/env python3
"""wb_camtalk: whoever has the camera talks.

Follows the stream's camera slots (one small state file each: who the camera is
on) and lets that character talk while its picture is open: alone, thinking
aloud in /say; with its party about, party chat and an answer or two; in a
battleground, that chat. When the camera leaves, it falls silent.

Talk only, as in wb_banter.py, whose model call rules it shares: the model gets
no tools; this program sends a character nothing but the reads in READS and the
words in SPEAK; a slow model means silence and play never waits on it. Whispers
never reach a prompt, and real players are never named in one.

What is told as fact is read from the client (`obs`, `near`, `quests`, `loots`,
`outdoors`) and from the life record kept by world/lineage.lua. Moods, jokes,
opinions and dreams are the speaker's own. Each has a steady voice drawn from
its guid, race and class. One newly born, or at its farewell (lives.jsonl), speaks of that.

    tools/wb_camtalk.py camtalk.json           # talk
    tools/wb_camtalk.py camtalk.json --dry     # ask the model, print the lines, say nothing in the game

camtalk.json (keep it under local/: it names endpoints and paths):
    { "endpoint": "http://127.0.0.1:8000/v1", "model": "some-model", "wb": "build/wb", "home": "local/camtalk",
      "slots": { "A": ".../camera-live-WB_A.json", "B": ".../camera-live-WB_B.json" },        (or, of the switcher: ".../on-air.json#WB_A")
      "dbc": ".../dbc", "kept": ".../kept", "lives": ".../lives.jsonl (births and farewells; without it, where the client writes it)",
      "leave_out": ["Names", "never", "spoken", "for"], "never_say": ["words"],
      "until": "2026-12-26 23:59" }

The switch: while <home>/off exists nobody talks; <home>/<name, lower case>.off silences one.
Standard library only.
"""
import collections, json, os, random, re, struct, subprocess, sys, threading, time, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from wb_banter import ARMOUR, BANNED, REFUSAL, RESERVED, similar   # noqa: E402

READS = ('status', 'obs', 'near', 'quests', 'loots', 'outdoors', 'group')
SPEAK = ('say', 'party', 'bgsay')        # never "raid": that verb turns a party into a raid
WORLD, BATTLEGROUND, ARENA = 0, 3, 4       # Map.dbc, the kind of a map; 1 and 2 are dungeons, for five and for many
TRAM = 369                                # of the world's kind there, though it is a tunnel with nothing above it

# --- a voice, steady for life: one from each, drawn from the guid ----------
RACE = {
    'human': 'A human: practical, thinks of farms, bread and what things cost.',
    'dwarf': 'A dwarf: hearty and stubborn, fond of ale, stone and complaint. No written accent.',
    'gnome': 'A gnome: quick, curious, sure that everything could be improved with a spring in it.',
    'night elf': 'A night elf: very old, patient, faintly amused by the young and by hurry.',
    'draenei': 'A draenei: courteous, hopeful, a stranger here who finds small things wonderful.',
    'orc': 'An orc: direct, proud of honest work, embarrassed by comfort.',
    'troll': 'A troll: easy, superstitious, laughs at danger. No written accent.',
    'tauren': 'A tauren: gentle and slow to speak, notices weather, grass and the size of doorways.',
    'undead': 'An undead: dry about being dead, misses taste and sleep, keeps an eye on loose joints.',
    'blood elf': 'A blood elf: elegant, particular, offended by mud.',
}
CLASS = {
    'warrior': 'Solves things by walking up to them.', 'paladin': 'Means well, and says so.', 'hunter': 'Watches tracks and talks to animals as equals.',
    'rogue': 'Notices pockets, exits and who is not looking.', 'priest': 'Worries about everybody, then about the worrying.', 'shaman': 'Asks the elements for their opinion.',
    'mage': 'Finds most problems beneath a trained mind.', 'warlock': 'On good terms with bad company.', 'druid': 'Has been a bear and thinks it clears the head.',
    'death knight': 'Grim, and a little funny about it without meaning to be.',
}
MANNER = ('Speaks in short flat sentences.', 'Asks questions and answers them.', 'Grumbles, but is happy.', 'Understates everything.', 'Makes grand announcements about small things.',
          'Talks to objects and to the weather.', 'Thinks in lists.', 'Is easily delighted.', 'Is suspicious of good luck.', 'Gives itself orders and advice.',
          'Compares everything to food.', 'Is polite even to enemies.', 'Loses the thread and finds a better one.', 'Is dry and dead serious.', 'Is a hopeless optimist.')
LOVES = ('soup', 'good boots', 'old maps', 'birds', 'a proper bed', 'fishing, badly', 'cheese', 'songs with too many verses', 'quiet mornings', 'buttons', 'thunderstorms', 'cartography errors',
         'counting coins', 'mushrooms', 'gossip', 'naming hills', 'hats', 'bridges', 'sunsets, though it denies it', 'bargains')
DREAMS = ('to own a small inn', 'to see the sea from every side', 'to retire with a goat', 'to have a statue, a modest one', 'to write a book about walking', 'to be feared, or at least remembered',
          'to sleep for a week', 'to win an argument with an innkeeper', 'to find a road that is all downhill', 'to plant an orchard', 'to be asked for advice', 'to see snow at the top of the world',
          'to be so rich that repairs are funny', 'to be told "well done" by somebody important')
DREADS = ('spiders', 'deep water', 'stairs', 'silence', 'heights', 'crowds', 'geese', 'being late', 'wet socks', 'caves', 'paperwork', 'murlocs, and their noise', 'owing money', 'being forgotten')

# What a line is about. The facts are all there each time; this turns the head.
SPARKS = {
    'quest': 'what you are out here to do, and what you think of it',
    'foe': 'the enemy in front of you, or the kind you have been fighting',
    'place': 'this place: what it looks, smells or feels like to somebody like you',
    'body': 'your feet, your stomach, your gear, your sleep: how it is to be you right now',
    'life': 'your own life so far, from the record of it',
    'dream': 'something you want, or would rather be doing',
    'opinion': 'an opinion nobody asked for, set off by something here',
    'odd': 'an odd small thought that has just come to you',
    'joke': 'a joke, made up by you this moment out of something here; not one anybody has heard before',
    'wonder': 'something in the world you have never understood, as a question',
    'memory': 'one small memory of home or of when you were young',
    'supper': 'what you would give for a proper meal, or what you ate instead',
    'trade': 'a trick of your calling that you are proud of, or never got right',
    'find': 'something you have just picked up',
    'purse': 'your purse, your bags or what things cost',
    'company': 'whoever is with you: a tease, thanks, a question to them',
    'rumour': 'the talk going round (the fact that begins with "Folk say"): what you make of it, what you would do, whether you believe it',
    'fight': 'the fight you are in, in a few words, between blows',
    'match': 'the battle going on around you, short, to your side',
    'first': 'the world, seen for the very first time: one thing in it that surprises you',
    'parents': 'your parents, and what you mean to do like them or quite differently',
    'road': 'what you will do with the life that begins now',
    'thanks': 'somebody or something in your life that you are thankful for',
    'back': 'one thing from your life as you look back on it',
    'watched': 'you have just stopped, turned round and are looking straight at whoever has been following and watching you: tell them, in your own way, that you are tired of being watched',
    'goodbye': 'goodbye: your last words, to the world or to whoever hears them',
}
ONLY = {'purse': 'Your purse:', 'quest': 'Among your errands:'}   # told when it is the subject and not else: told each time, one line in five
# was about gold (543 of 2,733 on 26 December), though it was the subject of one in fifty
SMALL = set('''about after again against ain't alone always another anybody anything around away back because been before behind being best better between both can't come could couldn't didn't doesn't
don't down each else enough even ever every everything from give going gone good have haven't here here's into isn't it's itself just keep know last least less like little long look looks made make makes maybe
might more most much must need never next nobody nothing once only other over people same seen should since some somebody someone something still such take tell than that that's their them then there there's these they
they're thing things think this those though through time together under until very want wants well were what what's when where which while whole will with without won't would wouldn't your you're yourself'''.split())
TURNS = {'birth': ('first', 'parents', 'road'), 'death': ('thanks', 'back')}
LAST_WORDS = 15     # seconds before the moment of a farewell, and
STANDS = 45         # after it, in silence: both from the farewell as it is planned (it waves 105 s into its 120 s of notice, and stands 45 s)
COMPANIONS = r'Totem|^(Water Elemental|Succubus|Imp|Voidwalker|Felhunter|Felguard|Ghoul|Shadowfiend|Mirror Image)$|(?i:trigger|bunny|invisible|dummy|credit|\[)'   # somebody's, or the game's own hidden helpers
# Not for a public chat, and nothing that steps out of the world.
NASTY = re.compile(r"\b(f+u+c+k\w*|sh[i1]t\w*|bitch\w*|cunt\w*|d[i1]ck(?:s|head)?|cocks?|puss(?:y|ies)|n[i1]gg\w*|fagg?\w*|retard\w*|rap(?:e[ds]?|ist)|nazi\w*|hitler|sex\w*|porn\w*|slut\w*|whore\w*|bastard\w*|arse\w*|ass(?:es|hole\w*)?|"
                   r"piss\w*|tits?|boob\w*|naked|suicid\w*|kill (?:myself|yourself)|genocid\w*|slaves?|slavery|crippl\w*|savages?|vermin race|terroris\w*|drugs?|cocaine|heroin|jesus|christ|allah|muslim\w*|jewish|jews?|trump|biden|putin)\b", re.I)
OUTSIDE = re.compile(r"\b(cameras?|streams?ing|(?:the|this|on|live) stream|viewers?|audience|stream(?:er|s)|broadcast\w*|bots?|npcs?|scripts?|scripted|programs?|programmed|algorithm\w*|servers?|respawn\w*|click\w*|keyboards?|"
                     r"screens?|video ?games?|this game|real life|developers?|blizzard|patch notes|players?|levell?ing|hit points?|hp|dps|xp|aggro|mobs?|quest ?log|simulat\w*|artificial|internet|online|offline|log(?:ged|ging)? (?:in|out|off))\b", re.I)
LORE = set('''light horde alliance azeroth elune earthmother naaru an'she sylvanas thrall warchief king lich scourge forsaken legion burning defias stormwind ironforge darnassus exodar orgrimmar thunder bluff
undercity silvermoon kalimdor outland northrend eastern kingdoms monday tuesday wednesday thursday friday saturday sunday human dwarf gnome night elf elves draenei orc orcs troll trolls tauren undead blood murloc murlocs
kobold kobolds gnoll gnolls dwarves gnomes humans loa ancestors goblin goblins warrior paladin hunter rogue priest shaman mage warlock druid death knight winter veil brewfest god gods titans titan maker'''.split())
PLAINLY = set('''the and but you not now what why who how when well yes good one two three this that these those there here maybe perhaps every each some any all none nobody somebody everybody nothing something still just even
only another such day note step rule item dear mister sir madam lord lady master captain old big little great first second third lesson reminder question answer'''.split())


def lua_value(s, i):
    """One Lua literal as wb.keep writes them (tables, numbers, strings, booleans), from s[i]: (value, where it ended)."""
    while s[i] in ' \n\t':
        i += 1
    if s[i] == '{':
        out, i = {}, i + 1
        while True:
            while s[i] in ' \n\t,;':
                i += 1
            if s[i] == '}':
                return out, i + 1
            if s[i] != '[':
                raise ValueError('a key expected at %d' % i)
            k, i = lua_value(s, i + 1)
            i = s.index('=', i) + 1
            out[k], i = lua_value(s, i)
    if s[i] == '"':
        j, out = i + 1, []
        while s[j] != '"':
            if s[j] == '\\':
                j += 1
            out.append(s[j])
            j += 1
        return ''.join(out), j + 1
    m = re.compile(r'true|false|nil|-?[\d.]+(?:e[+-]?\d+)?').match(s, i)
    if not m:
        raise ValueError('no value at %d' % i)
    t = m[0]
    return {'true': True, 'false': False, 'nil': None}[t] if t in ('true', 'false', 'nil') else float(t) if re.search(r'[.e]', t) else int(t), m.end()


def record_of(path):
    """The life record (world/lineage.lua) from a character's kept file, or {}."""
    try:
        s = open(path, encoding='utf-8', errors='replace').read()
        i = s.find('["lineage"]={')
        return lua_value(s, i + len('["lineage"]='))[0] if i >= 0 else {}
    except (OSError, ValueError, IndexError):
        return {}


def areas_of(folder):
    """AreaTable.dbc: area id -> (name, the zone's id or 0)."""
    try:
        d = open(os.path.join(folder, 'AreaTable.dbc'), 'rb').read()
    except (OSError, TypeError):
        return {}
    return {f[0]: (text(f[11]), f[2]) for f, text in dbc(d) if text(f[11])}


def maps_of(folder):
    """Map.dbc: map id -> (its name, its kind)."""
    try:
        d = open(os.path.join(folder, 'Map.dbc'), 'rb').read()
    except (OSError, TypeError):
        return {}
    return {f[0]: (re.sub(r'^(?=Isle |Eastern Kingdoms)', 'the ', text(f[5])), f[2]) for f, text in dbc(d) if text(f[5])}


def dbc(d):
    n, cols, size, _ = struct.unpack_from('<4I', d, 4)
    strings = 20 + n * size
    for r in range(n):
        yield struct.unpack_from('<%dI' % cols, d, 20 + r * size), lambda at: d[strings + at:d.index(b'\0', strings + at)].decode('utf-8', 'replace')


def voice(guid, race, cls, spark=None):
    """Its voice; what it loves, dreams of or dreads only with a spark that calls for it: told each time, one spoke of bridges in three lines of five."""
    r = random.Random('voice %x' % guid)
    loves, dreams, dreads = r.choice(LOVES), r.choice(DREAMS), r.choice(DREADS)
    return ' '.join((RACE.get(race.lower(), ''), CLASS.get(cls.lower(), ''), r.choice(MANNER),
                     {'opinion': 'Loves %s.', 'dream': 'Dreams %s.', 'body': 'Dreads %s.'}.get(spark, '%.0s') % {'opinion': loves, 'dream': dreams}.get(spark, dreads))).strip()


def tidy(raw, name, limit):
    """One sayable line from a model's answer, or None."""
    raw = re.sub(r'<think>.*?(</think>|$)', '', raw or '', flags=re.S)
    text = next((r.strip() for r in raw.split('\n') if r.strip()), '')
    for a, b in (('\u2019', "'"), ('\u2018', "'"), ('\u201c', '"'), ('\u201d', '"'), ('\u2014', ', '), ('\u2013', ', '), ('\u2026', '...')):
        text = text.replace(a, b)
    text = re.sub(r'^\[?%s\]?\s*[:>-]\s*' % re.escape(name), '', text, flags=re.I)
    text = re.sub(r'\*[^*]*\*|\([^)]*\)', ' ', text).replace('|', ' ')   # a stage direction; "|" begins a link or a colour in the game
    text = re.sub(r'[^\x20-\x7e]', '', text)
    text = re.sub(r'\s+', ' ', re.sub(r'\s+([,.!?])', r'\1', text)).strip().strip('"\'`').strip()
    text = re.sub(r'^[^A-Za-z0-9]+', '', text)       # never a line that opens like a command (. / ! #)
    if len(text) > limit:
        ends = [m.end() for m in re.finditer(r'[.!?](?= |$)', text[:limit])]
        text = text[:ends[-1]] if ends else ''
    if len(text) < 2 or text.upper().rstrip('.!') == 'SILENT':
        return None
    return text[0].upper() + text[1:]


def unfit(text, facts, vocabulary, never=()):
    """Why a line may not be said in public, or None. Only what is nasty, out of the world, or plainly invented."""
    if NASTY.search(text):
        return 'not for a public chat'
    if OUTSIDE.search(text) or BANNED.search(text):
        return 'out of the world'
    if any(re.search(r'\b%s\b' % re.escape(w), text, re.I) for w in never):
        return 'a word never said'
    if REFUSAL.match(text) or re.match(r"(i can(no|')?t (help|do|say|assist)|as an? )", text, re.I):
        return 'reads like a refusal'
    if re.match(r'[A-Za-z]+', text) and re.match(r'[A-Za-z]+', text)[0].lower() in RESERVED:
        return 'opens like an order to the policies'
    if set(re.findall(r'\d+', text)) - set(re.findall(r'\d+', facts)):
        return 'a number not given'
    held = set(re.findall(r"[a-z']+", facts.lower()))
    for m in re.finditer(r"(?<![.!?:] )(?<!^)\b([A-Z][a-z']{2,})\b", text):   # a person, a place or a kind that no fact holds
        w = re.sub(r"'(s|m|ve|ll|d|re|t)$", '', m[1].lower())
        if w == 'i':
            continue
        if not {w, w.rstrip('s')} & (held | vocabulary | LORE | PLAINLY):
            return 'a name not given (%s)' % m[1]
    return None


def roughly(n):
    """A count in words, as somebody would remember it: exact figures came back garbled ("thirty-one hundred", of 310)."""
    small = 'no one two three four five six seven eight nine ten eleven twelve'.split()
    tens = 'ten twenty thirty forty fifty sixty seventy eighty ninety'.split()
    if n <= 12:
        return small[int(n)]
    if n < 100:
        return 'more than %s' % tens[int(n) // 10 - 1]
    if n < 1000:
        return 'more than %s hundred' % ('a' if n < 200 else small[int(n) // 100])
    return 'more than a thousand' if n < 2000 else 'thousands of'


def rows(text):
    return [r for r in (text or '').split('\n') if r]


class Mind:
    """What is known of one character while the camera is on it."""

    def __init__(self, show, name, guid):
        self.show, self.name, self.guid = show, name, guid
        self.lines, self.used = [], []           # what was said around here: (who, text); sparks used, the latest last
        self.news, self.was = [], None           # (when, what) seen to happen since the camera came
        self.seen_loot = None
        self.facts, self.who, self.now = [], {}, {}
        self.heard = None                        # what goes round, for a line about it
        self.turn = None                         # its birth or its farewell, while that lasts
        self.record = record_of(os.path.join(show.cfg.get('kept') or '', name.lower() + '.lua'))

    def read(self, *args):
        return self.show.ctl(self.name, *args)

    # --- the game, read ---
    def look(self, now):
        """`obs`, every few seconds: how it is, and what changed."""
        out = self.read('obs')
        v = dict(re.findall(r'(\w+)=(\S+)', re.sub(r'(?m)^(unit|press|aura|quest|errand|member|bar) .*$', '', out)))
        try:
            hp, most = (int(x) for x in v['health'].split('/'))
            n = {'hp': hp / max(1, most), 'fight': v['in_combat'] == '1', 'dead': v['dead'] == '1' or hp == 0, 'level': int(v['level']), 'map': int(v['map']),
                 'money': int(v['money']), 'free': int(v['free_slots']), 'moving': v['moving'] == '1', 'target': v.get('target', '0').lower()}
        except (KeyError, ValueError):
            return False                             # between two worlds, or gone
        n['done'] = set(re.findall(r'(?m)^quest (\d+) complete', out))
        n['quests'] = set(re.findall(r'(?m)^quest (\d+)', out))
        n['mates'] = [int(g, 16) for g, d in re.findall(r'(?m)^member \S+ (\w+) .*? ([\d.]+) yd(?! out-of-view)', out) if float(d) <= 60]
        w = self.was
        if w:
            if n['level'] > w['level']:
                self.tell(now, 'You have just reached level %d.' % n['level'])
            if n['dead'] and not w['dead']:
                self.tell(now, 'You have just died.' + (' What killed you was probably %s.' % self.foe if getattr(self, 'foe', None) else ''))
            if w['dead'] and not n['dead']:
                self.tell(now, 'You have just come back to life.')
            low = getattr(self, 'low', 1.0)
            if n['fight']:
                self.low = min(low, n['hp'])
            elif w['fight'] and not n['dead']:
                if low <= 0.3:
                    self.tell(now, 'You have just come out of a fight barely alive.')
                self.low = 1.0
            for q in (n['done'] - w['done']) & w['quests']:
                self.tell(now, 'You have just finished what a quest asked for: %s.' % self.titles().get(q, 'an errand'))
        self.was = self.now = n
        before, self.turn = self.turn, self.show.turn_of(self.guid, now)
        if before and before['event'] == 'birth' and not self.turn:
            self.tell(now, 'You have just taken your very first steps out into the world.')
        return True

    def kind(self):
        return self.show.maps.get(self.now['map'], (None, None))[1]

    def tell(self, now, what):
        self.news = [x for x in self.news if now - x[0] < 60] + [(now, what)]

    def titles(self):
        return dict(re.findall(r'(?m)^quest (\d+) (.+?)(?:  \[\w+\])?$', self.read('quests')))

    def know(self, now):
        """Everything worth telling, as plain sentences; before each line."""
        n, out = self.now, []
        if not self.who:
            st = dict(x.split('=', 1) for x in rows(self.read('status')) if '=' in x)
            self.who = {'race': re.sub(r'(?<=[a-z])(?=[A-Z])', ' ', st.get('race', '')), 'class': st.get('class', '')}
        kind = self.kind()
        spot = kind == WORLD and re.search(r'\barea (\d+)', self.read('outdoors'))   # in a dungeon it gives what lies on the ground above
        area = self.show.areas.get(int(spot[1])) if spot else None
        zone = self.show.areas.get(area[1]) if area and area[1] else None
        here = (area and (area[0] + (', in ' + zone[0] if zone and zone[0] != area[0] else ''))) or self.show.maps.get(n['map'], ('', None))[0]
        if here:
            out.append('You are in %s%s.' % (here, ', the train under the mountains' if n['map'] == TRAM else '' if kind in (WORLD, BATTLEGROUND) else ', an arena' if kind == ARENA else ', a dungeon'))
        if n['dead']:
            out.append('You are dead at the moment, a ghost.')
        elif n['fight']:
            out.append('You are in a fight and %s.' % ('unhurt' if n['hp'] > 0.95 else 'holding up' if n['hp'] > 0.6 else 'hurt' if n['hp'] > 0.3 else 'close to death'))
        else:
            out.append('You are %s, and %s.' % ('on the move' if n['moving'] else 'standing still', 'in good health' if n['hp'] > 0.9 else 'a bit battered' if n['hp'] > 0.5 else 'badly hurt'))
        self.foe, kinds, people = None, {}, 0
        for r in rows(self.read('near'))[1:]:
            m = re.match(r'\s*([\d.]+) yd\s+(\w+)\s+(.+?)\s{2,}level (\d+) hp (\d+)/(\d+)(.*)', r)
            if not m or float(m[1]) > 45:
                continue
            if m[3] == 'player':
                people += 1
                if m[2].lower() == n['target'] and n['fight'] and int(m[2], 16) not in n['mates'] and int(m[2], 16) != self.guid:
                    self.foe = 'an enemy fighter of level %s' % m[4]
                continue
            if m[2].lower() == n['target'] and (n['fight'] or 'dead' in m[7]):
                self.foe = m[3]
                out.append('%s: %s.' % ('You have just killed' if 'dead' in m[7] else 'You are fighting', m[3]))
            elif not re.search(COMPANIONS, m[3]):
                kinds[m[3]] = kinds.get(m[3], 0) + 1
        if kinds:
            out.append('Near you: %s.' % ', '.join(sorted(kinds, key=lambda k: -kinds[k])[:5]))
        if people > 1 + len(n['mates']):
            out.append('There are other folk about.')
        self.mates = [self.show.names[g] for g in n['mates'] if g in self.show.names and g != self.guid]
        if self.mates:
            out.append('With you, your party: %s.' % ', '.join(self.mates))
        if kind != BATTLEGROUND:
            open_, title = [], None
            for r in rows(self.read('quests')):
                m = re.match(r'quest \d+ (.+?)(  \[(\w+)\])?$', r)
                if m:
                    title = m[1]
                    if m[3] == 'complete':
                        open_.append((1, '"%s", which is done and only wants handing in' % title))
                elif title and re.match(r'\s+(kill|item|use|talk)?', r):
                    g = re.match(r'\s+(\w+) (.+): (\d+)/(\d+)', r)
                    if g and int(g[3]) < int(g[4]):
                        open_.append((0 if int(g[3]) else 2, '"%s": %s %s, %s done and %d still to go' % (title, {'kill': 'kill', 'item': 'gather'}.get(g[1], g[1]), g[2], g[3], int(g[4]) - int(g[3]))))
            if open_:
                r = random.Random('%s %d' % (self.name, now // 40))
                open_.sort(key=lambda q: (q[0], r.random()))
                out.append('Among your errands: %s.' % '; '.join(q[1] for q in open_[:2]))
        got = [m[1] for m in re.finditer(r', (\d+x [^,(\n]+)', self.read('loots'))]
        if self.seen_loot is not None and len(got) > self.seen_loot:
            self.tell(now, 'You have just picked up a thing: %s.' % got[-1].strip())
        self.seen_loot = len(got)
        gold = n['money'] / 10000
        out.append('Your purse: %s.%s' % ('%d gold' % gold if gold >= 1 else '%d silver' % (n['money'] // 100), ' Your bags are full.' if n['free'] == 0 else ''))
        if self.turn:
            out += self.turning()
        self.facts = out
        return out

    def turning(self):
        """Its birth or its farewell in plain words. Why a life ends is not told: not here, not to anybody."""
        if self.turn['event'] == 'birth':
            names = [str(p['name']) for p in self.turn.get('parents') or [] if isinstance(p, dict) and p.get('name')]
            return ['You came into the world a moment ago. You have seen nothing of it yet and done nothing in it; in a minute or two you set out.'] + (['Your parents: %s.' % ' and '.join(names)] if names else [])
        return ['Your life ends here today, in a minute or two. You have come to this place to say goodbye.']

    def life(self):
        """The record of its life, in a few sentences; real players are not named."""
        k, out = self.record.get('record') or {}, []
        ours = {x.lower() for x in self.show.names.values()}
        d = k.get('deaths') or {}
        died = sum(v for v in d.values() if isinstance(v, (int, float)))
        if k.get('played', 0) >= 7200:
            out.append('You have been out in the world for %s hours.' % roughly(k['played'] // 3600))
        if died:
            out.append('You have died %s so far, and got up again each time.' % ('once' if died == 1 else 'thousands of times' if died >= 2000 else roughly(died) + ' times'))
        if k.get('quests'):
            out.append('You have done %s quests that you remember.' % roughly(k['quests']))
        if k.get('home'):
            out.append('You call an inn home; the innkeeper is %s.' % re.sub(r'^Innkeeper ', '', str(k['home'])))
        for key, what in (('friends', 'You have spent the most time with %s.'), ('rivals', 'The one who keeps killing you, or you them, is %s.')):
            known = sorted(((c, w) for w, c in (k.get(key) or {}).items() if str(w).lower() in ours and isinstance(c, (int, float))), reverse=True)
            if known:
                out.append(what % known[0][1])
        m = k.get('matches') or {}
        if m.get('played'):
            out.append('You have fought in %s battles and won %s.' % (roughly(m['played']), roughly(m.get('won', 0)) if m.get('won') else 'none'))
        parents = (self.record.get('life') or {}).get('parents')
        names = [str(p.get('name')) for p in parents.values() if isinstance(p, dict) and p.get('name')] if isinstance(parents, dict) else []
        if names:
            out.append('Your parents: %s.' % ' and '.join(names))
        return out

    # --- what to say ---
    def channel(self):
        if self.kind() == BATTLEGROUND:
            return 'bgsay'
        return 'party' if getattr(self, 'mates', None) else 'say'

    def spark(self, rng, life, now=0):
        n = self.now
        if self.turn and not n['fight']:
            if self.turn['event'] == 'death' and now >= self.turn['moment_at'] - LAST_WORDS:
                return 'goodbye'
            can = [s for s in TURNS[self.turn['event']] if s != 'parents' or 'Your parents' in ' '.join(self.facts)]
            return min(can, key=lambda s: (self.used.count(s), rng.random()))
        if self.kind() == BATTLEGROUND:
            can = {'match': 5, 'fight': 3 if n['fight'] else 0, 'body': 1, 'odd': 1, 'opinion': 1, 'joke': 1, 'life': 1 if life else 0}
        elif n['fight']:
            can = {'fight': 4, 'foe': 3, 'opinion': 1, 'odd': 1}
        else:
            t = ' '.join(self.facts)
            can = {'quest': 3 if 'errands' in t else 0, 'foe': 2 if 'killed' in t or 'Near you' in t else 0, 'place': 3, 'body': 2, 'life': 3 if life else 0, 'dream': 2, 'opinion': 2, 'odd': 2,
                   'joke': 2, 'wonder': 2, 'memory': 2, 'supper': 1, 'trade': 1,
                   'purse': 1, 'company': 5 if self.mates else 0}
            rumours = self.show.rumours()
            if rumours:
                can['rumour'], self.heard = rumours[0], 'Folk say ' + rng.choice(rumours[1])
        for s in self.used[-4:]:
            can[s] = 0
        left = [s for s in can if can[s]] or ['odd']
        return rng.choices(left, [can.get(s) or 1 for s in left])[0]

    def messages(self, spark, news, life, answer=None):
        c, limit = self.who, self.show.cfg.get('max_line_chars', 120)
        level, cls = self.now['level'], c['class'].lower()
        worn = ARMOUR.get(cls)
        chan = self.channel() if answer is None else answer['channel']
        how = {'say': 'You are alone and think aloud: talk to yourself, to the world, to the thing in front of you. Nobody answers.',
               'party': 'You talk to your party, who walk with you.', 'bgsay': 'You call to your side in a battle: short, a handful of words.'}[chan]
        rules = ('You are %s, a level %d %s %s in the world of Azeroth. %s%s\n%s\n'
                 'Say ONE line, as a living person would say it out loud: usually 6 to 16 words, never over %d characters. Be specific, be surprising, be yourself. '
                 'Funny, tired, proud, wistful, rude to a boar: all good. Dull is the only failure: do not just report the facts, have a feeling or a thought about one of them. Plain words are often best; a comparison only now and then.\n'
                 'Moods, jokes, opinions, dreams, memories of home and wild comparisons are yours to make up. What HAPPENED is not: do not invent a fight, a death, a find, a deed of somebody else or something here that is not in the facts. '
                 'No numbers in figures unless a fact gives them, and rarely then.\n'
                 'Ordinary spelling, no written accent. Anybody may overhear: nothing crude, cruel or about anybody\'s body, sex, faith or the politics of the real world. Never leave the world: no players, games, cameras or machines. '
                 'Just the spoken words: no quotation marks, no stage directions, no name in front.'
                 % (self.name, level, c['race'], c['class'], voice(self.guid, c['race'], c['class'], spark), ' Wears %s.' % worn[level >= 40] if worn else '', how, limit))
        if self.turn:
            rules += {'birth': '\nYou are new to everything. No memories, no past, no home before this one; wonder, plans and wrong guesses.',
                      'death': '\nThese are your last words in this world, and you are at peace with it. Warm and plain, a smile is welcome. No fear, no pain, no bitterness, no wish to die, and no reason why.'}[self.turn['event']]
        facts = [w for w in self.facts if not any(w.startswith(start) and spark != of for of, start in ONLY.items())] + (life if spark == 'life' or self.turn and self.turn['event'] == 'death' else [])
        heard = [self.heard] if spark == 'rumour' and self.heard else []
        facts += heard
        user = 'How things are:\n%s\n' % '\n'.join('- ' + f for f in facts)
        if news:
            user += 'Just now: %s\n' % ' '.join(news)
        if self.lines:
            user += '\nSaid here a moment ago:\n%s\n' % '\n'.join('%s: %s' % x for x in self.lines[-6:])
        old = sorted({' '.join(t.split()[:2]) for t in self.show.said[-14:]})   # how they began and no more: another's foes were taken for one's own
        if old:
            user += '\nDo not begin with any of these: %s.\n' % ' / '.join(old)
        worn = [w for w in self.show.worn_words() if w not in ' '.join(heard).lower()]
        if worn:
            user += '\nTalked to death lately, so leave these and what they stand for alone: %s.\n' % ', '.join(worn)
        if answer:
            user += '\n%s just said: %s\nAnswer in one line: tease, agree, argue or wander off the subject. Do not repeat the words.' % answer['said']
        elif news:
            user += '\nReact to what just happened.'
        else:
            user += '\nThis time, talk about %s.' % SPARKS[spark]
        return [{'role': 'system', 'content': rules}, {'role': 'user', 'content': user}], ' '.join(facts + news + life)


class Show:
    def worn_words(self):
        """The eight words most lines of the last sixty have in common, if at least three do; small words don't count."""
        lines = collections.Counter(w for t in self.said[-60:] for w in set(re.findall(r"[a-z][a-z']{3,}", t.lower())) if w not in SMALL)
        return [w for w, c in lines.most_common(8) if c >= 3]

    def rumours(self):
        """(how often, what goes round) from rumours.json, read anew each time: {"weight": 3, "heard": ["there will be ..."]}. None: no talk going round.
        The weight stands beside those of the other subjects, some 25 in all."""
        try:
            v = json.load(open(os.path.join(self.cfg['home'], 'rumours.json')))
            heard = [str(x) for x in v['heard'] if x]
            return (float(v['weight']), heard) if heard and float(v['weight']) > 0 else None
        except (OSError, ValueError, KeyError, TypeError):
            return None

    def __init__(self, cfg, areas=None):
        self.cfg, self.lock = cfg, threading.Lock()
        self.areas = areas_of(cfg.get('dbc')) if areas is None else areas
        self.maps = maps_of(cfg.get('dbc'))
        self.vocabulary = {w for name, _ in self.areas.values() for w in re.findall(r"[a-z']+", name.lower())}
        self.names, self.names_at = {}, 0
        self.turns, self.turns_at = {}, None
        self.out = {x.lower() for x in cfg.get('leave_out') or []}
        self.book = os.path.join(cfg['home'], 'said.json')
        self.said, self.stop, self.fails, self.down_until = [], False, 0, 0
        try:
            self.said = [str(x) for x in json.load(open(self.book))][-400:]
        except (OSError, ValueError, TypeError):
            pass

    def log(self, slot, text):
        with self.lock:
            print('%s %s %s' % (time.strftime('%H:%M:%S'), slot, text), flush=True)

    def run(self, args, timeout=8):
        try:
            return subprocess.run([self.cfg['wb']] + args, capture_output=True, text=True, errors='replace', timeout=timeout).stdout
        except Exception as e:
            return 'error: %s' % e

    def ctl(self, name, verb, *args):
        if verb not in READS + SPEAK:
            raise ValueError('wb_camtalk does not send "%s"' % verb)
        return self.run(['ctl', name.lower(), verb, *args])

    def who_plays(self, now, guid=None):
        """guid -> name of everyone of ours in the world (`wb discover`), read again after ten minutes, and for one not in it: it may be newly born."""
        if now - self.names_at > 600 or guid is not None and guid not in self.names:
            found = {}
            for r in rows(self.run(['discover'], 20)):
                try:
                    v = json.loads(r)
                    found[int(v['guid'])] = v['character']
                except (ValueError, KeyError, TypeError):
                    pass
            if found:
                self.names, self.names_at = found, now
        return self.names

    def turn_of(self, guid, now):
        """The birth or the farewell somebody is in the middle of, as the game's client wrote it down (wb.life_event), or None.
        A farewell lasts until its standing is over: whoever is still here after that lives on."""
        path = self.cfg.get('lives') or os.path.expanduser('~/.local/state/wb/lives.jsonl')
        try:
            at = os.stat(path)
            if (at.st_mtime_ns, at.st_size) != self.turns_at:
                found = {}
                with open(path, encoding='utf-8', errors='replace') as f:
                    for r in f:
                        try:
                            v = json.loads(r)
                            g, stage = int(v['guid'], 16), v['stage']
                            if v['event'] not in TURNS or stage == 'cancel' or stage == 'moment' and v['event'] == 'birth':
                                found.pop(g, None)
                            else:
                                found[g] = {'event': v['event'], 'parents': v.get('parents'), 'moment_at': v['at'] if stage == 'moment' else v['moment_at']}
                        except (ValueError, KeyError, TypeError):
                            pass             # a line half written, or of another make
                self.turns, self.turns_at = found, (at.st_mtime_ns, at.st_size)
        except OSError:
            return None
        t = self.turns.get(guid)
        return t if t and now < t['moment_at'] + (STANDS if t['event'] == 'death' else 0) else None

    def silent(self, name):
        home = self.cfg['home']
        return self.stop or os.path.exists(os.path.join(home, 'off')) or os.path.exists(os.path.join(home, name.lower() + '.off'))

    def ask(self, messages):
        body = {'model': self.cfg['model'], 'messages': messages, 'temperature': self.cfg.get('temperature', 1.0), 'max_tokens': self.cfg.get('max_tokens', 60)}
        body.update(self.cfg.get('request_extra') or {})
        req = urllib.request.Request(self.cfg['endpoint'].rstrip('/') + '/chat/completions', json.dumps(body).encode(), {'Content-Type': 'application/json'})
        with urllib.request.urlopen(req, timeout=self.cfg.get('timeout_seconds', 10)) as r:
            return json.load(r)['choices'][0]['message'].get('content') or ''

    def about_turns(self, name):
        """The character's own count of about-turns in the last ten seconds, or None."""
        m = re.search(r'^about_turns_10s=(\d+)', self.run(['ctl', name.lower(), 'discover']), re.M)
        return int(m.group(1)) if m else None

    def glance(self, name):
        """Asks the character's own policy to turn to the camera at its next easy moment (world/glance.lua). It moves
        nothing itself: a policy that does not know the word does nothing."""
        return self.run(['ctl', name.lower(), 'brain', 'input', 'glance now'])

    def line(self, slot, mind, spark, news, life, answer=None):
        """A line fit to be said, or None."""
        if time.time() < self.down_until:
            return None
        messages, facts = mind.messages(spark, news, life, answer)
        try:
            raw = self.ask(messages)
            self.fails = 0
        except Exception as e:
            self.fails += 1
            self.down_until = time.time() + min(300, 10 * 2 ** self.fails)
            self.log(slot, 'the model did not answer (%s): silent for a while' % str(e)[:80])
            return None
        text = tidy(raw, mind.name, self.cfg.get('max_line_chars', 120))
        why = 'nothing sayable' if not text else unfit(text, facts + ' ' + ' '.join([mind.name] + (getattr(mind, 'mates', None) or []) + [w for x in mind.lines for w in x]), self.vocabulary, self.cfg.get('never_say') or ()) \
            or ('said before' if similar(text, self.said[-300:]) else None)
        if why:
            self.log(slot, '%s: dropped, %s: %s' % (mind.name, why, text or re.sub(r'\s+', ' ', raw)[:120]))
            return None
        return text

    def speak(self, slot, name, channel, text, spark, facts):
        dry = self.cfg.get('dry')
        if not dry:
            self.ctl(name, channel, text)
        with self.lock:
            self.said = (self.said + [text])[-400:]
            with open(self.book + '.new', 'w') as f:
                json.dump(self.said, f)
            os.replace(self.book + '.new', self.book)
            with open(os.path.join(self.cfg['home'], 'facts.log'), 'a') as f:   # to check a line against afterwards
                f.write('%s %s %s [%s]: %s\n    %s\n' % (time.strftime('%F %T'), name, channel, spark, text, ' '.join(facts)))
        self.log(slot, '%s%s [%s] %s: %s' % ('(dry) ' if dry else '', name, spark, channel, text))


def slot_state(path, now):
    """Who has this camera and whether its picture has begun: (name, guid, session, filming), or None."""
    path, _, lane = path.partition('#')
    try:
        v = json.load(open(path))
        if lane:                                     # the switcher's one file for all cameras: .../on-air.json#WB_A
            c = v['lanes'].get(lane) or {}
            if not c.get('character') or now - v['at'] > 30:
                return None
            return c['character'], int(c['camera']), c['since'], True
        c = v.get('current')
        if not c or now - v['at'] > 30 or not re.match(r'wow/\d+$', c['camera']):
            return None
        return c['label'], int(c['camera'][4:]), c.get('session'), bool(c.get('generation'))
    except (OSError, ValueError, KeyError, TypeError):
        return None


class Slot:
    """One camera: whoever it is on, from its first picture until it moves on."""

    def __init__(self, show, tag, path, sleep=time.sleep, clock=time.time):
        self.show, self.tag, self.path, self.sleep, self.clock = show, tag, path, sleep, clock
        self.mind, self.next, self.on, self.skip = None, 0, None, None
        self.rng = random.Random()

    def here(self, name):
        s = slot_state(self.path, self.clock())
        return s is not None and s[0] == name and not self.show.silent(name)

    def step(self):
        now, s = self.clock(), slot_state(self.path, self.clock())
        if not s:
            self.on = self.mind = None
            return
        if self.on != s[:3]:
            self.on, self.mind, self.next, self.looked, self.skip = s[:3], None, 0, 0, None
            self.show.who_plays(now, s[1])
            if s[0].lower() in self.show.out:
                self.skip = 'left out'
            elif self.show.names.get(s[1]) != s[0]:
                self.skip = 'not one of ours in the world'
            self.show.log(self.tag, 'the camera goes to %s%s' % (s[0], ': silent, ' + self.skip if self.skip else ''))
        if self.skip or self.show.silent(s[0]):
            return
        if not self.mind:
            self.mind = Mind(self.show, s[0], s[1])
        m = self.mind
        if now - self.looked >= 4:
            self.looked = now
            if not m.look(now):
                return
        if not m.was:
            return
        if any(self.show.names.get(g, '').lower() in self.show.out for g in m.now['mates']):
            return                                   # in company we leave out: not a word there
        if not s[3]:
            return
        if not self.next:                            # the picture has begun; what airs begins some seconds after
            self.next = now + self.show.cfg.get('first_after', 4)
        if m.news and self.next - now > 3 and now - getattr(m, 'spoke', 0) >= 9:
            self.next = now                          # something happened: not in twenty seconds, now
        last = m.turn['moment_at'] - LAST_WORDS if m.turn and m.turn['event'] == 'death' else None
        if last:
            if getattr(m, 'spoke', 0) >= last or now >= last + LAST_WORDS:
                return                               # the last words are said
            if now < last and self.next > last - 9:
                self.next = last                     # and nothing just before them
        if self.glance(now, m, last):
            return
        if now >= self.next:
            said = self.talk(now)
            low, high = self.show.cfg.get('every', (17, 25))
            self.next = self.clock() + (self.rng.uniform(low, high) if said else 6)

    def glance(self, now, m, last):
        """Now and then whoever is on this camera turns round to it and says they are tired of being watched (the owner,
        26 Dec). The line is made first, so that it is said as they turn; the turn is theirs (world/glance.lua) and is
        known by their own count of about-turns. glance_every_min: minutes on air between two, on the average; Tirion's
        thirty is chosen, not measured, and is read from the settings each time. True: this tick was the glance's."""
        show = self.show
        every = show.cfg.get('glance_every_min', 30)
        try:                                           # the settings file as it is now: turned while this runs
            every = json.load(open(show.cfg['settings'])).get('glance_every_min', every)
        except (OSError, ValueError, KeyError, AttributeError):
            pass
        if not isinstance(every, (int, float)) or isinstance(every, bool) or every < 0:
            every = 0
        if every != getattr(self, 'glance_every', every):
            self.glance_at = None                      # turned: drawn anew
        self.glance_every = every
        if not every or last or m.turn or m.now['fight'] or m.kind() == BATTLEGROUND:
            self.glance_at = None
            return False
        if not getattr(self, 'glance_at', None) or self.glance_for != m.name:
            self.glance_at, self.glance_for = now + self.rng.expovariate(1 / (every * 60.0)), m.name
        if now < self.glance_at:
            return False
        self.glance_at = None
        m.know(now)
        text = show.about_turns(m.name) is not None and show.line(self.tag, m, 'watched', [], [])
        if not text or not self.here(m.name):
            return False
        # Read once the line is ready, and each reading against the one before it: the count looks back ten
        # seconds only, so an older turn drops out of it while we wait (Tirion, 26 Dec: Desfay 1, 0, then 1).
        before = show.about_turns(m.name) or 0
        show.glance(m.name)
        for _ in range(int(show.cfg.get('glance_wait', 20) * 2)):       # it turns at its next easy step on a walk
            self.sleep(0.5)
            seen = show.about_turns(m.name) or 0
            if seen > before:
                break
            before = seen
        else:
            show.log(self.tag, '%s: did not turn to the camera, nothing said' % m.name)
            return True
        if not self.here(m.name):
            return True
        show.speak(self.tag, m.name, m.channel(), text, 'watched', m.facts)
        m.used.append('watched')
        m.news, m.spoke = [], self.clock()
        m.lines = (m.lines + [(m.name, text)])[-8:]
        self.next = self.clock() + self.rng.uniform(*show.cfg.get('every', (17, 25)))
        return True

    def talk(self, now):
        m, show = self.mind, self.show
        m.know(now)
        life, news = m.life(), [x[1] for x in m.news if now - x[0] < 45]
        for _ in range(2):                           # a line that may not be said: once more, about something else
            spark = 'news' if news and not m.turn else m.spark(self.rng, life, now)
            text = show.line(self.tag, m, spark, [] if m.turn else news, life)
            m.used.append(spark)
            if text:
                break
        else:
            return False
        if not self.here(m.name):
            show.log(self.tag, '%s: not said, the camera has moved on' % m.name)
            return False
        channel = m.channel()
        show.speak(self.tag, m.name, channel, text, spark, m.facts + news + (life if spark == 'life' or m.turn else []))
        m.news, m.spoke = [], self.clock()
        m.lines = (m.lines + [(m.name, text)])[-8:]
        if channel == 'party' and self.rng.random() < show.cfg.get('answered', 0.7):
            self.answers(m, text, 2 if self.rng.random() < 0.3 and len(m.mates) > 1 else 1)
        return True

    def answers(self, m, text, count):
        before, guids = (m.name, text), {n: g for g, n in self.show.names.items()}
        for name in self.rng.sample(m.mates, min(count, len(m.mates))):
            self.sleep(self.show.cfg.get('seconds_between_lines', 4))
            other = Mind(self.show, name, guids[name])
            if self.show.silent(name) or not other.look(self.clock()):
                return
            other.know(self.clock())
            other.lines = m.lines
            said = self.show.line(self.tag, other, 'company', [], [], {'said': before, 'channel': 'party'})
            if not said or not self.here(m.name):
                return
            self.show.speak(self.tag, name, 'party', said, 'answer', other.facts)
            before = (name, said)
            m.lines = (m.lines + [before])[-8:]

    def loop(self):
        while not self.show.stop:
            try:
                self.step()
            except Exception as e:
                self.show.log(self.tag, 'failed: %s: %s' % (type(e).__name__, e))
                self.sleep(5)
            self.sleep(1)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if not args:
        raise SystemExit(__doc__)
    cfg = json.load(open(args[0]))
    cfg['dry'] = '--dry' in sys.argv
    cfg['settings'] = os.path.abspath(args[0])
    cfg.setdefault('wb', os.path.join(HERE, '..', 'build', 'wb'))
    until = time.mktime(time.strptime(cfg['until'], '%Y-%m-%d %H:%M'))   # no start without an end
    os.makedirs(cfg['home'], exist_ok=True)
    show = Show(cfg)
    if not show.maps:
        raise SystemExit('no Map.dbc in "dbc" (%s): which map is a battleground, and so which chat, would be a guess' % cfg.get('dbc'))
    show.log('-', 'talking for the cameras %s until %s%s' % (', '.join(cfg['slots']), cfg['until'], ', saying nothing in the game' if cfg['dry'] else ''))
    slots = [threading.Thread(target=Slot(show, tag, path).loop, daemon=True) for tag, path in cfg['slots'].items()]
    for t in slots:
        t.start()
    try:
        while time.time() < until:
            time.sleep(1)
    except KeyboardInterrupt:
        pass
    show.stop = True
    for t in slots:
        t.join(15)
    show.log('-', 'ended')


if __name__ == '__main__':
    main()
