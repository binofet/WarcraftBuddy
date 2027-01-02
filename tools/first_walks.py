#!/usr/bin/env python3
"""Writes examples/brains/world/first_walks.lua: from each starting place a walk through areas that give experience
for being found, with as little as can be of it in reach of a hostile creature above level 1.

    tools/first_walks.py WB NAVIGATION_FOLDER ACORE_DB_WORLD_SQL_FOLDER > examples/brains/world/first_walks.lua

WB is the built program: every leg is one its own router ("wb route") walks to the end.
NAVIGATION_FOLDER holds maps, dbc and the mmaps the residents walk by. Some minutes, four processes.
From the published AzerothCore data (creature, creature_template), the extracted maps and the client's AreaTable and
FactionTemplate. A creature's reach: its detection range and a yard for each level it is over us (Creature::GetAttackDistance),
and how far it wanders. The ways and the
order of the areas: least in reach of where one spawns, then least where one may wander to, then the shortest. No area inside a building, and waypoint patrols are taken to stand where they spawn."""
import struct,re,sys,math,heapq,os,array,subprocess
from multiprocessing import Pool
if len(sys.argv) != 4: sys.exit(__doc__)
WB = sys.argv[1]
N, S = (os.path.join(a, '') for a in sys.argv[2:])
G=533.33333; BASE=[0,5,15,25,35,45,55,65,70,80,85,90,90,90]+[90]*80
def dbc(n):
    b=open(N+'dbc/'+n+'.dbc','rb').read(); r,f,sz,ss=struct.unpack('<4I',b[4:20]); st=b[20+r*sz:]
    return [struct.unpack('<%di'%f,b[20+i*sz:20+i*sz+f*4]) for i in range(r)],st
def s(st,o): return st[o:st.index(b'\0',o)].decode('utf8','replace')
def rows(t):
    for l in open(S+t+'.sql',encoding='utf8',errors='replace'):
        if l[0]!='(': continue
        yield [x[1:-1] if x[:1]=="'" else x for x in re.findall(r"'(?:[^'\\]|\\.)*'|[^,]+",l.rstrip().rstrip(';,')[1:-1])]
at,st=dbc('AreaTable'); AREA={r[0]:(r[1],r[2],r[3],r[10],s(st,r[11])) for r in at}
ft,_=dbc('FactionTemplate'); HOST={r[0]:r[5] for r in ft}
# Not those that cannot be fought or take no part: unit flags 0x2 and 0x2000000 (not attackable, not selectable), flags_extra 0x80 (a trigger).
TPL={int(r[0]):(r[6],int(r[10]),int(r[11]),int(r[13]),float(r[19]),int(r[14])) for r in rows('creature_template') if not int(r[28])&0x2000002 and not int(r[-3])&0x80}
EVENT={int(r[1]) for r in rows('game_event_creature') if int(r[0])>0}                       # there only while a holiday lasts
STARTS={'human':(0,-8950,-132,2),'dwarf/gnome':(0,-6240,331,2),'undead':(0,1676,1678,4),'night elf':(1,10311,832,2),
 'orc/troll':(1,-618,-4251,4),'tauren':(1,-2917,-257,4),'blood elf':(530,10349,-6357,4),'draenei':(530,-3961,-13931,2)}
MOB={}
for r in rows('creature'):
    m=int(r[4]); e=int(r[1])
    if e in TPL and int(r[0]) not in EVENT: MOB.setdefault(m,[]).append((float(r[10]),float(r[11]),e,float(r[15])))
C={}
def grid(m,gx,gy):
    k=(m,gx,gy)
    if k in C: return C[k]
    p=N+'maps/%03d%02d%02d.map'%k; g=None
    if os.path.exists(p):
        b=open(p,'rb').read(); ao,_,ho=struct.unpack('<3I',b[12:24])
        fl,ga=struct.unpack('<2H',b[ao+4:ao+8]); am=None if fl&1 else struct.unpack('<256H',b[ao+8:ao+520])
        hf,lo,hi=struct.unpack('<Iff',b[ho+4:ho+16]); v=None
        if not hf&1:
            n=129*129; q=b[ho+16:]
            v=array.array('H',q[:n*2]) if hf&2 else array.array('B',q[:n]) if hf&4 else array.array('f',q[:n*4])
        g=(ga,am,hf,lo,hi,v)
    C[k]=g; return g
