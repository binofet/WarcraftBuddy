-- A heal refused for line of sight, then a walk to the tank in which the
-- policy does not ask for heals: on arrival the refusal belongs to the place
-- it was pressed from, not to where we stand now. (Ragmir, Razorfen Downs, 26
-- Dec 2026 23:13:24: refused at 14 yards, walked to four; Inner Focus, and
-- then no spell on a tank at 493 of 2,135, who died four seconds later.)
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local NAMES = { "Flash Heal", "Heal", "Power Word: Shield" }
local log, sight, tick = {}, true, 1000
wb = setmetatable({ spell_count = function() return #NAMES end,
  spellbook = function() local t = {} for i, n in ipairs(NAMES) do t[i] = { id = i, name = n, level = 1 } end return t end,
  spell = function(i) return NAMES[i] and { name = NAMES[i], cost = 100, cost_percent = 0, power_type = 0, cast_time = i < 3 and 2 or 0, cooldown = 0, range_min = 0, range = 40, range_friend = 40, radius = 0,
    points = { i < 3 and 400 or 0, 0, 0 }, auras = { 0, 0, 0 }, effects = { i < 3 and 10 or 0, 0, 0 }, targets = { 0, 0, 0 } } end,
  cooldown = function() return 0 end, mounted = function() return false end, channeling = function() return nil end, sight = function() return sight end,
  auras = function() return {} end, cast = function(i) log[#log + 1] = NAMES[i] end, uses = function() return {} end, group = function() return {} end },
  { __index = function() return function() end end })
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local presses
local function support(x)
  log = {}
  include("class").support({ guid = "me", class = 5, tick = tick, time = tick / 4, level = 37, map = 129, health = 1500, max_health = 1500, power = 2500, max_power = 2700, power_type = 0,
    base_mana = 1000, x = x, y = 0, z = 0, facing = 0, moving = false, in_combat = true, move_remaining = 0, auras = {}, items = {}, presses = presses, free_slots = 5,
    units = { { guid = "tank", hostile = false, is_player = true, in_party = true, health = 493, max_health = 2135, distance = 14 - x, x = 14, y = 0, z = 0, bearing = 0, entry = 0, level = 37, power_type = 1, class = 1 },
      { guid = "foe", hostile = true, is_player = false, health = 900, max_health = 900, distance = 16 - x, x = 16, y = 0, z = 0, bearing = 0, target = "tank", entry = 0, level = 36 } } })
  return table.concat(log, ", ")
end
local function pressed_and_refused()
  inc, memory, presses, tick = {}, {}, {}, 1000
  local first = support(0)
  local id for i, n in ipairs(NAMES) do if n == first then id = i end end
  presses = { { spell = id, id = 1, stage = "failed", reason = 47, age = 1, target = "tank" } }
  return first
end
local first = pressed_and_refused()
expect(first ~= "", "a spell on the tank to begin with", first)
tick = 1016
local got = support(10)
expect(got == first, "ten yards on, support not asked meanwhile: the same spell at once", got)
pressed_and_refused()
tick = 1002
got = support(0)
expect(got == "", "refused and not moved: nothing more at the tank for now", got)
tick = 1006
got = support(1)
expect(got == "", "a step on: still nothing", got)
if bad > 0 then error("failed: " .. bad .. " wrong") end
