#!/usr/bin/env python3
"""Checks of tools/wb_banter.py with a made-up party, log and model: events from log lines only, silence in a
fight and behind the switch, the rate cap, no line twice, nothing sent but party chat and emotes.
Run: python3 -B dev/test_banter.py"""
import contextlib, io, re
import json, os, sys, tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import wb_banter as B

bad = 0


def expect(ok, what, got=''):
    global bad
    print('ok   ' if ok else 'WRONG', what, '' if ok else got)
    if not ok:
        bad += 1


SPELL = {'Tanka': 'Sunder Armor', 'Heala': 'Flash Heal', 'Maga': 'Frostbolt', 'Roga': 'Sinister Strike', 'Hunta': 'Arcane Shot'}
WORDS = ['apple', 'birch', 'cedar', 'delta', 'ember', 'flint', 'grove', 'heron', 'ivory', 'jolly', 'kelp', 'lotus']
NAMES = ['Tanka', 'Heala', 'Maga', 'Roga', 'Hunta']
CLASS = {'Tanka': 'Warrior', 'Heala': 'Priest', 'Maga': 'Mage', 'Roga': 'Rogue', 'Hunta': 'Hunter'}


def party(answers=None, **cfg):
    tmp = tempfile.mkdtemp()
    logf = os.path.join(tmp, 'p.log')
    open(logf, 'w').write('00:00:00.000 INF Tanka: lua: DG 1.0 boss down Old History\n')
    c = {'wb': 'none', 'home': os.path.join(tmp, 'banter'), 'model': 'm', 'endpoint': 'http://127.0.0.1:1/v1', 'seconds_between_lines': 0}
    c.update(cfg)
    p = B.Party(c, 'p', {'log': logf, 'members': NAMES})
    p.sent, p.asked, p.combat, p.mana = [], [], set(), 300

    def ctl(name, *args, timeout=8):
        if args[0] not in B.CTL:
            raise ValueError(args[0])
        p.sent.append((name,) + args)
        if args[0] == 'status':
            return 'level=%s\nrace=Human\nclass=%s\nmap=43\n' % (getattr(p, 'levels', {}).get(name, '20'), CLASS[name])
        if args[0] == 'obs':
            return 'health=%d/100 power=%d/1000 (type %d)\nin_combat=%d rooted=0 dead=0\n' % (getattr(p, 'health', 30), p.mana, 0 if name != 'Tanka' else 1, 1 if name in p.combat else 0)
        if args[0] == 'spells':
            return '3 known:\n  81 Dodge (Passive)\n  116 %s (Rank 1)\n  205 %s (Rank 2)\n  203 Unarmed\n' % ((SPELL[name],) * 2)
        if args[0] == 'chat':
            return 'seq=3\n1\t0\twhisper\tStranger\ta secret\n2\t0\tparty\tHeala\tmana\n3\t0\temote\tMaga\tcheers\n' if p.since is not None else 'seq=0\n'
        return 'sent\n'
    p.ctl = ctl
    queue = list(answers or [])

    def ask(name, e, before):
        p.asked.append((name, e['kind'], before, p.messages(name, e, before)))
        if not queue:
            return '%s%s %s says %s' % (e['boss'] + ' ' if e['kind'] == 'boss' and not before else '', WORDS[len(p.asked) % len(WORDS)], WORDS[-len(p.asked)], name)
        a = queue.pop(0)
        if isinstance(a, Exception):
            raise a
        return a
    p.ask = ask
    p.logf = logf
    return p


def ev(row):
    """A row written here short, as the policies' event line (examples/brains/dungeon/events.lua); any other row as it is."""
    m = re.match(r'(.*?\bINF |)(\w+): lua: DG ([\d.]+) (.*)$', row)
    if not m:
        return row
    who, t, text = m[2], m[3], m[4]
    for kind, pat, fields in (
            ('fight_start', r'fight (\d+) size=(\d+) of \d+.*? first=(.+?)(?: healer=\S*)?$', lambda g: {'fight': int(g[1]), 'size': int(g[2]), 'first': g[3]}),
            ('fight_over', r'fight (\d+) over seconds=([\d.]+) hp=([\d.]+)(?: most=(\d+))?', lambda g: {'fight': int(g[1]), 'seconds': float(g[2]), 'hp': float(g[3]), 'most': int(g[4] or 0), 'leader_died': 'leader died' in text}),
            ('wipe', r'wipe: all five down', lambda g: {'fight': 1}),
            ('boss', r'boss down (.+?)(?: \(seen by (\w+)\))?$', lambda g: dict({'name': g[1], 'entry': 1}, **({'seen_by': g[2]} if g[2] else {}))),
            ('run_end', r'run (\d+) end (\S+) seconds=(\d+) .*?kills=(\d+) bosses=(\d+) .*?deaths=(\d+) wipes=(\d+)', lambda g: dict(zip(('run', 'instance', 'seconds', 'kills', 'bosses', 'deaths', 'wipes'), [int(x) if x.isdigit() else x for x in g.groups()]))),
            ('run_start', r'run (\d+) (start|taken up) ?(\w*)', lambda g: {'run': int(g[1]), 'instance': g[3], 'fresh': g[2] == 'start'}),
            ('died', r'died(?:: by (.+?) \(.*|: .*)?$', lambda g: dict({'who': who}, **({'by': g[1]} if g[1] else {}))),
            ('big_pull', r'big pull: (\d+)', lambda g: {'expected': int(g[1])}),
            ('sap', r'sap (failed|holds)', lambda g: {'ok': g[1] == 'holds'}),
            ('healer_dry', r'the healer is dry', lambda g: {'who': 'Heala'})):
        g = re.match(pat, text)
        if g:
            return '%s%s: lua: EV %s' % (m[1], who, json.dumps(dict({'v': 1, 'kind': kind, 't': float(t)}, **fields(g)), separators=(',', ':')))
    return row


def write(p, *rows):
    with open(p.logf, 'a') as f:
        for r in rows:
            f.write('12:00:00.000 INF %s\n' % ev(r))


def said(p):
    return [s for s in p.sent if s[1] in ('party', 'emote')]


M = {n.lower(): n for n in NAMES}
# 1. Events from the log's own lines; other characters and other lines are nothing.
e = B.parse(ev('01:02:03.004 INF Tanka: lua: DG 55.0 boss down Hamhock'), M)
expect(e and e['kind'] == 'boss' and 'Hamhock' in e['fact'], 'a boss down line is an event', e)
e = B.parse(ev('01:02:03.004 INF Roga: lua: DG 55.0 died'), M)
expect(e and e['kind'] == 'died' and e['who'] == 'Roga', 'a death is an event, by whom', e)
expect(B.parse(ev('01:02:03.004 INF Tanka: lua: DG 55.0 tank story (roga died): rage 0'), M) is None, 'a tank story is no second death')
expect(B.parse(ev('01:02:03.004 INF Other: lua: DG 55.0 died'), M) is None, 'another party\'s line is nothing')
expect(B.parse(ev('01:02:03.004 INF Tanka: lua: DG 55.0 big pull: 1 (pack 1, 0 near it), plan=far'), M) is None and B.parse(ev('01:02:03.004 INF Tanka: lua: DG 55.0 big pull: 4 (pack 3, 1 near it), plan=far'), M), 'a pull of one or two is not a big one, whatever the log calls it')
expect(B.parse('01:02:03.004 INF Maga: level 20 -> 21', M)['level'] == 21, 'a level')
expect(B.parse('01:02:03.004 INF Heala: lua: roll: need on Staff of Tests', M)['item'] == 'Staff of Tests', 'a need roll')
expect(B.parse('01:02:03.004 INF Heala: lua: roll: greed on Moss Agate', M)['weight'] == 0, 'a greed roll is no event to speak of')
e = B.parse('01:02:03.004 INF Tanka: roll won: Heala need 87 on Staff of Tests', M)
expect(e and e['kind'] == 'roll_won' and e['who'] == 'Heala' and '87' in e['fact'] and 'Staff of Tests' in e['fact'], 'a need roll won is about the winner, whoever logged it', e)
expect(B.parse('01:02:03.004 INF Tanka: roll won: Heala greed 50 on Moss Agate', M) is None, 'a greed roll won is nothing')
expect(B.parse('01:02:03.004 INF Tanka: roll won: Heala need 50 on item 1234', M) is None, 'an item with no name yet is not spoken of')
expect(B.parse('01:02:03.004 INF Tanka: roll won: Stranger need 50 on Staff of Tests', M) is None, 'nor a winner who is not one of the five')
e = B.parse(ev('01:02:03.004 INF Tanka: lua: DG 9.0 fight 3 over seconds=75.0 hp=0.20 most=4'), M)
expect(e['kind'] == 'close' and '20%' in e['fact'], 'a long fight ended low is a close call', e)
expect(B.parse(ev('01:02:03.004 INF Tanka: lua: DG 9.0 fight 3 over seconds=12.0 hp=0.90 most=1'), M)['weight'] == 0, 'an easy fight is not worth a word')

