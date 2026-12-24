-- Ground is judged for our own side, by race: Tirion's residents never set
-- travel.faction, so the Alliance among them were judged as the Horde, and
-- Southshore's own guards made the inn's doorstep "ground of level 45" for
-- level-30 residents (23 Dec). Without a race, travel.faction still decides.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local said = {}
wb = setmetatable({
  log = function(t) said[#said + 1] = t end, name = "Ardhil",
  path = function(x, y) return { points = { { -700, -600, 50 }, { -864, -662, 50 }, { -1000, -700, 50 }, { x, y, 50 } } } end,
  -- Southshore's guards: level 45, hostile to the Horde only.
  ground_levels = function(_, _, _, side) if side == "horde" then return 40, 45 end end,
  cooldown = function() return 999 end,
}, { __index = function() return function() end end })
local travel = include("travel")

local bad = 0
local function expect(ok, what) print(ok and "ok" or "WRONG", what) if not ok then bad = bad + 1 end end
local function judged(race)
  memory, said = {}, {}
  local g = { map = 0, x = -1200, y = -800, z = 50 }
  for t = 1000, 1040 do
    travel.to({ map = 0, x = -500, y = -550, z = 50, tick = t, level = 30, race = race, units = {}, objects = {}, items = {} }, g, 5)
  end
  for _, t in ipairs(said) do if t:find("crosses ground", 1, true) then return true end end
  return false
end
expect(not judged(1), "a Human past Southshore's guards: fair")
expect(judged(2), "an Orc past them: ground of level 45")
travel.faction = "alliance"
expect(not judged(nil), "no race, travel.faction alliance: fair")
travel.faction = "horde"
expect(judged(nil), "no race, travel.faction horde: ground of level 45")
travel.faction = nil
expect(not judged(nil), "no race, no travel.faction: not judged, not guessed")
local told = 0
for _, t in ipairs(said) do if t:find("not judged", 1, true) then told = told + 1 end end
expect(told == 1, "and said once")
expect(travel.side({ race = 1 }) == "alliance" and travel.side({ race = 8 }) == "horde", "travel.side by race, for life.lua")
if bad > 0 then error("failed: " .. bad) end
