-- Healers: hold still for their own heals, shield the tank, drink. Expected presses and orders.
local inc={} function include(n) if inc[n]==nil then inc[n]=assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local N={"Flash Heal","Renew","Power Word: Shield","Penance","Lesser Heal","Smite","Shadow Word: Pain","Inner Fire","Power Word: Fortitude","Drink","Regrowth","Healing Touch","Wrath","Rejuvenation","Cat Form","Moonkin Form","Mark of the Wild","Thorns","Heal","Shoot","Mind Blast"}
local ID={} for i,n in ipairs(N) do ID[n]=i end
local CT={["Flash Heal"]=1.5,["Lesser Heal"]=2.5,Smite=2.5,Regrowth=2,["Healing Touch"]=3,Wrath=2}
local log,chan,auras
wb=setmetatable({spell_count=function() return #N end, spellbook=function() local t={} for i,n in ipairs(N) do t[i]={id=i,name=n,level=1,passive=n=="Drink"} end return t end,
 spell=function(i) return N[i] and {name=N[i],cost=0,cost_percent=0,power_type=0,cast_time=CT[N[i]] or 0,cooldown=0,range_min=0,range=30,range_friend=40,points={0,0,0},auras={0,0,0},effects={0,0,0},targets={0,0,0}} end,
 cooldown=function() return 0 end,mounted=function() return false end,channeling=function() return chan end,
 auras=function(g) if g~="me" then return {} end local t={} for i,n in ipairs(auras) do t[i]={spell=ID[n],mine=true} end return t end,
 cast=function(i,g) log[#log+1]=N[i]..(g and g~="me" and " "..g or "") end,use_item=function(g) log[#log+1]="use "..g end,
 cancel_aura=function(i) log[#log+1]="cancel "..N[i] end,
 stop=function() log[#log+1]="stop" end,approach=function() log[#log+1]="approach" end,move_to=function() log[#log+1]="move" end,
 log=function(m) print("LOG",m) end,uses=function() return {} end},{__index=function() return function() end end})
local bad=0
local function foe(d,on,player) return {guid="foe",hostile=true,is_player=player~=false,health=1000,max_health=1000,distance=d,x=d,y=0,z=0,bearing=0,target=on,entry=0,level=20} end
local function mate(h,d,level) return {guid="mate",hostile=false,is_player=true,health=h*1000,max_health=1000,distance=d or 10,x=5,y=0,z=0,bearing=0,entry=0,level=level or 20} end
local function as(u,g) u.guid=g return u end
local OURS={Bot=true}
wb.group=function() return {{guid="mate",name="Bot"},{guid="joel",name="Person"}} end
wb.is_ours=function(n) return OURS[n]==true end
local water={guid="water",name="Dew",entry=8766,count=20,slot=30,use_spell=ID.Drink,required_level=45}
local function T(title,want,s)
  inc={} memory=s.memory or {} log={} chan=s.chan auras=s.auras or {"Inner Fire","Power Word: Fortitude"}
  local class=include("class") local units={} if s.foe then units[1]=s.foe end if s.mate then units[#units+1]=s.mate end if s.man then units[#units+1]=as(s.man,"joel") end
  local o={guid="me",class=s.class or 5,tick=1000,time=250,level=s.me or 50,health=1000,max_health=1000,power=(s.mana or 1)*1000,max_power=1000,power_type=0,base_mana=1000,x=0,y=0,z=0,facing=0,moving=s.moving or false,in_combat=s.combat or false,move_remaining=0,units=units,auras={},items=s.items or {},presses=s.presses or {},casting_spell=s.casting,free_slots=5,attack_target="foe"}
  local r if s.call=="fight" then r=class.fight(o,s.foe) else r=class[s.call](o) end
  local got=table.concat(log,", ")..(s.call=="support" and (r and " +hold" or "") or "")
  if got~=want then bad=bad+1 end
  print((got==want and "ok   " or "WRONG")..title.." -> "..got..(got==want and "" or "   wanted: "..want))
end
local casting={spell=ID["Flash Heal"],stage="started",age=.5}
T("own heal under way: hold still"," +hold",{call="support",combat=true,mate=mate(.3),casting=ID["Flash Heal"],presses={casting}})
T("own heal under way, enemy far: no step towards it","",{call="fight",combat=true,mate=mate(.3),foe=foe(60),casting=ID["Flash Heal"],presses={casting}})
T("Penance runs: hold still"," +hold",{call="support",combat=true,mate=mate(.3),chan=47540})
T("friend hurt, enemy far: heal, no step","Penance mate",{call="fight",combat=true,mate=mate(.4),foe=foe(60)})
T("nobody hurt, enemy far: walk to it","approach",{call="fight",combat=true,mate=mate(1),foe=foe(60)})
T("druid, friend hurt, enemy far: heal, no step","Regrowth mate",{class=11,auras={},call="fight",combat=true,mate=mate(.4),foe=foe(60)})
T("nobody hurt: free to move","",{call="support",combat=true,mate=mate(1)})
T("a monster on the tank: shield","Power Word: Shield mate +hold",{call="support",combat=true,mate=mate(.8),foe=foe(12,"mate",false)})
T("out of mana, nobody near: drink","use water",{call="rest",mana=.2,items={water}})
T("on the way, out of mana: stop first","stop",{call="rest",mana=.2,items={water},moving=true})
T("drinking: stay","",{call="rest",mana=.6,items={water},auras={"Inner Fire","Power Word: Fortitude","Drink"},mate=mate(.8)})
T("drinking, friend badly hurt: heal","Penance mate",{call="rest",mana=.6,items={water},auras={"Inner Fire","Power Word: Fortitude","Drink"},mate=mate(.4)})
T("enemy near: no drink","",{call="rest",mana=.2,items={water},foe=foe(40)})
T("enough mana: no drink","",{call="rest",mana=.7,items={water}})
T("human and bot equally hurt: human","Penance joel +hold",{call="support",combat=true,mate=mate(.55),man=mate(.55)})
T("human a little better off: still the human","Penance joel +hold",{call="support",combat=true,mate=mate(.55),man=mate(.6)})
T("human clearly better off: bot","Penance mate +hold",{call="support",combat=true,mate=mate(.52),man=mate(.64)})
T("bot below half: bot","Penance mate +hold",{call="support",combat=true,mate=mate(.48),man=mate(.5)})
T("the enemies are on the bot: bot","Power Word: Shield mate +hold",{call="support",combat=true,mate=mate(.6),man=mate(.6),foe=foe(12,"mate",false)})
T("a human far above our level: no favour","Penance mate +hold",{call="support",combat=true,mate=mate(.55),man=mate(.56,10,49),me=19})
T("bot about to die, human scratched: bot","Power Word: Shield mate +hold",{call="support",combat=true,mate=mate(.1),man=mate(.9)})
T("human at 70%: a real heal","Penance joel +hold",{call="support",combat=true,man=mate(.7)})
T("bot at 70%: Renew","Renew mate +hold",{call="support",combat=true,mate=mate(.7)})
T("druid: near tie, human","Rejuvenation joel +hold",{class=11,auras={},call="support",combat=true,mate=mate(.7),man=mate(.75)})
T("druid: bot below half","Regrowth mate +hold",{class=11,auras={},call="support",combat=true,mate=mate(.45),man=mate(.49)})
-- Dungeon parties, 23 Dec: the priest went dry in thirty seconds under four,
-- shielding the warrior tank every cooldown and casting at the creatures.
local function tank(h) local u=mate(h) u.power_type=1 return u end
T("a warrior under a creature: Renew, no shield","Renew mate +hold",{call="support",combat=true,mate=tank(.8),foe=foe(12,"mate",false)})
T("a warrior under a player: shield","Power Word: Shield mate +hold",{call="support",combat=true,mate=tank(.8),foe=foe(12,"mate")})
T("a warrior in danger under creatures: shield","Power Word: Shield mate +hold",{call="support",combat=true,mate=tank(.3),foe=foe(12,"mate",false)})
T("no Penance or Renew, at 55%: Heal, not Flash Heal","Heal mate +hold",{call="support",combat=true,mate=tank(.55),foe=foe(12,"mate",false),memory={cool={[ID.Penance]=1100,[ID.Renew]=1100}}})
T("no Penance or Renew, at 38%: Flash Heal","Flash Heal mate +hold",{call="support",combat=true,mate=tank(.38),foe=foe(12,nil,false),memory={cool={[ID.Penance]=1100,[ID.Renew]=1100}},auras={"Inner Fire","Power Word: Fortitude"}})
local wand={guid="wand",worn=true,slot=17,inventory_type=26}
local function pmate(h,d) local u=mate(h,d) u.in_party=true return u end
T("with our party, a creature, half mana: the wand","Shoot foe",{call="fight",combat=true,mana=.6,mate=pmate(1,10),foe=foe(20,"mate",false),items={wand}})
T("with others, a player: spells","Shadow Word: Pain foe",{call="fight",combat=true,mana=.6,mate=mate(1,10),foe=foe(20,"mate"),items={wand}})
-- Thrall, 23 Dec: a party's healer presses no damage spell while a friend is
-- under 80% or three or more are in the fight; above 90% mana, else the wand.
local function foe2(d,on,g) local u=foe(d,on,false) u.guid=g return u end
local function TF(title,want,s,extra) s.call="fight" s.combat=true
  local f=s.foe local more=extra or {}
  local mates=s.mate if mates and not s.stranger then mates.in_party=true end
  inc={} memory=s.memory or {} log={} chan=nil auras={"Inner Fire","Power Word: Fortitude"}
  local class=include("class") local units={f,mates} for _,u in ipairs(more) do units[#units+1]=u end
  local o={guid="me",class=5,tick=1000,time=250,level=50,health=1000,max_health=1000,power=s.mana*1000,max_power=1000,power_type=0,base_mana=1000,x=0,y=0,z=0,facing=0,moving=false,in_combat=true,move_remaining=0,units=units,auras={},items=s.items or {},presses={},free_slots=5,attack_target="foe"}
  class.fight(o,f) local got=table.concat(log,", ")
  if got~=want then bad=bad+1 end
  print((got==want and "ok   " or "WRONG")..title.." -> "..got..(got==want and "" or "   wanted: "..want))
end
TF("no wand, 60% mana, all well, one creature: no spell","",{mana=.6,mate=mate(1),foe=foe(20,"mate",false)})
TF("no wand, 60% mana, a player: spells as before","Shadow Word: Pain foe",{mana=.6,mate=mate(1),foe=foe(20,"mate")})
TF("a stranger near, not our party, 60% mana: spells","Shadow Word: Pain foe",{mana=.6,mate=mate(.5),foe=foe(20,"mate",false),stranger=true,memory={cool={[ID.Penance]=1100,[ID.Renew]=1100,[ID["Power Word: Shield"]]=1100,[ID.Heal]=1100,[ID["Flash Heal"]]=1100,[ID["Lesser Heal"]]=1100}}})
TF("full mana, all well, one creature: spells","Shadow Word: Pain foe",{mana=.95,mate=mate(1),foe=foe(20,"mate",false)})
TF("full mana, the tank at 75%, heals cooling: no spell at the creature","",{memory={cool={[ID.Penance]=1100,[ID.Renew]=1100,[ID["Power Word: Shield"]]=1100,[ID.Heal]=1100,[ID["Flash Heal"]]=1100,[ID["Lesser Heal"]]=1100}},mana=.95,mate=mate(.75),foe=foe(20,"mate",false)})
TF("full mana, three creatures, all well: no spell, no wand","",{mana=.95,mate=mate(1),foe=foe(20,"mate",false)},{foe2(21,"mate","f2"),foe2(22,"mate","f3")})
TF("full mana, three creatures, a wand: the wand","Shoot foe",{mana=.95,mate=mate(1),foe=foe(20,"mate",false),items={wand}},{foe2(21,"mate","f2"),foe2(22,"mate","f3")})
TF("full mana, the friend at 75%, heals cooling, a player: spells as before","Shadow Word: Pain foe",{memory={cool={[ID.Penance]=1100,[ID.Renew]=1100,[ID["Power Word: Shield"]]=1100,[ID.Heal]=1100,[ID["Flash Heal"]]=1100,[ID["Lesser Heal"]]=1100}},mana=.95,mate=mate(.75),foe=foe(20,"mate")})
local is_ours=wb.is_ours wb.is_ours=false
T("a build without is_ours: worst first","Penance mate +hold",{call="support",combat=true,mate=mate(.55),man=mate(.6)})
wb.is_ours=is_ours
print("wrong",bad)
if bad > 0 then error("failed: " .. bad .. " wrong") end
