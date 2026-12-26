-- Killed out in the open, all of us rise together: each ghost says "coming" on
-- the way and "ready" at its body, and none stands up while another is still
-- coming. (Husdan's five at the Deadmines' mine, 2026-12-26 09:40: up one by
-- one, half dead, among the same ten players who had killed them, and down
-- again one by one.)
-- No time is set for it. One who gives the way up (to the spirit healer, or
-- waiting to be placed) or is raised says no more, and is not waited for.
local M = {}
local HEARD = 15   -- seconds a word holds: as long as a member's own "hi" does in party.lua

function M.heard(peer, text)
  local s = string.match(text, "^rise (%l+)$")
  if s ~= "coming" and s ~= "ready" then return false end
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

-- Who is still on the way: their names, or nil.
function M.coming(now)
  local list = {}
  for name, h in pairs(type(memory.rising) == "table" and memory.rising or {}) do
    if type(h) == "table" and h.s == "coming" and type(h.time) == "number" and now >= h.time and now - h.time < HEARD then list[#list + 1] = name end
  end
  if #list == 0 then return nil end
  table.sort(list)
  return table.concat(list, ", ")
end

return M
