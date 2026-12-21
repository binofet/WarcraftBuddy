-- Warlock, Affliction. Every damage-over-time spell on the target, fear
-- what reaches it, drain when hurt, Shadow Bolt otherwise.
local M = {}

M.nuke = "Shadow Bolt"

-- Asked every tick of a fight, casting or not: a summoning takes ten seconds,
-- far too long with an enemy here, so it is dropped.
function M.ranged(c)
  local cast = c.obs.casting_spell
  if cast and cast == c.known("Summon Imp") then wb.cancel(cast) end
  return true
end

-- The imp costs no soul shard. We cannot ask whether we have a demon, only
-- look for one near us; not seeing one, call it, at most every two minutes.
local DEMONS = { [416] = true, [417] = true, [1860] = true, [1863] = true, [17252] = true }
local function summon(c)
  local o = c.obs
  if o.in_combat or c.enemies(30) > 0 then return false end
  if memory.called and o.tick >= memory.called and o.tick - memory.called < 480 then return false end
  for _, u in ipairs(o.units) do
    if DEMONS[u.entry] and not u.hostile and not u.dead and u.distance < 40 then return false end
  end
  if not c.cast("Summon Imp") then return false end
  if memory.pressed_at == o.tick then memory.called = o.tick end
  return true
end

local function armor(c)
  if c.known("Fel Armor") then return c.buff("Fel Armor") end
  if c.known("Demon Armor") then return c.buff("Demon Armor") end
  return c.buff("Demon Skin")
end

function M.rest(c)
  return armor(c) or summon(c) or (c.mana < 0.6 and c.hp > 0.7 and c.cast("Life Tap"))
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local melee = c.pressed_by_melee(8)
  local fear = false
  if melee and melee.guid == e.guid and not c.aura(e, "Fear") and
     not (memory.feared and o.tick >= memory.feared and o.tick - memory.feared < 60) then
    fear = c.cast("Fear", e)
    if fear then memory.feared = o.tick end
  end
  return fear
      or (c.hp < 0.4 and c.cast("Death Coil", e))
      or (melee and c.enemies(8) >= 2 and c.cast("Howl of Terror"))
      or c.dot("Haunt", e)
      or c.dot("Unstable Affliction", e)
      or c.dot("Corruption", e)
      or c.dot("Curse of Agony", e)
      or (not c.known("Unstable Affliction") and c.dot("Immolate", e))
      or (c.hp < 0.5 and c.cast("Drain Life", e, { still = true }))
      or (c.mana < 0.2 and c.hp > 0.5 and c.cast("Life Tap"))
      or c.cast("Shadow Bolt", e)
end

return M
