-- Slice and Dice is pressed at the one who holds the combo points, never at ourselves, and not again while
-- it is on us (rogue.lua; aimed at ourselves it was refused 151 times of 151, 25 to 27 Dec 2026).
local inc = { bars = false }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local Z = { 0, 0, 0 }
local function fact(name, range, targets) return { name = name, effects = { 2, 6, 0 }, auras = Z, points = Z, targets = targets or { 6, 0, 0 }, triggers = Z, cost = 25, cost_percent = 0,
  power_type = 3, cooldown = 0, cast_time = 0, range = range, range_friend = range, range_min = 0, duration = 0 } end
local FACTS = { [1752] = fact("Sinister Strike", 5), [5171] = fact("Slice and Dice", 100, { 6, 1, 0 }) }
local FOE = "f1300010cf000092"
local function play(points, on, health, burn)
  local cast, tick = {}, 1000
  memory = {}
  for k in pairs(inc) do if k ~= "bars" then inc[k] = nil end end
  wb = setmetatable({ name = "Ragbol", kept = function() return {} end, keep = function() return true end, spell_count = function() return 2 end,
    spellbook = function() return { { id = 1752, name = "Sinister Strike", level = 1, passive = false }, { id = 5171, name = "Slice and Dice", level = 10, passive = false } } end,
    spell = function(i) return FACTS[i] end, cooldown = function() return 0 end, mounted = function() return false end, items = function() return {} end, sight = function() return true end,
    auras = function(g) return g == "me" and on and { { spell = 5171, remaining = 9, mine = true } } or {} end,
    combo_points = function() return points, FOE end,
    cast = function(i, g) cast[#cast + 1] = i .. "@" .. tostring(g) return true end }, { __index = function() return none end })
  local foe = { guid = FOE, entry = 4303, name = "Foe", kind = "creature", hostile = true, attackable = true, is_player = false, dead = false, health = health, max_health = 1000, x = 2, y = 0, z = 0,
                distance = 2, level = 36, unit_flags = 0x80000, casting_spell = 0, cast_remaining = 0, power = 0, max_power = 0, power_type = 1, target = "tank", in_combat = true }
  local o = { guid = "me", class = 4, tick = tick, time = tick / 4, level = 36, health = 1000, max_health = 1000, power = 100, max_power = 100, power_type = 3, base_mana = 0, x = 0, y = 0, z = 0, facing = 0,
              in_combat = true, moving = false, units = { foe }, party = {}, items = {}, auras = on and { { spell = 5171, remaining = 9 } } or {}, presses = {} }
  local class = include("class")
  if burn then class.burn(o, 20) end
  class.fight(o, foe)
  return table.concat(cast, " ")
end
local got = play(2, false, 1000)
expect(got == "5171@" .. FOE, "two points on a whole enemy: at the enemy", got)
got = play(2, true, 1000)
expect(got == "1752@" .. FOE, "it is on us already: the strike", got)
got = play(1, false, 1000)
expect(got == "1752@" .. FOE, "one point: the strike", got)
got = play(2, false, 500)
expect(got == "1752@" .. FOE, "the enemy at half: not worth it, the strike", got)
got = play(1, false, 500, true)
expect(got == "5171@" .. FOE, "a burn: with one point, at the enemy", got)
if bad > 0 then error(bad .. " wrong") end
