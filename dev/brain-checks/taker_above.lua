-- A hand-in whose way ends on another level under its taker is not walked to
-- (world/quest.lua, reaches_taker): quest 343 in Stormwind's keep.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local route, why, asks, said, poi = nil, nil, 0, {}, false
wb = setmetatable({ log = function(t) said[#said + 1] = t end, path = function(_, _, z) asks = asks + 1 return route, why end,
  quest = function() return { level = 15 } end,
  quest_poi = function() return poi and { { objective = -1, map = 0, x = -8336, y = 398, points = {} } } or {} end,
  quest_givers = function() return { { entry = 1440, kind = "creature", ender = true } } end,
  spawns = function() return { { map = 0, x = -8346, y = 384, z = 122 } } end }, { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local function obs(t) return { tick = t, map = 0, x = -8850, y = 650, z = 97, level = 15, moving = true, move_remaining = 500, units = {}, objects = {}, party = {}, items = {}, errands = {}, presses = {}, auras = {},
  health = 100, max_health = 100, quests = { { id = 343, complete = true, objectives = {} } } } end
local function fresh(by_poi)
  memory, asks, said, poi = {}, 0, {}, by_poi
  quest.round({ tick = 1, map = 0, x = 0, y = 0, z = 0, level = 15, units = {}, objects = {}, party = {}, items = {}, quests = {}, errands = {}, presses = {} }, function() return "going" end)
  memory.quest.givers = by_poi and {} or { [1440] = { name = "Taker", mark = "reward", map = 0, x = -8346, y = 384, z = 122 } }
end
local function walk(from, to) local n = 0 for t = from, to do quest.round(obs(t), function() n = n + 1 return "going" end) end return n end
local under = { partial = true, points = { { -8800, 700, 90 }, { -8346, 384, 59.5 } } }
route = under
fresh() local n = walk(10, 2400)
expect(n < 10 and #said == 1, "the way ends 62 yd below: not walked", n .. ", " .. #said)
expect(asks == 1, "and asked once", asks)
expect(walk(2401, 14000) == 0, "nor within the hour")
walk(14410, 14500)
expect(#said == 2 and walk(30000, 60000) == 0, "asked again after the hour, then four", #said)
fresh(true) n = walk(10, 2400)
expect(n < 10, "a place with no height: the taker's own is asked", n)
fresh() route, why = nil, "planning" walk(10, 100) local early = asks
route, why = under, nil n = walk(101, 2400)
expect(early > 1 and early < 14 and n < 10, "still planned: walked on, asked every eighth tick", early .. ", " .. n)
-- A gap travel.lua knows and crosses: walked. Not planned yet: asked again. None: rests.
local tv, had = include("travel"), include("travel").gap_to
local gap = { x = -8472, y = 416 }
tv.gap_to = function(_, place) return place.z == 122 and gap end
fresh() expect(walk(10, 200) > 180 and #said == 0, "a known gap on the way: walked", #said)
gap = nil tv.gap_to = function() return gap end
fresh() local waited = walk(10, 100)
gap = false n = walk(101, 2400)
expect(waited > 85 and n < 10, "the gap still planned: walked on, then, with none, not", waited .. ", " .. n)
tv.gap_to = had
-- Cut short by the gate: 68 yards off, on the taker's level.
route = { partial = true, points = { { -8414, 385, 122 } } }
fresh() expect(walk(10, 200) > 180, "cut short on its own level: walked")
route = { partial = true, points = { { -8600, 900, 60 } } }
fresh() expect(walk(10, 200) > 180, "cut short far off: walked")
route = { partial = false, points = { { -8346, 384, 122 } } }
fresh() expect(walk(10, 200) > 180, "a whole way: walked")
if bad > 0 then error(bad .. " wrong") end
