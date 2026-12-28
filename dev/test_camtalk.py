#!/usr/bin/env python3
"""tools/wb_camtalk.py with made-up cameras, clients and a made-up model: who talks, where, when, and what may never be sent."""
import json, os, random, struct, sys, tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import wb_camtalk as C

bad = 0


def expect(ok, what, got=''):
    global bad
    print('ok   ' if ok else 'WRONG', what, '' if ok else got)
    bad += not ok


# --- a line that may be said ---
V = {'ashenvale', 'barrens'}
for text, why in (('I miss soup, honestly.', None), ('This is a sh1t road.', 'not for a public chat'), ('Hello viewers, watch this.', 'out of the world'), ('Is the camera on me?', 'out of the world'),
                  ('My boots hate me and I\'ve earned it, I\'ll say.', None), ('Off to Ashenvale, and Elune help my knees.', None), ('My friend Bertram would hate it here.', 'a name not given (Bertram)'),
                  ('I owe 40 gold to a goose.', 'a number not given'), ('Only 7 boars to go.', None), ('Pause for a moment, would you.', 'opens like an order to the policies'), ('Smith was here first.', None),
                  ('I passed the class with an assassin, in Assam.', 'a name not given (Assam)'), ('Bless the Barrens, my old friend.', None)):
    got = C.unfit(text, 'Among your errands: kill 7 of 9 boars. Near you: Crag Boar.', V, ('Smithson',))
    expect(got == why, 'fit or not: ' + text, got)
expect(C.unfit('I saw Smithson there', 'Smithson', V, ('Smithson',)) == 'a word never said', 'a word on the list is never said, even if a fact holds it')
expect(C.tidy('<think>hm</think>\nHunta: "*sighs* I\u2019m tired \u2014 so tired."', 'Hunta', 120) == "I'm tired, so tired.", 'thinking, name, quotes and gestures are taken off', C.tidy('<think>hm</think>\nHunta: "*sighs* I\u2019m tired \u2014 so tired."', 'Hunta', 120))
expect(C.tidy('.quit now', 'x', 120) == 'Quit now' and C.tidy('SILENT', 'x', 120) is None and C.tidy('/dance', 'x', 120) == 'Dance' and '|' not in (C.tidy('A |cff link|r here', 'x', 120) or ''), 'nothing that opens like a command, no link codes')
expect(C.tidy('One two. ' + 'word ' * 40, 'x', 60) == 'One two.', 'too long: the sentences that fit')

# --- the voice and the record ---
expect(C.voice(5, 'Orc', 'Warrior') == C.voice(5, 'Orc', 'Warrior') and len({C.voice(g, 'Orc', 'Warrior', 'dream') for g in range(40)}) > 30 and 'Dreams' not in C.voice(5, 'Orc', 'Warrior', 'quest'), 'a voice is the same each time, and hardly two alike')
for race in ('Human', 'Dwarf', 'Gnome', 'Night Elf', 'Draenei', 'Orc', 'Troll', 'Tauren', 'Undead', 'Blood Elf'):
    expect(race.lower() in C.RACE, 'every race has a voice: ' + race)
v, end = C.lua_value('{["a"]={[1]=2,[2]=-3.5,},["b c"]="x\\"y",["t"]=true,}', 0)
expect(v == {'a': {1: 2, 2: -3.5}, 'b c': 'x"y', 't': True}, 'a kept table is read', v)
expect([C.roughly(n) for n in (1, 12, 57, 100, 310, 1500)] == ['one', 'twelve', 'more than fifty', 'more than a hundred', 'more than three hundred', 'more than a thousand'], 'counts as remembered', [C.roughly(n) for n in (1, 12, 57, 100, 310, 1500)])

# --- a made-up camera ---
OBS = ('tick=1 map={map} at=0 0 0 facing=0\nhealth={hp}/100 power=1/1 (type 1)\nmoving=0 (0.0 yd left) attacking=0 target=f1 in_combat={fight} rooted=0 dead=0 casting=0\n'
       'money=12345 base_mana=0 level={level} items=1 free_slots=3 quests=1\nquest 7  [1] 5 2/9\nparty leader=1\n{mates}unit f1 entry 5 lvl 3 hp 1/1 3 yd bearing 0 faction 1\n')


