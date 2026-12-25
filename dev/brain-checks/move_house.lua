-- A move of house (life.lua, M.moved): one who has left a place by a ride or a
-- leave binds at the first inn of the new place, for a side that asks for it.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, bound, approached = {}, {}, 0
local home = { map = 0, x = -6, y = -942 }
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
memory = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, spell = function() return nil end,
  home = function() return home.map, home.x, home.y end,
  bind = function(g) bound[#bound + 1] = g return true end,
  approach = function() approached = approached + 1 return true end },
  { __index = function() return function() end end })
local life = include("life")
local side = { moves_house = true, hubs = {
  { name = "Tarren Mill", map = 0, x = -6, y = -942, from = 19, to = 30 },
  { name = "Freewind Post", map = 1, x = -5478, y = -2460, from = 25, to = 35 },
  { name = "Orgrimmar", map = 1, x = 1633, y = -4439, from = 40, to = 60 } } }
life.side = side
local INN = { guid = "inn1", name = "Innkeeper Gryshka", npc_flags = 65536 + 1, x = 1633, y = -4439, z = 16, distance = 30, hostile = false, dead = false }
local function o(t, units)
  return { tick = t, map = 1, x = 1600, y = -4430, z = 16, level = 30, moving = false, in_combat = false, units = units or {}, errands = {},
           objects = {}, items = {}, quests = {}, party = {}, presses = {} }
end
memory.life = {}
-- Not moved: an innkeeper of a town not of our level is passed by, as before.
expect(life.settle(o(8, { INN }), side) == false and #bound == 0 and approached == 0, "not moved: an inn of a town over our level is passed by")
-- Without the flag, M.moved does nothing.
side.moves_house = nil
life.moved(o(8), "Tarren Mill")
expect(memory.life.moved == nil, "a side without moves_house: moved does nothing")
side.moves_house = true
life.moved(o(8), "Tarren Mill")
expect(type(memory.life.moved) == "table" and memory.life.moved.x == -6, "moved: kept with the home we had")
-- Looked for once in eight ticks.
expect(life.settle(o(9, { INN }), side) == false and approached == 0, "between looks: nothing")
expect(life.settle(o(16, { INN }), side) == true and approached == 1, "an innkeeper within 60 yd: walked to")
INN.distance = 3
expect(life.settle(o(17, { INN }), side) == true and bound[1] == "inn1" and has("moving house from Tarren Mill: home at Innkeeper Gryshka"),
       "at the innkeeper: bound, and said", said[#said])
home = { map = 1, x = 1633, y = -4439 }                    -- the server took it
expect(life.settle(o(18, { INN }), side) == true, "ten seconds for the answer")
expect(life.settle(o(60, { INN }), side) == false and has("home is now Innkeeper Gryshka, Orgrimmar, levels 40 to 60, we are 30") and memory.life.moved == nil,
       "home is now the inn, said once with the town's levels; the move is over", said[#said])
local n = #bound
expect(life.settle(o(64, { INN }), side) == false and #bound == n, "no second bind")
-- A hostile innkeeper, and one beyond 60 yd: not ours.
home = { map = 0, x = -6, y = -942 }
memory.life = {}
life.moved(o(100), "Tarren Mill")
local far = { guid = "inn2", name = "Innkeeper Far", npc_flags = 65536, x = 1700, y = -4439, z = 16, distance = 90, hostile = false, dead = false }
local foe = { guid = "inn3", name = "Innkeeper Foe", npc_flags = 65536, x = 1610, y = -4439, z = 16, distance = 10, hostile = true, dead = false }
expect(life.settle(o(104, { far, foe }), side) == false and #bound == n, "one 90 yd off and a hostile one: neither")
-- Home changed since we left (bound elsewhere by hand, or by settle): the move is over.
home = { map = 1, x = -5478, y = -2460 }
life.settle(o(112, { INN }), side)
expect(memory.life.moved == nil and #bound == n, "home is no longer the one we left: nothing to move")
-- An hour on: over.
home = { map = 0, x = -6, y = -942 }
memory.life = {}
life.moved(o(100), "Tarren Mill")
INN.distance = 30
life.settle(o(100 + 14408, { INN }), side)
expect(memory.life.moved == nil, "an hour after the move: over")
if bad > 0 then error(bad .. " wrong") end