# 2. The log is read from its end: history is never spoken of.
p = party()
p.tick(1000)
expect(not p.asked and not p.queue, 'the first pass starts at the log\'s end', p.queue)

# 3. A boss down: one line, one or two answers, each one request, all in party chat.
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(len(p.asked) == 3 and len(said(p)) == 3 and all(s[1] == 'party' for s in said(p)), 'a boss down: a line and two answers', said(p))
expect(p.asked[1][2] and p.asked[1][2][0] == p.asked[0][0], 'the answer is to the one who spoke', p.asked[1][2])
expect(len({a[0] for a in p.asked}) == 3, 'three different voices', [a[0] for a in p.asked])
text = json.dumps(p.asked[0][3])
expect('Hamhock' in text and 'Old History' not in text, 'the prompt carries the event and no history')
expect('a secret' not in json.dumps(p.asked[-1][3]) and 'Stranger' not in json.dumps(p.asked[-1][3]), 'a whisper never reaches a prompt')
expect(all(s[1] in B.CTL for s in p.sent), 'nothing sent but chat, status, obs, party, emote', p.sent)

# 4. The rate: nothing more within the minute, however much happens.
write(p, 'Maga: level 20 -> 21')
p.tick(1030)
expect(len(p.asked) == 3, 'no second exchange within a minute', len(p.asked))
p.tick(1075)
expect(len(p.asked) == 5 and p.asked[3][0] != 'Maga' and p.asked[4][0] == 'Maga', 'a level: another opens, the one it is about answers', [a[0] for a in p.asked[3:]])

# 5. Never in a fight: by the log, and by the speaker's own observation.
p = party(answers=['Roga died quick there.', 'So it goes.']); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=3 of 3 plan=far first=Thing', 'Roga: lua: DG 61.0 died')
p.tick(1010)
expect(not p.asked, 'a death in a fight: nothing said while it is on')
write(p, 'Tanka: lua: DG 70.0 fight 4 over seconds=20.0 hp=0.80 most=3')
p.tick(1012)
expect(not p.asked, 'nor in the first seconds after it')
p.tick(1020)
expect(len(p.asked) == 2 and p.asked[0][0] != 'Roga' and p.asked[1][0] == 'Roga', 'then one speaks of it and the dead one answers', [a[0] for a in p.asked])
p = party(); p.tick(1000)
p.combat = set(NAMES)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(not p.asked and len(p.queue) == 1, 'all in combat by their own observation: kept for later, nothing asked', p.asked)
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
real = p.ask
p.ask = lambda n, e, b: (p.combat.update(NAMES), real(n, e, b))[1]
p.tick(1010)
expect(len(p.asked) == 1 and not said(p), 'a fight that began while the model thought: the line is not said', said(p))

# 6. The switch: no request, no line, and nothing saved up for later.
p = party(); p.tick(1000)
os.makedirs(p.cfg['home'], exist_ok=True)
open(p.switch, 'w').close()
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(not p.asked and not said(p), 'switched off: no request and no line')
os.remove(p.switch)
p.tick(1020)
expect(not p.asked, 'switched on again: what happened meanwhile is not brought up')
write(p, 'Tanka: lua: DG 60.0 boss down Targorr')
p.tick(1030)
expect(len(p.asked) == 3, 'and the next event is spoken of', len(p.asked))

# 7. The model slow or down: silence and a back-off, nothing raised.
p = party(answers=[TimeoutError('timed out')]); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(len(p.asked) == 1 and not said(p) and p.down_until > 1010, 'the model down: silence, and a wait before the next request')
write(p, 'Tanka: lua: DG 60.0 boss down Targorr')
p.tick(1030)
expect(len(p.asked) == 1, 'no request during the wait')

# 8. No line twice; SILENT is silence; a line never opens like a command; mentions of a model are dropped.
p = party(answers=['Big ugly ogre, that Hamhock.', 'SILENT']); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(len(said(p)) == 1 and len(p.asked) == 2, 'SILENT ends the exchange', said(p))
p.queue.append({'kind': 'boss', 'who': 'Tanka', 'weight': 5, 'fact': 'x', 'at': 1100, 'boss': 'Hamhock'})
p.ask = lambda n, e, b: 'That Hamhock, big ugly ogre!'
p.exchange(1100)
expect(len(said(p)) == 1, 'the same words again are dropped', said(p))
expect(B.clean('.server shutdown now', 'Roga', 110)[0] == 'Server shutdown now', 'a leading dot is cut', B.clean('.server shutdown now', 'Roga', 110))
expect(B.clean('/g hello', 'Roga', 110)[0] == 'G hello', 'a leading slash is cut')
expect(B.clean('As an AI I cannot', 'Roga', 110)[0] is None, 'a line about being a model is dropped')
expect(B.clean('<think>hm</think>\nRoga: "Nice pull."\nEMOTE cheer', 'Roga', 110) == ('Nice pull.', 'cheer'), 'thinking, the name and quotes are cut; the emote is read', B.clean('<think>hm</think>\nRoga: "Nice pull."\nEMOTE cheer', 'Roga', 110))
expect(B.clean('Fine.\nEMOTE explode', 'Roga', 110) == ('Fine.', None), 'an emote off the list is nothing')
expect(B.clean('word ' * 60, 'Roga', 110)[0] is None, 'a line too long with no sentence that fits is dropped')
expect(B.clean('Nice pull. ' + 'word ' * 60, 'Roga', 110)[0] == 'Nice pull.', 'a line too long keeps the whole sentences that fit')
expect(B.clean('I am at 340 mana, go easy.', 'Roga', 110, 'Tanka rolled need on Gloves.')[0] is None, 'a number the log did not give is dropped')
expect(B.clean('An 87, lucky you.', 'Roga', 110, 'Heala won Staff with a need roll of 87.')[0] == 'An 87, lucky you.', 'a number from the event may be said')
expect(B.clean('release now, all of you', 'Roga', 110)[0] is None, 'a line opening with a word the policies use is dropped')
expect(B.clean('Shop: closed', 'Roga', 110)[0] is None, 'whatever its case or punctuation')
expect(B.clean('releasing my grip on hope', 'Roga', 110)[0] == 'Releasing my grip on hope', 'another word is fine, and a line opens with a capital')

# 9. Emotes only when switched on; --dry says nothing in the game.
p = party(answers=['Down goes Hamhock.\nEMOTE cheer', 'SILENT'], emotes=True); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect([s[1] for s in said(p)] == ['party', 'emote'] and said(p)[1][2] == 'cheer', 'an emote from the list is sent when emotes are on', said(p))
p = party(answers=['Down goes Hamhock.\nEMOTE cheer', 'SILENT']); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect([s[1] for s in said(p)] == ['party'], 'no emote when they are off', said(p))
p = party(dry=True); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(len(p.asked) == 3 and not said(p), 'dry: asked, nothing said in the game', said(p))

