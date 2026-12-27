-- The tank stops a cast that hurts, with the shield. His class file presses no
-- stop for one who tanks, and the party's own (stop_caller) looks at calls, mends
-- and mana burns only. (Nexus-Prince Shaffar, Ouldan's five, 2026-12-27 00:07:10 to
-- 00:08:07, their recording: of 35,284 damage to the five 26,589 came from casts of
-- one second, his Frostbolt and Fireball and the Beacons' Arcane Bolt, 28 of them;
-- the mage's Counterspell was pressed twice, Shield Bash never; the healer dry
-- after 32 seconds.) A stop costs 10 rage and no global cooldown.
local camp = include("camp")
local M = {}

local HURTS = {}   -- by spell: does damage (effect 2) or goes on doing it (aura 3)
function M.hurts(spell)
  if type(spell) ~= "number" or spell <= 0 then return false end
  if HURTS[spell] == nil then
    local f = wb.spell(spell)
    if type(f) ~= "table" then return false end
    local yes = false
    for i = 1, 3 do
      local e, a = type(f.effects) == "table" and f.effects[i], type(f.auras) == "table" and f.auras[i]
      if e == 2 or e == 6 and a == 3 then yes = true end
    end
    HURTS[spell] = yes
  end
  return HURTS[spell]
end

-- True when pressed. `keep(u)`: one that calls others; while such a one is in the
-- fight, or one that mends or burns mana, the stop is kept for it.
function M.stop(obs, foes, keep, say)
  local id = camp.known("Shield Bash")
  if not id or wb.cooldown(id) > 0 or not camp.aura(obs.guid, "Defensive Stance") then return false end
  local f = wb.spell(id)
  local range = f and (f.range or 0) > 0 and f.range or 5
  local best
  for _, u in ipairs(foes) do
    if not u.dead and keep(u) then return false end
    if not u.dead and u.distance <= range and (u.cast_remaining or 0) > 0.3 and M.hurts(u.casting_spell) and (not best or u.distance < best.distance) then best = u end
  end
  if not best or include("menders").about(obs, 40, function(guid) return include("hold").aura(guid) ~= nil end) then return false end
  if not camp.press(obs, "Shield Bash", best.guid) then return false end
  local s = wb.spell(best.casting_spell)
  say(obs, string.format("Shield Bash on %s, its %s", best.name or "?", s and s.name or "cast"))
  return true
end

return M
