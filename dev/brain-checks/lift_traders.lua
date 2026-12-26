-- Traders above a lift are gone to, though the way on foot ends below them, and
-- are no sign that we stand where no way leads anywhere (world/errands.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local errands, travel, lifts, used, said, went
local at = -919
local ABOVE = { { 8360, -1100, -100, 141 }, { 8361, -1000, -170, 146 }, { 8362, -1060, 20, 141 } }
local function setup(client)
  inc, memory, used, said, went = {}, {}, 0, {}, 0
  wb = setmetatable({ name = "Dungor", log = function(t) said[#said + 1] = t end,
    quest = function() return { level = 26, players = client and 0 or nil } end,
    path = function(x, y, z) return { partial = true, length = 90, points = { { at, -176, 65 }, { x, y, 66 } } } end,
    path_from = function(x, y, z, gx, gy, gz) return { partial = false, length = 200, points = { { x, y, z }, { gx, gy, gz } } } end,
    transports = function() return {} end, board = function() end, alight = function() end, riding = function() end,
    move_to = function() went = went + 1 return true end, use_item = function() used = used + 1 return true end, cooldown = function() return 0 end,
    home = function() return 1, 2300, -2500 end, creature_name = function(e) return tostring(e) end, ground_levels = function() return 5, 5 end },
    { __index = function() return function() end end })
  errands, travel, lifts = include("errands"), include("travel"), include("lifts")
end
local function obs(t, x) return { map = 1, x = x or -919, y = -176, z = 65, tick = t, level = 29, class = 7, race = 6, units = {}, objects = {}, items = { { entry = 6948, guid = 9 } }, quests = {}, errands = {},
  party = {}, auras = {}, presses = {}, money = 20000, free_slots = 5, health = 100, max_health = 100, power = 100, max_power = 100 } end
local function errand(t, i, x, z)
  local m, n = memory.errands, ABOVE[i]
  m.npcs[n[1]] = { entry = n[1], map = 1, x = n[2] + (x and x + 919 or 0), y = n[3], z = z or n[4], sells = true, met = true }
  m.job = { entry = n[1], name = tostring(n[1]), wanted = { sell = "strong" }, since = t }
  errands.step(obs(t, x), {}, 900)
  return m.job ~= nil
end
local function dropped() local n = 0 for _, t in ipairs(said) do if t:find("dropped", 1, true) then n = n + 1 end end return n end
local function three(x, z)
  errands.see(obs(1, x))
  at = x or -919
  local kept = 0
  for i = 1, 3 do if errand(100 + 4 * i, i, x, z) then kept = kept + 1 end end
  return kept
end

setup(true)
expect(three() == 3 and dropped() == 0 and used == 0, "at the foot, three traders above: none dropped, no hearthstone", dropped() .. " " .. used .. " " .. (said[#said] or ""))
for t = 113, 116 do errands.step(obs(t), {}, 900) end
expect(went > 0 and memory.travel.lifts.ride ~= nil, "and set out for, by the lift", went)
setup(false)
three()
expect(dropped() == 3 and used == 1, "a client that shows no lifts: as before", dropped() .. " " .. used)
setup(true)
three(-3000)
expect(dropped() == 3 and used == 1, "no lift there: as before", dropped() .. " " .. used)
setup(true)
three(nil, 80)
expect(dropped() == 3, "a trader on a ledge on our own side of the lift: as before", dropped())
setup(true)
expect(lifts.leads({ map = 1, x = -1100, y = 0, z = 141 }, { map = 1, x = -1100, y = -250, z = 20 }), "from above to below: a lift leads there")
expect(not lifts.leads({ map = 1, x = -1100, y = 0, z = 141 }, { map = 1, x = -1200, y = 0, z = 160 }), "both above: none")
expect(not lifts.leads({ map = 0, x = -1100, y = 0, z = 141 }, { map = 0, x = -1100, y = -250, z = 20 }), "another map: none")
if bad > 0 then error(bad .. " wrong") end
