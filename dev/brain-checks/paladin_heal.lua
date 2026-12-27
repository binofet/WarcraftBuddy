-- A paladin heals like the other healers (wsg, 22 Dec: it waited for 40% and
-- healed a fraction of what they did): a teammate at 70% gets Flash of Light,
-- at 50% Holy Light, at 30% the quick Flash of Light; at 95% nothing.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local N = { "Flash of Light", "Holy Light", "Seal of Righteousness", "Judgement of Light", "Blessing of Might", "Battle Shout", "Cleanse", "Judgement of Wisdom" }
local DISEASE = 99         -- slows, and a cleanse takes it off
local CT = { ["Flash of Light"] = 1.5, ["Holy Light"] = 2.5 }
local function heal(part, mana, mine, how, sick)
  inc, memory = { bars = false }, {}
  local pressed = {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #N end,
    spellbook = function() local t = {} for i, n in ipairs(N) do t[i] = { id = i, name = n, level = 20 } end return t end,
    spell = function(i) if i == DISEASE then return { name = "Plague", dispel = 3, mechanic = 0, auras = { 33, 0, 0 }, effects = { 6, 0, 0 } } end return N[i] and { name = N[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = CT[N[i]] or 0, range = 30,
                                          range_friend = 40, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, auras = function(g) local t = {} if sick and g == sick then t[1] = { spell = DISEASE, harmful = true } end for i, n in ipairs(g == "me" and mine or {}) do for id, m in ipairs(N) do if m == n then t[#t + 1] = { spell = id } end end end return t end,
    combo_points = function() return 0 end,
    cast = function(i, g) pressed[#pressed + 1] = N[i] .. (g and g ~= "me" and " on " .. g or "") return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local mate = { guid = "mate", hostile = false, is_player = true, dead = false, health = part * 1000, max_health = 1000, distance = 15, x = 15, y = 0, z = 0, bearing = 0 }
  local o = { guid = "me", class = 2, tick = 100, time = 25, level = 27, health = 1000, max_health = 1000, power = (mana or 1) * 1000, max_power = 1000, power_type = 0,
              base_mana = 1000, x = 0, y = 0, z = 0, in_combat = true, moving = false, units = { mate }, items = {}, auras = {}, presses = {} }
  if how == "rest" then o.in_combat = false class.rest(o) else class.support(o) end
  return pressed[1] or "nothing"
end
expect(heal(0.7) == "Flash of Light on mate", "a teammate at 70%: Flash of Light", heal(0.7))
expect(heal(0.5) == "Holy Light on mate", "at 50%: Holy Light", heal(0.5))
expect(heal(0.3) == "Flash of Light on mate", "at 30%: the quick Flash of Light", heal(0.3))
expect(heal(0.95) == "nothing", "at 95%: nothing", heal(0.95))
expect(heal(0.7, 0.3) == "nothing", "a scratch with mana low: kept for the worse ones", heal(0.7, 0.3))
-- Stratholme, 27 Dec: the tank at 42, 25 and 21%, cleansed twice and an enemy judged, no heal for 4.8 seconds.
expect(heal(0.25, 1, nil, nil, "mate") == "Flash of Light on mate", "at 25% and diseased: healed first", heal(0.25, 1, nil, nil, "mate"))
expect(heal(0.25, 1, nil, nil, "me") == "Flash of Light on mate", "at 25%, we diseased: healed first", heal(0.25, 1, nil, nil, "me"))
expect(heal(0.42, 1, nil, nil, "mate") == "Cleanse on mate", "at 42% and diseased: cleansed first, as before", heal(0.42, 1, nil, nil, "mate"))
expect(heal(0.95, 1, nil, nil, "mate") == "Cleanse on mate", "whole and diseased: cleansed", heal(0.95, 1, nil, nil, "mate"))
-- The rotation's own turn, between two looks of support.
local function strike(part)
  heal(1)
  local got = {}
  local mate = { guid = "mate", hostile = false }
  local c = setmetatable({ obs = { guid = "me", units = {}, in_combat = true, level = 60 }, hp = 1, mana = 1, dist = 4,
    enemy = { guid = "foe", health = 900, max_health = 1000, hostile = true, level = 60 },
    known = function() return true end, has = function() return false end, buff = function() return false end, enemies = function() return 1 end,
    interrupt = function() return false end, ready = function() return true end, pressed_by_melee = function() return nil end,
    hurt = function(below) return part < below and mate or nil end,
    cast = function(name, who) got[#got + 1] = name .. (who == mate and " on mate" or "") return name ~= "Avenging Wrath" end }, { __index = function() return function() return false end end })
  include("classes/paladin").fight(c)
  return got[#got] or "nothing"
end
expect(strike(0.21) == "Flash of Light on mate", "in the rotation, a teammate at 21%: healed, nobody judged", strike(0.21))
expect(strike(0.8) == "Judgement of Wisdom", "nobody low: the Judgement", strike(0.8))
local function might(auras)
  local got = heal(1, 1, auras, "rest")
  return got
end
expect(might({ "Seal of Righteousness" }) == "Blessing of Might", "at rest, sealed: Blessing of Might", might({ "Seal of Righteousness" }))
expect(might({ "Seal of Righteousness", "Battle Shout" }) == "nothing", "with a warrior's Battle Shout on us: no Might to bounce off it",
       might({ "Seal of Righteousness", "Battle Shout" }))
if bad > 0 then error("failed: " .. bad) end
