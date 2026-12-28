-- One we pull walks on before it has come, and stands among others than we counted:
-- the pull is broken off and judged anew. (Tibdan's five in Stratholme, 2026-12-27
-- 22:21:37: a Plague Ghoul on its walk, counted as three, shot at from 29 yards and not
-- brought; it went on twenty yards to the next pack, the tank after it. Seven at once
-- and eight more three seconds later, four of five dead.) In our logs of that day 2,036
-- pulls opened with a shot. In 1,965 the fight began within five seconds, 105 of them
-- (5 %) with four or more beyond our count and no tank lost; in the 71 where it did not,
-- 11 (15 %) and the one tank.
local field = include("field")
local M = {}

local PLACE = 4    -- yards: so near it stands where it stood (turned.lua, tried on 3,780 fights)
local CHAIN = 10   -- yards from one to the next: a pack (field.pack)
local TWICE = 2    -- for one target; then it is pulled all the same (as on_way.lua)

-- Those that would come with `unit` from where it is now, itself too: by distance
-- alone. Who once came alone says nothing of whom it has walked up to.
local function company(obs, unit)
  local pack, rest = { unit }, {}
  for _, u in ipairs(obs.units or {}) do
    if u.guid ~= unit.guid and u.hostile and field.real(u) and type(u.x) == "number" and not field.walled(obs, u) then rest[#rest + 1] = u end
  end
  local i = 1
  while pack[i] do
    local left = {}
    for _, u in ipairs(rest) do
      if field.gap(u, pack[i]) <= CHAIN then pack[#pack + 1] = u else left[#left + 1] = u end
    end
    rest, i = left, i + 1
  end
  local n = #pack
  for _, u in ipairs(rest) do
    for _, p in ipairs(pack) do
      if field.gap(u, p) <= field.ASSIST and math.abs((u.z or 0) - (p.z or 0)) < 10 then n = n + 1 break end
    end
  end
  return n
end

-- A tick on the way to `unit`, in the pull begun at tick `since` and counted as
-- `counted`. True: broken off.
function M.off(obs, unit, since, counted, say)
  if type(counted) ~= "number" or type(unit.x) ~= "number" then return false end
  local w = memory.walked_on
  if type(w) ~= "table" or w.guid ~= unit.guid or type(w.n) ~= "number" then
    w = { guid = unit.guid, n = 0 }
    memory.walked_on = w
  end
  if w.since ~= since or type(w.x) ~= "number" or type(w.y) ~= "number" then w.since, w.x, w.y = since, unit.x, unit.y end
  if w.n >= TWICE or field.gap(unit, w) <= PLACE then return false end
  local n = company(obs, unit)
  if n <= counted then return false end
  w.n = w.n + 1
  say(obs, string.format("%s walked on %.0f yards before it came, and has %d about it where we counted %d: broken off, judged anew", unit.name or tostring(unit.entry),
                         field.gap(unit, w), n, counted))
  return true
end

return M
