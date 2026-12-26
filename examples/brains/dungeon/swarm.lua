-- Many weak ones at once: the mage among them, with Arcane Explosion. (Herod's
-- twenty trainees, the Armory, the Horde 32s, 2026-12-25 18:36:09: 111 health
-- each, a blast does a hundred to every one about us; the mage stood seven
-- yards from the healer with eight of them on her, put one to sleep, which
-- held back every blow at more than one, and struck four singly. She died.)
local camp, field = include("camp"), include("field")
local M = {}

local MANY = 5        -- of them in the fight
local HERE = 3        -- of them about one place: worth a blast
local REACH = 8       -- yards: the blast reaches ten
local HEALTH = 8      -- health for each level of ours: two blasts at most

function M.weak(obs, unit)
  return type(unit.max_health) == "number" and unit.max_health > 1 and unit.max_health <= (obs.level or 1) * HEALTH
end

-- And those of middling health when they stand in a knot: thirteen blasts or
-- fewer each (a blast does what mage.lua reckons), five of them in the fight,
-- four within a blast of one of ours. (The same imps, 4,126 health each, five
-- of them within five yards of the tank for twenty seconds; the mage threw
-- single bolts at them from twenty yards. Six of the eight fell, then we did.)
local KNOT, BLASTS = 4, 13
local function middling(obs, unit)
  local l = obs.level or 1
  return type(unit.max_health) == "number" and unit.max_health > 1 and unit.max_health <= BLASTS * (0.07 * l * l + 1.2 * l)
end

local function about(list, at)
  local n = 0
  for _, u in ipairs(list) do if field.gap(u, at) <= REACH then n = n + 1 end end
  return n
end

-- The mage's tick against them; true when it was used.
function M.fight(obs, foes, healer, go, say)
  if obs.class ~= 8 or obs.health < obs.max_health * 0.3 then return false end
  local list = {}
  for _, u in ipairs(foes) do if not u.dead and M.weak(obs, u) then list[#list + 1] = u end end
  local need = HERE
  if #list < MANY then
    local mid = {}
    for _, u in ipairs(foes) do if not u.dead and middling(obs, u) then mid[#mid + 1] = u end end
    if #mid >= MANY and obs.health >= obs.max_health * 0.5 then
      local top = about(mid, obs)
      for _, m in ipairs(obs.party or {}) do
        if m.in_view and not m.dead and type(m.x) == "number" and (m.distance or 99) <= 30 then top = math.max(top, about(mid, m)) end
      end
      if top >= KNOT then list, need = mid, KNOT end
    end
  end
  if #list < MANY and not (type(memory.swarm) == "number" and obs.tick >= memory.swarm and obs.tick - memory.swarm < 80 and #list >= HERE) then return false end
  local id = camp.known("Arcane Explosion")
  local f = id and wb.spell(id)
  if not f then return false end
  if (f.cost or 0) + (f.cost_percent or 0) * (obs.base_mana or 0) / 100 > obs.power then return false end
  if type(memory.swarm) ~= "number" or obs.tick < memory.swarm or obs.tick - memory.swarm >= 80 then
    say(obs, string.format("%d %s at once: among them, with Arcane Explosion", #list, need == HERE and "weak ones" or "in a knot"))
  end
  memory.swarm = obs.tick
  local mine = about(list, obs)
  if mine >= need then
    if obs.moving then wb.stop() end
    camp.press(obs, "Arcane Explosion")
    return true
  end
  -- To the healer first, then to whichever of ours has most of them about.
  local best, most
  for _, m in ipairs(obs.party or {}) do
    if m.in_view and not m.dead and type(m.x) == "number" and (m.distance or 99) <= (need == HERE and 40 or 30) then
      local n = about(list, m)
      if n >= need and string.lower(m.name or "") == healer then n = n + 100 end
      if n >= need and (not most or n > most) then best, most = m, n end
    end
  end
  if not best then return false end
  go(obs, best, "among the weak ones")
  return true
end

return M
