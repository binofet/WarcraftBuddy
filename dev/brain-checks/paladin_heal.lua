-- A paladin heals like the other healers (wsg, 22 Dec: it waited for 40% and
-- healed a fraction of what they did): a teammate at 70% gets Flash of Light,
-- at 50% Holy Light, at 30% the quick Flash of Light; at 95% nothing.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local N = { "Flash of Light", "Holy Light", "Seal of Righteousness", "Judgement of Light" }
local CT = { ["Flash of Light"] = 1.5, ["Holy Light"] = 2.5 }
local function heal(part, mana)
  inc, memory = { bars = false }, {}
  local pressed = {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #N end,
    spellbook = function() local t = {} for i, n in ipairs(N) do t[i] = { id = i, name = n, level = 20 } end return t end,
    spell = function(i) return N[i] and { name = N[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = CT[N[i]] or 0, range = 30,
                                          range_friend = 40, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end, combo_points = function() return 0 end,
    cast = function(i, g) pressed[#pressed + 1] = N[i] .. (g and g ~= "me" and " on " .. g or "") return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local mate = { guid = "mate", hostile = false, is_player = true, dead = false, health = part * 1000, max_health = 1000, distance = 15, x = 15, y = 0, z = 0, bearing = 0 }
  local o = { guid = "me", class = 2, tick = 100, time = 25, level = 27, health = 1000, max_health = 1000, power = (mana or 1) * 1000, max_power = 1000, power_type = 0,
              base_mana = 1000, x = 0, y = 0, z = 0, in_combat = true, moving = false, units = { mate }, items = {}, auras = {}, presses = {} }
  class.support(o)
  return pressed[1] or "nothing"
end
expect(heal(0.7) == "Flash of Light on mate", "a teammate at 70%: Flash of Light", heal(0.7))
expect(heal(0.5) == "Holy Light on mate", "at 50%: Holy Light", heal(0.5))
expect(heal(0.3) == "Flash of Light on mate", "at 30%: the quick Flash of Light", heal(0.3))
expect(heal(0.95) == "nothing", "at 95%: nothing", heal(0.95))
expect(heal(0.7, 0.3) == "nothing", "a scratch with mana low: kept for the worse ones", heal(0.7, 0.3))
if bad > 0 then error("failed: " .. bad) end
