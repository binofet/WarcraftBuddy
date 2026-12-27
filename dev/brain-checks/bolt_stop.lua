-- bolt.lua: the tank's own stop is pressed on a cast that hurts and on one that takes one of us out
-- of the fight, and not on one immune for longer than the cast lasts (Arcanist Doan, the Library,
-- 2026-12-27 03:20:12: Polymorph on the healer, then Detonation inside his Arcane Bubble).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local FACTS = {
  [72] = { name = "Shield Bash", cast_time = 0, range = 5, cost = 100, effects = { 68, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } },
  [12809] = { name = "Concussion Blow", cast_time = 0, range = 5, cost = 150, effects = { 6, 0, 0 }, auras = { 12, 0, 0 }, targets = { 6, 0, 0 } },
  [8800] = { name = "Throw Dynamite", effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, prevention = 0 },
  [9435] = { name = "Detonation", effects = { 2, 0, 0 }, auras = { 0, 0, 0 } },
  [13323] = { name = "Polymorph", effects = { 6, 6, 0 }, auras = { 5, 56, 0 } },
  [8362] = { name = "Renew", effects = { 6, 0, 0 }, auras = { 8, 0, 0 } },
  [9438] = { name = "Arcane Bubble", effects = { 6, 6, 6 }, auras = { 39, 25, 39 } },
  [1] = { name = "Thick Hide", effects = { 6, 0, 0 }, auras = { 22, 0, 0 } },
}
local pressed, worn, watched
local BOOK = { { id = 72, name = "Shield Bash" } }
local function id_of(n) for id, f in pairs(FACTS) do if f.name == n then return id end end end
wb = setmetatable({ spellbook = function() return BOOK end, spell_count = function() return #BOOK end,
  spell = function(id) return FACTS[id] end, cooldown = function() return 0 end, auras = function() return worn end }, { __index = function() return function() end end })
local STUB = { camp = { known = id_of, press = function(_, n) pressed = n return true end },
  stoppable = { can = function(id) return FACTS[id].prevention ~= 0 end, pressed = function(_, u, id) watched = id end },
  menders = { about = function() return false end }, hold = { aura = function() end } }
function include(n) return STUB[n] end
memory = {}
local M = assert(loadfile(BRAINS .. "/dungeon/bolt.lua"))()
local function run(spell, left, auras)
  pressed, worn, watched = nil, auras, nil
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
expect(run(9435, 4.8) == "Shield Bash" and watched == 72, "an interrupt pressed: what becomes of it is watched", watched)
expect(run(8800, 1.4) == nil, "a cast no interrupt ends (Throw Dynamite): the interrupt kept", pressed)
BOOK = { { id = 72, name = "Shield Bash" }, { id = 12809, name = "Concussion Blow" } }
expect(run(8800, 1.4) == "Concussion Blow" and watched == nil, "with a stun: the stun, and nothing learned from it", pressed)
if bad > 0 then error("failed: " .. bad) end