def at_(m,x,y):
    fx,fy=32-x/G,32-y/G; g=grid(m,int(fx),int(fy))
    if not g: return None,None
    u,w=fx%1,fy%1; a=g[0] if g[1] is None else g[1][int(u*16)*16+int(w*16)]
    if g[5] is None: return a,g[3]
    i=round(u*128)*129+round(w*128); h=g[5][i]
    if g[2]&2: h=h*(g[4]-g[3])/65535+g[3]
    elif g[2]&4: h=h*(g[4]-g[3])/255+g[3]
    return a,h

RACES={'human':(1,),'dwarf/gnome':(3,7),'undead':(5,),'night elf':(4,),'orc/troll':(2,8),'tauren':(6,),'blood elf':(10,),'draenei':(11,)}
P=6.0          # yards a square for the reach of creatures: finer than the 33-yard squares an area is made of
STEP=5         # squares between two places we may stop at: about one a square of an area
LEG=140.0      # shorter than JUDGE_FROM (150) in travel.lua: such a walk is not refused for the ground round it
WIDE=1200.0    # how far out we look each way; of the draenei's valley the first area lies 955 yards off, so further there
NEED=400       # what level 2 takes. The walk ends at twice that or where there is no more: each area may fail us once
def walk(job):
    m,sx,sy,side=job; FAR=1600.0 if m==530 and sx<0 else WIDE
    near,ring=set(),set(); legs={}; spots={}         # squares in reach of one where it spawns; and where it may wander to
    for x,y,e,w in MOB[m]:
        if abs(x-sx)>FAR+80 or abs(y-sy)>FAR+80: continue
        n,l0,l1,f,det,npc=TPL[e]
        if l1<=1 or not HOST.get(f,0)&(1|side): continue
        R=max(5,det+l1-1); k=int((R+w)/P)+1; cx,cy=round((x-sx)/P),round((y-sy)/P)
        for i in range(-k,k+1):
            for j in range(-k,k+1):
                d=math.hypot((cx+i)*P+sx-x,(cy+j)*P+sy-y)
                if d<R: near.add((cx+i,cy+j))
                elif d<R+w: ring.add((cx+i,cy+j))
    def pos(c): return sx+c[0]*P,sy+c[1]*P
    def spot(n):                                          # the place to stop at in a big square: the safest, then nearest its middle
        if n not in spots:
            spots[n]=None
            if n==(0,0): c=[(0,0)]
            else: c=sorted(((n[0]*STEP+i,n[1]*STEP+j) for i in range(-2,3) for j in range(-2,3)),key=lambda q:(q in near,q in ring,(q[0]-n[0]*STEP)**2+(q[1]-n[1]*STEP)**2))
            for q in c:
                x,y=pos(q); a,z=at_(m,x,y)
                if z is not None: spots[n]=(x,y,z,a); break
        return spots[n]
    def leg(a,b):                                         # yards in reach, in the ring, and in all, by our own router; None: no way
        k=(a,b) if a<b else (b,a)
        if k not in legs:
            p,q=spot(k[0]),spot(k[1]); legs[k]=None
            if p and q and abs(p[2]-q[2])<=1.19*math.hypot(p[0]-q[0],p[1]-q[1]):         # a player's slope, 50 degrees
                o=subprocess.run([WB,'route',str(m)]+['%.1f'%v for v in p[:3]+q[:3]],capture_output=True,text=True,env={'WB_NAV_DIR':N+'mmaps'}).stdout.split('\n')
                g=re.match(r'ok.*: ([\d.]+) yd.*\(([\d.]+) yd from',o[0])
                if g and float(g.group(2))<12:                                            # travel.lua: there, within 12 yards of height
                    pts=[tuple(map(float,l.split())) for l in o[1:] if l.startswith('  ')]; risk=[0,0]
                    for u,v in zip(pts,pts[1:]):
                        L=math.hypot(v[0]-u[0],v[1]-u[1]); n=int(L/3)+1
                        for i in range(n):
                            q=(round((u[0]+(v[0]-u[0])*(i+.5)/n-sx)/P),round((u[1]+(v[1]-u[1])*(i+.5)/n-sy)/P))
                            if q in near: risk[0]+=L/n
                            elif q in ring: risk[1]+=L/n
                    legs[k]=(risk[0],risk[1],float(g.group(1)))
        return legs[k]
    def worth(a):
        A=AREA.get(a)
        return 0 if not A or A[3]<=0 else BASE[6] if A[3]>6 else BASE[A[3]]                # Player::CheckAreaExploreAndOutdoor at level 1
    def inside(s): return all(at_(m,s[0]+i,s[1]+j)[0]==s[3] for i in(-9,0,9) for j in(-9,0,9))
    at=(0,0); seen=set(); points=[(spot(at),0,'',None)]; sum_=0
    while sum_<2*NEED:
        D={at:(0,0,0)}; F={}; H=[((0,0,0),at)]; to=None
        while H:
            d,c=heapq.heappop(H)
            if d>D[c]: continue
            s=spot(c)
            if s[3] and s[3] not in seen and worth(s[3]) and inside(s): to=c; break
            for i in(-1,0,1):
                for j in(-1,0,1):
                    n=(c[0]+i,c[1]+j)
                    if n==c or abs(n[0])*STEP*P>FAR or abs(n[1])*STEP*P>FAR or not spot(n): continue
                    L=leg(c,n)
                    if L is None: continue
                    e=tuple(u+v for u,v in zip(d,L))                                      # the least in reach first, then in the ring, then the shortest
                    if e<D.get(n,(1e9,)): D[n]=e; F[n]=c; heapq.heappush(H,(e,n))
        if not to: break
        way=[to]
        while way[-1]!=at: way.append(F[way[-1]])
        way.reverse(); i=0
        while i<len(way)-1:
            j=i+1
            for k in range(i+2,len(way)):
                p,q=spot(way[i]),spot(way[k])
                if math.hypot(p[0]-q[0],p[1]-q[1])>LEG: break
                L=leg(way[i],way[k])
                if L is not None and all(u<=v+.5 for u,v in zip(L,(e-f for e,f in zip(D[way[k]],D[way[i]])))): j=k      # no worse in anything
            i=j; s=spot(way[i]); last=i==len(way)-1; xp=worth(s[3]) if last else 0
            points.append((s,xp,AREA[s[3]][4] if last else '',D[to] if last else None)); sum_+=xp
        seen.add(spot(to)[3]); at=to
    return [(round(s[0]),round(s[1]),round(s[2]),xp,name,d) for s,xp,name,d in points]
if __name__=='__main__':
  with Pool(4) as pool: walks=pool.map(walk,list(STARTS.values()),1)
  print('-- Written by tools/first_walks.py: do not edit. By race: the map, and the walk from the starting place as x, y, z and,')
  print('-- where an area is reached that gives experience for being found, how much and its name.')
  print('return {')
  for (who,(m,sx,sy,side)),w in zip(STARTS.items(),walks):
      got=0; yards=[0,0,0]
      for p in w:
          if p[3] and got<NEED: got+=p[3]; yards=[u+v for u,v in zip(yards,p[5])]
      print('  -- %s: %d areas, %d experience. The first %d of it: %d yards, %d in reach of a creature, %d more where one may wander to'%(who,sum(1 for p in w if p[3]),sum(p[3] for p in w),got,yards[2],yards[0],yards[1]))
      print('  { races = { %s }, map = %d, points = {'%(', '.join(map(str,RACES[who])),m))
      line='   '
      for x,y,z,xp,name,d in w:
          s=' { %d, %d, %d%s },'%(x,y,z,', %d, "%s"'%(xp,name) if xp else '')
          if len(line)+len(s)>118: print(line); line='   '
          line+=s
      print(line); print('  } },')
  print('}')
