#!/usr/bin/env python3
"""The words of a service (world/brawl_ground.lua): the sermon, the confessions and the last amen.

The policy has no voice. It writes on the board "service" who speaks now and what about; this program reads the board,
has the model write the line from facts only, and says it in the game as that character (`wb ctl <name> say`).

  wb_service.py <camtalk settings.json> <facts.json> [--dry] [--hours N]

facts.json, read anew for each line: {"alliance": [...], "horde": [...], "both": [...]}: what really happened, in plain
sentences. A sermon speaks from these and from nothing else; a confession from the character's own life record.
It moves nothing and gives nothing; it ends by itself after --hours (6 unless told).
"""
import glob
import json
import os
import random
import re
import sys
import time
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wb_camtalk as C

SERMON_CHARS, LINE_CHARS = 200, 160
GAP = 26            # seconds between a priest's lines within one part of the sermon: time to read one on a screen
LINES = 3           # lines in one part, while the part lasts


def policy_time():
    """obs.time, as the board has it: seconds since the moment the client wrote down in its clock file (lua_brain.cpp, policy_clock_offset)."""
    path = os.environ.get('WB_CLOCK_FILE') or os.path.expanduser('~/.local/state/wb/clock')
    try:
        return time.time() - float(open(path).read())
    except (OSError, ValueError):
        return time.monotonic()


def board(kept):
    """Every entry on the board "service": name -> table. A file that does not read is left out, not fatal."""
    out = {}
    for p in glob.glob(os.path.join(kept, 'board-service', '*.pub')):
        try:
            s = open(p, encoding='utf-8', errors='replace').read()
            v = C.lua_value(s, s.index('{'))[0]
            if isinstance(v, dict) and not v.get('gone'):
                out[os.path.basename(p)[:-4]] = v
        except (OSError, ValueError, IndexError):
            pass
    return out


def facts_of(path, side):
    try:
        v = json.load(open(path))
        return [str(x) for x in (v.get(side) or []) + (v.get('both') or []) if x]
    except (OSError, ValueError, AttributeError):
        return []


def confession_facts(name, ours, most=3):
    """Up to three things this one has truly done, from its own kept record (Saurfang, 27 Dec 2026). A player is named only when it is one of ours."""
    p = os.path.expanduser('~/.local/state/wb/kept/%s.lua' % name.lower())
    try:
        s = open(p, encoding='utf-8', errors='replace').read(); v = C.lua_value(s, s.index('{'))[0]
    except (OSError, ValueError, IndexError):
        return []
    r = (v.get('lineage') or {}).get('record') or {}; ours = {str(x).lower() for x in ours}
    num = lambda x: x if isinstance(x, (int, float)) else 0
    out = []
    def top(key):
        l = sorted(((num(c), str(w)) for w, c in (r.get(key) or {}).items() if str(w).lower() in ours), reverse=True)
        return l[0] if l else (0, None)
    c, who = top('rivals')
    if c >= 2: out.append('%s of the other side has had a hand in your death %s times.' % (who, C.roughly(c)))
    m = r.get('matches') or {}
    if num(m.get('killing_blows')) >= 2: out.append('In the battlegrounds you have struck %s enemies down with the last blow.' % C.roughly(m['killing_blows']))
    d = r.get('deaths') or {}
    if num(d.get('creature')) >= 2: out.append('Beasts and monsters, not enemy soldiers, have killed you %s times.' % C.roughly(d['creature']))
    dread = sorted((str(x['name']), num(x.get('level'))) for x in ((v.get('quest') or {}).get('dread') or {}).values()
                   if isinstance(x, dict) and x.get('name') and num(x.get('level')) <= num(r.get('level')))   # no shame in fearing one far above
    if dread:
        out.append('You lost a fight to this one and have kept away from its kind since: %s.' % dread[zlib.crc32(name.lower().encode()) % len(dread)][0])
    h = r.get('held_up') or {}
    if num(h.get('times')) >= 2: out.append('You have got stuck on the scenery %s times.' % C.roughly(h['times']))
    if num((r.get('dry') or {}).get('most')) >= 3: out.append('Once you died %s times in a row without learning a thing.' % C.roughly(r['dry']['most']))
    if num(r.get('idle')) >= 3600: out.append('You have stood about doing nothing for more than an hour, all told.')
    if not out: return []
    k = zlib.crc32(name.lower().encode()) % len(out)       # not the same first fact for everybody
    return (out[k:] + out[:k])[:most]


