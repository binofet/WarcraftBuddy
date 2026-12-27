#!/usr/bin/env python3
"""gen_turned.py <recording.spc> ... > examples/brains/dungeon/turned_seen.lua
Which enemies turned on a party together, from our own recordings (src/spectator/spectator.h has their format).
A group: every creature that came into combat within 2.5 seconds of the first, where each stood just before. A fight begins
when a creature near a player comes into combat and none did in the five seconds before with any still in it.
Left out: what players own, what was summoned, what nobody had seen standing before the fight."""
import struct,sys,math,collections
CALL,NEAR=2.5,4
def path(b,o,t):
    fl,dur,el,n=struct.unpack_from('<4I',b,o);o+=16
    return ([struct.unpack_from('<3f',b,o+12*i) for i in range(n)],t-el/1000,dur/1000) if n else None,o+12*n
def where(u,t):
    if not u['path']: return u['p']
    pts,t0,d=u['path']
    if d<=0 or t>=t0+d: return pts[-1]
    s=[0]
    for a,b in zip(pts,pts[1:]): s.append(s[-1]+math.dist(a,b))
    w=s[-1]*max(0,(t-t0)/d)
    for i in range(1,len(s)):
        if w<=s[i]:
            k=(w-s[i-1])/max(s[i]-s[i-1],1e-6);a,b=pts[i-1],pts[i]
            return tuple(a[j]+(b[j]-a[j])*k for j in range(3))
    return pts[-1]
creature=lambda g:g>>52==0xF13
def groups(film):
    us={};now=None;out=[];at_map=None
    def begin(t): return {'t':t,'map':at_map,'who':{}}
    def end():
        if now and now['who']: out.append((now['map'],sorted(now['who'].values())))
    def turned(t,g,u):
        nonlocal now
        if not creature(g) or u['own'] or u['fl']&8 or t-u['born']<1: return
        p=where(u,t)
        if not any(k>>48==0 and math.dist(where(v,t),p)<=60 for k,v in us.items()): return
        if now and t-now['t']>CALL and not any(creature(k) and k!=g and v['fl']&0x80000 and not v['fl']&8 and v['hp']>0 for k,v in us.items()): end();now=None
        if now is None: now=begin(t)
        if t-now['t']<=CALL: now['who'][g]=(u['e'],*(round(c) for c in p))
    with open(film,'rb') as f:
        f.read(8)
        while len(h:=f.read(4))==4:
            n=struct.unpack('<I',h)[0];b=f.read(n)
            if len(b)<n: break
            m=struct.unpack_from('<I',b,12)[0];mono,wall=struct.unpack_from('<QQ',b,24);at=40
            if m!=at_map: end();now=None;us={};at_map=m
            while at+24<=len(b):
                k,_,size,when=struct.unpack_from('<HHIQ',b,at);g=struct.unpack_from('<Q',b,at+16)[0]
                if size<24 or at+size>len(b): break
                t=(wall-mono+when)/1000;o=at+24;at+=size
                if k==3:
                    ty,bits,au,nf,_=struct.unpack_from('<BBHHH',b,o)
                    if ty not in(3,4): continue
                    q=o+48;w=None
                    if bits&2: w,q=path(b,q,t)
                    q+=24*au;v=dict(struct.unpack_from('<HI',b,q+6*i) for i in range(nf));old=us.get(g)
                    u={'e':v.get(3,0),'fl':v.get(0x3B,0),'hp':v.get(0x18,0),'own':v.get(0xE,0) or v.get(0x10,0),'p':struct.unpack_from('<3f',b,o+12),'path':w,'born':old['born'] if old else t}
                    us[g]=u
                elif k==4 and g in us: us[g]['p']=struct.unpack_from('<3f',b,o+4);us[g]['path']=path(b,o+24,t)[0] if b[o+20] else None
                elif k==5 and g in us:
                    c=struct.unpack_from('<H',b,o)[0];v=dict(struct.unpack_from('<HI',b,o+4+6*i) for i in range(c));u=us[g]
                    if 0x18 in v: u['hp']=v[0x18]
                    if 0x3B in v:
                        was=u['fl']&0x80000;u['fl']=v[0x3B]
                        if u['fl']&0x80000 and not was: turned(t,g,u)
                elif k==9: us.pop(g,None)
                elif k==10: us={}
    end()
    return out
def same(a,b):
    if len(a)!=len(b): return False
    left=list(b)
    for m in a:
        q=[x for x in left if x[0]==m[0] and math.dist(x[1:],m[1:])<=NEAR]
        if not q: return False
        left.remove(min(q,key=lambda x:math.dist(x[1:],m[1:])))
    return True
if __name__=='__main__':
    # Only instances: the maps the dungeon rows are on.
    maps=collections.defaultdict(list);films=0
    INSTANCES={33,36,43,47,48,70,90,109,129,189,209,229,230,289,329,349,389,429,34,542,543,545,546,547,557}
    for f in sys.argv[1:]:
        films+=1
        for m,g in groups(f):
            if m in INSTANCES and not any(same(g,x) for x in maps[m]): maps[m].append(g)
    print('-- Who turned on us together, and where each stood before, by map: kind x y z, one after another, a semicolon after each group.\n-- Made by dev/tools/gen_turned.py from %d recordings of our own parties. Read by turned.lua. Not to be edited by hand.'%films)
    print('return {')
    for m in sorted(maps): print('  [%d] = [[\n%s\n]],'%(m,'\n'.join(' '.join('%d %d %d %d'%x for x in g)+';' for g in sorted(maps[m]))))
    print('}')
    for m in sorted(maps): print('map %d: %d groups, %d of one'%(m,len(maps[m]),sum(len(g)==1 for g in maps[m])),file=sys.stderr)
