-- Driven off a place by players who do not strike: out of it on foot, by a ride,
-- or home by the hearthstone; not to its guards and back (world/life.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, used, home, refuse, walked
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local ratchet = { name = "Ratchet", map = 1, x = -1000, y = -3700, z = 5, from = 10, to = 40 }
local theramore = { name = "Theramore Isle", map = 1, x = -3616, y = -4471, z = 14, from = 20, to = 45 }
local function setup(hubs)
  inc, said, used, refuse, walked, home = {}, {}, {}, false, 0, { 1, 6407, 516 }
  memory = { life = {}, stats = { idle = 0, stuck = 0 } }
  wb = setmetatable({ name = "Elnhil", log = function(t) said[#said + 1] = t end, home = function() return home[1], home[2], home[3] end,
    cooldown = function() return 0 end, use_item = function(g) used[#used + 1] = g end, xp = function() return 0, 1000 end,
    transports = function() return {} end, posters = function() return {} end }, { __index = function() return function() end end })
  local life = include("life")
  include("travel").to = function() walked = walked + 1 return refuse and "stuck" or "going" end
  include("ride").allow = {}
  life.side = { hubs = hubs }
  return life
end
local function foe(i, level) return { guid = "f" .. i, is_player = true, hostile = true, targeting_me = true, level = level or 19, distance = 15, x = -1050, y = -3700, z = 5 } end
local function o(t, more)
  local obs = { tick = t, time = 100000 + t / 4, map = 1, x = -1039, y = -3694, z = 5, level = 29, health = 838, max_health = 838, power = 0, max_power = 0,
                units = { foe(1), foe(2), foe(3), foe(4), foe(5), foe(6) }, objects = {}, quests = {}, party = {}, presses = {}, errands = {}, auras = {},
                items = { { entry = 6948, guid = "stone", count = 1 } } }
  for k, v in pairs(more or {}) do obs[k] = v end
  return obs
end
local function driven(life, side)
  for i = 1, 12 do life.flee(o(1000 + i * 100), side) memory.life.fleeing = nil end
  return memory.life.leave
end
-- A town in reach on foot: walked to, past them.
local side = { hubs = { ratchet, theramore } }
local life = setup(side.hubs)
expect(life.slip_out(o(500), side) == false, "not driven off: as before")
local L = driven(life, side)
expect(L and L.driven, "driven off: marked", L)
walked = 0
expect(life.slip_out(o(2300), side) == true and has("leaving for Theramore Isle") and #used == 0, "nobody strikes: on the way to the other town", said[#said])
expect(life.slip_out(o(2301, { in_combat = true }), side) == false, "in a fight: flee's business")
expect(life.slip_out(o(2302, { health = 500 }), side) == false, "hurt: flee's business")
expect(life.slip_out(o(2303, { units = { foe(1, 40) } }), side) == false, "one far above us: flee's business")
-- No town but the closed one: home by the stone.
side = { hubs = { ratchet } }
life = setup(side.hubs)
driven(life, side)
expect(life.slip_out(o(2300), side) == true and used[1] == "stone" and has("driven off, and no way out on foot"), "no other town: the hearthstone", said[#said])
expect(life.slip_out(o(2310), side) == true and #used == 1, "stands for the cast, one press", #used)
-- Come home: the leave is over, and no second stone.
local there = { x = 6407, y = 516, units = {} }
life.slip_out(o(2360, there), side)
life.slip_out(o(2361, there), side)
expect(memory.life.leave == nil and #used == 1, "at home: that leave is over", memory.life.leave)
-- Home is the closed town: no stone.
life = setup(side.hubs)
driven(life, side)
home = { 1, -977, -3788 }
expect(life.slip_out(o(2300), side) == false and #used == 0, "home by the closed town: no stone", #used)
-- The stone not ready.
life = setup(side.hubs)
driven(life, side)
wb.cooldown = function() return 900 end
expect(life.slip_out(o(2300), side) == false and #used == 0, "not ready: flee as before", #used)
-- Towns there are, but no way to any.
side = { hubs = { ratchet, theramore } }
life = setup(side.hubs)
driven(life, side)
refuse = true
for t = 2300, 2320 do life.slip_out(o(t), side) end
expect(used[1] == "stone", "no way to the other town: the hearthstone", said[#said])
if bad > 0 then error(bad .. " wrong") end