def messages(kind, who, side, facts, said, limit, part=None):
    race, cls = who.get('race', ''), who.get('class', '')
    base = ('You are %s, a level %s %s %s in the world of Azeroth. %s\n'
            'It is Sunday. For the first time the Alliance and the Horde hold a service together, sitting in the open air by Tarren Mill with its old chapel in view, under a truce that lasts until the last amen; '
            'then the truce ends and there is a brawl on this same ground, as everybody knows.\n'
            % (who['name'], who.get('level', '?'), race, cls, C.voice(who['guid'], race, cls)))
    if kind == 'sermon':
        base += ('You are the priest of the %s today and you preach to your own side; the others, sitting across from yours, do not understand your tongue. '
                 'Say the NEXT one or two sentences of your sermon, never over %d characters. Preach from what truly happened this week, given below: '
                 'take ONE of those things and find the lesson in it. Warm, dry, a little funny; a preacher who knows the brawl is coming and does not mind.\n' % (side.capitalize(), limit))
    elif kind == 'confession':
        base += ('You have stepped up before the whole congregation to confess. Say ONE confession, one or two sentences, never over %d characters, '
                 'out of your own life as given below: something you are ashamed of, or secretly proud of. Honest, plain, a smile is welcome.\n' % limit)
    else:
        base += ('You are the priest of the %s. These are the last words of the service: bless your side, wish them luck in what comes next, and end with the word Amen. '
                 'One or two sentences, never over %d characters.\n' % (side.capitalize(), limit))
    base += ('What HAPPENED is not yours to make up: no deed, death, name or number that is not in the facts. No numbers in figures. '
             'Ordinary spelling. Anybody may overhear: nothing crude or cruel, nothing about the real world\'s faiths or politics; the Light, the ancestors, the spirits and the elements are yours. '
             'Never leave the world: no players, games, cameras or machines. Just the spoken words: no quotation marks, no stage directions, no name in front.')
    user = 'What is true:\n%s\n' % '\n'.join('- ' + f for f in facts)
    if said:
        user += '\nYou have said so far:\n%s\nGo on from there; do not repeat it, and take another thing this time.\n' % '\n'.join(said[-4:])
    if part:
        user += '\nThis is part %s of the sermon.' % part
    return [{'role': 'system', 'content': base}, {'role': 'user', 'content': user}]


