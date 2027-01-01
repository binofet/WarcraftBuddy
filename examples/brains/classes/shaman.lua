-- Shaman, Elemental. Wind Shear casts, Flame Shock then lightning, a totem
-- at its feet, heals for the badly hurt, and Thunderstorm for whatever gets
-- into melee.
local M = {}

M.ranged = true
M.nuke = "Lightning Bolt"

local function shield(c)
  if c.known("Water Shield") then return c.buff("Water Shield") end
  return c.buff("Lightning Shield")
end

-- The shocks and Wind Shear share one cooldown: after any of them, leave the
-- others alone for six seconds.
local function shock(c, press)
  local o = c.obs
  if memory.shock and o.tick >= memory.shock and o.tick - memory.shock < 24 then return false end
  local at = memory.pressed_at
  if not press() then return false end
  if memory.pressed_at == o.tick and at ~= o.tick then memory.shock = o.tick end
  return true
end

-- A totem stands where it was dropped: again after five minutes, or once the
-- fight has moved out of its reach.
local function totem(c, name)
  local o = c.obs
  memory.totems = memory.totems or {}
  local t = memory.totems[name]
  if t and o.tick >= t.tick and o.tick - t.tick < 1100 and (o.x - t.x) ^ 2 + (o.y - t.y) ^ 2 < 25 * 25 then return false end
  if c.moving or not c.cast(name) then return false end
  memory.totems[name] = { x = o.x, y = o.y, tick = o.tick }
  return true
end

-- A weapon imbue goes on the weapon itself and is not an aura we can see: put
-- it on every twenty-five minutes, and leave a refused one for five.
local function imbue(c)
  local o = c.obs
  local wait = memory.imbued and 6000 or 1200
  if memory.imbue and o.tick >= memory.imbue and o.tick - memory.imbue < wait then return false end
  for _, item in ipairs(o.items) do
    if item.worn and item.slot == 15 then
      if not c.cast("Flametongue Weapon", { guid = item.guid, distance = 0, hostile = false }) then return false end
      memory.imbue, memory.imbued = o.tick, nil
      return true
    end
  end
  return false
end

-- Whether the last imbue took.
local function note_imbue(c)
  local last = c.obs.presses[1]
  if last and last.stage == "launched" and last.spell == c.known("Flametongue Weapon") then memory.imbued = true end
end

local function flagged(c)
  return c.carrying or c.has("Warsong Flag") or c.has("Silverwing Flag") or c.has("Netherstorm Flag")
end

-- Nothing can be cast as a wolf.
local function leave(c)
  local wolf = c.aura(nil, "Ghost Wolf")
  if not wolf or not wb.cancel_aura then return false end
  wb.cancel_aura(wolf.spell)
  return true
end

-- Ghost Wolf for a run with no enemy near that cannot be ridden: with a flag,
-- or before there is a mount. It takes two seconds standing still, so the
-- wish is remembered for a few seconds, as the engine does for mounts.
local function wolf(c)
  local o = c.obs
  if (o.in_combat and not flagged(c)) or c.has("Ghost Wolf") or not c.known("Ghost Wolf") then return false end   -- a carrier is hardly ever out of combat
  local last = o.presses[1]
  if last and last.stage == "failed" and last.reason == 93 and last.spell == c.known("Ghost Wolf") then memory.wolf = nil end   -- under a roof
  if c.indoors() then memory.wolf = nil return false end   -- the server would refuse it: no press, no standing still for one
  local at = memory.wolf
  if not (at and o.tick >= at and o.tick - at < 16) then
    local rides = c.mount or (c.mount == nil and o.level >= 40)
    local far = (c.run or 0) > 0 and c.run or o.move_remaining or 0
    if not o.moving or far < 50 or c.enemies(45) > 0 or (rides and not flagged(c)) then return false end
    -- Indoors it is refused: no more of it for ten seconds.
    if memory.wolfed and o.tick >= memory.wolfed and o.tick - memory.wolfed < 40 then return false end
    memory.wolf, memory.wolfed = o.tick, o.tick
  end
  memory.wolf_since = nil   -- counted afresh from the new wolf
  return c.cast("Ghost Wolf")
