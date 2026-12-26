-- Killed out in the open, all of us rise together: each ghost says "coming" on
-- the way and "ready" at its body, and none stands up while another is still
-- coming. (Husdan's five at the Deadmines' mine, 2026-12-26 09:40: up one by
-- one, half dead, among the same ten players who had killed them, and down
-- again one by one.)
-- No time is set for it. One who goes to the spirit healer or is raised says
-- no more, and is not waited for. One who cannot get to the body says "stuck":
-- the healer is waited for then too, the others can be raised by the healer.
-- (The same mine, 09:56: four up without Berbel, the only one who can raise.)
local M = {}
local HEARD = 15   -- seconds a word holds: as long as a member's own "hi" does in party.lua

function M.heard(peer, text)
  local s = string.match(text, "^rise (%l+)$")
  if s ~= "coming" and s ~= "ready" and s ~= "stuck" then return false end
  if type(memory.rising) ~= "table" then memory.rising = {} end
  memory.rising[peer] = { s = s, time = memory.now or 0 }
  return true
end

-- `party`: all five names, `me`: our own.
function M.tell(obs, s, party, me)
  if memory.rise_told ~= s or obs.tick % 12 == 0 then   -- every three seconds, as the "hi"
    memory.rise_told = s
    for _, name in ipairs(party) do if name ~= me then wb.tell(name, "rise " .. s) end end
  end
end

local function healer(name)
  local h = type(memory.heard) == "table" and memory.heard[name]
  return type(h) == "table" and h.role == "healer"
end

-- Who is still to be waited for: their names, or nil.
function M.coming(now)
  local list = {}
  for name, h in pairs(type(memory.rising) == "table" and memory.rising or {}) do
    if type(h) == "table" and (h.s == "coming" or h.s == "stuck" and healer(name)) and type(h.time) == "number" and now >= h.time and now - h.time < HEARD then list[#list + 1] = name end
  end
  if #list == 0 then return nil end
  table.sort(list)
  return table.concat(list, ", ")
end

-- Killed by players: not up while one of theirs is in sight, nor for a minute
-- after. (Husdan's five, 2026-12-26: up at 09:40 among those who had killed
-- them, down again by 09:42.) The minute is world/life.lua's, for one alone.
-- What came of it in our own logs of 24 to 26 December: 3,542 such waits, 2,210
-- of them with a minute's quiet in the end, after 123 s in the middle, 350 s
-- for 99 of 100 and 372 s at the longest. So a wait longer than that one has
-- not been seen to end well. A five that met by itself is given up then
-- (chance.lua); any other rises all the same, as before.
local QUIET, LONGEST = 240, 372 * 4   -- ticks

function M.players(obs, died, say)
  if type(died) ~= "table" or died.by_players ~= true or died.waited_out then return false end
  if type(died.at_body) ~= "number" or obs.tick < died.at_body then died.at_body = obs.tick end
  local n = 0
  for _, u in ipairs(obs.units or {}) do if u.is_player and u.hostile and not u.dead then n = n + 1 end end
  if n > 0 then died.foe_seen = obs.tick end
  if type(died.foe_seen) ~= "number" or obs.tick - died.foe_seen >= QUIET or obs.tick < died.foe_seen then
    if died.foes_said then
      died.waited_out = true
      say(string.format("a minute with none of theirs in sight: up after %.0f s by the body", (obs.tick - died.at_body) / 4))
    end
    return false
  end
  if not died.foes_said then
    died.foes_said = true
    say(string.format("%d players of the other side in sight of the body: not up until a minute passes without one", n))
  end
  if obs.tick - died.at_body <= LONGEST then return true end
  if type(memory.chance) == "table" and not memory.chance.over then
    memory.chance.crowded = "players of the other side by our bodies"
    return true
  end
  died.waited_out = true
  say(string.format("players of the other side by the body for %.0f s: up all the same", (obs.tick - died.at_body) / 4))
  return false
end

return M
