-- A warrior tanking for a group (in Defensive Stance, a groupmate in sight):
-- no stance changes, and what has gone for somebody else is taunted back, or
-- shouted and clapped at when Taunt is spent (dga Stockade, 23 Dec: two
-- Taunts and no Demoralizing Shout in 120 presses; a pull of five went for
-- the healer). An enemy on another tank is left to it.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local STANCE = 9101
local AURAS = { [STANCE] = "Defensive Stance" }
local ALL = { ["Taunt"] = { 30 }, ["Challenging Shout"] = { 0 }, ["Thunder Clap"] = { 0 }, ["Demoralizing Shout"] = { 0 },
              ["Sunder Armor"] = { 5 }, ["Battle Stance"] = { 0 }, ["Defensive Stance"] = { 0 }, ["Charge"] = { 25, 8 } }

-- how: spells (names known), foes ({ distance, target, bearing }), grouped, stance, rest, moving
local function scene(how)
  inc, memory = { bars = false }, {}
  local spells = {}
  for _, n in ipairs(how.spells) do spells[n] = ALL[n] end
  local names, book, pressed = {}, {}, {}
  local id = 100
  for name in pairs(spells) do id = id + 1; names[id] = name; book[#book + 1] = { id = id, name = name, level = 10 } end
  local none = function() return nil end
  local on = { ["00000000000003A0"] = how.stance == false and {} or { STANCE }, ["00000000000003A2"] = { STANCE } }
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      if AURAS[i] then return { name = AURAS[i], cost = 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = 0, range_friend = 0,
                                range_min = 0, effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end
      local f = names[i] and spells[names[i]]
      return f and { name = names[i], cost = 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = f[1], range_friend = f[1],
                     range_min = f[2] or 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return 0 end,
    auras = function(guid)
      local out = {}
      for _, s in ipairs(on[guid] or {}) do out[#out + 1] = { spell = s, harmful = false } end
      return out
    end,
    pet = function() return nil end, item = function() return nil end,
    cast = function(i) pressed[#pressed + 1] = names[i] return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local units = {}
  for i, f in ipairs(how.foes or {}) do
    units[i] = { guid = "foe" .. i, hostile = true, dead = false, health = 1000, max_health = 1000, x = f[1], y = 0, z = 0, distance = f[1], bearing = f[3] or 0,
                 moving = false, target = f[2], targeting_me = f[2] == "00000000000003A0", is_player = false, entry = 500 + i, level = 25, unit_flags = 0x80000 }
  end
  local party = how.grouped == false and {} or { { name = "Degmir", guid = "00000000000003A1", in_view = true, online = true, dead = false, distance = 15 } }
  local o = { guid = "00000000000003A0", class = 1, tick = 100, time = 25, level = 25, health = 900, max_health = 1000, power = 300, max_power = 1000, moving = how.moving or false,
              power_type = 1, base_mana = 0, x = 0, y = 0, z = 0, in_combat = not how.rest, units = units, items = {}, auras = {}, presses = {}, party = party,
              attack_target = units[1] and units[1].guid, attacking = true }
  if how.rest then class.rest(o) else class.fight(o, units[1]) end
  return table.concat(pressed, ",")
end

local p
p = scene{ spells = { "Taunt", "Sunder Armor", "Demoralizing Shout" }, foes = { { 3, "00000000000003A0" }, { 20, "00000000000003A1" } } }
expect(p == "Taunt", "one on the healer 20 yd off: Taunt", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 20, "00000000000003A2" } } }
expect(p == "Sunder Armor", "one on another tank: left to it", p)
p = scene{ spells = { "Challenging Shout", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 6, "00000000000003A1" }, { 7, "00000000000003A1" } } }
expect(p == "Challenging Shout", "no Taunt, two on the healer close by: Challenging Shout", p)
p = scene{ spells = { "Thunder Clap", "Demoralizing Shout", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 6, "00000000000003A1" } } }
expect(p == "Thunder Clap", "no Taunt, one astray at 6 yd, two near: Thunder Clap", p)
p = scene{ spells = { "Demoralizing Shout", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 9, "00000000000003A1" } } }
expect(p == "Demoralizing Shout", "no Taunt or Clap, one astray at 9 yd: Demoralizing Shout", p)
p = scene{ spells = { "Taunt", "Sunder Armor", "Battle Stance", "Charge" }, foes = { { 3, "00000000000003A0" } } }
expect(p == "Sunder Armor", "all on us: Sunder Armor, no stance change", p)
p = scene{ spells = { "Taunt", "Sunder Armor", "Battle Stance", "Charge" }, foes = { { 15, "0000000000000000" } } }
expect(p == "", "a fresh one 15 yd off: no Charge, no Battle Stance", p)
p = scene{ spells = { "Battle Stance" }, rest = true }
expect(p == "", "between fights in a group: the stance kept", p)
p = scene{ spells = { "Battle Stance" }, rest = true, grouped = false }
expect(p == "Battle Stance", "between fights alone: back to Battle Stance", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 20, "00000000000003A1" } }, grouped = false }
expect(p ~= "Taunt", "alone in Defensive Stance: no tanking", p)

-- The healer stands behind the tank, and so does what has gone for her. Taunt
-- needs no facing: pressed on the move, and standing without a turn first
-- (dga run 11, 23 Dec: 7 tank stories, Taunt in none, 10 s with nothing pressed).
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 12, "00000000000003A1", 3.0 } }, moving = true }
expect(p == "Taunt", "one on the healer behind us, on the move: Taunt", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 12, "00000000000003A1", 3.0 } } }
expect(p == "Taunt", "one on the healer behind us, standing: Taunt, no turn first", p)
p = scene{ spells = { "Sunder Armor" }, foes = { { 3, "00000000000003A0", 3.0 } }, moving = true }
expect(p == "", "Sunder Armor at one behind us on the move: still not pressed", p)

if bad > 0 then error(bad .. " wrong") end