class Service:
    def __init__(self, cfg, facts_path, dry, clock=time.time, sleep=time.sleep, now=None):
        self.cfg, self.facts_path, self.dry, self.clock, self.sleep, self.now = cfg, facts_path, dry, clock, sleep, now or policy_time
        self.show = C.Show(cfg)
        self.done = {}            # (name, what, n, at) -> lines said for it
        self.ready = {}           # name -> a confession written while it walks up
        self.sermon = {}          # side -> what its priest has said
        self.rng = random.Random()

    def who(self, name, entry):
        row = {}
        for line in self.show.run(['discover']).splitlines():
            try:
                r = json.loads(line)
            except ValueError:
                continue
            if str(r.get('character', '')).lower() == name:
                row = r
                break
        return {'name': row.get('character') or entry.get('name') or name.capitalize(), 'guid': int(row.get('guid') or 0), 'level': row.get('level', '?'),
                'race': str(row.get('race') or ''), 'class': str(row.get('class') or '')}

    def write(self, kind, who, side, facts, said, limit, part=None):
        """A line fit to be said, or None; three tries."""
        held = ' '.join(facts + [who['name'], side, 'Tarren Mill Sunday Amen Alliance Horde Azeroth'])
        for _ in range(3):
            try:
                raw = self.show.ask(messages(kind, who, side, facts, said, limit, part))
            except Exception as e:
                self.show.log('service', 'the model did not answer (%s)' % str(e)[:80])
                return None
            text = C.tidy(raw, who['name'], limit)
            why = 'nothing sayable' if not text else C.unfit(text, held, self.show.vocabulary, self.cfg.get('never_say') or ()) or \
                ('said before' if C.similar(text, said + self.show.said[-100:]) else None)
            if not why:
                return text
            self.show.log('service', '%s: dropped, %s: %s' % (who['name'], why, text or re.sub(r'\s+', ' ', raw)[:120]))
        return None

    def say(self, who, kind, text, facts):
        if not self.dry:
            self.show.run(['ctl', who['name'].lower(), 'say', text])
        self.show.said = (self.show.said + [text])[-400:]
        with open(os.path.join(self.cfg['home'], 'service.log'), 'a') as f:
            f.write('%s %s [%s]: %s\n    %s\n' % (time.strftime('%F %T'), who['name'], kind, text, ' '.join(facts)))
        self.show.log('service', '%s%s [%s]: %s' % ('(dry) ' if self.dry else '', who['name'], kind, text))

    def step(self):
        now = self.now()       # the board's times are the client's own clock (obs.time), not the time of day
        for name, e in sorted(board(self.cfg['kept']).items()):
            s = e.get('says')
            if not isinstance(s, dict) or not isinstance(s.get('at'), (int, float)) or now - s['at'] > 120:
                continue
            what, side = str(s.get('what')), str(e.get('side') or '')
            key = (name, what, s.get('n'), s['at'])
            count, last = self.done.get(key, (0, 0))
            if what == 'steps up':
                if not count:
                    self.done[key] = (1, now)
                    who = self.who(name, e)
                    facts = confession_facts(who['name'], self.show.names.values())
                    self.ready[name] = (who, facts, self.write('confession', who, side, facts, [], LINE_CHARS) if facts else None)
            elif what == 'confesses':
                if not count:
                    self.done[key] = (1, now)
                    who, facts, text = self.ready.pop(name, None) or (self.who(name, e), None, None)
                    if facts is None:
                        facts = confession_facts(who['name'], self.show.names.values())
                        text = self.write('confession', who, side, facts, [], LINE_CHARS) if facts else None
                    if text:
                        self.say(who, 'confession', text, facts)
                    else:
                        self.show.log('service', '%s: no confession to make' % who['name'])
            elif what == 'sermon':
                if count < LINES and now - last >= GAP:
                    self.done[key] = (count + 1, now)
                    who, facts = self.who(name, e), facts_of(self.facts_path, side)
                    said = self.sermon.setdefault(side, [])
                    text = self.write('sermon', who, side, facts, said, SERMON_CHARS, s.get('n')) if facts else None
                    if text:
                        said.append(text)
                        self.say(who, 'sermon', text, facts)
            elif what == 'amen':
                if not count:
                    self.done[key] = (1, now)
                    who, facts = self.who(name, e), facts_of(self.facts_path, side)
                    text = self.write('amen', who, side, facts, self.sermon.get(side, []), LINE_CHARS)
                    self.say(who, 'amen', text if text and 'amen' in text.lower() else (text + ' Amen.' if text else 'Go well, all of you. Amen.'), facts)

    def loop(self, until):
        while self.clock() < until and not os.path.exists(os.path.join(self.cfg['home'], 'service.off')):
            try:
                self.step()
            except Exception as e:                      # one bad entry or a file half written must not end the service
                self.show.log('service', 'a step failed and is tried again: %r' % e)
            self.sleep(2)
        self.show.log('service', 'ended')


def main():
    argv, hours = sys.argv[1:], 6.0
    if '--hours' in argv:
        i = argv.index('--hours')
        hours = float(argv[i + 1])
        del argv[i:i + 2]
    args = [a for a in argv if not a.startswith('--')]
    if len(args) != 2:
        sys.exit(__doc__)
    cfg = json.load(open(args[0]))
    Service(cfg, args[1], '--dry' in sys.argv).loop(time.time() + hours * 3600)


if __name__ == '__main__':
    main()
