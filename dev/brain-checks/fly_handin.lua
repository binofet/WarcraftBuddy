-- A far hand-in that would be flown: taken up to 8,000 yd, and the ground
-- between not judged (world/quest.lua, round and way_passes).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, X = {}, 5700
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
wb = setmetatable({ log = function(t) said[#said + 1] = t end, quest = function() return { level = 15 } end, ground_levels = function() return 40, 45 end,
  path = function(x) return { points = { { 0, 0, 0 }, { x, 0, 0 } }, partial = false } end,
  quest_poi = function() return { { objective = -1, map = 0, x = X, y = 0, points = {} } } end,
  quest_givers = function() return { { entry = 1, kind = "creature", ender = true } } end,
  spawns = function() return { { map = 0, x = X, y = 0, z = 0 } } end }, { __index = function() return function() end end })
local quest, tv = include("quest"), include("travel")
tv.hot = function() return true end
local asks
local function try(x, flies)
  X, said, asks, memory = x, {}, 0, {}
  tv.flies = flies ~= nil and function() asks = asks + 1 return flies end or nil
  local walks = 0
  for t = 10, 209 do
    quest.round({ tick = t, map = 0, x = 0, y = 0, z = 0, level = 15, race = 3, class = 1, moving = true, move_remaining = 100, units = {}, objects = {}, party = {}, items = {}, errands = {},
      presses = {}, auras = {}, health = 100, max_health = 100, quests = { { id = 353, complete = true, objectives = {} } } }, function() walks = walks + 1 return "going" end)
  end
  return walks
end
memory = {}
local n = try(5700, true)
expect(n > 150 and has("hand-in trip begun"), "5,700 yd and flown: set out, though the ground between is over us", n .. " " .. tostring(said[#said]))
expect(asks <= 2, "asked once a minute at most", asks)
n = try(5700, false)
expect(n == 0 and asks <= 2, "5,700 yd and not flown: not", n .. ", " .. asks)
expect(try(5700, nil) == 0, "a travel.lua without flies: not, as before")
expect(try(8100, true) == 0, "over 8,000: not, flown or not")
n = try(3000, false)
expect(n == 0 and has("ground over us on the way"), "3,000 yd on foot: judged as before", n .. " " .. tostring(said[#said]))
expect(try(3000, true) > 150, "3,000 yd and flown: set out")
if bad > 0 then error(bad .. " wrong") end
