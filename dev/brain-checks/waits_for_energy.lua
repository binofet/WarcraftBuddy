-- One that fights in arm's reach and presses nothing for a while waits for its energy or rage: the class goes on
-- fighting (life.lua, engage). It was set aside for twelve seconds after three without a press, and struck no more.
-- A caster that presses nothing still swings its weapon, and so does everyone with a broken one.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/classes/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local NAMES = { [1758] = "Sinister Strike", [133] = "Fireball" }
local COST = { [1758] = 45, [133] = 30 }
local book, struck = {}, {}
local now, energy, press = 0, 100, { id = 1, spell = 6603, stage = "launched" }
memory = {}
wb = setmetatable({ name = "Kissyn", log = function() end, creature = function() return { rank = 0, type = 7 } end,
  spells = function() return book end, spellbook = function() return book end, auras = function() return {} end,
  cooldown = function() return 0 end, combo_points = function() return 0 end,
  spell = function(i)
    if not NAMES[i] then return nil end
    return { id = i, name = NAMES[i], rank = 1, level = 1, cost = COST[i], cost_percent = 0, power_type = i == 133 and 0 or 3, range = i == 133 and 35 or 5, range_min = 0,
             range_friend = 0, cast_time = 0, cooldown = 0, duration = 0, school = i == 133 and 4 or 1, mechanic = 0, gcd = 1, auras = { 0, 0, 0 }, effects = { 2, 0, 0 } }
  end,
  cast = function(id)
    struck[#struck + 1] = now
    energy = energy - COST[id]
    press = { id = press.id + 1, spell = id, stage = "launched" }
    return true
  end }, { __index = function() return function() end end })
local life, class = include("life"), include("class")

-- A fight of 40 seconds against one foe, four ticks a second; `gain` of power comes each tick.
local function fight(cls, power_type, gain)
  struck, energy = {}, 100
  for _ = 1, 160 do
    now = now + 1
    energy = math.min(100, energy + gain)
    local foe = { guid = "F", entry = 5, name = "one", level = 20, x = 2, y = 0, z = 0, distance = 2.2, bearing = 0, hostile = true, dead = false, targeting_me = true,
                  health = 2000 - now % 1000, max_health = 2000, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, power = 0, max_power = 0 }
    life.engage({ tick = now, time = now / 4, map = 1, x = 0, y = 0, z = 0, level = 23, race = 5, class = cls, units = { foe }, objects = {}, quests = {}, party = {}, auras = {},
                  items = {}, bar = {}, health = 900, max_health = 1000, power = energy, max_power = 100, power_type = power_type, base_mana = 100, in_combat = true, moving = false,
                  attacking = true, attack_target = "F", guid = "me", errands = {}, presses = { press } }, foe)
  end
  local longest = 0
  for i = 2, #struck do longest = math.max(longest, struck[i] - struck[i - 1]) end
  return #struck, longest / 4
end

book = { { id = 1758, name = "Sinister Strike", rank = 1, level = 1, passive = false } }
local n, longest = fight(4, 3, 2.5)
expect(n >= 9, "a rogue strikes as often as its energy allows: 40 s bring 400, a strike costs 45", n .. " strikes")
expect(longest > 3 and longest <= 5, "and never waits longer than for 45 energy", longest .. " s")
memory.errands = { broken = true }
n = fight(4, 3, 2.5)
expect(n == 0, "with a broken weapon it only swings, as before", n .. " strikes")
memory = {}
book = { { id = 133, name = "Fireball", rank = 1, level = 1, passive = false } }
local swung = 0
class.fight = function() return true end   -- a caster with nothing to press
class.at_hand = function() return false end
wb.attack = function() swung = swung + 1 end
for t = 1, 20 do
  now = now + 1
  life.engage({ tick = now, map = 1, x = 0, y = 0, z = 0, level = 5, race = 5, class = 8, units = {}, objects = {}, quests = {}, party = {}, auras = {}, items = {}, health = 90, max_health = 100,
                power = 0, max_power = 100, power_type = 0, in_combat = true, moving = false, guid = "me", errands = {}, presses = { press } },
              { guid = "G", entry = 5, name = "two", level = 5, x = 2, y = 0, z = 0, distance = 2.2, bearing = 0, hostile = true, dead = false, targeting_me = true, health = 9, max_health = 40,
                unit_flags = 0, npc_flags = 0 })
end
expect(swung > 0, "a caster with nothing to press swings after three seconds, as before", swung)
if bad > 0 then error(bad .. " wrong") end