class Fake(C.Show):
    def __init__(self, **cfg):
        home = tempfile.mkdtemp()
        base = {'wb': 'none', 'home': home, 'model': 'm', 'endpoint': 'none', 'kept': home, 'leave_out': ['Ownera'], 'never_say': [], 'answered': 1.0, 'seconds_between_lines': 0, 'glance_every_min': 0}   # no glance by chance in the other cases
        base.update(cfg)
        base.setdefault('lives', os.path.join(home, 'lives.jsonl'))
        super().__init__(base, {14: ('Durotar', 0), 362: ('Razor Hill', 14)})
        self.maps = {1: ('Kalimdor', 0), 489: ('Warsong Gulch', 3), 43: ('Wailing Caverns', 1), 369: ('Deeprun Tram', 0), 900: ('A New Field', 3)}
        self.sent, self.asked, self.kit, self.reads, self.n = [], [], dict(map=1, hp=90, fight=0, level=5, mates=''), [], 0
        self.people = {1: 'Hunta', 2: 'Heala', 3: 'Ownera'}

    def run(self, args, timeout=8):
        if args[0] == 'discover':
            return '\n'.join(json.dumps({'guid': g, 'character': n}) for g, n in self.people.items())
        name, verb = args[1], args[2]
        self.reads.append(verb)
        if verb in ('say', 'party', 'bgsay', 'raid'):
            self.sent.append((name, verb, args[3]))
            return 'sent'
        return {'obs': OBS.format(**self.kit), 'status': 'race=NightElf\nclass=Hunter\n', 'outdoors': 'map 1: outdoors; area 362 flags',
                'near': 'self:\n  3.0 yd  f1  Crag Boar                level 5 hp 9/9 moving\n  9.0 yd  0000000000000099  player                   level 5 hp 9/9\n  5.0 yd  f2  Searing Totem II         level 5 hp 9/9\n',
                'quests': 'quest 7 Boar War\n  kill Crag Boar: 2/9\n', 'loots': 'loot 1 of f: done, 4 copper\n'}.get(verb, '')

    def ask(self, messages):
        self.asked.append(messages)
        self.n += 1
        return self.answer() if getattr(self, 'answer', None) else 'So ' + ' '.join(random.Random(self.n * 10 + k).choice('bdfgklmnprst') + 'a' + random.Random(self.n * 77 + k).choice('bdglmnprst') + 'ow' for k in range(6))


class Stage:
    def __init__(self, **cfg):
        self.now, self.show = 1000.0, Fake(**cfg)
        self.path = os.path.join(self.show.cfg['home'], 'cam.json')
        self.slot = C.Slot(self.show, 'A', self.path, sleep=lambda s: None, clock=lambda: self.now)

    def camera(self, name, guid, filming=True):
        self.on = (name, guid, filming)

    def go(self, seconds):
        for _ in range(seconds):
            n, g, f = self.on
            json.dump({'at': self.now, 'current': n and {'camera': 'wow/%d' % g, 'label': n, 'session': 's', 'generation': 'x' if f else None}}, open(self.path, 'w'))
            self.slot.step()
            self.now += 1


