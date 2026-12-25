-- A boss strikes all that stand before him: the melee, the tank excepted,
-- fight from behind. (Herod, the Armory, the Horde 32s, 2026-12-25 15:44:00
-- to 15:45:41, by the film: Ragbol stood 49 to 85 degrees from the tank and
-- had six Cleaves for 1,534; the healer was dry after 75 seconds, and tank
-- and hunter died in the last ten.)
local M = {}

local FRONT = 110    -- degrees from the tank, seen from the boss: nearer is before him
local BACK = 150     -- where we go: on our own side, not round through the tank
local THERE = 130    -- far enough round
local OUT = 3        -- yards from him
local NEAR = 9       -- yards: at him already
local TRY, REST = 16, 60   -- ticks at it, and before the next try
local WAKE = 12      -- yards round the spot free of any not in the fight

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function placed(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" end

-- The angle from the tank round to us, seen from the boss, signed, in degrees.
local function round_from(boss, tank, us)
  local a = math.atan2(us.y - boss.y, us.x - boss.x) - math.atan2(tank.y - boss.y, tank.x - boss.x)
  return math.deg((a + math.pi) % (2 * math.pi) - math.pi)
end

-- Where to stand, or nil: well placed, or no boss held by the tank.
function M.spot(obs, target, lead, stops, foes, going)
  if not placed(target) or not placed(lead) or target.moving or target.target ~= lead.guid then return nil end
  if gap(target, lead) > NEAR or gap(target, obs) > NEAR or gap(target, lead) < 0.5 then return nil end
  local boss
  for _, st in ipairs(stops or {}) do if type(st) == "table" and st.boss and st.boss == target.entry then boss = true end end
  if not boss then return nil end
  local a = round_from(target, lead, obs)
  if math.abs(a) >= (going and THERE or FRONT) then return nil end
  local b = math.atan2(lead.y - target.y, lead.x - target.x) + math.rad(a < 0 and -BACK or BACK)
  local spot = { x = target.x + OUT * math.cos(b), y = target.y + OUT * math.sin(b), z = target.z }
  local ours = {}
  for _, u in ipairs(foes or {}) do ours[u.guid] = true end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and not u.is_player and not ours[u.guid] and (u.health or 0) > 1 and placed(u) and gap(u, spot) < WAKE then return nil end
  end
  return spot, a
end

-- True while on the way there. Four seconds a try, fifteen between tries.
function M.step(obs, target, lead, stops, foes, go, say)
  local m = memory.behind_boss
  if type(m) ~= "table" or type(m.at) ~= "number" or type(m.guid) ~= "string" or m.guid ~= target.guid or obs.tick < m.at then m = nil end
  local since = m and obs.tick - m.at
  if m and since >= TRY and since < REST then return false end
  local going = m and since < TRY and not m.done
  local spot, a = M.spot(obs, target, lead, stops, foes, going)
  if not spot then
    if going then m.done = true end
    return false
  end
  if not going then
    if not m then say(obs, string.format("behind %s: we stood %.0f degrees from the tank", target.name or tostring(target.entry), math.abs(a))) end
    memory.behind_boss = { guid = target.guid, at = obs.tick }
  end
  go(obs, spot, "behind a boss")
  return true
end

return M