# 10. What was lived is kept and shapes the voice; a long drink takes three lines of it.
p = party(); p.tick(1000)
write(p, 'Roga: lua: DG 61.0 died', 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
q = B.Party(p.cfg, 'p', {'log': p.logf, 'members': NAMES})
expect(q.led['chars']['Roga'].get('deaths') == 1 and q.led['bosses'] == ['Hamhock'] and len(q.led['said']) == 3, 'the ledger survives a restart', q.led)
q.ctl = p.ctl
expect('rogue' in q.persona('Roga') and 'Dry and sly' in q.persona('Roga'), 'the persona tells who speaks: class and a voice', q.persona('Roga'))
expect('died' not in q.persona('Roga') and 'Hamhock' not in p.persona('Roga') and 'runs' not in q.persona('Roga'), 'and nothing lived: history is not for saying', (p.persona('Roga'), q.persona('Roga')))
p = party(answers=['Hamhock is down and my mana is gone.', 'SILENT']); p.tick(1000); p.mana = 100
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
out = io.StringIO()
with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
    p.tick(1010)
expect('(given:' in out.getvalue() and 'mana nearly empty)' in out.getvalue(), 'a said line about mana is logged with the mana it was given', out.getvalue())
open(p.book, 'w').write('[1, 2]')
q = B.Party(p.cfg, 'p', {'log': p.logf, 'members': NAMES})
expect(q.led['said'] == [] and q.led['chars'] == {}, 'a ledger of another shape starts a new one')
p = party(); p.tick(1000)
row = 'Maga: lua: EV {"v":1,"kind":"drinking","t":60,"who":"Maga"}'
write(p, row, row)
p.tick(1005)
expect(not p.queue and not p.asked, 'two drinking lines are nothing')
write(p, row)
p.tick(1010)
expect(len(p.asked) == 2 and p.asked[0][1] == 'long_drink' and p.asked[1][0] == 'Maga', 'three within a minute and a half: a long drink, and the drinker answers', p.asked)
text = p.asked[0][3][0]['content'] + p.asked[0][3][1]['content']
expect('never promise it' in text and 'is waiting' not in text and 'we wait' not in text.lower(), 'what the party does next is not promised, and no example or fact promises it', text)

# The tank's health at a fight's end, in words that fit what a viewer sees on the bar; and which of them the tank is.
for hp, want in ((0.99, 'the tank Tanka ended it at nearly full health (how much it was hurt'), (0.89, 'the tank Tanka ended it lightly hurt'), (0.6, 'the tank Tanka ended it bruised')):
    p = party(); p.tick(1000)
    write(p, 'Tanka: lua: DG 50.0 big pull: 5', 'Tanka: lua: DG 60.0 fight 7 size=1 of 5 plan=hold first=Deviate Viper healer=100%',
          'Tanka: lua: DG 80.0 fight 7 over seconds=20.0 hp=%.2f most=5' % hp)
    p.tick(1010); p.tick(1020)
    expect(p.asked and want in p.asked[0][3][1]['content'], 'at %.2f: %s' % (hp, want), p.asked and p.asked[0][3][1]['content'])

# 10b. A roll won, logged by all five, is one event; another opens and the winner answers.
p = party(); p.tick(1000)
write(p, *['%s: roll won: Heala need 87 on Staff of Tests' % n for n in NAMES])
p.tick(1010)
expect(len(p.asked) == 2 and p.asked[0][0] != 'Heala' and p.asked[1][0] == 'Heala' and not p.queue, 'five lines of one roll: one exchange, the winner answers', [a[0] for a in p.asked])
expect(p.led['chars']['Heala'].get('won') == ['Staff of Tests'] and 'Staff' not in p.persona('Heala'), 'and it is kept in the ledger, not told as lived', p.led['chars']['Heala'])
# Who else rolled is told: untold, the winner teased one who had passed for a roll never made.
WON = ['%s: roll won: Heala need 87 on Staff of Tests' % n for n in NAMES]
for votes, want, no, what in (
        (['Roga: lua: roll: pass on 1234, bags full', 'Heala: lua: roll: need on Staff of Tests'], 'Nobody else rolled on it: the others passed.', 'Also rolled', 'the others passed: told so'),
        (['Heala: lua: roll: need on Staff of Tests', 'Roga: lua: roll: greed on Staff of Tests', 'Tanka: lua: roll: greed on Moss Agate'], 'Also rolled on it: Roga.', 'Tanka.', 'one more rolled, and a roll on another item is not one on this'),
        ([], 'with a need roll of 87.', 'else rolled', 'no roll of the winner seen: nothing is said of the others')):
    p = party(); p.tick(1000)
    write(p, *votes, *WON)
    p.tick(1010)
    told = [x for x in p.asked[0][3][1]['content'].split('\n') if 'need roll of' in x]
    expect(told and want in told[0] and no not in told[0], what, told)

# 12. What a viewer could check comes from the facts; feeling and opinion are free.
p = party(answers=['Roga dead, and still a thing of beauty, that pull.', 'My pet is jealous of all of you.']); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=2 of 6 plan=far first=Deviate Viper healer=100%', 'Tanka: lua: DG 60.5 big pull: 6 (pack 3, 3 near it), plan=far',
      'Roga: lua: DG 61.0 died', 'Tanka: lua: DG 70.0 fight 4 over seconds=48.0 hp=0.30 most=6')
p.tick(1010); p.tick(1020)
text = p.asked[0][3][1]['content']
expect('6 enemies' in text and 'Deviate Viper' in text and '48 seconds' in text and 'badly hurt' in text and 'Died in it: Roga.' in text, 'the facts tell the fight: size, first enemy, length, the tank at the end, who died', text)
expect("Heala the healer's mana right now: low." in text and 'No loot is known of' in text, 'and the healer\'s mana as a word, and that no loot is known', text)
R = p.asked[0][3][0]['content']
expect('are all you know' in R and 'what you or anyone did in the fight' in R and SPELL[p.asked[0][0]] not in R, 'the rules: the facts are all it knows, what was done in the fight is not for saying, and no spell is offered', R)
expect('"again"' in R and '"as always"' in R, 'the rule on history names "again" and "as always"', R)
expect(not [l for ls in B.EXAMPLES.values() for l in ls if re.search(r'\b(again|always|another|usual|first|last)\b', l, re.I)], 'and no example line breaks it')
expect('The place: the Wailing Caverns, a cave.' in p.asked[0][3][1]['content'], 'the place is a fact', p.asked[0][3][1]['content'])
expect('exactly as given' in R and 'belongs to the one who won it' in R and 'You are %s: speak to the others' % p.asked[0][0] in R, 'the rules: a fact is kept as given, loot is its winner\'s, nobody speaks to itself', R)
expect('Lines of the right shape' in R and ('Orla' in R or 'Grimtooth' in R), 'with two or three lines of the right shape for this kind of event', R)
expect('talk, not fact' in p.asked[1][3][1]['content'], 'the answerer gets the first line marked as talk')
expect(len(said(p)) == 2, 'feeling and boasting pass', said(p))
F = 'A big pull of 6 enemies. Nobody died in it.'
expect(B.invented('Thirty-fourty mana and climbing', F, [], False), 'a number in words that was not given is caught')
expect(B.invented('Six at once, lovely', F, [], False) is None, 'a number in words that was given may be said')
expect(B.invented('That one was mine, no one else', F, [], False) is None, '"one" is not a count')
expect(B.invented('Level twenty two already', 'Hunta just reached level 22.', [], False) is None, 'twenty two is 22')
expect(B.invented('Your voidbolt spam carried', F, ['Frostbolt', 'Fireball'], False), 'a spell that is in nobody\'s book is caught')
expect(B.invented('My Frostbolt did the work', F, ['Frostbolt', 'Fireball'], False) is None, 'the speaker\'s own spell may be named')
expect(B.invented('Shadow Bolt for the win', F, ['Frostbolt'], False), 'another class\'s spell is caught, two words or one')
expect(B.invented('Good shot, that', F, [], False) is None, 'plain speech is not a spell')
expect(B.invented('He dropped that robe though', F, [], False), 'loot nobody rolled on is caught')
expect(B.invented('That robe dropped for me', F, [], True) is None, 'loot may be spoken of when it was rolled on')
expect(B.invented('Sixty-six seconds and nobody dropped', F + ' It took 66 seconds.', [], False) is None, 'nobody dropped is about dying, not loot')
expect(B.invented('Wrap it up, Ratzquil is hungry', F, [], False, NAMES), 'a name nobody gave (a pet, a place) is caught')
expect(B.invented('Wrap it up, Roga. Good pull, Tanka', F, [], False, NAMES) is None, 'the party\'s own names may be said')
expect(B.invented('That Viper never saw my Frostbolt', F + ' The first of them Deviate Viper.', ['Frostbolt'], False, NAMES) is None, 'and names from the facts and the spellbook')
p = party(); p.tick(1000); p.mana = 900
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect('mana' not in p.asked[0][3][1]['content'], 'the healer\'s mana is no fact while it is not low', p.asked[0][3][1]['content'])

