-- Advice is taken only in reach: closing on something out of reach, the walk
-- comes first, as for the rotation. In reach, the advised press goes out
-- tagged 1. At somebody out of sight it is masked: the rotation chooses.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local NAMES = { [116] = "Frostbolt" }
local function run(distance, blind)
  inc, memory = {}, {}
  local got = { approach = 0, pressed = 0, tagged = 0, fell_back = 0, masked = 0 }
  local none = function() return true end
  wb = setmetatable({
    spell_count = function() return 1 end,
    spellbook = function() return { { id = 116, name = "Frostbolt", level = 4 } } end,
    spell = function(i) return NAMES[i] and { name = NAMES[i], cost = 25, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
                                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end,
    auras = function() return {} end, channeling = function() return false end,
    advice = function() return { spell = 116, target = "foe", age_ticks = 0, confidence = 0.9 } end,
    advised = function(what) if got[what] then got[what] = got[what] + 1 end return true end,
    sight = function() return not blind end,
    approach = function() got.approach = got.approach + 1 return true end,
    cast = function(id, guid, tag) if tag == 1 then got.tagged = got.tagged + 1 end return true end }, { __index = function() return none end })
  local class = include("class")
  local e = { guid = "foe", hostile = true, dead = false, health = 900, max_health = 900, x = distance, y = 0, z = 0, distance = distance, bearing = 0,
              targeting_me = false, is_player = true }
  class.fight({ guid = "me", class = 8, tick = 10, time = 2.5, level = 26, health = 900, max_health = 900, power = 900, max_power = 1000, power_type = 0, base_mana = 500,
                x = 0, y = 0, z = 0, in_combat = true, moving = false, units = { e }, items = {}, auras = {}, presses = {} }, e)
  return got
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local far = run(28)   -- in Frostbolt's 30 yards, out of the 26 a mage closes to
expect(far.approach == 1, "28 yards: walks in", far.approach)
expect(far.tagged == 0 and far.pressed == 0, "28 yards: no advised press", far.tagged)
local near = run(15)
expect(near.approach == 0, "15 yards: no walk", near.approach)
expect(near.tagged == 1 and near.pressed == 1, "15 yards: the advised Frostbolt, tagged", near.tagged)
local hidden = run(15, true)
expect(hidden.tagged == 0 and hidden.masked == 1, "15 yards out of sight: masked, no advised press", hidden.tagged .. " " .. hidden.masked)
if bad > 0 then error("failed: " .. bad) end
