-- One of ours who has come to stand on a floor above or below the leader's, with no way to them: back along our own steps
-- to where a way still led there, and up from that place anew.
-- (Zul'Farrak's stair, 30 Dec 2026, 01:13:29: at its foot, by 1877 1231, the stair and the ground that runs on under it are
-- two floors not two yards apart. Guxfay and Puxhil, running up it a second time, came under it; the map joins the two
-- nowhere, and the leader stood thirty-one yards straight above for a quarter of an hour, waiting, till the run was given up.)
local M = {}
local FLOOR = 10    -- yards: another floor (summon.lua)
local LOOK = 20     -- ticks between the two looks that have to say so (summon.lua)
local STEPS = 60    -- as many as the client keeps of its own trail (character.cpp, trail)
local STEP = 25     -- yards: wb.step goes no farther

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function whole(way, to)
  if type(way) ~= "table" then return false end
  if not way.partial then return true end
  local e = type(way.points) == "table" and way.points[#way.points]
  return type(e) == "table" and type(e[1]) == "number" and flat({ x = e[1], y = e[2] }, to) <= FLOOR and math.abs((e[3] or 0) - to.z) < FLOOR
end
local function planning(why) return type(why) == "string" and string.find(why, "planning", 1, true) ~= nil end

-- Our own steps, two yards apart, the newest last.
function M.mark(obs)
  local s = type(memory.own_steps) == "table" and memory.own_steps or {}
  memory.own_steps = s
  local last = s[#s]
  if type(last) ~= "table" or type(last.x) ~= "number" or last.map ~= obs.map or flat(last, obs) >= 2 then
    s[#s + 1] = { x = obs.x, y = obs.y, z = obs.z, map = obs.map }
    if #s > STEPS then table.remove(s, 1) end
  end
end

-- `lead`: the leader, of obs.party. True while we are at it.
function M.back(obs, lead, say)
  if type(obs.x) ~= "number" or obs.dead or obs.ghost or not rawget(wb, "path_from") then memory.retrace = nil return false end
  local r = type(memory.retrace) == "table" and type(memory.retrace.tick) == "number" and obs.tick >= memory.retrace.tick and memory.retrace or nil
  if not (r and r.to) then M.mark(obs) end
  if obs.in_combat then memory.retrace = nil return false end
  if type(lead) ~= "table" or lead.dead or not lead.in_view or type(lead.x) ~= "number" or type(lead.z) ~= "number" or math.abs(lead.z - obs.z) < FLOOR then
    memory.retrace = nil
    return false
  end
  if r and type(r.lead) == "table" and (flat(r.lead, lead) > FLOOR or math.abs(r.lead.z - lead.z) > FLOOR) and not r.to then r = nil end   -- somewhere else now: asked anew
  if not r then r = { tick = obs.tick, n = 0, lead = { x = lead.x, y = lead.y, z = lead.z } } memory.retrace = r end
  if r.none then return false end
  local to = type(r.to) == "table" and r.to or nil
  if to then
    -- The two floors may lie a yard apart: only the straight step brings us over, or standing on the very place.
    if flat(to, obs) < (r.stepped and 1 or 0.3) then
      say("back where a way leads to the leader: from here anew")
      memory.retrace, memory.own_steps = nil, nil
      return false
    end
    if obs.moving then return true end
    if type(r.at) == "number" and obs.tick - r.at < 4 then return true end   -- an order takes a moment to be seen
    if r.stepped then
      say("no way back along our own steps either")
      r.none, r.to = true, nil
      return false
    end
    r.at = obs.tick
    if not r.walked then
      local ok, why = wb.move_to(to.x, to.y, to.z)
      if ok or not planning(why) then r.walked = true end
      return true
    end
    if flat(to, obs) <= STEP then wb.step(to.x, to.y, to.z) end
    r.stepped = true
    return true
  end
  if r.n < 2 then
    if obs.tick - r.tick < LOOK then return false end
    local way, why = wb.path(lead.x, lead.y, lead.z)
    if not way and planning(why) then return false end
    if whole(way, lead) then memory.retrace = nil return false end
    r.tick, r.n = obs.tick, r.n + 1
    if r.n < 2 then return false end
    r.i = type(memory.own_steps) == "table" and #memory.own_steps or 0
  end
  local s = type(memory.own_steps) == "table" and memory.own_steps[r.i or 0]
  if type(s) ~= "table" or type(s.x) ~= "number" or s.map ~= obs.map then r.none = true return false end
  local way, why = wb.path_from(s.x, s.y, s.z, lead.x, lead.y, lead.z)
  if not way and planning(why) then return true end
  if whole(way, lead) then
    r.to, r.at = { x = s.x, y = s.y, z = s.z }, nil
    say(string.format("no way to the leader, %.0f yards %s us: back %.0f yards along our own steps, to %.0f %.0f", math.abs(lead.z - obs.z), lead.z > obs.z and "above" or "below", flat(s, obs), s.x, s.y))
  else r.i = r.i - 1 end
  return true
end

return M
