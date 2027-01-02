-- The adviser's hook in class.lua, against a stand-in for the harness. Run by wb_selftest,
-- which gives include(name). Every check names what it holds.
memory = {}
local SPELLS = {
  [116] = { name = "Frostbolt", cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range = 30, range_friend = 0, range_min = 0 },
  [2136] = { name = "Fire Blast", cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range = 20, range_friend = 0, range_min = 0 },
  [12051] = { name = "Evocation", cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range = 0, range_friend = 0, range_min = 0 },
}
for _, f in pairs(SPELLS) do f.auras, f.effects, f.points, f.targets = {}, {}, {}, {} end
local casts, counts, advice, silent = {}, {}, nil, function() return nil end
wb = setmetatable({
  spell = function(id) return SPELLS[id] end,
  spell_count = function() return 3 end,
  spellbook = function() return { { id = 116, name = "Frostbolt", level = 4 }, { id = 2136, name = "Fire Blast", level = 6 },
                                  { id = 12051, name = "Evocation", level = 20 } } end,
  cooldown = function() return 0 end,
  auras = function() return {} end,
  mounted = function() return false end,
  cast = function(spell, guid, tag) casts[#casts + 1] = { spell = spell, guid = guid, tag = tag } end,
  advice = function() return advice end,
  advised = function(what) counts[what] = (counts[what] or 0) + 1 return true end,
}, { __index = function() return silent end })
local class = include("class")

local tick = 0
local function fight(given, press)
  tick, casts, advice = tick + 40, {}, given
  local enemy = { guid = "wolf", hostile = true, is_player = true, health = 50, max_health = 100, distance = 15, bearing = 0, moving = false, level = 20, auras = {} }
  local obs = { tick = tick, guid = "00000000000000me", class = 8, health = 90, max_health = 100, power = 500, max_power = 500, power_type = 0,
                base_mana = 100, level = 20, x = 0, y = 0, z = 0, moving = false, in_combat = true, units = { enemy }, items = {}, bar = {},
                auras = {}, party = {}, errands = {}, objects = {}, presses = { press } }
  class.fight(obs, enemy)
  return casts[1]
end
local function expect(what, ok) if not ok then error(what, 2) end end

local p = fight(nil)
expect("without advice the rotation presses", p and p.spell == 116 and not p.tag and counts.rotation == 1 and not counts.fell_back)
p = fight({ spell = 2136, target = "wolf", age_ticks = 1, confidence = 0.9 })
expect("fresh advice is pressed, once, and marked", p and p.spell == 2136 and p.guid == "wolf" and p.tag == 1 and #casts == 1 and counts.pressed == 1)
p = fight({ spell = 2136, target = "wolf", age_ticks = 4, confidence = 0.9 }, { spell = 2136, stage = "failed", reason = 85 })
expect("a refusal of an advised press is counted as one", counts.refused == 1 and not counts.rotation_refused)
expect("old advice is no advice", p and p.spell == 116 and not p.tag and counts.rotation == 2 and not counts.fell_back)
p = fight({ spell = 116, target = "gone", age_ticks = 1, confidence = 0.9 }, { spell = 116, stage = "failed", reason = 97 })
expect("a refusal of a rotation press is counted as one", counts.rotation_refused == 1)
expect("a target out of sight falls back", p and not p.tag and counts.fell_back == 1)
for _, id in ipairs({ 12051, 999 }) do
  p = fight({ spell = id, age_ticks = 1, confidence = 0.9 })
  expect("a spell with notes of its own, or unknown, falls back", not p or not p.tag)
end
expect("each of them counted", counts.fell_back == 3 and counts.pressed == 1)
-- A service that leads says when to wait; the rotation then presses nothing, and only while that answer is fresh.
local waits
wb.advice_waits = function() return waits end
waits = 1
p = fight(nil)
expect("the net says wait: the rotation presses nothing, and it is counted", p == nil and counts.waited == 1)
waits = 4
p = fight(nil)
expect("an old wait is no wait", p and p.spell == 116 and not p.tag and counts.waited == 1)
waits = nil
p = fight({ spell = 2136, target = "wolf", age_ticks = 1, confidence = 0.9 })
expect("a spell named after a wait is pressed", p and p.spell == 2136 and p.tag == 1)
wb.advice, wb.advised, wb.advice_waits = false, false, false
p = fight(nil)
expect("a build without the calls plays as before", p ~= nil)
