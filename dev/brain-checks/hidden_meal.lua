-- A rogue alone presses Stealth once it is eating (the first bite ends a Vanish
-- or a Stealth), and drops it when the meal is over (classes/rogue.lua, M.rest).
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { [1] = { name = "Stealth", auras = { 16, 0, 0 } }, [5] = { name = "Food", auras = { 84, 0, 0 } }, [6] = { name = "Well Fed", auras = { 84, 0, 0 } } }
local function scene(how)
  inc, memory = { bars = false }, { meal_hid = how.hid, errands = { resting = not how.over and { since = 90 } or nil } }
  local did = {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 1, name = "Stealth", level = 10 } } end,
    spell = function(i) local s = SPELLS[i] return s and { name = s.name, auras = s.auras, cost = 0, cost_percent = 0, power_type = 3, cooldown = 10, cast_time = 0, range = 0,
      range_friend = 0, range_min = 0, effects = { 6, 0, 0 }, points = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return how.cooling and 5 or 0 end, mounted = function() return false end, combo_points = function() return 0 end,
    auras = function() local t = {} for _, i in ipairs(how.auras or {}) do t[#t + 1] = { spell = i, harmful = false } end return t end,
    cancel_aura = function(i) did.cancel = i return i end, cast = function(i) did.cast = SPELLS[i].name return i end }, { __index = function() return none end })
  local o = { guid = "me", class = 4, tick = 100, time = 25, level = 42, health = (how.hp or 0.4) * 1000, max_health = 1000, power = 100, max_power = 100, moving = false,
              power_type = 3, base_mana = 0, x = 0, y = 0, z = 0, in_combat = how.combat or false, units = {}, items = {}, auras = {}, presses = {}, party = how.party or {} }
  include("class").rest(o)
  return did
end

expect(scene{ auras = { 5 } }.cast == "Stealth", "eating, in sight: Stealth")
expect(memory.meal_hid == true, "and it is remembered")
expect(scene{}.cast == nil, "not eating yet: the bite would end it, nothing")
expect(scene{ auras = { 5, 1 } }.cast == nil, "eating and hidden: nothing")
expect(scene{ auras = { 5 }, cooling = true }.cast == nil, "Stealth not ready: nothing")
expect(scene{ auras = { 6 } }.cast == nil, "a dish's lasting good is no meal")
expect(scene{ auras = { 5 }, party = { { guid = "friend", in_view = true } } }.cast == nil, "in company: in sight, so the others do not lose us")
expect(scene{ auras = { 5 }, combat = true }.cast == nil, "in a fight: nothing")
expect(scene{ auras = { 1 }, hp = 1, hid = true, over = true }.cancel == 1, "the meal over: Stealth dropped")
expect(memory.meal_hid == nil, "once")
expect(scene{ auras = { 1 }, hp = 1, over = true }.cancel == nil, "a Stealth of another purpose stays")
expect(scene{ auras = { 1 }, hp = 0.5, hid = true }.cancel == nil, "between two bites, still hurt: stays hidden")
expect(scene{ auras = { 5 }, hp = 0.96, over = true }.cast == nil, "the rest over, the food's aura still on: nothing")
expect(scene{ auras = { 5, 1 }, hp = 0.96, hid = true, over = true }.cancel == 1, "the same, hidden: Stealth dropped, not carried into the next walk")
if bad > 0 then error(bad .. " wrong") end