expect('is in good health now' not in text, 'a tank still hurt is not called healed', text)
p = party(); p.tick(1000); p.health = 99
write(p, 'Tanka: lua: DG 60.0 fight 4 size=1 of 3 plan=far first=Hamhock healer=100%')
p.tick(1001)
write(p, 'Tanka: lua: DG 70.0 boss down Hamhock', 'Tanka: lua: DG 70.0 fight 4 over seconds=31.0 hp=0.48 most=3')
p.tick(1010); p.tick(1020)
text = p.asked[0][3][1]['content']
expect('badly hurt, and is in good health now' in text, 'a tank hurt in the fight and healed since is told as healed', text)
# 13. Loot rolled on reaches the facts with its winner; big pulls once in ten minutes; no subject twice running.
p = party(); p.tick(1000)
write(p, *['%s: roll won: Heala need 87 on Staff of Tests' % n for n in NAMES], 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect('Loot rolled on: Staff of Tests, won by Heala.' in p.asked[0][3][1]['content'], 'a boss down with loot: the item and its winner are facts', p.asked[0][3][1]['content'])
expect(p.asked[0][3][1]['content'].count('Staff of Tests, won by Heala') == 1, 'one roll that all five clients logged is told once, not five times', p.asked[0][3][1]['content'])
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 59.0 fight 3 size=1 of 2 plan=far first=Old Enemy healer=100%', 'Tanka: lua: DG 59.5 fight 3 over seconds=58.0 hp=1.00 most=2')
p.tick(1002)
write(p, 'Tanka: lua: DG 60.5 big pull: 6 (pack 3, 3 near it), plan=far')
p.tick(1010); p.tick(1012)
expect(not p.asked, 'a big pull is not spoken of before it is fought', len(p.asked))
write(p, 'Tanka: lua: DG 60.6 fight 4 size=1 of 6 plan=far first=New Enemy healer=100%')
p.tick(1014)
write(p, 'Tanka: lua: DG 61.5 fight 4 over seconds=29.0 hp=0.83 most=6')
p.tick(1044); p.tick(1050)
text = p.asked[0][3][1]['content'] if p.asked else ''
expect('29 seconds' in text and 'New Enemy' in text and '58 seconds' not in text and 'Old Enemy' not in text, 'and then with its own fight\'s facts, not those of the fight before', text)
n = len(p.asked)
write(p, 'Tanka: lua: DG 60.5 big pull: 5 (pack 3, 2 near it), plan=far', 'Tanka: lua: DG 60.6 fight 5 size=1 of 5 plan=far first=New Enemy healer=100%')
p.tick(1200)
write(p, 'Tanka: lua: DG 61.5 fight 5 over seconds=9.0 hp=0.83 most=5')
p.tick(1210); p.tick(1220)
expect(n == 2 and len(p.asked) == n, 'a second big pull within ten minutes is not spoken of', len(p.asked))
# The number a big pull is logged with is a forecast: what came is told, and a forecast that did not come is not.
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 big pull: 4 (pack 2, 2 near it), plan=back', 'Tanka: lua: DG 60.5 fight 6 size=1 of 4 plan=back first=Defias Henchman healer=100%')
p.tick(1002)
write(p, 'Tanka: lua: DG 66.8 fight 6 over seconds=6.3 hp=0.86 most=2 anchor_gap=4')
p.tick(1010); p.tick(1020)
expect(not p.asked and not p.queue, 'four expected and two came: not told as a big pull', [a[1] for a in p.asked])
write(p, 'Tanka: lua: DG 90.0 big pull: 6 (pack 6, 0 near it), plan=far', 'Tanka: lua: DG 90.5 fight 7 size=1 of 6 plan=far first=Defias Miner healer=100%')
p.tick(1030)
write(p, 'Tanka: lua: DG 110.0 fight 7 over seconds=20.0 hp=0.86 most=4')
p.tick(1040); p.tick(1050)
text = p.asked[0][3][1]['content'] if p.asked else ''
expect('4 enemies at once' in text and not re.search(r'\b6\b', text), 'six expected and four came: told as four, and the pull before did not use up the turn', text)
p = party(answers=['I need a drink after that Hamhock.', 'SILENT', 'Out of mana again after Targorr, me.', 'Fine work, all.']); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
write(p, 'Tanka: lua: DG 60.0 boss down Targorr')
p.tick(1100)
expect(len(said(p)) == 1 and 'leave that subject alone' in p.asked[2][3][1]['content'], 'the last exchange\'s subject again is dropped, and the model is told to leave it', said(p))
write(p, 'Tanka: lua: DG 60.0 the healer is dry, and nothing is kept for it')
p.prev = {'mana'}
p.tick(1200)
expect(len(p.asked) == 4 and 'Targorr' in p.asked[3][3][1]['content'] and 'healer is dry' not in p.asked[3][3][1]['content'],
       'a small event on the subject just talked about is let go', len(p.asked))
expect(p.asked[3][0] != p.asked[2][0], 'a boss whose first line was dropped is tried once more, by another', [a[0] for a in p.asked])
p.tick(1300); p.tick(1400)
expect(len(p.asked) == 4, 'and only once more', len(p.asked))

# 14. An event keeps its own fight; an exchange with nothing said changes no subject.
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=3 of 3 plan=far first=Old Foe healer=100%', 'Roga: lua: DG 61.0 died', 'Tanka: lua: DG 70.0 fight 4 over seconds=30.0 hp=0.40 most=3')
p.tick(1002)
write(p, 'Tanka: lua: DG 80.0 fight 5 size=1 of 1 plan=far first=New Foe healer=100%', 'Tanka: lua: DG 85.0 fight 5 over seconds=5.0 hp=1.00 most=1')
p.tick(1004); p.tick(1020)
text = p.asked[0][3][1]['content']
expect('Old Foe' in text and 'Died in it: Roga.' in text and 'New Foe' not in text, 'a death is told with the fight it happened in, not the one after', text)
p = party(answers=['I need a drink after that Hamhock.', 'SILENT', 'SILENT', 'Out of mana again after Kam, me.']); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
write(p, 'Tanka: lua: DG 60.0 boss down Targorr')
p.tick(1100)
write(p, 'Tanka: lua: DG 60.0 boss down Kam')
p.tick(1200)
expect(len(said(p)) == 1 and p.prev == {'mana'}, 'a silent exchange in between does not free the subject', (said(p), p.prev))
expect(B.invented('Watching all five health bars here', F, [], False) is None, 'five, of a party of five, is given')
expect(B.invented('Not bad for a Tuesday', F, [], False, NAMES) is None, 'a weekday is no made-up name')

# 15. Each caster's own mana is a fact for its own line; after a death the first line is about the death.
p = party(); p.tick(1000); p.mana = 100
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
by = {a[0]: a[3][1]['content'] for a in p.asked}
expect('Your own mana right now: nearly empty.' in by['Maga'] and 'Your own mana' not in by['Tanka'], 'a caster low on mana is told its own; a warrior has none', by)
p = party(); p.tick(1000); p.mana = 900
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(not any('mana' in a[3][1]['content'] for a in p.asked), 'mana that is not low is told to nobody', [a[0] for a in p.asked])
expect(B.invented('Tanka rolling need five times on the same legguards', F, [], True, NAMES), 'a count of times is not the party\'s five')
expect(B.invented('Heala rolling need on a fifth robe', F, [], True, NAMES), 'nor is an ordinal')
expect(B.invented('Five rolls and Tanka wins all five', F, [], True, NAMES), 'five of anything but the party is a count like any other')
expect(B.invented('The five of us did fine', F, [], False, NAMES) is None, 'the five of us is the party')
expect(B.invented('Skum fell and my raptor never got a bite in', F, [], False, NAMES), 'a pet\'s kind the tool does not know is not said')
expect(B.invented("Hunta's wolf did all the work", F, [], False, NAMES), 'nor another\'s pet\'s')
expect(B.invented('My pet never got a bite in', F, [], False, NAMES) is None, 'my pet is free')
expect(B.invented('Sineed, the warlock is basically a tailor now', F, [], False, NAMES), 'somebody addressed who is not of the party is a made-up name')
expect(B.invented('Maga, sit down and drink', F, [], False, NAMES) is None and B.invented('Honestly, that went fine. Well, mostly', F, [], False, NAMES) is None, 'a member or a plain word of address passes')
expect(B.invented('Nobody dropped, that is still the fastest I have seen her go down', F, [], False, NAMES) and B.invented('Best clean run we have done yet', F, [], False, NAMES), 'a record is not said: an earlier run can prove it wrong')
expect(B.invented('That was fast, keep that pace', F, [], False, NAMES) is None, 'fast is an opinion')
KEL = 'The party just killed the boss Twilight Lord Kelris, 31 seconds into the fight. Nobody died in it.'
expect(B.invented('Held him well, Tanka', KEL, [], False, NAMES) is None, 'a boss with Lord anywhere in the name is a he')
expect(B.invented('Kelris down and zero deaths', KEL, [], False, NAMES) is None, 'zero deaths, when nobody died')
expect(B.invented('Kelris down and zero deaths', 'The boss Kelris is dead. Died in it: Roga.', [], False, NAMES), 'and not when somebody did')
expect(B.invented('Save the stories till she is back to full', F, [], False, NAMES) and B.invented('Heala just needs to pace himself', F, [], False, NAMES), 'he or she of one of the party is not said: the tool does not know')
expect(B.invented('Nobody dropped and she went down quick', 'The party just killed the boss Lady Anacondra. ' + F, [], False, NAMES) is None, 'a foe whose title says it may be called she')
expect(B.invented('He never stood a chance', 'The party just killed the boss Lady Anacondra. ' + F, [], False, NAMES), 'but not he')
expect(B.invented('Heala, sit down, you look tired', F, [], False, NAMES) is None, 'the name or you passes')
expect(B.invented('Maybe he is finally learning', F + ' Tanka was there when Lord Pythas fell earlier in this run.', [], False, NAMES), 'a Lord the persona remembers does not make a he of anybody')
expect(B.invented('Everyone at full health after that, I am counting breaths', F, [], False, NAMES) and B.invented('Quick work and nobody scratched', F, [], False, NAMES), 'the health of the five is not in the facts: not said')
expect(B.invented('Quick work and nobody died', F, [], False, NAMES) is None, 'nobody died is')
expect(B.invented('I barely even pressed a heal button', F, [], False, NAMES), 'a press is a deed too')
p = party(); p.tick(1000)
p.led['chars'].update({'Tanka': {'level': '22'}, 'Hunta': {'level': '23'}})
p.levels = {'Tanka': '23', 'Hunta': '23'}            # as the client answers once the level is gained
write(p, 'Tanka: level 22 -> 23')
p.tick(1010)
expect(p.asked and 'Levels now:' in p.asked[0][3][1]['content'] and 'Tanka and Hunta at 23' in p.asked[0][3][1]['content'], 'a level is told with everyone\'s level, those who share one together', p.asked and p.asked[0][3][1]['content'])
expect(B.invented('Ten seconds and I never even had to cast a heal', F, [], False, NAMES) and B.invented('Water is conjured, let us go again', F, [], False, NAMES), 'what a speaker cast, conjured or healed is not in the facts: not said')
expect(B.invented('Sit still and I will patch you up', F, [], False, NAMES) is None and B.invented('Share the heals with the rest of us', F, [], False, NAMES) is None, 'a promise or a tease is free')
expect(B.invented('Roga sapped it clean', 'The sap held on the Deviate Viper. ' + F, [], False, NAMES) is None, 'a deed the facts hold may be said')
expect(B.invented('That raptor hit hard', 'The first of them Deviate Raptor. ' + F, [], False, NAMES) is None and B.invented('This party collects snakes like trophies', F, [], False, NAMES) is None, 'a beast of the fight, or beasts as talk, pass')
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=1 of 2 plan=far first=Hamhock healer=100%')
p.tick(1001)
write(p, 'Tanka: lua: DG 61.0 fight 4 over seconds=13.0 hp=0.89 most=1')
p.tick(1014)
write(p, 'Tanka: lua: DG 62.0 fight 5 size=1 of 1 plan=attacked first=Hamhock healer=-')
p.tick(1017)
write(p, 'Tanka: lua: DG 89.0 boss down Hamhock', 'Tanka: lua: DG 89.0 fight 5 over seconds=13.0 hp=0.81 most=1')
p.tick(1030); p.tick(1040)
text = p.asked[0][3][1]['content'] if p.asked else ''
expect('Hamhock, 29 seconds into the fight' in text and 'one enemy at a time' in text, 'a fight the log ended and began again with the same enemy is one fight, with the whole time', text)
# The boss's own time, or none: a fight that began with others, or went on after, is not the boss's.
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=1 of 3 plan=far first=Lord Cobrahn healer=100%')
p.tick(1001)
write(p, 'Tanka: lua: DG 87.0 boss down Lord Cobrahn', 'Tanka: lua: DG 91.0 fight 4 over seconds=31.0 hp=0.48 most=3')
p.tick(1035); p.tick(1045)
text = p.asked[0][3][1]['content'] if p.asked else ''
expect('27 seconds into the fight' in text and '31' not in text, 'a boss is told by when it fell, not by when the fight ended', text)
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=1 of 3 plan=far first=Moonrage Gluttons healer=100%')
p.tick(1001)
write(p, 'Tanka: lua: DG 106.0 boss down Rethilgore', 'Tanka: lua: DG 276.0 fight 4 over seconds=216.0 hp=0.90 most=3')
p.tick(1220); p.tick(1230)
text = p.asked[0][3][1]['content'] if p.asked else ''
expect('Rethilgore' in text and 'seconds' not in text.split('Party chat')[0], 'a boss met in the middle of a fight has no time told', text)
p = party(answers=['I will conjure water for everyone.', 'Roga went too fast, that one.', 'I noticed.']); p.tick(1000)
write(p, 'Roga: lua: DG 61.0 died')
p.tick(1010)
expect(not said(p), 'after a death, a first line about something else is dropped', said(p))
p.seen = {}
write(p, 'Roga: lua: DG 61.0 died')
p.tick(1100)
expect(len(said(p)) == 2 and 'about the death itself' in p.asked[1][3][1]['content'], 'a first line about the death is said, and the model is asked for that', said(p))

# 16. A model explaining itself is never said; mana only when somebody's is low; a count from the ledger may be said.
expect(B.clean("I can't reply to that, the exact same thing was already said in this chat", 'Tanka', 110)[0] is None, 'a model explaining itself is dropped')
expect(B.clean('Already said my piece, pull.', 'Tanka', 110)[0] is None, 'so is "already said"')
p = party(answers=['Mana still full, Hamhock bored me back there.', 'Hamhock never stood a chance.', 'SILENT']); p.tick(1000); p.mana = 900
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(not said(p), 'mana while nobody is low is dropped', said(p))
p = party(answers=['Hamhock is down and Heala is out of mana, sit.', 'SILENT']); p.tick(1000); p.mana = 100
write(p, 'Tanka: lua: DG 60.0 boss down Hamhock')
p.tick(1010)
expect(len(said(p)) == 1, 'mana when the healer is low may be said', said(p))
p = party(answers=['Roga died again, hm.', 'Two deaths now, I keep count.']); p.tick(1000)
p.led['chars']['Roga'] = {'deaths': 1, 'class': 'Rogue', 'level': '20', 'race': 'Human'}
write(p, 'Roga: lua: DG 61.0 died')
p.tick(1010)
expect(len(said(p)) == 1, 'a count from the ledger is no longer given: the answer that says it is dropped', said(p))

# 17. The first line after a boss names it; a line that opens like a refusal and names nothing of the game is dropped.
p = party(answers=['Twenty seconds, barely a scratch.', 'Cobrahn went down easy.', 'Quick work.']); p.tick(1000)
write(p, 'Tanka: lua: DG 59.0 fight 4 size=1 of 1 plan=far first=Lord Cobrahn healer=100%', 'Tanka: lua: DG 60.0 boss down Lord Cobrahn', 'Tanka: lua: DG 60.0 fight 4 over seconds=20.0 hp=0.90 most=1')
p.tick(1010)
p.tick(1020)
expect(not said(p) and 'name Lord Cobrahn in it' in p.asked[0][3][1]['content'], 'a first line that does not name the boss is dropped; the model is asked to name it', said(p))
p.seen = {}
write(p, 'Tanka: lua: DG 60.0 boss down Lord Cobrahn')
p.tick(1100); p.tick(1110)
expect(len(said(p)) >= 2, 'a first line with the name is said, and the answer need not name it', said(p))
F2 = 'The party just killed the boss Lord Cobrahn. Nobody died in it.'
expect(B.about_task("I'm not able to help with that request", F2, NAMES, []), 'opens like a refusal, names nothing of the game: about the task')
expect(B.about_task('Sorry, that would repeat an earlier line', F2, NAMES, []), 'whatever the wording')
expect(B.about_task("I won't do that one again", F2, NAMES, []), 'when in doubt, silence')
expect(not B.about_task("I'm not carrying Roga through another one", F2, NAMES, []), 'the same opening with a member named is talk')
expect(not B.about_task("Sorry Cobrahn, wrong party to hiss at", F2, NAMES, []), 'or with a thing from the event')
expect(not B.about_task('Quick work, that.', F2, NAMES, []), 'a line that opens otherwise is not judged by this')

# 11. This program refuses to send anything else.
p = party()
try:
    B.Party.ctl(p, 'Tanka', 'brain', 'input', 'x')
    expect(False, 'a brain command is refused')
except ValueError:
    expect(True, 'a brain command is refused')

# A client started again logs the last level once more.
p = party(); p.tick(1000)
p.led['chars']['Maga'] = {'class': 'Mage', 'level': '20', 'race': 'Human'}
write(p, 'Maga: level 20 -> 21')
p.tick(1010)
n = len(said(p))
write(p, 'Maga: level 20 -> 21')
p.tick(1100)
expect(n >= 1 and len(said(p)) == n and not p.queue, 'a level logged again after a restart is told once', said(p))
write(p, 'Maga: level 21 -> 22')
p.tick(1200)
expect(len(said(p)) > n, 'and the next level is told', said(p))

# A fight the log tells of while the answer is written, the speaker not in it yet.
p = party(); p.tick(1000)
ask = p.ask
def late(name, e, before):
    if before:
        write(p, 'Tanka: lua: DG 71.0 fight 5 size=1 of 1 plan=hold first=Rat healer=100%')
    return ask(name, e, before)
p.ask = late
write(p, 'Maga: level 20 -> 21')
p.tick(1010)
expect(len(p.asked) == 2 and len(said(p)) == 1, 'an answer is held back when a fight began while it was written', (len(p.asked), said(p)))

# The policies' longer death line, and a boss killed after the leader fell: no "over" line comes, and another client saw the boss die.
for tail in (': by Archmage Arugal (level 21, 1 yards); the leader 4 yards off', ': nothing hostile seen within sixty yards'):
    e = B.parse(ev('01:02:03.004 INF Heala: lua: DG 55.0 died' + tail), M)
    expect(e and e['kind'] == 'died' and e['fact'] == 'Heala just died.', 'a death told with what killed it is a death', e)
e = B.parse(ev('01:02:03.004 INF Tanka: lua: DG 55.0 boss down Archmage Arugal (seen by maga)'), M)
expect(e and e['boss'] == 'Archmage Arugal', 'who saw a boss die is no part of its name', e)
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=1 of 1 plan=hold first=Archmage Arugal healer=100%',
      'Heala: lua: DG 97.0 died: by Archmage Arugal (level 21, 1 yards); the leader 4 yards off',
      'Tanka: lua: DG 115.0 died: by Archmage Arugal (level 21, 2 yards)',
      'Tanka: lua: DG 138.0 boss down Archmage Arugal (seen by maga)')
