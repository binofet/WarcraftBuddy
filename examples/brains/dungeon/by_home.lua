-- The next dungeon lies over the sea, and so does our home: there by the
-- hearthstone, all five, and on from home on foot, as a player would.
-- (Ragdan's five, 2026-12-26 22:12:17: before Uldaman, their next Razorfen
-- Downs on the other continent, all five bound on that one, a whole way of
-- 7,900 yards from there to its door; they asked to be placed.)
-- Only where all five stones lead to one place on the door's map and none has
-- to wait. Else nothing changes: the ask to be placed, as before.
-- The leader's word "homes" asks for them; each answers "home <map> <x> <y>
-- <seconds till the stone is ready, or -1 without one>" (homes.lua).
local homes = include("homes")
local M = {}

local HEARTH, STONE = 8690, 6948
local WAIT = 40       -- ticks for the answers, as in homes.lua
local SAY = 12        -- ticks between two askings, the same
local HS = 8          -- ticks between two of the leader's "hs", as for the shopping by the stone

-- Our own answer.
function M.mine(holdings)
  if not rawget(wb, "home") then return nil end
  local map, x, y = wb.home()
  if type(map) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return nil end
  local has = false
  for _, item in ipairs(holdings) do if item.entry == STONE then has = true end end
  local ok, cd = pcall(wb.cooldown, HEARTH)
  return { map = map, x = x, y = y, cd = not has and -1 or ok and type(cd) == "number" and cd or 0 }
end

function M.answer(holdings)
  local h = M.mine(holdings)
  return h and string.format("home %d %.0f %.0f %.0f", h.map, h.x, h.y, math.ceil(h.cd)) or nil
end

-- Why not by the stone, or nil when all is well; the second value: an answer is still out.
local function against(u, mine, now)
  if mine.map ~= u.out.map then return "our home is not on its continent either" end
  local waits
  for _, n in ipairs(u.party) do
    local h = n == u.me and mine or homes.of(n, now)
    if not h or type(h.cd) ~= "number" then waits = waits or n
    elseif h.map ~= mine.map or not homes.one(h, mine) then return "the hearthstones lead apart: " .. n
    elseif h.cd < 0 then return n .. " has no hearthstone"
    elseif h.cd > 1.5 then return string.format("%s's hearthstone is ready in %.0f minutes", n, h.cd / 60), nil, true end
  end
  if waits then return "no word of where " .. waits .. " is bound", true end
  for _, n in ipairs(u.party) do
    local h = n ~= u.me and type(memory.heard) == "table" and memory.heard[n]
    if n ~= u.me and (type(h) ~= "table" or h.map ~= u.from) then return n .. " is not with us" end
  end
end

-- The leader's, before he asks to be placed. "go": the tick is ours. "later":
-- no ask yet either. False: not this way.
function M.go(obs, u)
  if obs.dead or obs.ghost then return false end
  if obs.in_combat then return "later" end
  local s = memory.by_home
  if type(s) ~= "table" or s.key ~= u.key or s.from ~= obs.map or type(s.at) ~= "number" or obs.tick < s.at then
    s = { key = u.key, from = obs.map, at = obs.tick }
    memory.by_home = s
  end
  if s.failed then return false end
  if s.going then
    local m = memory.home_by
    if type(m) ~= "table" or m.failed then
      s.failed, s.going = true, nil
      return false
    end
    if obs.tick % HS == 0 then u.tell_all("hs") end
    u.stone(obs)
    return "go"
  end
  if type(memory.shop) == "table" then return "later" end   -- the round in this town first
  local mine = M.mine(u.holdings(obs))
  if not mine then return false end
  u.from = obs.map
  local no, out = against(u, mine, u.now)
  if out then
    if type(s.asked) ~= "number" or obs.tick - s.asked >= SAY then s.asked = obs.tick u.tell_all("homes") end
    if obs.tick - s.at < WAIT then return "later" end
  end
  if no then
    if not s.said then
      s.said = true
      u.say(obs, "not by the hearthstone to the other continent: " .. no)
    end
    return false
  end
  s.going = true
  u.begin(obs)
  u.say(obs, string.format("%s is over the sea, and so is our home, %.0f %.0f on map %d: all five there by the hearthstone, then on foot", u.name, mine.x, mine.y, mine.map))
  u.tell_all("hs")
  return "go"
end

-- Home, and one of us is not: the word again to that one, until it is here.
function M.rest(obs, u)
  local s = memory.by_home
  if type(s) ~= "table" then return end
  if not s.going or s.key ~= u.key or obs.map ~= u.out.map then
    if obs.map ~= s.from then memory.by_home = nil end
    return
  end
  if not s.there then
    s.there = true
    u.over()   -- the stone has done its work
  end
  local left = false
  for _, n in ipairs(u.party) do
    local h = n ~= u.me and type(memory.heard) == "table" and memory.heard[n]
    if type(h) == "table" and h.map == s.from then
      left = true
      if obs.tick % HS == 0 then wb.tell(n, "hs") end
    end
  end
  if not left then memory.by_home = nil end
end

return M
