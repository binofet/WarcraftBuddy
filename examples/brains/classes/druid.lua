-- Druid, Balance. Caster form at rest, where it can mend teammates, Travel
-- Form on the run, Moonkin Form once it fights; roots and steps away from
-- melee, then moon and sun, with the instants spread over every enemy in reach.
local engine = include("class")
local M = {}

M.ranged = true
M.nuke = "Wrath"

-- The form we run in, if we are in one: nothing but its own abilities can be
-- pressed from it. Moonkin Form is not one of these.
local RUNNING = { "Travel Form", "Cat Form" }
local function running(c)
  for _, name in ipairs(RUNNING) do
    local a = c.aura(nil, name)
    if a then return name, a.spell end
  end
  return nil
end

local function leave(spell, c)
  if not spell or not wb.cancel_aura then return false end
  wb.cancel_aura(spell)
  if c then memory.unshaped = c.obs.tick end
  return true
end

-- Into a running form. The server refuses to go from one form to another, so
-- the old one goes first and the new one follows on the next tick; meanwhile
-- we run on.
local function shift(c, name)
  if not c.free or not c.ready(name) then return false end
  local old = c.aura(nil, "Moonkin Form") or c.aura(nil, "Travel Form") or c.aura(nil, "Cat Form")
  if old then leave(old.spell) return false end
  if not c.cast(name) then return false end
  if memory.pressed_at == c.obs.tick then memory.shifted = c.obs.tick end
  return true
end

local function lately(at, now, ticks)
  return at ~= nil and now >= at and now - at < ticks
end

local function flagged(c)
  return c.carrying or c.has("Warsong Flag") or c.has("Silverwing Flag") or c.has("Netherstorm Flag")
end

-- Speed on foot, where there is no riding: with a flag, in a fight, enemies
-- near, a short way. Travel Form under the sky; under a roof Cat Form, and
-- only for Dash or Prowl, since the form itself is no faster.
local function run(c)
  local o = c.obs
  if not o.moving or not (c.known("Travel Form") or c.known("Cat Form")) then return false end
  local flag = flagged(c)
  local far = (c.run or 0) > 0 and c.run or (o.move_remaining or 0) > 0 and o.move_remaining or 30
  -- A shift costs a global cooldown, and leaving to heal, fight or ride wastes
  -- it. Without a flag or someone to chase, only for a run known to be worth
  -- it, and not again within fifteen seconds.
  if not flag and not c.chasing and not running(c) then
    if far < 40 or ((c.run or 0) <= 0 and (o.move_remaining or 0) <= 0) or lately(memory.shifted, o.tick, 60) then
      return false
    end
  end
  -- A chase past an enemy in reach turns into a fight, and that ends the form.
  if c.chasing and not flag and not running(c) and (far < 20 or c.enemies(25) > 0) then return false end
  -- Left a form a moment ago, to fight, heal or ride: get that done first.
  if not flag and lately(memory.unshaped, o.tick, 24) then return false end
  local near = c.enemies(45)
  if not flag and not c.chasing and o.in_combat and c.enemies(35) > 0 then return false end
  local rides = c.mount or (c.mount == nil and o.level >= 40)
  if rides and far >= 70 and near == 0 and not flag and not o.in_combat then return false end
  -- Refused for being indoors: no more of it for ten seconds.
  local last = o.presses[1]
  if last and last.stage == "failed" and last.reason == 93 and last.spell == c.known("Travel Form") and
     memory.roofed_on ~= memory.pressed_at then
    memory.roofed, memory.roofed_on = o.tick, memory.pressed_at
  end
  -- The server's own answer where the build has it; the refusal above where it has not.
  local roof = c.indoors() or lately(memory.roofed, o.tick, 40)
  local form = running(c)
  -- On our own and not yet in a fight, creep up on whoever is there; with
  -- teammates beside us we would only arrive after them.
  local sneak = not flag and not c.chasing and not o.in_combat and near > 0 and c.mana > 0.4 and c.known("Prowl")
  for _, u in ipairs(sneak and o.units or {}) do
    if u.is_player and u.hostile == false and not u.dead and u.distance < 40 then sneak = false end
  end
  if sneak and form ~= "Cat Form" then return shift(c, "Cat Form") end
  if form == "Cat Form" then
    if (flag or c.chasing or o.in_combat) and c.cast("Dash") then return true end
    if sneak and not c.has("Prowl") and c.cast("Prowl") then return true end
    if c.has("Dash") or c.has("Prowl") then return false end
  end
  if form == "Travel Form" then return false end
  if not roof and c.known("Travel Form") then return shift(c, "Travel Form") end
  if form or not (flag or c.mana > 0.4) then return false end
  return (flag or c.chasing) and c.ready("Dash") and shift(c, "Cat Form") or false
end

-- Called by the policy while it runs (class.travel).
function M.travel(c)
  return run(c)
end

function M.support(c)
  local shape, spell = running(c)
  if shape then     -- a flag carrier under way keeps running; anyone else stops for the badly hurt
    if (flagged(c) and c.obs.moving) or c.mana < 0.15 or not c.hurt(0.5) then return false end
    return leave(spell, c)
  end
  local form = c.aura(nil, "Moonkin Form")
  if form then      -- no healing in that form: leave it for someone in real trouble
    -- Nor in a burn (class.burn): the seconds out of form are the damage asked for.
    if c.burn or not wb.cancel_aura or c.mana < 0.3 or not c.hurt(0.4) or c.pressed_by_melee(8) then return false end
    wb.cancel_aura(form.spell)
    return true
  end
  local who = c.hurt(0.5)
  if who then
    return (not c.aura(who, "Regrowth", true) and c.cast("Regrowth", who)) or c.cast("Healing Touch", who)
  end
  who = c.hurt(0.85)
  return who ~= nil and not c.aura(who, "Rejuvenation", true) and c.cast("Rejuvenation", who) or false
