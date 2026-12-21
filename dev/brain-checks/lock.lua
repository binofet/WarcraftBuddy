local inc={} function include(n) if inc[n]==nil then inc[n]=assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local N={"Demon Armor","Drain Soul","Drain Life","Health Funnel","Create Healthstone","Life Tap","Shadow Bolt","Corruption","Curse of Agony","Fear","Death Coil","Summon Imp","Summon Felhunter"}
local ID={} for i,n in ipairs(N) do ID[n]=i end
local CT={["Create Healthstone"]=3,["Shadow Bolt"]=3,Fear=1.5,["Summon Imp"]=10,["Summon Felhunter"]=10}
local log,pet,chan,known
wb=setmetatable({spell_count=function() return #known end, spellbook=function() local t={} for i,n in ipairs(known) do t[i]={id=ID[n],name=n,level=1,passive=false} end return t end,
 spell=function(i) return {name=N[i],cost=0,cost_percent=0,power_type=0,cast_time=CT[N[i]] or 0,cooldown=0,range_min=0,range=30,range_friend=30,points={0,0,0},auras={0,0,0},effects={0,0,0},targets={0,0,0}} end,
 cooldown=function() return 0 end,mounted=function() return false end,auras=function(g) return g=="me" and {{spell=ID["Demon Armor"],mine=true}} or {{spell=ID["Corruption"],mine=true},{spell=ID["Curse of Agony"],mine=true}} end,
 cast=function(i,g) log[#log+1]=N[i] end,use_item=function(g) log[#log+1]="use "..g end,cancel=function(i) log[#log+1]="cancel "..N[i] end,stop=function() log[#log+1]="stop" end,
 pet=function() return pet end,channeling=function() return chan end,log=function(m) print("LOG",m) end,uses=function() return {} end},{__index=function() return function() end end})
local bad=0
local function foe(h,d,on) return {guid="foe",hostile=true,is_player=true,health=h*1000,max_health=1000,distance=d or 20,x=d or 20,y=0,z=0,bearing=0,targeting_me=on} end
local function imp(h) return {guid="imp",entry=416,hostile=false,health=h*100,max_health=100,distance=5,x=5,y=0,z=0,bearing=0} end
local function it(name,entry,n) local t={} for i=1,n do t[i]={guid=name..i,name=name,entry=entry,count=1,slot=30+i} end return t end
local function T(title,want,s)
  inc={} memory=s.memory or {} known=s.known or N pet=s.pet chan=s.chan log={}
  local class=include("class") local items=s.items or {}
  local o={guid="me",class=9,tick=1000,time=250,level=50,health=(s.hp or 1)*1000,max_health=1000,power=(s.mana or 1)*1000,max_power=1000,power_type=0,base_mana=1000,x=0,y=0,z=0,moving=s.moving or false,in_combat=s.fight~=nil,move_remaining=0,units={s.fight,s.imp},auras={},items=items,presses=s.presses or {},casting_spell=s.casting,free_slots=5}
  if not s.fight then o.units={s.imp} end
  if s.fight then class.fight(o,s.fight) else class.rest(o) end
  local got=table.concat(log,", ") local ok=got==want if not ok then bad=bad+1 end
  print((ok and "ok   " or "WRONG")..title.." -> "..got..(ok and "" or "   wanted: "..want))
end
T("dying enemy, no shard","Drain Soul",{fight=foe(.2)})
T("dying enemy, three shards","Shadow Bolt",{fight=foe(.2),items=it("Soul Shard",6265,3)})
T("dying enemy, someone hits us","Fear",{fight=foe(.2,4,true)})
T("healthy enemy","Shadow Bolt",{fight=foe(.9)})
T("Drain Soul runs on","",{fight=foe(.1),chan=2,memory={channel=1050,channel_from=990,channel_name="Drain Soul"}})
T("Drain Soul stopped: on with it","Shadow Bolt",{fight=foe(.9),memory={channel=1050,channel_from=990,channel_name="Drain Soul"}})
T("Drain Soul, then hit in melee","Fear",{fight=foe(.1,4,true),chan=2,memory={channel=1050,channel_from=990,channel_name="Drain Soul"}})
T("badly hurt with a healthstone","use Healthstone1",{fight=foe(.9),hp=.3,items=it("Healthstone",5509,1)})
T("badly hurt, stone just used","Death Coil",{fight=foe(.9),hp=.3,items=it("Healthstone",5509,1),memory={stone=900}})
T("enemy during a summoning","cancel Summon Felhunter",{fight=foe(.9),casting=ID["Summon Felhunter"]})
T("rest: imp out, a shard: a better demon","Summon Felhunter",{pet="imp",imp=imp(1),items=it("Soul Shard",6265,1)})
T("rest: imp out, no better demon known","Create Healthstone",{known={"Demon Armor","Create Healthstone","Summon Imp"},pet="imp",imp=imp(1),items=it("Soul Shard",6265,1)})
T("rest: just tried to trade","Create Healthstone",{memory={traded=900},pet="imp",imp=imp(1),items=it("Soul Shard",6265,1)})
T("rest: demon hurt","Health Funnel",{pet="imp",imp=imp(.3)})
T("rest: demon hurt, funnel not known","",{pet="imp",imp=imp(.3),known={"Demon Armor","Shadow Bolt"}})
T("rest: no demon, one shard: kept for it","Summon Felhunter",{items=it("Soul Shard",6265,1)})
T("rest: demon out, nothing to do","",{pet="imp",imp=imp(1)})
T("level 1","Shadow Bolt",{fight=foe(.2),known={"Shadow Bolt"}})
print("wrong",bad)
if bad > 0 then error("failed: " .. bad .. " wrong") end
