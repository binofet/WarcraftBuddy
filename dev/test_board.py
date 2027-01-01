#!/usr/bin/env python3
"""tools/board.py: the notes, the rows out of company.lua, and the groups' story from their log lines."""
import os, sys, tempfile, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import board as B

r = B.rows(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'examples/brains/world/company.lua')).read())
assert r[386]['name'] == 'the Stockade' and r[386]['size'] == 5 and r[386]['dungeon'] and r[386]['side'] == 'alliance', r[386]
assert -36 in r and r[-36]['side'] == 'horde' and not r[256]['dungeon']

with tempfile.TemporaryDirectory() as d:
    os.makedirs(d + '/board-company386'); os.makedirs(d + '/board-companyn36')
    p = d + '/board-company386/anna.pub'; now = time.time()
    open(p, 'w').write('return {["side"]="alliance",["class"]=5,["since"]=100.5,["x"]=-1.5,["time"]=700.5,["times"]=2,["level"]=27,["holds"]=true,}')
    os.utime(p, (now - 60, now - 60))
    n = B.notes(d, 386, now)
    assert len(n) == 1 and n[0]['class'] == 'Priest' and n[0]['waits'] in (659, 660, 661) and n[0]['quest'] and n[0]['runs'] == 2, n
    assert not {'x', 'y', 'map'} & set(n[0]), 'no place leaves'
    assert B.notes(d, 386, now + 400) == [] and B.notes(d, -36, now) == []
    open(d + '/board-company386/bad.pub', 'w').write('return os.exit()'); assert len(B.notes(d, 386, now)) == 1

t = 1000000
five = 'anna, bert, carl, dora, emil'
g, talk = B.follow([], [], [(t, 'Anna', 'calling bert, carl, dora, emil for the Stockade (quest 386), 0 old companions, the farthest 9 yd from the meeting'),
                            (t + 1, 'Bert', 'anna calls for the Stockade (quest 386): going'), (t + 5, 'Anna', five + ' meet for the Stockade, 2395 s')], t + 6)
assert g[0]['phase'] == 'meeting' and g[0]['caller'] == 'anna' and len(talk) == 3, (g, talk)
g, talk = B.follow(g, talk, [(t + 300, n, five + ' for the Stockade: the run begins') for n in ('Anna', 'Bert', 'Carl')], t + 301)
assert len(g) == 1 and g[0]['phase'] == 'inside' and g[0]['at'] == t + 300, g
g, talk = B.follow(g, talk, [(t + 4000, n, 'back from the Stockade after 61 min: the run is done, 5 bosses down; 4 free places, 9 before') for n in ('Anna', 'Bert')], t + 4001)
assert len(g) == 1 and g[0]['phase'] == 'done' and g[0]['clear'] and g[0]['bosses'] == 5 and g[0]['minutes'] == 61, g
assert B.follow(g, talk, [], t + 4000 + B.KEEP + 1)[0] == []
g, _ = B.follow([], [], [(t, 'Anna', five + ' meet for the Stockade, 9 s'), (t + 9, 'Anna', 'over for quest 386 after 9 s, too few said yes')], t + 10)
assert g == []
print('board: all good')
