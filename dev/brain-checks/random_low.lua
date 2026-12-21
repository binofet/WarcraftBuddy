-- Runs every class file against random worlds; reports errors and which spells each class ever pressed.
math.randomseed(7)
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local KITS={[5]={"Smite","Lesser Heal","Power Word: Fortitude"},[7]={"Lightning Bolt","Healing Wave"},[8]={"Fireball","Frost Armor","Arcane Intellect"},[9]={"Shadow Bolt","Demon Skin","Corruption"},[11]={"Wrath","Healing Touch","Mark of the Wild"}}
local AURAS={"Weakened Soul","Fear","Frost Nova","Entangling Roots","Warsong Flag","Shadow Trance","Cone of Cold","Drain Life","Moonkin Form"}
local CAST={["Flash Heal"]=1.5,Smite=2.5,["Lightning Bolt"]=2.5,["Chain Lightning"]=2,Frostbolt=3,["Shadow Bolt"]=3,Fear=1.5,["Unstable Affliction"]=1.5,Starfire=3.5,Wrath=2,Regrowth=2,["Healing Touch"]=3}
local names, ids = {}, {}
local function id(n) if not ids[n] then names[#names+1]=n ids[n]=#names end return ids[n] end
local r = math.random
local cls, pressed, last
wb = setmetatable({
 spell_count=function() return #KITS[cls] end,
 spellbook=function() local t={} for i,n in ipairs(KITS[cls]) do t[i]={id=id(n),name=n,level=1,rank="",passive=false} end return t end,
 spell=function(i) local n=names[i] return n and {name=n,cost=0,cost_percent=5,power_type=0,cast_time=CAST[n] or 0,cooldown=0,range_min=0,range=30,range_friend=40,passive=false,points={0,0,0},auras={0,0,0},effects={0,0,0},targets={0,0,0}} end,
 cooldown=function() return r()<.3 and 5 or 0 end,
 auras=function() local t={} for i=1,r(0,3) do t[i]={spell=id(AURAS[r(#AURAS)]),mine=r()<.5,harmful=r()<.5,remaining=5,stacks=0} end return t end,
 cast=function(i) pressed[names[i]]=(pressed[names[i]] or 0)+1 last=i return 1 end,
 channeling=function() return r()<.5 and 1 or nil end, uses=function() return {} end, button=function() return nil end, mounted=function() return false end, combo_points=function() return 0 end,
},{__index=function() return function() end end})
local bad=0
for c in pairs(KITS) do
  cls, pressed, last, memory = c, {}, nil, {}
  inc={}
  local class=include("class")
  for tick=1,40000 do
    local function unit(i) local h=r()<.5 return {guid=string.format("%016x",100+i),target=string.format("%016x",r(99,110)),hostile=true,is_player=false,dead=r()<.1,health=r(0,2000),max_health=2000,power=1,max_power=1,x=r(-30,30),y=r(-30,30),z=0,distance=r()*40,bearing=r()*6-3,moving=r()<.5,targeting_me=h and r()<.4,auras={},casting_spell=r()<.2 and 1 or nil,cast_remaining=1} end
    local us={} for i=1,8 do us[i]=unit(i) end
    local o={guid=string.format("%016x",99),class=c,tick=tick,time=tick/4,health=r(1,2000),max_health=2000,power=r(0,4000),max_power=4000,power_type=0,base_mana=1000,x=0,y=0,z=0,moving=r()<.3,in_combat=r()<.7,move_remaining=r(0,150),level=r(1,10),units=us,auras={},items={{guid="4000000000000001",worn=true,slot=15,quality=2,inventory_type=17,bag=255}},bar={},
      presses=last and {{spell=last,stage=({"launched","failed","launched"})[r(3)],reason=({47,134,67,12,40})[r(5)]}} or {}}
    local f = r()<.75 and function() return class.fight(o,us[1]) end or function() return class.rest(o) end
    local ok,err=pcall(f) if not ok then bad=bad+1 if bad<6 then print("ERROR",c,err) end end
  end
  local out,never={}, {} for _,n in ipairs(KITS[c]) do if pressed[n] then out[#out+1]=n..":"..pressed[n] else never[#never+1]=n end end
  print(c,table.concat(out," ")) print("   never:",table.concat(never,", "))
end
print("errors",bad)
if bad > 0 then error("failed: "..bad.." errors") end
