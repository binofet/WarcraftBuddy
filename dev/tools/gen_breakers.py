#!/usr/bin/env python3
"""gen_breakers.py <build/wb> <recording.spc> ... > examples/brains/dungeon/breakers_seen.lua
Which creatures were seen to break a cast of ours, and with which spell, from our own recordings (read with `wb dump`).
A break: a creature's spell strikes a player with a cast under way, and that cast fails within an eighth of a second of it,
in either order. Taken in: what did so at least twice, and more often than not when it struck one who was casting."""
import collections,subprocess,sys
from concurrent.futures import ThreadPoolExecutor
NEAR,ENDING=125,60   # ms: two packets of one moment; a cast this near its end may have gone off by itself
def film(f):
    hit=collections.Counter();broke=collections.Counter();cast={};failed={};struck=[]
    out=subprocess.Popen([sys.argv[1],'dump',f],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True,errors='replace')
    for line in out.stdout:
        w=line.split()
        if len(w)<5 or w[1] not in '~!' or not w[0].isdigit(): continue
        t,who=int(w[0]),w[2]
        if w[1]=='~' and who.startswith('0000'):
            if w[3]=='starts' and w[-1]=='ms)': cast[who]=(t,t+int(w[-2].strip('(')))
            elif w[3]=='launches': cast.pop(who,None)
            elif w[3]=='fails':
                c=cast.pop(who,None)
                if c and t<c[1]-ENDING:
                    failed[who]=t
                    for s in struck:
                        if s[1]==who and t-s[0]<=NEAR: broke[s[2]]+=1;failed.pop(who,None)
        elif w[1]=='!' and w[3]=='spell-hits' and who.startswith('f13') and w[4].startswith('0000'):
            key=(int(who[4:10],16),int(line[line.rindex('(spell ')+7:].split(')')[0]));v=w[4]
            if t-failed.get(v,-NEAR-1)<=NEAR: hit[key]+=1;broke[key]+=1;failed.pop(v)
            elif v in cast and t<cast[v][1]-ENDING: hit[key]+=1;struck.append((t,v,key))
        struck=[s for s in struck if t-s[0]<=NEAR]
    out.wait();return hit,broke
hit=collections.Counter();broke=collections.Counter()
with ThreadPoolExecutor(4) as pool:
    for h,b in pool.map(film,sys.argv[2:]): hit.update(h);broke.update(b)
print("-- Made by dev/tools/gen_breakers.py from %d of our own recordings: who broke a cast of ours, with which spell."%len(sys.argv[2:]))
print("-- breakers.lua takes from it what the game's data call an interrupt, and adds to it in play.\nreturn {")
rows=collections.defaultdict(list)
for (e,s),n in sorted(broke.items()):
    if n>=2 and 2*n>hit[e,s]: rows[e].append((n,s,hit[e,s]))
for e,l in sorted(rows.items()):
    print("  [%d] = { %s },   -- %s"%(e,', '.join(str(s) for n,s,h in sorted(l,reverse=True)),', '.join('%d of %d'%(n,h) for n,s,h in sorted(l,reverse=True))))
print("}")
