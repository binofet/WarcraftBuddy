-- The spores a mushroom of Hungarfen's leaves are ground, no creature: known by
-- the mushroom's own cast, stepped out of, and walked over by nobody while they
-- lie. Places and times from the recording of 2026-12-26 21:04:47 to 21:04:57.
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
memory = {}
local MUSHROOM = "f1300046460000e7"
local cast = nil
wb = { log = function() end, auras = function() return {} end, stop = function() end,
       casts = function(guid) return guid == MUSHROOM and cast and { cast } or {} end,
       spell = function(id) return id == 34168 and { name = "Spore Cloud", duration = 20 } or nil end }
local here = include("instances").instances.ubog
local mines = include("mines")
local function look(time, x, y)
  local obs = { time = time, tick = time * 4, map = 546, x = x, y = y, z = 35, health = 5491, power_type = 0, moving = false, objects = {}, party = {},
                units = { { guid = MUSHROOM, entry = 17990, name = "Underbog Mushroom", hostile = true, dead = false, is_player = false, health = 1, max_health = 1,
                            x = -102.4, y = -370.2, z = 36, distance = math.sqrt((x + 102.4) ^ 2 + (y + 370.2) ^ 2), unit_flags = 0, moving = false } } }
  mines.note(obs, here)
  return obs, mines.laid(obs, {})
end

local _, laid = look(100, -99.3, -358.1)
expect(#laid == 0, "a mushroom that has not burst leaves nothing", #laid)
expect(mines.over(-104.2, -368.6) == nil, "and no walk is held for it")

cast = { spell = 34168, went = false, ago = 0 }
_, laid = look(101, -99.3, -358.1)
expect(#laid == 0, "a cast only begun lays nothing", #laid)

cast = { spell = 34168, went = true, ago = 0.2 }
_, laid = look(102, -99.3, -358.1)
expect(#laid == 1 and laid[1].name == "Spore Cloud" and laid[1].x == -102.4, "burst: spores lie where it stands", #laid)
expect(mines.over(-104.2, -368.6) ~= nil, "the walk to the dead boss leads through them", "free")
expect(mines.over(-92, -350) == nil, "a walk away from them is free")

cast = { spell = 34168, went = true, ago = 1.2 }
_, laid = look(103, -99.3, -358.1)
expect(#laid == 1, "the same cast seen again is the same cloud", #laid)
_, laid = look(103, -99.6, -365.1)
expect(#laid == 1 and laid[1].distance < 10, "one who stands in them is told how near", laid[1] and laid[1].distance)

cast = nil
_, laid = look(120, -99.3, -358.1)
expect(#laid == 1, "eighteen seconds on they still lie", #laid)
for t = 122, 127 do _, laid = look(t, -99.3, -358.1) end
expect(#laid == 0, "after their twenty seconds they are gone", #laid)
expect(mines.over(-104.2, -368.6) == nil, "and the way is free again")
print(bad == 0 and "spore_clouds: all right" or "spore_clouds: " .. bad .. " wrong")
if bad > 0 then error("spore_clouds") end
