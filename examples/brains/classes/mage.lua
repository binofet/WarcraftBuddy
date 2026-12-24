-- Mage, Frost. Counterspell casts, freeze or slow what gets into melee and
-- step away from it, Frostbolt otherwise, and instants for the dying.
local M = {}

-- Frostbolt comes at level 4: until then, Fireball.
function M.ranged(c)
  M.nuke = c.known("Frostbolt") and "Frostbolt" or "Fireball"
  return true
end

local function armor(c)
  if c.known("Ice Armor") then return c.buff("Ice Armor") end
  return c.buff("Frost Armor")
end

-- A channel does not show as a cast: note the press and hold still through it.
local function evocate(c)
  if not c.cast("Evocation", nil, { still = true }) then return false end
  if memory.pressed_at == c.obs.tick then memory.channel = c.obs.tick + 32 end
  return true
end

local function channelling(c)
  local till, last = memory.channel, c.obs.presses[1]
  if not till or c.obs.tick >= till or till - c.obs.tick > 32 then return false end
  if c.obs.moving or (last and last.stage == "failed") or c.pressed_by_melee(8) then
    memory.channel = nil
    return false
  end
  -- Seen to have stopped, once it has had a second to start.
  if wb.channeling and till - c.obs.tick < 28 and not wb.channeling() then return false end
  return true
end

function M.rest(c)
  -- Brilliance on us refuses the smaller one: 33 presses of 34 (24 Dec 09:09).
  return channelling(c) or armor(c) or (not c.has("Arcane Brilliance") and c.buff("Arcane Intellect")) or (c.mana < 0.4 and evocate(c))
end

function M.fight(c)
  if channelling(c) then return true end
  if c.hp >= 0.2 and c.stepping() then return true end
  local e = c.enemy
  local melee = c.pressed_by_melee(9)
  local frozen = c.aura(e, "Frost Nova") or c.aura(e, "Frostbite")
  local dying = e.health < e.max_health * 0.2
  -- In a raid (memory.unpressed: a tank has them all) what bursts about us is for
  -- three and more: at one boss it drank the mana, and the wand did the rest.
  local burst = c.dist <= 9
  if burst and memory.unpressed == c.obs.tick then
    local n = 0
    for _, u in ipairs(c.obs.units) do if u.hostile and not u.dead and u.in_combat ~= false and (u.distance or 99) <= 9 then n = n + 1 end end
    burst = n >= 3
  end
  return c.interrupt("Counterspell")
      or (c.hp < 0.2 and (c.cast("Ice Block") or (c.known("Ice Block") and c.cast("Cold Snap"))))
      or (c.obs.in_combat and c.buff("Ice Barrier"))
      or (melee and c.cast("Frost Nova"))
      -- Away from what is frozen. Not from what is only slowed: it follows, and
      -- a step every three seconds leaves no time to cast.
      or (frozen and c.dist < 10 and c.back_off(15))
      or (dying and c.cast("Fire Blast", e))
      or (burst and c.cast("Cone of Cold"))
      -- In melee, an instant that moves with us. Not at what is frozen: it breaks the Nova.
      or (burst and not frozen and c.cast("Arcane Explosion"))
      or (not c.closing and (c.cast("Summon Water Elemental") or c.cast("Icy Veins")))
      or (frozen and (c.cast("Deep Freeze", e) or c.cast("Ice Lance", e)))
      or (c.mana < 0.1 and not melee and evocate(c))
      or (c.mana < 0.1 and (c.wand(e) or c.swing(e)))
      or ((c.obs.moving or melee) and c.cast("Fire Blast", e))   -- in melee, an instant has no pushback
      or c.cast(M.nuke, e)
      or c.cast("Fire Blast", e)
      or c.cast("Ice Lance", e)
end


-- A player far above us, on us (c.outclassed): Ice Block when nearly dead,
-- Frost Nova when it is at our feet (the fight then steps away from what is
-- frozen). Not Blink: in a fight we face it, and Blink would carry us to it.
function M.evade(c)
  local p = c.outclassed()
  if not p then return false end
  return (c.hp < 0.25 and c.cast("Ice Block"))
      or (c.enemies(10) > 0 and c.cast("Frost Nova"))
      or false
end

-- What the flight may press to get away, by name: M.escape's spells and the
-- run's own. Training (world/errands.lua) buys these ahead of damage ranks.
M.escapes = { "Blink", "Frost Nova", "Ice Block" }

-- On the run and caught (class.lua M.escape, from the flight): freeze what is
-- at our heels, then Blink on along the way we run, twenty yards out of a
-- root or a slow. Blink goes the way we face: only with the chaser behind us.
-- A run begun at the first hit (caught short, outclassed: life.lua) asks on
-- its first tick, standing, often facing the one who struck us, and Blink
-- would carry us twenty yards towards it.
function M.escape(c, chaser, why)
  return (c.enemies(10) > 0 and c.cast("Frost Nova"))
      or (math.abs(chaser and chaser.bearing or 0) > 1.6 and c.cast("Blink"))
      or false
end

return M
