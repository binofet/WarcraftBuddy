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
  if memory.no_mana == c.obs.tick then return false end      -- raid/raid.lua, spare_mana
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

-- In a fight, while nothing can be cast at the enemy (class.lua): the same, with nobody at us
-- to beat us out of it. Evocation gives 60% of our mana (15% four times, 12051), so none is lost
-- under 40%.
function M.meanwhile(c)
  return not c.pressed_by_melee(9) and M.rest(c)
end

-- How many foes in reach make Arcane Explosion and Cone of Cold worth their mana.
local MANY = 3
-- About what one Arcane Explosion does at our level, with no spell power: 34
-- at 14, 101 at 30, 145 at 38, 255 at 54, 560 at 80 (its ranks' tooltips).
local function blast(level) return 0.07 * level * level + 1.2 * level end

-- Whether this unit is in a fight, by its own combat bit; one that stands by
-- (a pack not pulled yet) is no foe of this fight.
local function fighting(u) return u.unit_flags == nil or math.floor(u.unit_flags / 0x80000) % 2 == 1 end

-- One of our party in view, to whom a knot at our feet turns as well.
local function beside(c)
  for _, u in ipairs(c.obs.units) do
    if u.in_party and u.is_player and u.hostile == false and not u.dead then return true end
  end
  return false
end

function M.fight(c)
  if channelling(c) then return true end
  if c.hp >= 0.2 and c.stepping() then return true end
  local e = c.enemy
  local melee = c.pressed_by_melee(9)
  local frozen = c.aura(e, "Frost Nova") or c.aura(e, "Frostbite")
  local dying = e.health < e.max_health * 0.2
  -- What hits everything about us goes by how many living foes of this fight
  -- stand in its reach, in a raid, a party and alone alike. Three: by the
  -- spells' own numbers (3.3.5, top rank) Frostbolt does about 75 damage for
  -- each hundredth of base mana (830 for 11), Arcane Explosion 25 a foe (560
  -- for 22) and Cone of Cold 30 a foe (740 for 25); at 38 it is 21 against 6.6
  -- and 7. So at two foes they give two thirds of a Frostbolt's damage for the
  -- mana, and at three they draw level and do it in half the time. (Ragtok at
  -- Arcanist Doan, 25 Dec 05:57: 28 Arcane Explosion and 10 Cone of Cold to 17
  -- Frostbolt at one foe, and two wipes.)
  local near = 0
  for _, u in ipairs(c.obs.units) do
    if u.hostile and not u.dead and fighting(u) and (u.distance or 99) <= 9 then near = near + 1 end
  end
  local burst = near >= MANY
  -- At one foe or two, Arcane Explosion only to finish: the foe at our feet,
  -- within two blasts of dead, and no instant left to do it with (Fire Blast
  -- cooling): a cast would not end before the blow that kills us or it.
  local finish = not burst and c.dist <= 9 and e.health <= 2 * blast(c.obs.level or 1) and c.known("Fire Blast") and not c.ready("Fire Blast")
  -- And Cone of Cold at one foe only as the slow to get away with: what hits
  -- us in melee with Frost Nova spent, once a Cone, and then a step away
  -- from what the Cone slowed.
  local coned = melee and c.aura(melee, "Cone of Cold")
  local slow = not burst and melee and not frozen and not coned and c.known("Frost Nova") and not c.ready("Frost Nova")
  return c.interrupt("Counterspell")
      or (c.hp < 0.2 and (c.cast("Ice Block") or (c.known("Ice Block") and c.cast("Cold Snap"))))
      or (c.obs.in_combat and c.buff("Ice Barrier"))
      or (melee and c.cast("Frost Nova"))
      -- Away from what is frozen. Not from what is only slowed: it follows, and
      -- a step every three seconds leaves no time to cast. Nor out of a knot with our party in it:
      -- the Cone comes first. (Oultok at Shaffar and his Beacons, the Mana-Tombs, 27 Dec 2026, 04:52:26: Frost
      -- Nova, fifteen yards off in 3.4 s, no Cone and no Arcane Explosion, 851 damage in the first
      -- fifteen seconds; without that step at 04:31 and 04:41, 6,114 and 5,285.)
      or (frozen and c.dist < 10 and not (burst and beside(c)) and c.back_off(15))
      or (coned and c.dist < 10 and c.back_off(15))
      or (dying and c.cast("Fire Blast", e))
      -- What one instant kills is not worth a cast of 2.5 seconds: a totem of 5 health that
      -- holds the tank (Mennu, the Slave Pens, dg5a-slave-pk4, 26 Dec 2026; Bolvar's find).
      or (c.kills("Fire Blast", e) and c.cast("Fire Blast", e))
      or (c.kills("Ice Lance", e) and c.cast("Ice Lance", e))
      or ((burst or slow) and c.cast("Cone of Cold"))
      -- Not at what is frozen: it breaks the Nova.
      or ((burst or finish) and not frozen and c.cast("Arcane Explosion"))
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