s = Stage()
s.camera('Hunta', 1, False)
s.go(20)
expect(not s.show.sent, 'the picture has not begun: nothing said', s.show.sent)
s.camera('Hunta', 1)
s.go(6)
expect(len(s.show.sent) == 1 and s.show.sent[0][:2] == ('hunta', 'say'), 'then a line within six seconds, aloud, alone', s.show.sent)
s.go(60)
expect(3 <= len(s.show.sent) <= 5, 'and one every twenty seconds or so', len(s.show.sent))
user, rules = s.show.asked[0][1]['content'], s.show.asked[0][0]['content']
expect('Razor Hill, in Durotar' in user and 'Crag Boar' in user and 'Totem' not in user, 'the place and who is near are told', user)
of = lambda spark: s.slot.mind.messages(spark, [], [])[0][1]['content']
expect('2 done and 7 still to go' in of('quest') and 'Your purse' not in of('quest'), 'the errand is told when it is the subject, the purse is not', of('quest'))
expect('Your purse' in of('purse') and 'still to go' not in of('purse') and 'Your purse' not in of('joke'), 'the purse likewise', of('purse'))
kept, s.show.said = s.show.said, ['gold and more gold', 'my gold is gone', 'no gold today', 'a red boar']
expect('leave these' in of('joke') and 'gold' in of('joke').split('alone: ')[1] and 'boar' not in of('joke').split('alone: ')[1], 'words said too often lately are named', of('joke'))
s.show.said = kept
expect(s.show.rumours() is None and 'Folk say' not in of('odd'), 'no rumour file, no rumour')
R = os.path.join(s.show.cfg['home'], 'rumours.json')
json.dump({'weight': 999, 'heard': ['there will be fireworks one of these nights.']}, open(R, 'w'))
expect(s.slot.mind.spark(random.Random(1), [], 0) == 'rumour', 'what goes round becomes a subject as soon as the file is there')
s.show.said = ['fireworks tonight', 'fireworks for me', 'fireworks again']
expect('Folk say there will be fireworks' in of('rumour') and 'alone: fireworks' not in of('rumour') and 'Folk say' not in of('joke'), 'it is told when it is the subject and only then', of('rumour'))
open(R, 'w').write('{broken')
expect(s.show.rumours() is None, 'a broken file is no rumour')
os.remove(R)
s.show.said = kept
expect('Night Elf Hunter' in rules and 'other folk' not in user.replace('There are other folk about', ''), 'who it is', rules[:200])
n = len(s.show.sent)
s.show.kit['level'] = 6
s.go(12)
expect(len(s.show.sent) > n and any('just reached level 6' in a[1]['content'] for a in s.show.asked), 'a level gained is spoken of soon')
s.show.kit.update(fight=1, hp=20)
s.go(5)
s.show.kit.update(fight=0, hp=40)
s.go(15)
expect(any('barely alive' in a[1]['content'] for a in s.show.asked), 'and a near death')
n = len(s.show.sent)
s.camera(None, 0)
s.go(60)
expect(len(s.show.sent) == n, 'the camera gone: silence')

s = Stage()
s.show.kit['mates'] = 'member Heala 2 hp 9/9 6.0 yd\n'
s.camera('Hunta', 1)
s.go(8)
expect([x[:2] for x in s.show.sent] == [('hunta', 'party'), ('heala', 'party')], 'with a friend about: party chat, and an answer', s.show.sent)
s = Stage()
s.show.kit['mates'] = 'member Heala 2 hp 0/0 160.0 yd out-of-view\n'
s.camera('Hunta', 1)
s.go(8)
expect([x[:2] for x in s.show.sent] == [('hunta', 'say')], 'the friend far away: aloud, alone', s.show.sent)
s = Stage()
s.show.kit['map'] = 489
s.camera('Hunta', 1)
s.go(8)
expect([x[:2] for x in s.show.sent] == [('hunta', 'bgsay')] and 'Warsong Gulch' in s.show.asked[0][1]['content'], 'in a battleground: its chat', s.show.sent)

for what, name, guid, mates in (('one left out', 'Ownera', 3, ''), ('one we do not play', 'Stranger', 77, ''), ('in the company of one left out', 'Hunta', 1, 'member Ownera 3 hp 9/9 6.0 yd\n')):
    s = Stage()
    s.show.kit['mates'] = mates
    s.camera(name, guid)
    s.go(40)
    expect(not s.show.sent and not s.show.asked, what + ': not a word, not a request', s.show.sent)
s = Stage()
s.camera('Hunta', 1)
s.go(8)
s.show.people[9] = 'Babya'
s.camera('Babya', 9)
s.go(8)
expect([x[0] for x in s.show.sent] == ['hunta', 'babya'], 'one who came into the world since the list was read is known at once', s.show.sent)
s = Stage()
open(os.path.join(s.show.cfg['home'], 'off'), 'w').close()
s.camera('Hunta', 1)
s.go(40)
expect(not s.show.sent and not s.show.asked, 'the switch: silent')
os.remove(os.path.join(s.show.cfg['home'], 'off'))
s.go(10)
expect(len(s.show.sent) == 1, 'and on again')
s = Stage(dry=True)
s.camera('Hunta', 1)
s.go(40)
expect(s.show.asked and not s.show.sent and not set(s.show.reads) - set(C.READS), 'a dry run says nothing in the game', s.show.sent)
s = Stage()


def broken():
    raise OSError('down')


s.show.answer = broken
s.camera('Hunta', 1)
s.go(40)
expect(not s.show.sent and len(s.show.asked) == 1, 'a model that is down: silence, and not asked again at once', len(s.show.asked))
s = Stage()
s.show.answer = lambda: 'Hello viewers'
s.camera('Hunta', 1)
s.go(5)
expect(not s.show.sent and len(s.show.asked) == 2, 'an unfit line is not said; one more try', (s.show.sent, len(s.show.asked)))
s = Stage()


