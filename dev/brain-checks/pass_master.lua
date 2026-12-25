-- travel.lua: the walk to a flight master we pass is held once begun, though
-- its first steps lead away from him (Auberdine, 25 Dec); and the hearthstone
-- is used on foot, never from the saddle (refusal 64).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local MASTER = "f130000b3a000001"
local me, at, turns, last, asks, errands, said, t, target, travel, detour
local function setup(way)
  inc, memory = {}, {}
  me, at, turns, last, asks, errands, said, t, target, detour = { x = 0, y = 0 }, { x = 29.5, y = 0 }, 0, nil, 0, {}, {}, 1000, nil, way
  wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Elndan",
    path = function(x, y, z) return { points = { { x, y, z } } } end, ground_levels = function() return 5, 5 end,
    move_to = function(x, y)
      local to = math.abs(x - at.x) < 1 and math.abs(y - at.y) < 1 and "master" or "goal"
      if last and last ~= to then turns = turns + 1 end
      last, target = to, { x = x, y = y, to = to }
      return true
    end,
    cooldown = function() return 999 end,
    taxi_ask = function(guid) asks = asks + 1 table.insert(errands, 1, { id = asks, kind = "taxi_ask", stage = "sent", guid = guid, age = 0, code = 0 }) end,
    taxi_board = function() return { here = 1, nodes = { { id = 1, name = "Auberdine", map = 0, x = at.x, y = at.y, z = 0, legs = 0, cost = 0 } } } end,
  }, { __index = function() return function() end end })
  travel = include("travel")
end
local function tick(goal)
  local d = math.sqrt((at.x - me.x) ^ 2 + (at.y - me.y) ^ 2)
  local how = travel.to({ map = 0, x = me.x, y = me.y, z = 0, tick = t, level = 20, race = 1, money = 5000, objects = {}, items = {}, errands = errands,
    units = { { guid = MASTER, x = at.x, y = at.y, z = 0, distance = d, npc_flags = 0x2001, hostile = false, dead = false } } }, goal, 5)
  if errands[1] and errands[1].stage == "sent" then errands[1].stage = "done" end
  if target then
    -- The way to him leads round by `detour`, a list of points.
    local to = target
    if target.to == "master" and detour[1] then
      to = detour[1]
      if math.abs(me.x - to.x) + math.abs(me.y - to.y) < 2 then table.remove(detour, 1) to = detour[1] or target end
    end
    local gap = math.sqrt((to.x - me.x) ^ 2 + (to.y - me.y) ^ 2)
    local step = math.min(gap, 2)
    if gap > 0 then me.x, me.y = me.x + (to.x - me.x) / gap * step, me.y + (to.y - me.y) / gap * step end
  end
  t = t + 1
  return how
end
local GOAL = { map = 0, x = 0, y = 60, z = 0 }

setup({ { x = -8, y = -6 }, { x = 10, y = -20 } })
-- Our own goal lies past him, so each step toward it brings us back in reach.
for _ = 1, 120 do if tick({ map = 0, x = 25, y = 60, z = 0 }) == "there" then break end end
expect(asks == 1 and turns == 1 and me.y > 50, "29.5 yd from him, the way starting away: asked once, one change of goal, then on", asks .. " asked, " .. turns .. " changes, y " .. me.y)

setup({ { x = -60, y = 0 }, { x = -60, y = -60 } })
for _ = 1, 200 do if tick(GOAL) == "there" then break end end
expect(asks == 0 and turns == 1 and me.y > 50, "led over 60 yd from him: let go, and he rests; the walk goes on", asks .. " asked, " .. turns .. " changes")

setup({ { x = -5, y = 0 }, { x = -5, y = -5 }, { x = 0, y = 0 } })
for i = 1, 300 do
  if #detour < 2 and asks == 0 and i < 260 then detour = { { x = -5, y = 0 }, { x = -5, y = -5 }, { x = 0, y = 0 } } end
  if tick(GOAL) == "there" then break end
end
expect(asks == 0 and turns == 1 and t > 1240 and me.y > 50, "not there in a minute: let go, and the walk goes on", asks .. " asked, " .. turns .. " changes, tick " .. t)

-- The hearthstone from the saddle.
local used, up, presses, sticky
local function stone(stays)
  setup({})
  used, up, presses, sticky = 0, true, 0, stays
  rawset(wb, "cooldown", function() return 0 end)
  rawset(wb, "items", function() return { { entry = 6948, guid = "hs" } } end)
  rawset(wb, "mounted", function() return up end)
  rawset(wb, "dismount", function() presses = presses + 1 if not sticky then up = false end end)
  rawset(wb, "use_item", function() used = used + (up and 100 or 1) end)
  rawset(wb, "home", function() return 1, 0, 0 end)
end
local function ob(n) return { map = 0, x = 0, y = 0, z = 0, tick = n, level = 20, items = {}, units = {}, objects = {}, errands = {}, in_combat = false } end
stone(false)
expect(travel.home(ob(1000), "walled in") == true and presses == 1 and used == 0, "mounted: off the mount, the stone not yet", used)
expect(travel.homing(ob(1001)) == true and used == 1, "on foot: the stone, once", used)
expect(travel.homing(ob(1002)) == true and used == 1, "the cast under way: not used again", used)
stone(true)
expect(travel.home(ob(1000), "walled in") == true, "a mount that stays: tried")
for n = 1001, 1019 do travel.homing(ob(n)) end
expect(used == 0 and presses == 5 and travel.homing(ob(1021)) == false and travel.home(ob(1022), "walled in") == false,
       "still mounted after five seconds: let go, no stone from the saddle, not again at once", presses .. " presses")
expect(travel.home(ob(3500), "walled in") == true, "ten minutes on: tried again")
up = false
expect(travel.home(ob(3600), "walled in") == true and used == 1, "on foot from the start: the stone at once, as before", used)
if bad > 0 then error(bad .. " wrong") end
