-- The flee when ganked (world/life.lua): three to one runs to a guard; rally's
-- "run" plan runs to its refuge whatever the odds; a defender stands.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, approached = {}, nil
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function obs_with(units)
  return { tick = 100, map = 0, x = 0, y = 0, z = 0, level = 20, in_combat = true, moving = false, units = units, objects = {} }
end
local function foe(i) return { guid = "f" .. i, is_player = true, hostile = true, targeting_me = true, level = 20, distance = 10 } end
local function setup()
  inc, memory, said, approached = {}, { life = {} }, {}, nil
  wb = setmetatable({ name = "Dunbel", log = function(t) said[#said + 1] = t end,
    approach = function(g) approached = g return true end }, { __index = function() return function() end end })
  return include("life")
end
local life = setup()
local flee = life.flee
expect(flee ~= nil, "life.flee is there to check")
if flee then
  local side = { hubs = { { name = "Town", map = 0, x = 200, y = 0, z = 0, from = 1, to = 60 } } }
  local guard = { guid = "g", is_player = false, hostile = false, level = 60, distance = 120 }
  expect(flee(obs_with({ foe(1) }), side) == false, "one foe: no flight")
  expect(flee(obs_with({ foe(1), foe(2), foe(3), guard }), side) == true and approached == "g", "three to one: to the guard", approached)
  memory.rally = { defending = true }
  expect(flee(obs_with({ foe(1), foe(2), foe(3), guard }), side) == false, "a defender stands")
  life = setup() flee = life.flee
  local walked
  memory.rally = { run = { map = 0, x = 50, y = 0, z = 0, name = "the inn" } }
  expect(flee(obs_with({ foe(1) }), side) ~= nil and has("rally says run") and has("the inn"), "rally says run: to its refuge with one foe", said[1])
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 50, y = 0, z = 0, name = "the inn" } }
  flee(obs_with({ foe(1), guard }), side)
  expect(approached == "g", "rally says run, a guard in sight: the guard first", approached)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 1, x = 50, y = 0, z = 0, name = "elsewhere" } }
  expect(flee(obs_with({ foe(1) }), side) == false, "a refuge on another map: our own rule only")
end
if bad > 0 then error(bad .. " wrong") end