end

-- Heals one to full (class.lua, M.tend). Out of a form for it only when the
-- fight is over: in one, the shape is worth more than the wound.
function M.close(c, who)
  local form = c.aura(nil, "Moonkin Form") or c.aura(nil, "Bear Form") or c.aura(nil, "Dire Bear Form")
  local shape, spell = running(c)
  if shape or form then return not c.obs.in_combat and not flagged(c) and leave(spell or form.spell, c) end
  return (not c.aura(who, "Regrowth", true) and c.cast("Regrowth", who)) or c.cast("Healing Touch", who) or
         (not c.aura(who, "Rejuvenation", true) and c.cast("Rejuvenation", who)) or false
end

function M.rest(c)
  local o = c.obs
  local shape, spell = running(c)
  -- A long ride ahead: nobody gets on a mount in a form, Moonkin Form included.
  -- Not with a flag: riding drops it, and the policy calls M.travel and this in
  -- turn, which would take the form and leave it over and over.
  if not flagged(c) and not o.in_combat and (o.move_remaining or 0) >= 70 and c.enemies(45) == 0 and
     (c.mount or (c.mount == nil and o.level >= 40)) then
    local moonkin = c.aura(nil, "Moonkin Form")
    if leave(spell or (moonkin and moonkin.spell), c) then return true end
  end
  if shape then return run(c) end
  return c.buff("Mark of the Wild") or c.buff("Thorns") or c.drink(0.4) or run(c)
end

-- Each unit is rooted once in twenty seconds: sooner, it hardly lasts.
local function root(c, unit)
  local o = c.obs
  memory.roots = memory.roots or {}
  local at = memory.roots[unit.guid]
  if at and o.tick >= at and o.tick - at < 80 then return false end
  if c.aura(unit, "Entangling Roots") or not c.cast("Entangling Roots", unit) then return false end
  if memory.pressed_at == o.tick then memory.roots[unit.guid] = o.tick end
  return true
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

-- Whether there is anybody but ourselves to save mana for.
local function company(c)
  for _, u in ipairs(c.obs.units) do
    if u.is_player and u.hostile == false and not u.dead and u.distance <= 40 then return true end
  end
  return false
end

function M.fight(c)
  local e = c.enemy
  local shape, spell = running(c)
  if shape then
    if c.closing and c.dist > 38 then return false end      -- still on the way there
    return leave(spell, c)
  end
  if c.hp >= 0.2 and c.stepping() then return true end
  local melee = c.pressed_by_melee(8)
  local dying = e.health < e.max_health * 0.15
  return (c.hp < 0.7 and melee and c.cast("Barkskin"))
      or (melee and c.cast("Typhoon"))
      or (not c.hurt(0.6) and c.buff("Moonkin Form"))
      or (c.mana < 0.3 and c.cast("Innervate", "self"))
      -- Alone, the last quarter of the mana is for our own heals: the staff
      -- once the creature is at us (22 Dec, hw: a druid 15 spent its mana on
      -- Moonfire and died at 9% health with 21 mana).
      or (c.mana < 0.25 and not dying and not company(c) and c.swing(e))
      or (melee and melee.guid ~= e.guid and root(c, melee))
      or (c.aura(e, "Entangling Roots") and c.dist < 10 and c.back_off(15))
      or c.cast("Starfall")
      or c.dot("Insect Swarm", e)
      or c.dot("Moonfire", e)
      or (dying and c.cast("Moonfire", e))
      or (c.obs.moving and spread(c, "Moonfire"))
      or spread(c, "Insect Swarm")
      or (not melee and e.health > e.max_health * 0.5 and c.cast("Starfire", e))
      or c.cast("Wrath", e)
end


-- A player far above us, on us (c.outclassed): Barkskin, then Entangling
-- Roots on it if it is not held already. Not a form: in one we cannot heal.
function M.evade(c)
  local p = c.outclassed()
  if not p then return false end
  if c.cast("Barkskin") then return true end
  if not c.aura(p, "Entangling Roots") and c.cast("Entangling Roots", p) then return true end
  return false
end

-- What the flight may press to get away, by name: M.escape's spells and the
-- run's own. Training (world/errands.lua) buys these ahead of damage ranks.
M.escapes = { "Travel Form", "Cat Form", "Dash", "Entangling Roots", "Barkskin" }

-- On the run and caught (class.lua M.escape, from the flight): a shift sheds
-- roots and slows. Travel Form under the sky, Cat Form under a roof; a form we
-- are already in is left first (shift does that over two ticks). Not for a
-- daze alone, which a shift does not shed, and not again within six seconds.
-- Outclassed or struck by a player in flight (why.outclassed, why.struck,
-- world/life.lua #357): at once.
function M.escape(c, chaser, why)
  if not why or not (why.rooted or why.outclassed or why.struck or (why.slowed and not why.dazed)) then return false end
  if lately(memory.shifted, c.obs.tick, 24) then return false end
  local roof = c.indoors and c.indoors()
  local name = (not roof and c.known("Travel Form")) and "Travel Form" or (c.known("Cat Form") and "Cat Form")
  return name and shift(c, name) or false
end

return M
