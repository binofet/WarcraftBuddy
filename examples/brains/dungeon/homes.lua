-- Before a party leaves by the hearthstone: whether all five stones lead to
-- one place. (Hoxdan's five after Stratholme, 2026-12-26 00:58: one landed in
-- Northshire, one in Shadowglen; never bound anywhere since they were born.)
-- Each says its home to the others while about to leave. Homes apart and the
-- way to the exit whole: on foot. Else the stone, as before.
local M = {}

local WAIT = 40       -- ticks for the others to say theirs
local SAY = 12        -- ticks between two sayings
local FRESH = 120     -- seconds a saying is good for
local ONE = 300       -- yards: one place
local LONG = 2400     -- ticks an answer stands

local function place(h) return type(h) == "table" and type(h.map) == "number" and type(h.x) == "number" and type(h.y) == "number" end

-- "home <map> <x> <y>" from one of the five; to the word "homes" also when its
-- stone is ready (by_home.lua).
function M.heard(name, map, x, y, now, cd)
  local h = { map = tonumber(map), x = tonumber(x), y = tonumber(y), time = now or 0, cd = tonumber(cd) }
  if not place(h) then return end
  if type(memory.homes_heard) ~= "table" then memory.homes_heard = {} end
  memory.homes_heard[string.lower(name)] = h
end

-- What that one said last, while it is good; and whether two homes are one place.
function M.of(name, now)
  local h = type(memory.homes_heard) == "table" and memory.homes_heard[name]
  if place(h) and type(h.time) == "number" and now >= h.time and now - h.time <= FRESH then return h end
end
function M.one(a, b) return a.map == b.map and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 <= ONE * ONE end

-- "wait", "walk" or "stone". `party`: the five names; `exit`: the door out.
function M.way(obs, party, me, exit, now, say)
  if not rawget(wb, "home") then return "stone" end
  local map, x, y = wb.home()
  local mine = { map = map, x = x, y = y }
  if not place(mine) then return "stone" end
  local s = memory.homes
  if type(s) ~= "table" or type(s.at) ~= "number" or obs.tick < s.at or obs.tick - s.at > LONG then s = { at = obs.tick } memory.homes = s end
  if s.way then return s.way end
  if type(s.told) ~= "number" or obs.tick - s.told >= SAY then
    s.told = obs.tick
    for _, n in ipairs(party) do if n ~= me then wb.tell(n, string.format("home %d %.0f %.0f", map, x, y)) end end
  end
  local all, apart = true, nil
  local heard = type(memory.homes_heard) == "table" and memory.homes_heard or {}
  for _, n in ipairs(party) do
    if n ~= me then
      local h = heard[n]
      if not place(h) or type(h.time) ~= "number" or now - h.time > FRESH or now < h.time then all = false
      elseif h.map ~= map or (h.x - x) ^ 2 + (h.y - y) ^ 2 > ONE * ONE then apart = apart or { n = n, h = h } end
    end
  end
  if not apart then
    if not all and obs.tick - s.at < WAIT then return "wait" end
    s.way = "stone"
    return s.way
  end
  local route = rawget(wb, "path") and exit and wb.path(exit.x, exit.y, exit.z)
  s.way = type(route) == "table" and not route.partial and "walk" or "stone"
  say(obs, string.format("the hearthstones lead apart: ours to %.0f %.0f on map %d, %s's to %.0f %.0f on map %d; %s", x, y, map, apart.n, apart.h.x, apart.h.y, apart.h.map,
                         s.way == "walk" and "to the exit on foot" or "and no whole way to the exit: by the stone all the same"))
  return s.way
end

-- Whether we came from where the stone was begun to where we stand through a
-- dungeon's own door, on foot: from no farther than we can walk in that time.
-- That is no placement. (Delzin, 2026-12-26 17:35:32, the stone begun outside
-- Blackfathom, then through its door: taken for a placement, the stone called
-- off and not begun again, Delzin left there and the four in Ratchet.)
local RUN = 7 / 4      -- yards a tick, on foot
local THROUGH = 10     -- yards: a door's own breadth, as its place in the row is one point of it
function M.by_door(obs, m, rows)
  if m.map == obs.map or type(m.since) ~= "number" or type(m.x) ~= "number" then return false end
  local far = (obs.tick - m.since) * RUN + THROUGH
  for _, row in pairs(rows) do
    local out = row.outside
    if type(out) == "table" and type(out.door) == "table" and type(row.exit) == "table" then
      local from = obs.map == row.map and m.map == out.map and out.door or obs.map == out.map and m.map == row.map and row.exit
      if from and (m.x - from.x) ^ 2 + (m.y - from.y) ^ 2 <= far * far then return true end
    end
  end
  return false
end

return M
