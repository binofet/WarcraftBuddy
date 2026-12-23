-- Scripted running scenarios for druid forms and Ghost Wolf (engine with the travel hook)
local inc={} function include(n) if inc[n]==nil then inc[n]=assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local N={"Mark of the Wild","Thorns","Moonkin Form","Travel Form","Cat Form","Dash","Prowl","Wrath","Regrowth","Healing Touch","Rejuvenation","Moonfire","Ghost Wolf","Water Shield","Lightning Bolt","Lesser Healing Wave","Warsong Flag","Swift Brown Wolf","Insect Swarm","Starfire"}
local ID={} for i,n in ipairs(N) do ID[n]=i end
local cast={["Ghost Wolf"]=2,Wrath=2,["Lightning Bolt"]=2.5,["Healing Touch"]=3,Regrowth=2,["Lesser Healing Wave"]=1.5,Starfire=3,["Swift Brown Wolf"]=1.5}
local known,auras,log
local sky   -- wb.outdoors(): true under the sky, false under a roof, nil when the build or the realm cannot tell
wb=setmetatable({spell_count=function() return #known end,
 spellbook=function() local t={} for i,n in ipairs(known) do t[i]={id=ID[n],name=n,level=1,passive=false} end return t end,
 spell=function(i) local n=N[i] local m=n=="Swift Brown Wolf" return {name=n,cost=0,cost_percent=1,power_type=0,cast_time=cast[n] or 0,cooldown=n=="Dash" and 180 or 0,range_min=0,range=30,range_friend=40,points={0,m and 100 or 0,0},auras={m and 78 or 0,m and 32 or 0,0},effects={0,0,0},targets={0,0,0}} end,
 cooldown=function(i) return N[i]=="Dash" and auras.Dash and 170 or 0 end, mounted=function() return false end, outdoors=function() return sky end, combo_points=function() return 0 end, uses=function() return {} end,
 auras=function(g) if g~="me" then return {} end local t={} for n in pairs(auras) do t[#t+1]={spell=ID[n],mine=true,harmful=false} end return t end,
 cast=function(i) log[#log+1]=N[i] end, cancel_aura=function(i) log[#log+1]="cancel "..N[i] auras[N[i]]=nil end, stop=function() log[#log+1]="stop" end,
 log=function(m) print("LOG",m) end},{__index=function() return function() end end})
local bad=0
local druid={"Mark of the Wild","Thorns","Moonkin Form","Travel Form","Cat Form","Wrath","Regrowth","Healing Touch","Rejuvenation","Moonfire","Insect Swarm","Starfire","Swift Brown Wolf"}
local both={} for _,n in ipairs(druid) do both[#both+1]=n end both[#both+1]="Dash" both[#both+1]="Prowl"
local sham={"Ghost Wolf","Water Shield","Lightning Bolt","Lesser Healing Wave","Swift Brown Wolf"}
local function foe(d) return {guid="foe",hostile=true,is_player=true,health=900,max_health=1000,distance=d,x=d,y=0,z=0,bearing=0} end
local function mate(p) return {guid="mate",hostile=false,is_player=true,health=1000*p,max_health=1000,distance=20,x=20,y=0,z=0,bearing=0} end
local function T(title,want,s)
  inc={} memory=s.memory or {} known=s.known auras={} log={} sky=s.sky for _,a in ipairs(s.auras or {}) do auras[a]=true end
  auras["Mark of the Wild"]=true auras["Thorns"]=true auras["Water Shield"]=true
  if s.class==7 then auras["Mark of the Wild"]=nil auras["Thorns"]=nil end
  local class=include("class")
  local o={guid="me",class=s.class or 11,tick=1000,time=250,level=s.level or 50,health=(s.hp or 1)*1000,max_health=1000,power=(s.mana or 1)*1000,max_power=1000,power_type=0,base_mana=1000,x=0,y=0,z=0,moving=s.moving~=false,in_combat=s.combat or false,move_remaining=s.far or 0,units=s.units or {},auras={},items={},presses=s.presses or {},free_slots=1}
  if s.call=="fight" then class.fight(o,s.units[1]) elseif s.call=="rest" then class.rest(o) else class.travel(o,s.how or {}) end
  if s.next then o.tick=1001 s.next(o) if s.call=="rest" then class.rest(o) elseif s.call=="fight" then class.fight(o,s.units[1]) else class.travel(o,s.how or {}) end end
  local got=table.concat(log,", ") local ok=got==want if not ok then bad=bad+1 end
  print((ok and "ok   " or "WRONG")..title.." -> "..(got=="" and "nothing" or got)..(ok and "" or "   wanted: "..want))
end
T("carrier outdoors","Travel Form",{known=druid,how={carrying=true,remaining=200}})
T("carrier already in Travel Form","",{known=druid,auras={"Travel Form"},how={carrying=true,remaining=200}})
T("carrier under a roof, no Dash","",{known=druid,how={carrying=true,remaining=200},memory={roofed=990}})
T("carrier under a roof, Dash known","Cat Form",{known=both,how={carrying=true,remaining=200},memory={roofed=990}})
T("carrier in Cat Form","Dash",{known=both,auras={"Cat Form"},how={carrying=true,remaining=200},memory={roofed=990}})
T("no Prowl with the flag","",{known=both,auras={"Cat Form","Dash"},units={foe(40)},how={carrying=true,remaining=200},memory={roofed=990}})
T("sneaking up under a roof","Cat Form",{known=both,units={foe(40)},how={remaining=60},memory={roofed=990}})
T("Prowl once a cat","Prowl",{known=both,auras={"Cat Form"},units={foe(40)},how={remaining=60},memory={roofed=990}})
T("alone outdoors, enemy ahead: Cat Form","Cat Form",{known=both,units={foe(40)},how={remaining=60}})
T("alone outdoors, then Prowl","Prowl",{known=both,auras={"Cat Form"},units={foe(40)},how={remaining=60}})
T("with a teammate: Travel Form","Travel Form",{known=both,units={foe(40),mate(1)},how={remaining=60}})
T("sneaking stays put","",{known=both,auras={"Cat Form","Prowl"},units={foe(40)},how={remaining=60}})
T("long free run: leave it to the mount","",{known=druid,how={remaining=200}})
T("long free run at level 20, no mount","Travel Form",{known={"Travel Form","Wrath"},level=20,how={remaining=200}})
T("run out of Moonkin Form","cancel Moonkin Form, Travel Form",{next=function() end,known=druid,auras={"Moonkin Form"},combat=true,units={foe(36)},how={chasing=true,remaining=36}})
T("just left a form to fight: no flicker","",{known=druid,how={remaining=60},memory={unshaped=995}})
T("carrier left a form: straight back","Travel Form",{known=druid,how={carrying=true,remaining=60},memory={unshaped=995}})
T("in a fight, enemy in reach","",{known=druid,combat=true,units={foe(20)},how={remaining=60}})
T("chasing in a fight","Travel Form",{known=druid,combat=true,units={foe(36)},how={chasing=true,remaining=36}})
T("a few steps","",{known=druid,how={remaining=8}})
T("shifted a moment ago: not again","",{known=druid,how={remaining=60},memory={shifted=960}})
T("shifted a while ago: yes","Travel Form",{known=druid,how={remaining=60},memory={shifted=900}})
T("shifted a moment ago, but carrying","Travel Form",{known=druid,how={carrying=true,remaining=60},memory={shifted=960}})
T("run of unknown length","",{known=druid,call="rest",far=0})
T("run too short to pay for the shift","",{known=druid,how={remaining=30}})
T("chasing something a few steps away","",{known=druid,how={chasing=true,remaining=4}})
T("rest with the flag, long way: keep the form","",{known=druid,call="rest",auras={"Travel Form","Warsong Flag"},far=300})
T("rest in a long chase, nobody near: ride","cancel Travel Form, stop",{known=druid,call="rest",auras={"Travel Form"},far=300,next=function() end})
T("rest, no hurry, long way: out to ride","cancel Travel Form, stop",{known=druid,call="rest",auras={"Travel Form"},far=300,next=function() end})
T("chasing, enemy in reach: no shift","",{known=druid,units={foe(20)},how={chasing=true,remaining=60}})
T("rest, long run in Moonkin: out, then mount","cancel Moonkin Form, stop",{known=druid,call="rest",auras={"Moonkin Form"},far=200,next=function() end})
T("Ghost Wolf pressed a moment ago, not shown yet: no mount pressed","",{class=7,known=sham,call="rest",far=200,moving=false,memory={pressed_spell=ID["Ghost Wolf"],pressed_at=998,wolf_since=998}})
T("Travel Form pressed a moment ago, not shown yet: no mount pressed","",{known=druid,call="rest",far=200,moving=false,memory={pressed_spell=ID["Travel Form"],pressed_at=998}})
T("rest, buffs do not end a run","",{known=druid,call="rest",auras={"Travel Form"},far=40})
T("rest, friend badly hurt: out of Travel Form","cancel Travel Form",{known=druid,call="rest",auras={"Travel Form"},far=40,units={mate(.3)}})
T("carrier runs on past a hurt friend","",{known=druid,call="rest",auras={"Travel Form","Warsong Flag"},far=0,units={mate(.3)}})
T("fight from Travel Form","cancel Travel Form, Moonkin Form",{next=function() end,known=druid,call="fight",auras={"Travel Form"},units={foe(20)},combat=true,moving=false})
T("fight from Travel Form, still far","",{known=druid,call="fight",auras={"Travel Form"},units={foe(60)},combat=true})
T("low druid fights from Cat Form","cancel Cat Form",{known={"Wrath","Cat Form","Moonfire"},level=20,call="fight",auras={"Cat Form"},units={foe(20)},combat=true,moving=false})
T("shaman carrier, clear","stop, Ghost Wolf",{class=7,known=sham,how={carrying=true,remaining=150},next=function(o) o.moving=false end})
T("shaman carrier, in combat but clear","stop, Ghost Wolf",{class=7,known=sham,combat=true,how={carrying=true,remaining=150},next=function(o) o.moving=false end})
T("shaman carrier, just refused indoors","",{class=7,known=sham,how={carrying=true,remaining=150},memory={wolf=992,wolfed=992},presses={{spell=ID["Ghost Wolf"],stage="failed",reason=93}},moving=false})
T("shaman carrier, enemy near","",{class=7,known=sham,units={foe(30)},how={carrying=true,remaining=150}})
T("shaman free to ride","",{class=7,known=sham,how={remaining=150}})
T("shaman at 20 without a mount","stop, Ghost Wolf",{class=7,known={"Ghost Wolf","Lightning Bolt"},level=20,call="rest",far=150,next=function(o) o.moving=false end})
T("wolf meets an enemy","cancel Ghost Wolf",{class=7,known=sham,auras={"Ghost Wolf"},call="fight",units={foe(20)},combat=true,moving=false})
T("wolf arrives","cancel Ghost Wolf",{class=7,known=sham,auras={"Ghost Wolf"},call="rest",moving=false,memory={wolf_since=980}})
T("wolf just cast, the walk not yet picked up","",{class=7,known={"Ghost Wolf","Lightning Bolt"},auras={"Ghost Wolf"},call="rest",moving=false,far=1900,level=17})
T("wolf just cast, the route stopped for the cast","",{class=7,known={"Ghost Wolf","Lightning Bolt"},auras={"Ghost Wolf"},call="rest",moving=false,far=0,level=17})
-- wb.outdoors: the server's own inside/outside answer, known before the press. No refusal is needed to learn of the roof.
T("the server says roof: no Travel Form, no Dash","",{known=druid,how={carrying=true,remaining=200},sky=false})
T("the server says roof, Dash known: Cat Form","Cat Form",{known=both,how={carrying=true,remaining=200},sky=false})
T("the server says sky: Travel Form","Travel Form",{known=druid,how={carrying=true,remaining=200},sky=true})
T("the server says sky, but it refused a moment ago: its refusal stands","",{known=druid,how={carrying=true,remaining=200},sky=true,memory={roofed=990}})
T("shaman carrier, the server says roof: no stop, no Ghost Wolf","",{class=7,known=sham,how={carrying=true,remaining=150},sky=false,next=function(o) o.moving=false end})
T("shaman carrier, the server says sky","stop, Ghost Wolf",{class=7,known=sham,how={carrying=true,remaining=150},sky=true,next=function(o) o.moving=false end})
T("shaman at 20 under a roof: walks on","",{class=7,known={"Ghost Wolf","Lightning Bolt"},level=20,call="rest",far=150,sky=false,next=function(o) o.moving=false end})
print("wrong",bad)
if bad > 0 then error("failed: " .. bad .. " wrong") end