p.tick(1010)
p.tick(1320)
text = p.asked and p.asked[0][3][1]['content']
expect(text and 'Died in the fight it happened in: Heala, Tanka.' in text and '78 seconds into the fight' in text and 'Nobody died' not in text, 'the dead of a fight the leader did not see the end of are told with its boss', text)
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=2 of 2 plan=hold first=Thing healer=100%', 'Roga: lua: DG 61.0 died: by Thing (level 20, 1 yards)',
      'Tanka: lua: DG 70.0 boss down Hamhock', 'Tanka: lua: DG 71.0 fight 4 over seconds=11.0 hp=0.90 most=2')
p.tick(1010)
p.tick(1020)
text = p.asked and p.asked[0][3][1]['content']
expect(text and 'Died in it: Roga.' in text and 'Nobody died' not in text, 'and "nobody died" is not said over the longer line', text)

# Who died in the run so far is told, and asks for a sober line; a new run begins without its dead.
def boss_told(*rows):
    p = party()
    write(p, 'Tanka: lua: DG 1.0 run 1 start sfk with 5', *rows[:1])       # before the program came: read back once
    p.tick(1000)
    write(p, *rows[1:], 'Tanka: lua: DG 60.0 fight 9 size=1 of 1 plan=hold first=Hamhock healer=100%', 'Tanka: lua: DG 70.0 boss down Hamhock',
          'Tanka: lua: DG 70.0 fight 9 over seconds=10.0 hp=0.90 most=1')
    p.tick(1010)
    p.tick(1020)
    return p.asked[0][3][0]['content'] + p.asked[0][3][1]['content']