end

function M.travel(c)
  return wolf(c)
end

local function heal(c, who)
  return c.cast("Gift of the Naaru", who) or c.cast("Lesser Healing Wave", who) or c.cast("Healing Wave", who)
end

-- The healer of a five (memory.healing, dungeon/chance.lua): whoever is worst hurt of those who lack all that the
-- heal gives, by the spell's own figure, so nothing of it is lost. The quick one for who is under half, as below:
-- it costs more for what it gives.
local function tend(c)
  local o = c.obs
  local worst, least
  local function look(who, u)
    local part = u.health / math.max(u.max_health, 1)
    if (not least or part < least) and not c.fills("Healing Wave", u.max_health - u.health + 1) then worst, least = who, part end
  end
  look("self", o)
  for _, u in ipairs(o.units) do
    if u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.max_health > 0 and u.distance <= 38 and c.sees(u) ~= false then look(u, u) end
  end
  return worst ~= nil and (c.cast("Healing Wave", worst) or c.cast("Lesser Healing Wave", worst)) or false
end

function M.support(c)
  local who = c.hurt(0.5)
  if not who and memory.healing and c.known("Healing Wave") and not c.has("Ghost Wolf") then return tend(c) end
  if not who then return false end
  if c.has("Ghost Wolf") then return not (flagged(c) and c.obs.moving) and leave(c) end
  return heal(c, who)
end

-- Heals one to full (class.lua, M.tend): the quick heal when it alone does it.
function M.close(c, who, missing)
  if c.has("Ghost Wolf") then return not flagged(c) and leave(c) end
  return (c.fills("Lesser Healing Wave", missing) and c.cast("Lesser Healing Wave", who)) or c.cast("Healing Wave", who) or heal(c, who)
end

local function company(c)
  for _, u in ipairs(c.obs.units) do
    if u.is_player and u.hostile == false and not u.dead and u.distance <= 40 then return true end
  end
  return false
end

function M.rest(c)
  note_imbue(c)
  local o = c.obs
  if c.has("Ghost Wolf") then
    -- Off to ride, or standing about with nowhere to go: back to our own
    -- shape. Not in the first three seconds as a wolf: the cast stopped the
    -- walk, and until the next walk order we stand with no route left.
    -- Leaving then and casting again held a shaman in place for an hour
    -- (22 Dec, hw).
    local since = memory.wolf_since
    if not (since and o.tick >= since) then since = o.tick; memory.wolf_since = since end
    local left = o.move_remaining or 0
    local ride = left >= 70 and not flagged(c) and (c.mount or (c.mount == nil and o.level >= 40))
    return (ride or (not o.moving and left < 10 and o.tick - since >= 12)) and leave(c)
  end
  memory.wolf_since = nil
  return shield(c) or imbue(c) or wolf(c)
end

-- Whether this unit is in a fight, by its own combat bit; one that stands by
-- (a pack not pulled yet) is no foe of this fight.
local function fighting(u) return u.unit_flags == nil or math.floor(u.unit_flags / 0x80000) % 2 == 1 end

-- Chain Lightning only where it has three to jump between: at one foe it does
-- 1040 for 26 hundredths of base mana where Lightning Bolt does 765 for 10
-- (3.3.5, top rank), half the damage for the mana. With a jump at 70% and
-- another at 49% it passes the bolt at three. Foes of this fight within ten
-- yards of the one we cast at, that one counted.
local function chain(c, e)
  local n = 0
  for _, u in ipairs(c.obs.units) do
    if u.hostile and not u.dead and fighting(u) then
      if u.guid == e.guid then n = n + 1
      elseif u.x and e.x and (u.x - e.x) ^ 2 + (u.y - e.y) ^ 2 <= 100 then n = n + 1 end
    end
  end
  return n >= 3
end

