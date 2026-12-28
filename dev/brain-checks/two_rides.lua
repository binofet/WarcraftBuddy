-- No town for our level here nor one ride away, but one a second ride on: the
-- first is taken, and the second does not wait two hours (world/life.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, board = {}, {}
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
memory = { life = {}, stats = {} }
wb = setmetatable({ name = "Elngor", log = function(t) said[#said + 1] = t end, xp = function() return 0, 1000 end,
  transports = function() return {} end, riding = function() return nil end, move_to = function() return true end,
  posters = function() local l = {} for n in pairs(board) do l[#l + 1] = n end return l end,
  posted = function(_, n) return board[n] end }, { __index = function() return function() end end })
local life, ride = include("life"), include("ride")
ride.allow, ride.side = true, "alliance"
local function routes(second)
  ride.ROUTES = {
    { name = "island boat", proven = true, side = "alliance", a = { map = 530, x = -4265, y = -11332, z = 6, at = "the island pier" },
      b = { map = 1, x = 6545, y = 924, z = 6, at = "the shore pier" } },
    { name = "east boat", proven = second, side = "alliance", a = { map = 1, x = 6420, y = 823, z = 6, at = "the south pier" },
      b = { map = 0, x = -8650, y = 1331, z = 6, at = "the harbor" } } }
end
local watch = { name = "Blood Watch", map = 530, x = -2059, y = -11897, z = 46, from = 10, to = 20 }
local shore = { name = "Auberdine", map = 1, x = 6407, y = 516, z = 8, from = 10, to = 20 }
local dark = { name = "Darkshire", map = 0, x = -10516, y = -1161, z = 28, from = 19, to = 30 }
local side = { faction = "alliance", hubs = { watch, shore, dark } }
local function o(t, map, level, x, y)
  return { tick = t, time = 100000 + t / 4, map = map, x = x or -2000, y = y or -11900, z = 0, level = level, race = 11, units = {}, objects = {}, items = {}, quests = {},
           party = {}, presses = {}, errands = {}, auras = {}, health = 100, max_health = 100, power = 0, max_power = 0 }
end
local function where(t, map, level, x, y) memory.life = {} return life.worked_out(o(t, map, level, x, y), side, true) end
routes(true)
local to = where(1000, 530, 23)
expect(to and to.map == 1 and to.x == 6545 and to.onward and to.name == "Darkshire", "23 on the islands: to the far dock of the first boat, for Darkshire", to and to.name)
expect((where(1000, 530, 15) or {}).onward == nil, "15: Blood Watch or Auberdine, no second ride")
to = where(1000, 1, 23, 6545, 924)
expect(to == dark, "at Auberdine: one ride away, as before", to and to.name)
routes(false)
expect(where(1000, 530, 23) == nil, "the second boat not proven: they stay")
routes(true)
board.elnmir = { seen = { Darkshire = 100000 } }
to = where(1000, 530, 23)
expect(to and to.name == "Darkshire" and to.onward, "an enemy player seen by Darkshire this hour: on for it all the same, the isles' towns are for lower levels", to and to.name)
expect((where(1000, 530, 20) or {}).name ~= "Darkshire", "20: Blood Watch is still ours, so not to a seen one")
memory.life = { seen_last = true }
to = life.worked_out(o(1000, 530, 23), side, true)
expect(to and to.name == "Darkshire" and to.onward, "the trial's switch on: seen, and the only one: on for it", to and to.name)
board.elnmir = nil
-- The ride itself.
memory.life = { stalled = true, xp_at = 900, xp_level = 23, xp_seen = 0 }
life.ride_away(o(1300, 530, 23), side)
local r = memory.life.ride
expect(r and r.name == "island boat" and r.onward and has("and on from there for Darkshire"), "stalled: sets out, and says for where", said[#said])
memory.ride = { name = "island boat", to_map = 1, stage = "off", since = 1300, tries = 0 }
life.ride_away(o(2000, 1, 23, 6545, 924), side)
expect(memory.life.ride == nil and memory.life.landed == 2000 and memory.life.rode_at == nil, "landed on the way: the two hours' rest does not begin", memory.life.rode_at)
memory.life.landed = nil
-- With a quest to do on this shore: on all the same, for an hour.
include("quest").at_hand = function() return 1 end
memory.life.xp_at = 16000                       -- not stalled
life.ride_away(o(2000 + 14401, 1, 23, 6545, 924), side)
expect(memory.life.ride == nil, "a quest held here, over an hour after the landing: stays for it")
memory.life.xp_at = 2000
life.ride_away(o(2100, 1, 23, 6545, 924), side)
r = memory.life.ride
expect(r and r.name == "east boat" and not r.onward, "and the second boat is taken", r and r.name)
memory.ride = { name = "east boat", to_map = 0, stage = "off", since = 2100, tries = 0 }
life.ride_away(o(3000, 0, 23, -8650, 1331), side)
expect(memory.life.rode_at == 3000, "at the end of it: two hours before the next, as before", memory.life.rode_at)
if bad > 0 then error(bad .. " wrong") end
