-- The tank walks back from a pull with all of it at his heels. Two things for
-- when that walk is long. (The Horde 61s at Watchkeeper Gargolmar, 2026-12-25
-- 16:33:02 to 16:33:10, by the film: fifty yards back to a corner, three on
-- him, 5,300 health gone in eight seconds. The healer stood out of reach and
-- sight for the first half of it and stepped up only when a heal had failed;
-- he himself pressed nothing.)
local M = {}

local CLOSE = 8        -- yards between the tank and what strikes him
local HURT = 0.85      -- of his health: under it the healer comes to where it can reach him
local REACH = 36       -- yards a heal goes, with some to spare
local FAR = 65         -- yards: farther off than this is no walk back to us
local LOW = 0.4        -- of his health: under it he presses what he keeps
local KEPT = { "Shield Wall", "Last Stand", "Divine Protection", "Barkskin", "Frenzied Regeneration" }

local function share(u) return type(u.health) == "number" and type(u.max_health) == "number" and u.max_health > 0 and u.health / u.max_health or 1 end

-- How many strike him now. A place of his own for the healer's view of him.
local function on_him(foes, guid, x, y)
  local n = 0
  for _, u in ipairs(foes or {}) do
    if not u.dead and type(u.target) == "string" and string.lower(u.target) == string.lower(guid) and type(u.x) == "number" and type(u.y) == "number" and
       (u.x - x) ^ 2 + (u.y - y) ^ 2 <= CLOSE * CLOSE then n = n + 1 end
  end
  return n
end

-- For the healer: is the tank struck on his way back where no heal of ours
-- gets to him?
function M.cut_off(obs, foes, phase, lead)
  if phase ~= "pull" or type(lead) ~= "table" or lead.dead or type(lead.guid) ~= "string" or type(lead.x) ~= "number" or type(lead.y) ~= "number" or
     type(lead.distance) ~= "number" or lead.distance > FAR or share(lead) >= HURT then return false end
  if lead.distance <= REACH and not (wb.sight and wb.sight(lead.guid) == false) then return false end
  return on_him(foes, lead.guid, lead.x, lead.y) > 0
end

-- Then up to him, the way party.lua steps up (memory.sight_until), and the
-- step is over the moment a heal can reach him.
function M.step_up(obs, foes, phase, lead, say)
  local h = memory.haul
  if type(h) ~= "table" or type(h.at) ~= "number" or type(h.from) ~= "number" or obs.tick < h.at or obs.tick - h.at > 40 then h = nil end
  if M.cut_off(obs, foes, phase, lead) then
    if not h then
      h = { from = obs.tick }
      say(obs, string.format("the tank struck on his way back, %.0f yards off, out of our heals: stepping up", lead.distance))
    end
    h.at = obs.tick
    memory.sight_until = obs.tick + 4
  elseif h and h.at == obs.tick - 1 then
    memory.sight_until = nil
    if obs.moving then wb.stop() end
  end
  memory.haul = h
end

-- Stepped up a moment ago: we stay where we reach him.
function M.stay(obs, phase)
  local h = memory.haul
  return phase == "pull" and type(h) == "table" and type(h.at) == "number" and obs.tick >= h.at and obs.tick - h.at < 24
end

-- For the tank: under four tenths with something on him, what he keeps for the
-- worst, one at a time, five seconds between. It costs no step.
function M.keep_alive(obs, foes, press, known, say)
  if share(obs) >= LOW or type(obs.guid) ~= "string" or on_him(foes, obs.guid, obs.x, obs.y) == 0 then return end
  local last = memory.haul_kept
  if type(last) == "number" and obs.tick >= last and obs.tick - last < 20 then return end
  for _, name in ipairs(KEPT) do
    local id = known(name)
    if id and wb.cooldown(id) == 0 and press(obs, name) then
      memory.haul_kept = obs.tick
      say(obs, string.format("struck on the way back, %.0f%% left: %s", 100 * share(obs), name))
      return
    end
  end
end

return M