def moved():
    json.dump({'at': s.now, 'current': None}, open(s.path, 'w'))
    return 'A fine day for it'


s.show.answer = moved
s.camera('Hunta', 1)
s.go(5)
expect(not s.show.sent, 'the camera left while the model thought: not said')

# --- which map is what, from the game's own table ---
def table(folder, name, records):
    cols, strings, out = 66, b'\0', b''
    for r in records:
        row = [0] * cols
        for at, v in r.items():
            if isinstance(v, str):
                row[at], strings = len(strings), strings + v.encode() + b'\0'
            else:
                row[at] = v
        out += struct.pack('<%dI' % cols, *row)
    with open(os.path.join(folder, name), 'wb') as f:
        f.write(b'WDBC' + struct.pack('<4I', len(records), cols, cols * 4, len(strings)) + out + strings)


home = tempfile.mkdtemp()
table(home, 'Map.dbc', [{0: 0, 2: 0, 5: 'Eastern Kingdoms'}, {0: 30, 2: 3, 5: 'Alterac Valley'}, {0: 36, 2: 1, 5: 'Deadmines'}, {0: 628, 2: 3, 5: 'Isle of Conquest'}])
expect(C.maps_of(home) == {0: ('the Eastern Kingdoms', 0), 30: ('Alterac Valley', 3), 36: ('Deadmines', 1), 628: ('the Isle of Conquest', 3)}, 'names and kinds of maps are read', C.maps_of(home))
for m, chan, told in ((900, 'bgsay', 'You are in A New Field.'), (43, 'say', 'You are in Wailing Caverns, a dungeon.'), (369, 'say', 'the train under the mountains'), (1, 'say', 'Razor Hill, in Durotar.')):
    s = Stage()
    s.show.kit['map'] = m
    s.camera('Hunta', 1)
    s.go(8)
    expect([x[1] for x in s.show.sent] == [chan] and told in s.show.asked[0][1]['content'], 'map %d: %s' % (m, chan), (s.show.sent, s.show.asked[0][1]['content']))


# --- a birth and a farewell ---
def write(s, **v):
    with open(s.show.cfg['lives'], 'a') as f:
        f.write(json.dumps(dict({'v': 1, 'guid': '0000000000000001', 'name': 'Hunta', 'at': s.now, 'reason': 'early'}, **v)) + '\n')


s = Stage()
write(s, event='birth', stage='notice', moment_at=s.now + 120, parents=[{'guid': '7', 'name': 'Mamawow'}, {'guid': '8', 'name': 'Papawow'}])
s.camera('Hunta', 1)
s.go(100)
said = [a[1]['content'] for a in s.show.asked]
expect(len(s.show.sent) >= 3 and all('came into the world a moment ago' in x and 'Mamawow and Papawow' in x for x in said) and {k for k in C.TURNS['birth'] if any(C.SPARKS[k] in x for x in said)} == set(C.TURNS['birth']), 'one newly born speaks of that, each of its subjects once', said)
expect('No memories' in s.show.asked[0][0]['content'], 'and remembers nothing')
s.go(20)
write(s, event='birth', stage='moment')
n = len(s.show.asked)
s.go(40)
expect('very first steps' in s.show.asked[n][1]['content'] and 'came into the world' not in s.show.asked[-1][1]['content'], 'it sets out, and is one like any other', s.show.asked[n][1]['content'])

s = Stage()
end = s.now + 120
write(s, event='death', stage='notice', moment_at=end)
s.camera('Hunta', 1)
times, real = [], s.show.speak
s.show.speak = lambda *a: (times.append(s.now), real(*a))
s.go(120)
write(s, event='death', stage='moment')
s.go(40)
expect(times[-1] == end - 15 and all(b - a >= 9 for a, b in zip(times, times[1:])), 'a farewell: the last words fifteen seconds before the moment, then silence', (times, end))
expect(C.SPARKS['goodbye'] in s.show.asked[-1][1]['content'] and 'at peace' in s.show.asked[-1][0]['content'] and not any('early' in m['content'] for a in s.show.asked for m in a), 'they are a goodbye, and why it ends is told to nobody')
s.go(30)
expect(len(times) and times[-1] > end + 45 and 'ends here today' not in s.show.asked[-1][1]['content'], 'still here when the standing is over: it lives on, and talks so', times)
s = Stage()
write(s, event='death', stage='notice', moment_at=s.now + 120)
write(s, event='death', stage='cancel')
with open(s.show.cfg['lives'], 'a') as f:
    f.write('{"half a li')
