#!/usr/bin/env python3
"""examples/brains/dungeon/beats_seen.lua: the kinds of creature most of which do
not walk a beat, from our own recordings of runs. Counted is every creature
once a recording, at peace: from where it was first seen, until it fights,
falls or is lost from view. One that got more than 12 yards away walked (the
same distance as in dungeon/field.lua, beat_of); one watched a minute or more
that did not, stayed. Listed are the kinds of which no more walked than stayed.
Read by field.lua. Run again after new recordings; it reads them all.
Usage: gen_beats.py <recordings> > beats_seen.lua
  <recordings>: a folder of run folders, each with `started` (the log's "run N
  start <dungeon>" line) and the leader's .spc."""
import collections, glob, math, os, re, struct, sys
from multiprocessing import Pool

def one(d):
    try: m=re.search(r'INF (\w+): lua: DG [\d.]+ run \d+ start (\w+)',open(d+'/started',errors='replace').read(400))
    except OSError: return None
    p=m and d+'/'+m[1].lower()+'.spc'
    if not p or not os.path.exists(p): return None
    S={};out=[]   # g: [entry, x,y, since, last, far, done]
    def close(g):
        c=S.pop(g,None)
        if c and not c[6] and (c[5]>12 or c[4]-c[3]>=60): out.append((g,c[0],round(c[5],1)))
    def pts(b,o):
        fl,du,el,n=struct.unpack_from('<4I',b,o);return [struct.unpack_from('<2f',b,o+16+12*i) for i in range(n)],o+16+12*n
    def seen(c,t,ps):
        c[4]=t
        for x,y in ps: c[5]=max(c[5],math.hypot(x-c[1],y-c[2]))
    fought=set()
    with open(p,'rb') as f:
        f.read(8)
        while len(h:=f.read(4))==4:
            n=struct.unpack('<I',h)[0];b=f.read(n)
            if len(b)<n: break
            mono,wall=struct.unpack_from('<QQ',b,24);at=40
            while at+24<=len(b):
                k,_,size,when=struct.unpack_from('<HHIQ',b,at);g=struct.unpack_from('<Q',b,at+16)[0]
                if size<24 or at+size>len(b): break
                t=(wall-mono+when)/1000;o=at+24;at+=size
                if k==10:
                    for x in list(S): close(x)
                    continue
                if g>>52!=0xF13: continue
                if k==3:
                    _,bits,au,nf,_=struct.unpack_from('<BBHHH',b,o);x,y=struct.unpack_from('<2f',b,o+12);q=o+48;ps=[(x,y)]
                    if bits&2: w,q=pts(b,q);ps+=w
                    v=dict(struct.unpack_from('<HI',b,q+24*au+6*i) for i in range(nf))
                    if g in fought or v.get(0xE) or v.get(0x10) or v.get(0x3B,0)&0x80008 or not v.get(0x18): fought.add(g);close(g);continue
                    c=S.get(g)
                    if not c or t-c[4]>3 and c[6]: c=S[g]=[v.get(3,0),x,y,t,t,0,0]
                    seen(c,t,ps)
                elif g in S:
                    c=S[g]
                    if k==4:
                        ps=[struct.unpack_from('<2f',b,o+4)]
                        if b[o+20]: ps+=pts(b,o+24)[0]
                        seen(c,t,ps)
                    elif k==5:
                        n2=struct.unpack_from('<H',b,o)[0];v=dict(struct.unpack_from('<HI',b,o+4+6*i) for i in range(n2))
                        if v.get(0x3B,0)&0x80000 or v.get(0x18,1)==0: c[4]=t;fought.add(g);close(g)
                    elif k==9: c[4]=t;close(g)
    return m[2],os.path.basename(d),out
if __name__ == "__main__":
    kinds, films = collections.defaultdict(lambda: [0, 0]), 0
    with Pool(4) as pool:
        for r in pool.imap_unordered(one, sorted(glob.glob(os.path.join(sys.argv[1], "*")))):
            if not r: continue
            films += 1
            for _, entry, far in r[2]:
                kinds[entry][0] += 1
                kinds[entry][1] += far > 12
    print("-- Kinds of creature most of which do not walk a beat: kind, how many we watched, how many of them walked.")
    print("-- Made by dev/tools/gen_beats.py from %d recordings of our own parties. Read by field.lua. Not to be edited by hand." % films)
    print("return [[")
    row = ""
    for entry, (n, walked) in sorted(kinds.items()):
        if 2 * walked > n: continue
        word = "%d %d %d;" % (entry, n, walked)
        if len(row) + len(word) > 118: print(row.strip()); row = ""
        row += " " + word
    print(row.strip())
    print("]]")