text = boss_told('Heala: lua: DG 5.0 died: by Rat (level 20, 1 yards)', 'Roga: lua: DG 40.0 died')
expect('Died in this run, but not in this fight: Heala, Roga.' in text and 'Nobody died in it.' in text and 'Be sober' in text and 'I could get used to this' not in text, 'the run\'s dead are told, those from before we came too, and the line is to be sober', text)
text = boss_told('Heala: level 20 -> 21')
expect('Died in this run' not in text and 'Be sober' not in text and 'I could get used to this' in text, 'nobody died in the run: free to cheer', text)
text = boss_told('Heala: lua: DG 5.0 died', 'Tanka: lua: DG 50.0 run 1 end sfk seconds=49 pulls=8 kills=9 bosses=1 gap=1.0 deaths=1 wipes=0', 'Tanka: lua: DG 55.0 run 2 start sfk with 5')
expect('not in this fight' not in text, 'a new run begins without the dead of the last', text)
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 1.0 run 1 start sfk with 5', 'Heala: lua: DG 5.0 died', 'Tanka: lua: DG 50.0 run 1 end sfk seconds=49 pulls=8 kills=9 bosses=1 gap=1.0 deaths=1 wipes=0')
p.queue = [e for e in p.queue if e['kind'] == 'run_end']
p.tick(1010)
text = p.asked and p.asked[0][3][1]['content']
expect(text and 'Be sober' in text and 'Heala' in text, 'the end of a run somebody died in is told soberly', text)