function M.fight(c)
  local e = c.enemy
  if c.has("Ghost Wolf") then return not (c.closing and c.dist > 35) and leave(c) end
  local dying = e.health < e.max_health * 0.25
  local alone = not company(c)
  -- Under half health, our own heal before the next bolt. The engine offers
  -- support on every other tick only, and a bolt ending on the other one was
  -- followed by another bolt (22 Dec, hw: a shaman 15 lost to a raptor 14 in
  -- 17 s from full health, four heals in 130 presses).
  if c.hp < 0.5 and heal(c, "self") then return true end
  -- Something hitting us: the weapon swings between casts, Flametongue and
  -- all (it stood in melee casting bolts with no swing at all).
  c.swing(e)
  -- Alone, the last third of the mana is for heals.
  local bolts = not alone or c.mana > 0.3 or dying
  return shock(c, function() return c.interrupt("Wind Shear") end)
      or (c.pressed_by_melee(8) and c.cast("Thunderstorm"))
      or shield(c)
      or (bolts and c.strip("Purge", e))
      or (dying and shock(c, function() return c.cast("Earth Shock", e) end))
      or (c.dist < 30 and totem(c, "Totem of Wrath"))
      or (not c.closing and (c.cast("Blood Fury") or c.cast("Elemental Mastery")))
      or shock(c, function() return c.dot("Flame Shock", e) end)
      or (e.is_player and e.moving and shock(c, function() return c.cast("Frost Shock", e) end))
      or (bolts and ((chain(c, e) and c.cast("Chain Lightning", e)) or c.cast("Lightning Bolt", e)))
      or shock(c, function() return c.cast("Earth Shock", e) end)
      or c.swing(e)
      or c.cast("Lightning Bolt", e)   -- nothing else to do: better a bolt than standing idle
end


-- A player far above us, on us (c.outclassed): Earthbind where we stand when
-- it is near, then a Frost Shock at it (we face it in a fight). The heals
-- follow from support as ever.
function M.evade(c)
  local p, n = c.outclassed()
  if not p then return false end
  if p.distance <= 15 and c.cast("Earthbind Totem") then return true end
  return (n <= 1 and shock(c, function() return c.cast("Frost Shock", p) end)) or false
end

-- What the flight may press to get away, by name: M.escape's spells and the
-- run's own. Training (world/errands.lua) buys these ahead of damage ranks.
M.escapes = { "Earthbind Totem", "Frost Shock", "Ghost Wolf" }

-- On the run and caught (class.lua M.escape, from the flight): a totem that
-- slows all that follow, dropped as we pass; standing rooted with one on us, a
-- Frost Shock at it (a single target only when it is the only one: Thrall,
-- 23 Dec; on the run it is behind us and the server would refuse it). Then
-- Ghost Wolf, which every shaman knows from 16: forty percent faster for the
-- rest of the run. Its two seconds' cast stands us still, so not for a daze
-- (a creature at our back, soon left behind), as the druid's Travel Form;
-- outdoors only, and not again for six seconds after a press that did not
-- turn us (interrupted, or refused). Nothing is cast as a wolf: as one, the
-- flight just runs. (Tirion, 23 Dec 22:35-23:15: shaman flights died 50%
-- with no escape pressed; Travel Form took druids from 28% to 12%.)
function M.escape(c, chaser, why)
  if c.has("Ghost Wolf") then return false end
  if chaser and chaser.distance <= 15 and c.cast("Earthbind Totem") then return true end
  if why and why.rooted and chaser and (why.foes or 1) <= 1 and
     shock(c, function() return c.cast("Frost Shock", chaser) end) then return true end
  if not why or not (why.rooted or why.outclassed or why.struck or (why.slowed and not why.dazed)) then return false end
  local o = c.obs
  if memory.wolf_run and o.tick >= memory.wolf_run and o.tick - memory.wolf_run < 24 then return false end
  if (c.indoors and c.indoors()) or not c.ready("Ghost Wolf") or not c.cast("Ghost Wolf") then return false end
  if memory.pressed_at == o.tick then memory.wolf_run, memory.wolf_since = o.tick, nil end
  return true
end

return M
