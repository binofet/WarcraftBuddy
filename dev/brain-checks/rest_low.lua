-- A rest begins away from a creature far below us too, when we stand where it
-- notices us: 20 yards less one a level, never under 5 (26 Dec: a level 42
-- ate two yards from a Shadowforge Digger of 35 and was dead 17 s later).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
local moved
memory = {}
wb = setmetatable({ log = function() end, name = "Tolsyn", move_to = function(x) moved = x return true end, spell = function() return nil end },
  { __index = function() return function() end end })
local errands = include("errands")
include("class").rest = function() return false end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Where the rest sends a level 42 with one creature of `level` at `at` yards: x, or nil.
local function rest(level, at, dead)
  memory, moved = {}, nil
  errands.rest({ map = 0, x = 0, y = 0, z = 50, tick = 10, guid = "0000000000001234", level = 42, class = 4, health = 32, max_health = 100, power = 100, max_power = 100, power_type = 3,
    units = { { guid = "foe", hostile = true, dead = dead or false, is_player = false, entry = 1, name = "Digger", level = level, health = 100, x = at, y = 0, z = 50, distance = at } },
    objects = {}, auras = {}, quests = {}, errands = {}, presses = {}, money = 500, free_slots = 5, items = {} })
  return moved
end

expect((rest(35, 2) or 0) < -40, "seven levels below, two yards off: away", rest(35, 2))
expect((rest(35, 12.9) or 0) < 0, "seven below notices at 13 yards: away at 12.9", rest(35, 12.9))
expect(rest(35, 13.1) == nil, "and not at 13.1", rest(35, 13.1))
expect((rest(5, 4.9) or 0) < 0 and rest(5, 5.1) == nil, "far below us: five yards", rest(5, 5.1))
expect((rest(38, 34) or 0) < 0 and rest(38, 36) == nil, "four levels below or nearer: 35 yards, as before", rest(38, 36))
expect(rest(35, 2, true) == nil, "a dead one: no", rest(35, 2, true))
if bad > 0 then error(bad .. " wrong") end