# The event lines themselves, as dev/brain-checks/event_lines.lua holds them.
L = '01:02:03.004 INF Tanka: lua: '
e = B.parse(L + 'EV {"v":1,"kind":"boss","t":60,"entry":1717,"fight":12,"name":"Hamhock"}', M)
expect(e and e['boss'] == 'Hamhock' and e['t'] == 60 and e['n'] == 12, 'a boss\'s event line', e)
e = B.parse(L + 'EV {"v":1,"kind":"fight_over","t":9.26,"fight":3,"hp":0.2,"leader_died":false,"most":4,"seconds":75.04,"new":[1]}', M)
expect(e and e['kind'] == 'close' and e['most'] == 4, 'a fight\'s; a field we do not know is nothing to us', e)
for row in ('DG 55.0 boss down Hamhock', 'DG 55.0 died', 'EV {"v":2,"kind":"boss","t":60,"name":"Hamhock"}', 'EV {"v":1,"kind":"boss","t":60}', 'EV {"v":1,"kind":"died","t":1,"who":"Stranger"}',
            'EV {"v":1,"kind":"died","t":1}', 'EV {"v":1,"kind":"tea","t":1}', 'EV {"v":1,"kind":"wipe"', 'EV {"v":1,"kind":"fight_over","t":9,"fight":3,"hp":null,"leader_died":false,"most":4,"seconds":7}'):
    expect(B.parse(L + row, M) is None, 'prose, another version, or a line that lacks what we need: nothing', row)
p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=2 of 2 plan=hold first=Thing', 'Tanka: lua: DG 70.0 fight 4 over seconds=10.0 hp=0.00 most=2 leader died', 'Maga: lua: DG 75.0 boss down Hamhock (seen by Maga)')
p.tick(1010)
expect(not p.asked, 'the leader fell and the others fight on: silence', p.asked)
p.tick(1320)
text = p.asked and p.asked[0][3][1]['content']
expect(text and 'obody died' not in text, 'and "nobody died" is not told of it', text)

p = party(); p.tick(1000)
write(p, 'Tanka: lua: DG 60.0 fight 4 size=2 of 2 plan=hold first=Thing', 'Tanka: lua: DG 70.0 fight 4 over seconds=10.0 hp=0.90 most=2',
      'Tanka: lua: EV {"v":1,"kind":"boss","t":71,"entry":1717,"fight":3,"name":"Hamhock"}')
p.tick(1010)
p.tick(1020)
text = p.asked and p.asked[0][3][1]['content']
expect(text and 'Hamhock' in text and 'Thing' not in text and 'obody died' not in text, 'a boss of another fight than the last we know: no fight is told', text)

# A run we came into the middle of, with a death nobody told us the name of: its end is sober all the same.
for deaths, words_ in ((1, '1 death, no wipes'), (0, 'no deaths, no wipes')):
    p = party(); p.tick(1000)
    write(p, 'Tanka: lua: EV {"v":1,"kind":"run_end","t":50,"bosses":5,"deaths":%d,"instance":"stocks","kills":86,"pulls":42,"run":2,"seconds":3510,"wipes":0}' % deaths)
    p.tick(1010)
    text = p.asked and p.asked[0][3][1]['content']
    expect(text and words_ in text and ('Be sober' in text) == (deaths > 0), 'a run\'s end with %d dead' % deaths, text)

# 19b. He or she of one of the party, once the party's frames have told it.
expect(B.invented('Heala needs to pace herself', F, [], False, NAMES, {'Heala': 'f'}) is None, 'she, of one whose frame says so')
expect(B.invented('Heala needs to pace himself', F, [], False, NAMES, {'Heala': 'f'}), 'and not he')
expect(B.invented('Somebody should tell him', 'Nothing.', [], False, NAMES, {'Tanka': 'm'}), 'nor a he of nobody named')
p = party(); old = p.ctl
p.ctl = lambda n, *a, **k: 'group=2\nmember guid=1 name=Heala online=1 race=1 gender=1\nmember guid=2 name=Roga online=1 race=0 gender=0\n' if a[0] == 'frames' else old(n, *a, **k)
expect(p.sexes() == {'Heala': 'f'}, 'one whose race is not known yet is not known', p.sexes())

# 19c. What each may wear, and who leads.
p = party(); old = p.ctl
p.ctl = lambda n, *a, **k: 'group=2 leader=1\nmember guid=1 name=Tanka online=1 leader=1 race=1 gender=1\nmember guid=2 name=Roga online=1 leader=0 race=1 gender=0\n' if a[0] == 'frames' else old(n, *a, **k)
expect('leader' not in p.persona('Tanka'), 'who leads is not told before it is known', p.persona('Tanka'))
p.sexes()
expect('You are the leader' in p.persona('Tanka') and 'The leader of the party is Tanka' in p.persona('Roga'), 'the leader knows it, and so do the others', (p.persona('Tanka'), p.persona('Roga')))
for cls, level, has, no in (('Hunter', '25', 'wear leather armour and cannot wear mail', None), ('Hunter', '40', 'wear mail armour', 'cannot'), ('Warrior', '25', 'wear mail armour and cannot wear plate', None), ('Mage', '25', 'wear cloth armour', 'cannot'), ('Hunter', '?', 'Easygoing', 'armour')):
    p.who_is = lambda n: {'class': cls, 'level': level, 'race': 'Orc'}
    expect(has in p.persona('Roga') and not (no and no in p.persona('Roga')), 'armour of a %s of %s' % (cls, level), p.persona('Roga'))

# 19d. A wipe: what stood nearest to whom, and one sad exchange, not one for each of the dead.
p = party(); p.tick(1000)
write(p, 'Tanka: lua: EV {"v":1,"kind":"fight_start","t":10,"fight":4,"first":"Guard Dog","size":1}', 'Tanka: lua: EV {"v":1,"kind":"died","t":30,"by":"Iron Agent","who":"Tanka"}', 'Heala: lua: EV {"v":1,"kind":"died","t":31,"by":"Null Engine","who":"Heala"}')
p.tick(1002)
write(p, 'Tanka: lua: EV {"v":1,"kind":"wipe","t":40,"fight":4}', 'Roga: lua: EV {"v":1,"kind":"died","t":40,"by":"Null Engine","who":"Roga"}')
p.fighting = 1003
p.take(p.read_log(), 1003)
expect([q['kind'] for q in p.queue] == ['wipe'], 'the deaths of a wipe are told as the wipe alone', [q['kind'] for q in p.queue])
t = ' '.join(p.facts(p.queue[0], 1004)) if p.queue else ''
expect('Tanka fell with Iron Agent nearest. 2 of the party, Heala and Roga, fell with Null Engine nearest.' in t and 'killed' not in t and 'Guard Dog' not in t and 'more than one kind' in t, 'and with what was nearest to whom', t)

# 19e. A level gained while the banter was not running.
p = party(); p.tick(1000)
p.led['chars'].update({n: {'class': CLASS[n], 'race': 'Human', 'level': '20'} for n in NAMES})
p.levels = {'Maga': '21', 'Tanka': '21'}
write(p, 'Tanka: level 20 -> 21')
p.tick(1010)
t = p.asked and p.asked[0][3][1]['content']
expect(t and 'Tanka and Maga at 21' in t, 'a level gained while we were away is read from the client', t)

HURT = 'The fight it happened in: one enemy at a time, the first enemy Hogger; it took 9 seconds and the tank Tanka ended it lightly hurt. Nobody died in it.'
expect(B.invented('Not a scratch on me, Heala', HURT, [], False, NAMES) and B.invented('Tanka came out untouched', HURT, [], False, NAMES), 'a tank that was hurt is not without a scratch')
expect(B.invented('Barely scratched, Tanka', HURT, [], False, NAMES) is None and B.invented('Not a scratch on me', HURT.replace('lightly hurt', 'at nearly full health'), [], False, NAMES) is None, 'barely scratched may stand')
expect(all(B.LOW_MANA.search(x) for x in ('I am out of mana', 'My mana is low again', 'Need mana', 'oom')) and not any(B.LOW_MANA.search(x) for x in ('Plenty of mana for all of them', 'My mana thanks you')), 'only a claim of low mana is one')

