-- The next pack stands behind a shut door that any hand may open: opened first,
-- then back to where we stood, and the pull is judged anew.
-- (Hoxdan's five, Scholomance, 28 Dec 2026, 00:51:38 to 01:00:20: an Iron Gate
-- without a lock ten yards off, four behind it. Two minutes of waiting for one that
-- walks there, "not pulling Scholomance Adept (behind a door)", and the same again
-- with the next of them, nine minutes, until it was opened by hand.)
-- Before any wait for a patrol: what walks behind a shut door is not to be judged.
-- Whose door it is, and whether a hand opens it, shut_doors.lua says.
local field = include("field")
local doors = include("shut_doors")
local M = {}
local CLICK, AGAIN, CLICKS = 4, 8, 3   -- as shut_doors.lua
local LONG = 100                       -- ticks up to it or back: as long as a pull may take (party.lua)

local function shape(g, obs)
  return type(g) == "table" and type(g.guid) == "string" and type(g.last) == "number" and type(g.since) == "number" and type(g.x) == "number" and type(g.clicks) == "number" and
         obs.tick >= g.last and obs.tick - g.last <= 8
end

-- True while it takes our ticks.
function M.step(obs, unit, approach, go, say)
  local run = type(memory.run) == "table" and memory.run or {}
  if type(run.gates) ~= "table" then run.gates = {} end
  local g = memory.open_gate
  if not shape(g, obs) then
    g, memory.open_gate = nil, nil
    if not unit or unit.dead then return false end
    local d = doors.between(unit)
    if not d or run.gates[d.o.guid] or not doors.by_hand(d.o) then return false end
    g = { guid = d.o.guid, name = d.o.name or tostring(d.o.entry), since = obs.tick, last = obs.tick, clicks = 0, x = obs.x, y = obs.y, z = obs.z }
    memory.open_gate = g
    say(obs, string.format("%s stands shut before %s: opened first, the pull judged anew", g.name, unit.name or tostring(unit.entry)))
  end
  g.last = obs.tick
  local o
  for _, x in ipairs(obs.objects or {}) do if x.guid == g.guid then o = x end end
  local function over(why)
    if why then run.gates[g.guid] = true say(obs, g.name .. ": " .. why) end
    memory.open_gate = nil
    return false
  end
  if not o then return over("out of our view, left") end
  if not o.ready then
    if not g.open then g.open = obs.tick say(obs, g.name .. " is open: back to where we stood") end
    if field.gap(obs, g) > 3 and obs.tick - g.open < LONG then go(obs, { x = g.x, y = g.y, z = g.z }, "back from the gate") return true end
    return over()
  end
  if obs.tick - g.since > LONG then return over("not opened in 25 s, left for this run") end
  if (o.distance or 0) > CLICK then
    if not obs.moving then
      local ok, why = approach(o.guid, 3)
      if ok == false and not (type(why) == "string" and string.find(why, "planning", 1, true)) then return over("no way up to it, left for this run") end
    end
    return true
  end
  if obs.moving then wb.stop() return true end
  if g.at and obs.tick - g.at < AGAIN then return true end
  if g.clicks >= CLICKS then return over("stays shut after three clicks, left for this run") end
  g.clicks, g.at = g.clicks + 1, obs.tick
  wb.use_object(o.guid)
  return true
end

return M
