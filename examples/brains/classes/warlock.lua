-- Warlock, Affliction. Damage-over-time on every enemy player in reach,
-- fear for whoever is on us, drain when hurt, Shadow Bolt otherwise. The
-- engine calls the demon and sends it in; we keep Soul Shards for it.
local engine = include("class")
local M = {}

M.nuke = "Shadow Bolt"

-- Asked every tick of a fight, casting or not: a summoning takes ten seconds,
-- far too long with an enemy here, so it is dropped.
local SUMMONS = { "Summon Felguard", "Summon Felhunter", "Summon Succubus", "Summon Imp", "Summon Voidwalker" }
function M.ranged(c)
  local cast = c.obs.casting_spell
  for _, name in ipairs(cast and cast ~= 0 and SUMMONS or {}) do
    if cast == c.known(name) then wb.cancel(cast) end
  end
  return true
end

local SHARD = 6265
local function shards(c)
  local n = 0
  for _, item in ipairs(c.obs.items) do
    if item.entry == SHARD then n = n + (item.count or 1) end
  end
  return n
end

local function healthstone(c)
  for _, item in ipairs(c.obs.items) do
    if item.name and string.find(item.name, "Healthstone", 1, true) then return item end
  end
  return nil
end

-- Eats the healthstone when badly hurt: it works every two minutes.
local function eat(c)
  local o, at = c.obs, memory.stone
  if c.hp > 0.4 or not wb.use_item or (at and o.tick >= at and o.tick - at < 480) then return false end
  local stone = healthstone(c)
  if not stone then return false end
  wb.use_item(stone.guid)
  memory.stone = o.tick
  return true
end

-- Our demon, when we can see it.
local function demon(c)
  local pet = wb.pet and wb.pet()
  for _, u in ipairs(pet and c.obs.units or {}) do
    if u.guid == pet and not u.dead and u.health > 1 then return u end
  end
  return nil
end

local function armor(c)
  if c.known("Fel Armor") then return c.buff("Fel Armor") end
  if c.known("Demon Armor") then return c.buff("Demon Armor") end
  return c.buff("Demon Skin")
end

-- Each unit is feared once in twenty seconds: sooner, it hardly lasts.
local function fear(c, unit)
  local o = c.obs
  memory.fears = memory.fears or {}
  local at = memory.fears[unit.guid]
  if at and o.tick >= at and o.tick - at < 80 then return false end
  if c.aura(unit, "Fear") or c.aura(unit, "Howl of Terror") or not c.cast("Fear", unit) then return false end
  if memory.pressed_at == o.tick then memory.fears[unit.guid] = o.tick end
  return true
end

-- The channels do not show as casts: note the press and leave it running,
-- Drain Life for five seconds, Drain Soul for fifteen, Health Funnel for ten.
local function channel(c, name, unit, seconds)
  if not c.cast(name, unit, { still = true }) then return false end
  if memory.pressed_at == c.obs.tick then
    memory.channel, memory.channel_from, memory.channel_name = c.obs.tick + seconds * 4, c.obs.tick, name
  end
  return true
end

local function channelling(c)
  local o, till, from = c.obs, memory.channel, memory.channel_from
  if not till or not from or o.tick < from or o.tick >= till then return false end
  local last = o.presses[1]
  -- Seen to have stopped, once it has had a second to start.
  local stopped = wb.channeling and o.tick - from > 4 and not wb.channeling()
  -- Fifteen seconds is too long to stand there being hit.
  local hit = memory.channel_name ~= "Drain Life" and c.pressed_by_melee(8)
  if o.moving or (last and last.stage == "failed") or stopped or hit then
    memory.channel = nil
    return false
  end
  return true
end

-- An enemy that dies under Drain Soul leaves a shard: the better demons and
-- the healthstone cost one. Three are enough, they fill the bags.
local function reap(c, e)
  return e.health < e.max_health * 0.25 and shards(c) < 3 and channel(c, "Drain Soul", e, 15)
end

local function spread(c, name)
  if c.dot(name, c.enemy) then return true end
  for _, u in ipairs(c.obs.units) do
    if u.hostile and u.is_player and not u.dead and u.health > 1 and u.distance < 28 and
       math.abs(u.bearing or 0) < 1.4 and not engine.avoided(c.obs, u.guid) and c.dot(name, u) then
      return true
    end
  end
  return false
end