ROAD = 'Of the 5 bosses the party goes for in this dungeon, 2 down so far: Ghamoo-ra and Lady Sarevess. Still alive, 3, in the order of the way: Gelihast, Lorgus Jett and Twilight Lord Kelris.'
expect(B.invented('Two bosses down and three to go', ROAD, [], False, NAMES) is None and B.invented('Two down, three left. Good', ROAD, [], False, NAMES) is None, 'bosses down and to go, counted right')
expect(B.invented('Three down and three to go', ROAD, [], False, NAMES) and B.invented('Two bosses left', ROAD, [], False, NAMES), 'and counted wrong')
NONE = 'Of the 5 bosses the party goes for in this dungeon, none is down yet. Still alive, 5, in the order of the way: Ghamoo-ra, Lady Sarevess, Gelihast, Lorgus Jett and Twilight Lord Kelris.'
expect(B.invented('Five bosses still ahead and not a single one down', NONE, [], False, NAMES) is None and B.invented('Five bosses and not one down yet', NONE, [], False, NAMES) is None and B.invented('Three bosses to go and not one down', ROAD, [], False, NAMES), 'not one down, when none is')
expect(B.invented('Four of five bosses down and Lady Sarevess is left', 'Of the 5 bosses the party goes for in this dungeon, 4 down so far: A. Still alive, 1, in the order of the way: Lady Sarevess.', [], False, NAMES) is None, 'four of five down is four')
expect(B.invented('Heala, that is rough. Nobody died in that fight', 'Died in it: Heala.', [], False, NAMES) and B.invented('Nobody died in that fight', 'Died in this run, but not in this fight: Heala. Nobody died in it.', [], False, NAMES) is None, 'nobody died is not said of a fight that killed')
expect(B.invented('Not a single mirror. Unacceptable, truly.', 'Nothing.', [], False, NAMES) is None and B.invented('Look. Sineed, the warlock', 'Nothing.', [], False, NAMES), 'a word is not taken for a name')
expect(B.invented('Pretty and still here, two accomplishments, Heala', 'Nothing.', [], False, NAMES) is None and B.invented('Two fights, Heala', 'Nothing.', [], False, NAMES), 'two of nothing the game counts is talk')

expect(B.invented('Those Sea Witches in a sunken temple', 'Met in them: Blackfathom Sea Witch.', [], False, NAMES) is None, 'more than one of a kind the facts name')
expect(B.invented('Make sure of it before you strike a pose', 'Nothing.', [], False, NAMES) is None and B.invented('A fine lava strike, Maga', 'Nothing.', [], False, NAMES), 'to strike a pose is no spell')

# 20. When nothing has happened for a while: the last fights together, the bosses still to come, or nothing much.
LIST = B.bosses_of(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'examples', 'brains', 'dungeon', 'instances.lua'))
expect(LIST['bfd'][0] == 48 and LIST['bfd'][1][0] == 'Ghamoo-ra' and len(LIST['bfd'][1]) >= 5 and LIST['rfc'][1][0] == 'Oggleflint', 'the policies\' own list of bosses is read', LIST.get('bfd'))

# A list of our own from here on: the policies' one grows, and what is told of it does not hang on how many it has.
OWN = os.path.join(tempfile.mkdtemp(), 'instances.lua')


def own_list(*names):
    with open(OWN, 'w', encoding='utf-8') as f:
        f.write('M.instances.bfd = {\n  name = "Blackfathom Deeps", map = 48,\n  stops = {\n%s  },\n}\n' % ''.join('    { boss = %d, name = "%s", x = 1.0,\n      lure = { y = 2.0 } },\n' % (i + 1, n) for i, n in enumerate(names)))


FIVE = ('Ghamoo-ra', 'Lady Sarevess', 'Gelihast', 'Lorgus Jett', 'Twilight Lord Kelris')
own_list(*FIVE)


def quiet_party(place='48', **cfg):
    cfg.setdefault('instances', OWN)
    q = party(**cfg)
    q.cfg['quiet_seconds'] = 300
    old = q.ctl
    q.ctl = lambda n, *a, **k: re.sub(r'^map=\d+', '', old(n, *a, **k), flags=re.M) + '\nmap=%s\n' % place if a[0] == 'status' else old(n, *a, **k)
    return q


def fights(q, n, at, hp=0.9):
    for i in range(1, n + 1):
        write(q, 'Tanka: lua: DG %d.0 fight %d size=1 of 1 plan=far first=Murk Crab healer=100%%' % (i * 20, i), 'Tanka: lua: DG %d.0 fight %d over seconds=10.0 hp=%.2f most=%d' % (i * 20 + 10, i, hp, 1 + (i == 2)))
        q.tick(at + 10 * i)                          # apart: the same enemy again within six seconds is one fight gone on


p = quiet_party(); p.tick(1000)
write(p, ev('Tanka: lua: DG 5.0 run 1 start bfd'))
p.tick(1010)
fights(p, 4, 1010)
p.tick(1100); p.tick(1200)
expect(not p.asked, 'four small fights and three minutes: nothing said', [a[1] for a in p.asked])
p.tick(1310)
t = p.asked[0][3][1]['content'] if p.asked else ''
expect(p.asked and p.asked[0][1] == 'stretch' and '4 fights' in t and 'In the last' in t and 'no more than' not in t and 'none against more than 2 enemies at once' in t and 'Lady Sarevess' in t and 'Murk Crab' in t and 'Nobody died in them' in t
       and 'worst of them lightly hurt, and better' in t, 'five quiet minutes: the stretch of fights, with what the log holds of it', t)
expect('but those the facts tell of' in p.asked[0][3][0]['content'], 'and those fights may be spoken of')
n = len(p.asked)
p.tick(1400)
expect(len(p.asked) == n, 'not again before five more', len(p.asked))
p.tick(1640)
t = p.asked[n][3][1]['content'] if len(p.asked) > n else ''
expect(len(p.asked) > n and p.asked[n][1] == 'road' and 'none is down yet' in t and '5, in the order of the way: Ghamoo-ra, Lady Sarevess, Gelihast, Lorgus Jett and Twilight Lord Kelris' in t, 'then the bosses still to come', t)
n = len(p.asked)
p.tick(1960)
expect(len(p.asked) > n and p.asked[n][1] == 'idle', 'then nothing much', [a[1] for a in p.asked[n:]])
p = quiet_party(); p.tick(1000)
write(p, ev('Tanka: lua: DG 5.0 run 1 start bfd'), 'Tanka: lua: DG 9.0 boss down Ghamoo-ra')
p.tick(1010); n = len(p.asked)
p.tick(1400)
t = ' '.join(a[3][1]['content'] for a in p.asked[n:])
expect('1 down so far: Ghamoo-ra' in t and 'order of the way: Lady Sarevess' in t, 'a boss that fell is told as down', t)
own_list(*FIVE, "Old Serra'kis"); n = len(p.asked)
for at in (1720, 2040, 2360, 2680):
    p.tick(at)
t = [a[3][1]['content'] for a in p.asked[n:] if a[1] == 'road']
expect(t and 'Of the 6 bosses' in t[-1] and "Old Serra'kis" in t[-1], 'a boss put in the list while the party is inside is counted from then on', t)
own_list(*FIVE)
p = quiet_party(place='0'); p.tick(1000)
write(p, ev('Tanka: lua: DG 5.0 run 1 start bfd')); p.tick(1010); p.tick(1400)
expect([a[1] for a in p.asked][:1] == ['idle'], 'outside the dungeon nothing is said of its bosses', [a[1] for a in p.asked])
p = quiet_party(); p.tick(1000)
write(p, ev('Tanka: lua: DG 5.0 run 1 taken up bfd')); p.tick(1010); p.tick(1400)
expect([a[1] for a in p.asked][:1] == ['idle'], 'nor in a run whose beginning we did not see', [a[1] for a in p.asked])
p = quiet_party(); p.tick(1000)
write(p, 'Heala: lua: DG 4.0 died'); p.tick(1010); p.queue = []; n = len(p.asked)
p.queue = []; fights(p, 3, 1300); n = len(p.asked); p.dead = [('Heala', None)]; p.tick(1700)
expect(len(p.asked) > n and p.asked[n][1] == 'stretch' and 'Be sober' in p.asked[n][3][1]['content'], 'after a death the quiet talk is sober too')
p = party(); p.tick(1000); fights(p, 4, 1010); p.tick(1100); p.tick(1600)
expect(not p.asked, 'without quiet_seconds: events only')

if bad:
    raise SystemExit('%d wrong' % bad)
