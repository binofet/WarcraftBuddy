-- class.pet_away(true): no pet is called, revived, summoned or tamed until
-- class.pet_away(false); without it, as before.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function world(id, names)
  inc, memory = { bars = false }, {}
  local did, book, now = {}, {}, {}
  for i, n in ipairs(names) do book[i] = { id = 500 + i, name = n, level = 10 } end
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i - 500] and { name = names[i - 500], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_friend = 30, range_min = 0,
                                                    effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
    creature = function() return { type = 1, rank = 0, tameable = true } end, pet = function() return now.pet end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, map_kind = function() return "world" end,
    cast = function(i) did[#did + 1] = names[i - 500] return #did end, dismount = function() did[#did + 1] = "dismount" end,
  }, { __index = function() return none end })
  local class = include("class")
  local function o(t)
    return { guid = "me", class = id, map = 1, tick = t, time = t / 4, level = 30, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, base_mana = 500,
             x = 0, y = 0, z = 0, in_combat = false, moving = false, auras = {}, presses = {}, items = {}, party = {},
             units = { { guid = "crab", entry = 1, name = "crab", level = 28, hostile = true, dead = false, health = 100, max_health = 100, is_player = false, x = 15, y = 0, z = 0, distance = 15, bearing = 0 } } }
  end
  local function run(from, to, errand)
    local busy = 0
    for t = from, to do class.rest(o(t)) if errand and class.pet_errand(o(t)) then busy = busy + 1 end end
    local s = table.concat(did, ", ")
    for i = #did, 1, -1 do did[i] = nil end
    return s, busy
  end
  return class, run, now
end
local HUNTER, LOCK = { "Call Pet", "Revive Pet", "Tame Beast" }, { "Summon Imp", "Summon Voidwalker" }
local got, busy
do
  local class, run = world(3, HUNTER)
  got = run(1, 5)
  expect(got:find("Call Pet", 1, true), "a hunter without a pet: called, as before", got)
end
do
  local class, run = world(3, HUNTER)
  class.pet_away(true)
  got, busy = run(1, 300, true)
  expect(got == "" and busy == 0, "no pet now: not called, revived or tamed, and the errand is not busy", got .. " / " .. busy)
  class.pet_away(false)
  got = run(301, 305)
  expect(got:find("Call Pet", 1, true), "a pet again: called", got)
end
do
  local class, run = world(9, LOCK)
  class.pet_away(true)
  got = run(1, 100)
  expect(got == "", "a warlock, no pet now: no demon", got)
  class.pet_away(false)
  got = run(101, 105)
  expect(got:find("Summon", 1, true), "a pet again: summoned", got)
end
do
  local class, run = world(3, HUNTER)
  memory.pet_away = "x"
  got = run(1, 5)
  expect(got:find("Call Pet", 1, true), "memory of another shape: as before", got)
end
if bad > 0 then error("failed: " .. bad) end