-- The engine calls the best demon it can, which without a shard is the imp.
-- With one in hand, trade the imp for a demon that goes in and hits.
local IMP = 416
local function trade(c, pet)
  local o, at = c.obs, memory.traded
  if not pet or pet.entry ~= IMP or shards(c) == 0 or o.in_combat or c.enemies(45) > 0 then return false end
  if at and o.tick >= at and o.tick - at < 240 then return false end
  for _, name in ipairs({ "Summon Felguard", "Summon Felhunter", "Summon Succubus" }) do
    if c.known(name) and c.cast(name) then
      if memory.pressed_at == o.tick then memory.traded = o.tick end
      return true
    end
  end
  return false
end

function M.rest(c)
  if channelling(c) then return true end
  local pet = demon(c)
  return armor(c)
      or trade(c, pet)
      or (pet and c.hp > 0.7 and pet.health < pet.max_health * 0.5 and channel(c, "Health Funnel", pet, 10))
      or (shards(c) >= (pet and 1 or 2) and not healthstone(c) and c.cast("Create Healthstone"))
      or (c.mana < 0.7 and c.hp > 0.6 and c.cast("Life Tap"))
end

-- In a fight only for a demon about to die, and only while nobody is on us.
local function funnel(c, melee)
  local pet = not melee and c.hp > 0.7 and demon(c)
  return pet and pet.health < pet.max_health * 0.4 and channel(c, "Health Funnel", pet, 10)
end

-- Something alive has us as its target.
local function hit(c)
  for _, u in ipairs(c.obs.units) do
    if u.hostile and not u.dead and u.targeting_me then return true end
  end
  return false
end

-- In a fight, while nothing can be cast at the enemy (class.lua): armor, mana from health, and the
-- next healthstone. By the measures of rest and fight: not while something hits us, unless there is plenty.
function M.meanwhile(c)
  if channelling(c) then return true end
  if c.hp <= 0.8 and hit(c) then return false end
  return armor(c)
      or (c.mana < 0.7 and c.hp > 0.6 and c.cast("Life Tap"))
      or (not hit(c) and shards(c) >= (demon(c) and 1 or 2) and not healthstone(c) and c.cast("Create Healthstone"))
end

function M.fight(c)
  if channelling(c) then return true end
  local e = c.enemy
  local melee = c.pressed_by_melee(8)
  return eat(c)
      or (c.hp < 0.5 and c.cast("Death Coil", melee or e))
      or (melee and c.enemies(9) >= 2 and c.cast("Howl of Terror"))
      or (melee and fear(c, melee))
      or (c.has("Shadow Trance") and c.cast("Shadow Bolt", e))
      or funnel(c, melee)
      or (not melee and reap(c, e))
      or (not c.closing and c.cast("Blood Fury"))
      or c.dot("Haunt", e)
      or c.dot("Corruption", e)
      or c.dot("Curse of Agony", e)
      or c.dot("Unstable Affliction", e)
      or (c.hp < 0.6 and channel(c, "Drain Life", e, 5))
      -- Life Tap costs health: not while something is hitting us, unless there is plenty.
      or (c.mana < 0.2 and c.hp > 0.5 and (c.hp > 0.8 or not hit(c)) and c.cast("Life Tap"))
      or (c.mana < 0.15 and (c.wand(e) or c.swing(e)))
      or spread(c, "Corruption")
      or spread(c, "Curse of Agony")
      or (not c.known("Unstable Affliction") and c.dot("Immolate", e))
      or c.cast("Shadow Bolt", e)
end


-- A player far above us, on us (c.outclassed): Death Coil at it, Howl of
-- Terror when it is at our feet, else Fear it if it is the only one.
function M.evade(c)
  local p, n = c.outclassed()
  if not p then return false end
  return c.cast("Death Coil", p)
      or (p.distance <= 10 and c.cast("Howl of Terror"))
      or (n <= 1 and fear(c, p))
      or false
end

-- What the flight may press to get away, by name: M.escape's spells and the
-- run's own. Training (world/errands.lua) buys these ahead of damage ranks.
M.escapes = { "Fear", "Howl of Terror", "Death Coil" }

-- On the run and caught (class.lua M.escape, from the flight): Death Coil
-- (42) and Howl of Terror (40) are instant. Below them, Fear takes a second
-- and a half and the one it is at stands behind us: only rooted, with one
-- alone on us and close, is it worth the stop. Otherwise run on.
function M.escape(c, chaser, why)
  if c.cast("Death Coil", chaser) or (c.enemies(10) > 0 and c.cast("Howl of Terror")) then return true end
  if not (why and why.rooted and chaser and (why.foes or 1) <= 1 and chaser.distance <= 10) then return false end
  return fear(c, chaser) or false
end

return M
