-- bolt.lua: the tank's own stop is pressed on a cast that hurts and on one that takes one of us out
-- of the fight, and not on one immune for longer than the cast lasts (Arcanist Doan, the Library,
-- 2026-12-27 03:20:12: Polymorph on the healer, then Detonation inside his Arcane Bubble).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local FACTS = {
  [72] = { name = "Shield Bash", cast_time = 0, range = 5, cost = 100, effects = { 68, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } },
  [9435] = { name = "Detonation", effects = { 2, 0, 0 }, auras = { 0, 0, 0 } },
  [13323] = { name = "Polymorph", effects = { 6, 6, 0 }, auras = { 5, 56, 0 } },
  [8362] = { name = "Renew", effects = { 6, 0, 0 }, auras = { 8, 0, 0 } },
  [9438] = { name = "Arcane Bubble", effects = { 6, 6, 6 }, auras = { 39, 25, 39 } },
  [1] = { name = "Thick Hide", effects = { 6, 0, 0 }, auras = { 22, 0, 0 } },
}
local pressed, worn
wb = setmetatable({ spellbook = function() return { { id = 72, name = "Shield Bash" } } end, spell_count = function() return 1 end,
  spell = function(id) return FACTS[id] end, cooldown = function() return 0 end, auras = function() return worn end }, { __index = function() return function() end end })
local STUB = { camp = { known = function() return 72 end, press = function(_, n) pressed = n return true end },
  menders = { about = function() return false end }, hold = { aura = function() end } }
function include(n) return STUB[n] end
memory = {}
local M = assert(loadfile(BRAINS .. "/dungeon/bolt.lua"))()
local function run(spell, left, auras)
  pressed, worn = nil, auras
  M.stop({ tick = 1, presses = {} }, { { guid = "d", name = "Doan", distance = 3, casting_spell = spell, cast_remaining = left } }, function() return false end, function() end)
  return pressed
end
expect(run(9435, 4.8) == "Shield Bash", "a cast that hurts: stopped, as before")
expect(run(13323, 1.4) == "Shield Bash", "one that takes the healer out: stopped", pressed)
expect(run(8362, 1.4) == nil, "one that does neither: left", pressed)
expect(run(9435, 4.8, { { spell = 9438, remaining = 7.9 } }) == nil, "immune longer than the cast lasts: kept", pressed)
expect(run(9435, 4.8, { { spell = 9438, remaining = 2 } }) == "Shield Bash", "immune for less: pressed", pressed)
expect(run(9435, 4.8, { { spell = 9438, remaining = -1 } }) == "Shield Bash", "an immunity without an end, school not known: pressed", pressed)
expect(run(9435, 4.8, { { spell = 1, remaining = 60 }, {} }) == "Shield Bash", "another effect on it: pressed", pressed)
if bad > 0 then error("failed: " .. bad) end
