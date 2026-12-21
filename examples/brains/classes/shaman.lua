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

function M.support(c)
  local who = c.hurt(0.5)
  if not who then return false end
  return c.cast("Gift of the Naaru", who) or c.cast("Lesser Healing Wave", who) or c.cast("Healing Wave", who)
end

function M.rest(c)
  note_imbue(c)
  return shield(c) or imbue(c)
end

function M.fight(c)
  local e = c.enemy
  local dying = e.health < e.max_health * 0.25
  return shock(c, function() return c.interrupt("Wind Shear") end)
      or (c.pressed_by_melee(8) and c.cast("Thunderstorm"))
      or shield(c)
      or (dying and shock(c, function() return c.cast("Earth Shock", e) end))
      or (c.dist < 30 and totem(c, "Totem of Wrath"))
      or (not c.closing and (c.cast("Blood Fury") or c.cast("Elemental Mastery")))
      or shock(c, function() return c.dot("Flame Shock", e) end)
      or (e.is_player and e.moving and shock(c, function() return c.cast("Frost Shock", e) end))
      or c.cast("Chain Lightning", e)
      or c.cast("Lightning Bolt", e)
      or shock(c, function() return c.cast("Earth Shock", e) end)
end

return M