s.camera('Hunta', 1)
s.go(8)
expect(len(s.show.sent) == 1 and 'goodbye' not in s.show.asked[0][1]['content'], 'a farewell called off: a day like any other')
for verb in ('raid', 'cast', 'goto', 'whisper', 'yell', 'quit', 'brain'):
    try:
        s.show.ctl('Hunta', verb, 'x')
        expect(False, 'never sent: ' + verb)
    except ValueError:
        expect(True, 'never sent: ' + verb)
print('%d wrong' % bad if bad else 'all good')
sys.exit(1 if bad else 0)


# The glance: the line is made first, the character is asked to turn, and it is said when their own count shows the turn.
g = Stage(glance_every_min=0.0001)
count = {'n': 0}
g.show.about_turns = lambda name: count['n']
def turn(name):
    count['n'] += 1
    g.show.glanced = name
g.show.glance = turn
g.camera('Hunta', 1)
g.go(12)
expect(getattr(g.show, 'glanced', None) == 'Hunta' and 'watched' in g.slot.mind.used and any('tired of being watched' in a[1]['content'] for a in g.show.asked),
       'on air and at ease: asked to turn, and the line about being watched is said', g.slot.mind.used)
# One that does not turn (a policy that does not know the word): nothing is said about it.
h = Stage(glance_every_min=0.0001)
h.show.about_turns = lambda name: 0
h.show.glance = lambda name: None
h.camera('Hunta', 1)
h.go(12)
expect('watched' not in h.slot.mind.used, 'no turn: no such line', h.slot.mind.used)
# Switched off: never asked.
k = Stage(glance_every_min=0)
k.show.glance = lambda name: setattr(k.show, 'glanced', name)
k.camera('Hunta', 1)
k.go(30)
expect(not hasattr(k.show, 'glanced'), 'glance_every_min 0: never', '')
# An older turn drops out of the ten seconds while we wait: 1, 0, then 1 is still the turn.
d = Stage(glance_every_min=0.0001)
seq = iter([1, 1, 0, 0, 1, 1, 1, 1])
d.show.about_turns = lambda name: next(seq, 1)
d.show.glance = lambda name: None
d.camera('Hunta', 1)
d.go(4)
expect('watched' in d.slot.mind.used, 'a rise after a fall is the turn', d.slot.mind.used)
# The real reading, not a stand-in: the character's own line, and nothing where there is none. (A method of the
# name of the turns table, 26 Dec: every glance that came due failed, and the stand-ins above hid it.)
r = Stage(glance_every_min=0.0001)
real = r.show.run
r.show.run = lambda args, timeout=8: 'character=Hunta\nabout_turns_10s=3\n' if args[-1] == 'discover' and args[0] == 'ctl' else real(args, timeout)
expect(r.show.about_turns('Hunta') == 3 and isinstance(r.show.turns, dict), 'the count is read from the character itself', r.show.about_turns('Hunta'))
r.camera('Hunta', 1)
r.go(12)
expect(not any('failed' in str(x) for x in r.show.sent), 'a due glance with the real reading does not fail', r.show.sent)
# The switcher's one file for all its cameras: each slot follows its own lane; a file nobody writes any more says nothing.
one = os.path.join(tempfile.mkdtemp(), 'on-air.json')
json.dump({'version': 1, 'at': 1000.0, 'on_air': 'WB_A', 'lanes': {'WB_A': {'character': 'Hunta', 'camera': '1', 'since': 990.0, 'preparing': None},
          'WB_B': {'character': None, 'camera': None, 'since': None, 'preparing': None}}}, open(one, 'w'))
expect(C.slot_state(one + '#WB_A', 1002) == ('Hunta', 1, 990.0, True), 'a lane of the switcher', C.slot_state(one + '#WB_A', 1002))
expect(C.slot_state(one + '#WB_B', 1002) is None and C.slot_state(one + '#WB_C', 1002) is None, 'an empty or missing lane is nobody')
expect(C.slot_state(one + '#WB_A', 1040) is None, 'an old file is nobody')
