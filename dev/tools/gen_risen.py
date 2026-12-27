#!/usr/bin/env python3
"""gen_risen.py <recording.spc> ... > examples/brains/dungeon/risen_seen.lua
How many of each kind of enemy we fought, and how many rose or were called beside one of that kind while the fight was on
(src/spectator/spectator.h has the recordings' format).
Risen: a creature first seen after the fight began and in it within five seconds, counted to the nearest that was in the fight
already, dead or alive, if within five yards. Left out: what players own."""
import struct,sys,math,collections
from gen_turned import path,where,creature
BESIDE=5
INSTANCES={33,34,36,43,47,48,70,90,109,129,189,209,229,230,289,329,349,389,429,542,543,545,546,547,557}
def fights(film):
    us={};now=None;out=[];mp=None;look=0
    def end():
        nonlocal now
        if now: out.append(now)
        now=None
    def alive(): return any(creature(k) and v['fl']&0x80000 and not v['fl']&8 and v['hp']>0 for k,v in us.items())
    def on(t,g,u):
        nonlocal now
        if not creature(g) or u['fl']&8 or (u['own'] and u['own']>>48==0): return
        p=where(u,t)
        if not any(k>>48==0 and math.dist(where(v,t),p)<=60 for k,v in us.items()): return
        if now is None: now={'map':mp,'t':t,'q':t,'who':{},'new':set(),'by':[]}
        if g in now['who'] or g in now['new']: return
        if u['born']>=now['t']-0.3 and t-u['born']<5:
            now['new'].add(g)
            near=min(((math.dist(where(us[k],t),u['at']),us[k]['e']) for k in now['who'] if k in us),default=(999,0))
            now['by'].append(near[1] if near[0]<=BESIDE else 0)
        else: now['who'][g]=u['e']
    with open(film,'rb') as f:
        f.read(8)
        while len(h:=f.read(4))==4:
            n=struct.unpack('<I',h)[0];b=f.read(n)
            if len(b)<n: break
            m=struct.unpack_from('<I',b,12)[0];mono,wall=struct.unpack_from('<QQ',b,24);at=40
            if m!=mp: end();us={};mp=m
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
                    own=(v.get(0xE,0)|v.get(0xF,0)<<32) or (v.get(0x10,0)|v.get(0x11,0)<<32 if ty==3 else 0)
                    u={'e':v.get(3,0),'fl':v.get(0x3B,0),'hp':v.get(0x18,0),'own':own,'p':struct.unpack_from('<3f',b,o+12),'path':w}
                    u['born']=old['born'] if old else t;u['at']=old['at'] if old else where(u,t);us[g]=u
                    if u['fl']&0x80000: on(t,g,u)
                elif k==4 and g in us: us[g]['p']=struct.unpack_from('<3f',b,o+4);us[g]['path']=path(b,o+24,t)[0] if b[o+20] else None
                elif k==5 and g in us:
                    c=struct.unpack_from('<H',b,o)[0];v=dict(struct.unpack_from('<HI',b,o+4+6*i) for i in range(c));u=us[g]
                    if 0x18 in v: u['hp']=v[0x18]
                    if 0x3B in v:
                        was=u['fl']&0x80000;u['fl']=v[0x3B]
                        if u['fl']&0x80000 and not was: on(t,g,u)
                elif k==9: us.pop(g,None)
                elif k==10: us={}
                if now and t-look>1:
                    look=t
                    if alive(): now['q']=t
                    elif t-now['q']>4: end()
    end()
    return out
if __name__=='__main__':
    n=collections.defaultdict(lambda:[0,0]);films=0
    for f in sys.argv[1:]:
        films+=1
        for x in fights(f):
            if x['map'] not in INSTANCES: continue
            for e in x['who'].values(): n[e][0]+=1
            for e in x['by']:
                if e: n[e][1]+=1
    print('-- Kind of enemy, how many of it we fought, how many rose or were called beside one: three numbers to each.\n-- Made by dev/tools/gen_risen.py from %d recordings of our own parties. Read by risen.lua. Not to be edited by hand.'%films)
    print('return [[')
    for e in sorted(n): print('%d %d %d;'%(e,*n[e]))
    print(']]')
