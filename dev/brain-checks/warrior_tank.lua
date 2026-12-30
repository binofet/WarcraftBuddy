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
local AURAS = { [STANCE] = "Defensive Stance", [9102] = "Demoralizing Shout", [9103] = "Polymorph" }
local ALL = { ["Taunt"] = { 30 }, ["Challenging Shout"] = { 0 }, ["Thunder Clap"] = { 0 }, ["Demoralizing Shout"] = { 0 },
              ["Sunder Armor"] = { 5 }, ["Cleave"] = { 5 }, ["Heroic Strike"] = { 5 }, ["Battle Stance"] = { 0 }, ["Defensive Stance"] = { 0 }, ["Charge"] = { 25, 8 },
              ["Retaliation"] = { 0 }, ["Overpower"] = { 5 }, ["Revenge"] = { 5 }, ["Intimidating Shout"] = { 8 }, ["Rend"] = { 5 }, ["Battle Shout"] = { 0 } }

-- how: spells (names known), foes ({ distance, target, bearing }), grouped, stance, rest, moving,
-- unseen (the group is there but out of sight), health, combo (someone dodged),
-- presses ({ name, stage, age, reason }: the newest first, whoever pressed them), memory,
-- costs and cools (by name), on (auras by the foe's number), shy (names refused a moment ago)
local function scene(how)
  inc, memory = { bars = false }, how.memory or {}
  local spells = {}
  for _, n in ipairs(how.spells) do spells[n] = ALL[n] end
  local names, book, pressed = {}, {}, {}
  local id = 100
  for name in pairs(spells) do id = id + 1; names[id] = name; book[#book + 1] = { id = id, name = name, level = 10 } end
  local none = function() return nil end
  local on = { ["00000000000003A0"] = how.stance == false and {} or { STANCE }, ["00000000000003A2"] = { STANCE } }
  for i, list in pairs(how.on or {}) do on["foe" .. i] = list end
  for i, n in pairs(names) do
    if (how.shy or {})[n] then memory.shy = memory.shy or {} memory.shy[i] = { at = 100, wait = 8 } end
  end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      if AURAS[i] then return { name = AURAS[i], cost = 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = 0, range_friend = 0,
                                range_min = 0, effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end
      local f = names[i] and spells[names[i]]
      return f and { name = names[i], cost = (how.costs or {})[names[i]] or 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = f[1], range_friend = f[1],
                     range_min = f[2] or 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function(i) return (how.cools or {})[names[i]] or 0 end, mounted = function() return false end, combo_points = function() return how.combo or 0 end,
    auras = function(guid)
      local out = {}
      for _, s in ipairs(on[guid] or {}) do out[#out + 1] = { spell = s, harmful = false } end
      return out
    end,
    threat = function(guid) local f = (how.foes or {})[tonumber(string.match(guid, "%d+$"))] return f and f[4] and { holder = f[4], age = 1 } or nil end,
    pet = function() return nil end, item = function() return nil end,
    cast = function(i) pressed[#pressed + 1] = names[i] return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local ids = {}
  for i, n in pairs(names) do ids[n] = i end
  if how.laid then memory.repeating = ids[how.laid] end   -- as c.cast leaves it
  local presses = {}
  for i, q in ipairs(how.presses or {}) do
    presses[i] = { id = 900 + i, spell = ids[q[1]], stage = q[2], age = q[3], reason = q[4] }
  end
  local units = {}
  for i, f in ipairs(how.foes or {}) do
    units[i] = { guid = "foe" .. i, hostile = true, dead = false, health = 1000, max_health = 1000, x = f[1], y = 0, z = 0, distance = f[1], bearing = f[3] or 0,
                 moving = false, target = f[2], targeting_me = f[2] == "00000000000003A0", is_player = false, entry = 500 + i, level = 25, unit_flags = 0x80000 }
  end
  local party = how.grouped == false and {} or { { name = "Degmir", guid = "00000000000003A1", in_view = not how.unseen, online = true, dead = false, distance = 15 } }
  local o = { guid = "00000000000003A0", class = 1, tick = 100, time = 25, level = 25, health = how.health or 900, max_health = 1000, power = how.power or 300, max_power = 1000, moving = how.moving or false,
              power_type = 1, base_mana = 0, x = 0, y = 0, z = 0, in_combat = not how.rest, units = units, items = {}, auras = {}, presses = presses, party = party,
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

-- For the length of a cast an enemy turns to whom the spell is for and stays ours by the server's threat list
-- (25 to 27 Dec 2026: 613 of 615 wasted Taunts went at such a one).
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A1", 0, "00000000000003a0" } } }
expect(p == "Sunder Armor", "it looks at the healer and the list holds us: no Taunt", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A1", 0, "00000000000003A0" }, { 20, "00000000000003A1", 0, "00000000000003A1" } } }
expect(p == "Taunt", "beside such a one another that holds to the healer: Taunt", p)
p = scene{ spells = { "Challenging Shout", "Sunder Armor" }, foes = { { 3, "00000000000003A1", 0, "00000000000003A0" }, { 6, "00000000000003A1", 0, "00000000000003A0" } } }
expect(p == "Sunder Armor", "two such: no Challenging Shout", p)

-- The healer stands behind the tank, and so does what has gone for her. Taunt
-- needs no facing: pressed on the move, and standing without a turn first
-- (dga run 11, 23 Dec: 7 tank stories, Taunt in none, 10 s with nothing pressed).
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 12, "00000000000003A1", 3.0 } }, moving = true }
expect(p == "Taunt", "one on the healer behind us, on the move: Taunt", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 12, "00000000000003A1", 3.0 } } }
expect(p == "Taunt", "one on the healer behind us, standing: Taunt, no turn first", p)
p = scene{ spells = { "Sunder Armor" }, foes = { { 3, "00000000000003A0", 3.0 } }, moving = true }
expect(p == "", "Sunder Armor at one behind us on the move: still not pressed", p)

-- Taunt spent by any press the server took, the party's walk-taunt included
-- (dgh SFK, 24 Dec: three "not ready" refusals in 30 s while the cooldown
-- read 0): what is astray gets the shout and the claps instead.
local HEALER2 = { { 3, "00000000000003A0" }, { 20, "00000000000003A1" } }
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = HEALER2, presses = { { "Taunt", "launched", 3 } } }
expect(p == "Sunder Armor", "Taunt landed 3 s ago (the party's): no Taunt", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = HEALER2, presses = { { "Taunt", "launched", 9 } } }
expect(p == "Taunt", "Taunt landed 9 s ago: Taunt", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = HEALER2, presses = { { "Taunt", "sent", 0 } } }
expect(not p:find("Taunt"), "a Taunt on its way: not another", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = HEALER2, presses = { { "Taunt", "failed", 1, 67 } } }
expect(p == "Sunder Armor", "Taunt refused not ready 1 s ago: not again yet", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = HEALER2, presses = { { "Taunt", "failed", 3, 67 } } }
expect(p == "Taunt", "Taunt refused not ready 3 s ago: again", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = HEALER2, memory = { taunt_at = 90 } }
expect(p == "Sunder Armor", "a landed Taunt remembered from 2.5 s ago, gone from the presses: no Taunt", p)
p = scene{ spells = { "Taunt", "Sunder Armor" }, foes = HEALER2, memory = { taunt_at = "old" } }
expect(p == "Taunt", "an odd taunt_at in memory: ignored", p)
p = scene{ spells = { "Taunt", "Challenging Shout", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 6, "00000000000003A1" }, { 7, "00000000000003A1" } },
           presses = { { "Taunt", "launched", 2 } } }
expect(p == "Challenging Shout", "Taunt spent, two on the healer close by: Challenging Shout", p)

-- Cleave and Heroic Strike wait for the next swing; laid again before it, the
-- first is cut (dg5a, 25 Dec: 26 Cleaves cut, one landed). One a swing.
local TWO, ONE = { { 3, "00000000000003A0" }, { 4, "00000000000003A0" } }, { { 3, "00000000000003A0" } }
local BOTH = { "Cleave", "Heroic Strike" }
p = scene{ spells = BOTH, foes = TWO, power = 500 }
expect(p == "Cleave", "50 rage, two near: Cleave", p)
p = scene{ spells = BOTH, foes = ONE, power = 500 }
expect(p == "Heroic Strike", "50 rage, one near: Heroic Strike", p)
for _, stage in ipairs({ "sent", "started" }) do
  p = scene{ spells = BOTH, foes = TWO, power = 500, laid = "Cleave", presses = { { "Cleave", stage, 0.25 } } }
  expect(p == "", "a Cleave " .. stage .. " and waiting for the swing: neither it nor Heroic Strike", p)
end
p = scene{ spells = { "Cleave", "Sunder Armor" }, foes = TWO, power = 500, laid = "Cleave", presses = { { "Cleave", "sent", 0.25 } } }
expect(p == "Sunder Armor", "a Cleave waiting: the other blows go on", p)
p = scene{ spells = BOTH, foes = TWO, power = 500, laid = "Cleave", presses = { { "Cleave", "launched", 0.25 } } }
expect(p == "Cleave", "the last one landed: the next is laid at once", p)
p = scene{ spells = BOTH, foes = TWO, power = 500, laid = "Cleave", presses = { { "Cleave", "failed", 0.25, 12 } } }
expect(p == "Cleave", "the last one refused: laid again", p)
p = scene{ spells = BOTH, foes = TWO, power = 500, laid = "Cleave", presses = { { "Cleave", "sent", 5 } } }
expect(p == "Cleave", "one never answered in 5 s: not waited for any longer", p)

-- The group's tank with nobody in sight (Gnomeregan, 26 Dec: Retaliation three
-- times and Overpower twice refused for the stance in its last seconds).
local LAST = { "Retaliation", "Overpower", "Sunder Armor", "Battle Stance", "Taunt" }
p = scene{ spells = LAST, foes = ONE, unseen = true, health = 350, combo = 1 }
expect(p == "Sunder Armor", "nobody in sight, dying: no Retaliation or Overpower in Defensive Stance, no stance change", p)
p = scene{ spells = { "Taunt", "Challenging Shout", "Sunder Armor" }, foes = { { 3, "00000000000003A0" }, { 6, "00000000000003A1" }, { 7, "00000000000003A1" } }, unseen = true }
expect(p == "Sunder Armor", "nobody in sight: nothing taunted to us", p)
p = scene{ spells = { "Intimidating Shout", "Sunder Armor" }, foes = ONE, unseen = true, health = 250 }
expect(p == "Intimidating Shout", "nobody in sight, under a third: Intimidating Shout", p)
p = scene{ spells = LAST, foes = ONE, grouped = false, health = 350, combo = 1 }
expect(p == "Battle Stance", "in no group: Battle Stance before anything that needs it", p)
p = scene{ spells = LAST, foes = ONE, grouped = false, stance = false, health = 350, combo = 1 }
expect(p == "Retaliation", "in no group, in Battle Stance: Retaliation as before", p)

-- Three and more in reach: the rage is kept for Thunder Clap, which holds them all (655 fights of the dungeon parties,
-- 23 to 30 Dec 2026: 4.2 Sunders and 2.2 shouts a minute against 0.8 claps, less than 20 rage at five of six looks).
local PRICE = { ["Thunder Clap"] = 200, ["Sunder Armor"] = 150, ["Demoralizing Shout"] = 100, ["Revenge"] = 50, ["Rend"] = 100, ["Battle Shout"] = 100 }
local SPENT = { ["Thunder Clap"] = 3 }
local FIVE = {}
for i = 1, 5 do FIVE[i] = { 2 + i, "00000000000003A0" } end
local SHOUTED = { [2] = { 9102 }, [3] = { 9102 }, [4] = { 9102 }, [5] = { 9102 } }   -- all but the one we fight
local WAVE = { "Thunder Clap", "Demoralizing Shout", "Sunder Armor" }
local function wave(how)
  how.spells, how.foes, how.costs = how.spells or WAVE, how.foes or FIVE, PRICE
  how.on = how.on or SHOUTED
  return scene(how)
end
p = wave{ power = 190 }
expect(p == "", "five near, 19 rage: no Sunder and no shout for the one newcomer, the clap is next", p)
p = wave{ power = 200 }
expect(p == "Thunder Clap", "20 rage: the clap", p)
p = wave{ power = 200, cools = SPENT }
expect(p == "", "20 rage, the clap ready in 3 s: kept for it", p)
p = wave{ power = 350, cools = SPENT }
expect(p == "Sunder Armor", "35 rage, the clap ready in 3 s: Sunder, and the clap's price stays", p)
p = wave{ power = 150, on = {} }
expect(p == "Demoralizing Shout", "none of the five has the shout: shouted once", p)
p = wave{ power = 150, spells = { "Thunder Clap", "Demoralizing Shout", "Sunder Armor", "Revenge" } }
expect(p == "Revenge", "Revenge is never kept back", p)
p = wave{ power = 190, foes = { FIVE[1], FIVE[2], FIVE[3], FIVE[4], { 7, "00000000000003A1" } } }
expect(p == "", "one of five on the healer, all but one shouted: not shouted at again", p)
-- What stood behind Sunder in the list and was seldom reached (Varian's find).
for _, name in ipairs({ "Rend", "Battle Shout" }) do
  p = wave{ power = 250, cools = SPENT, spells = { "Thunder Clap", "Sunder Armor", name } }
  expect(p == "", "25 rage, the clap ready in 3 s: no " .. name, p)
  p = wave{ power = 310, cools = SPENT, spells = { "Thunder Clap", name } }
  expect(p == name, "31 rage: " .. name .. ", and the clap's price stays", p)
end
-- Where the clap cannot be pressed nothing waits for it.
p = wave{ power = 190, spells = { "Demoralizing Shout", "Sunder Armor" } }
expect(p == "Sunder Armor", "the clap not learned: Sunder", p)
p = wave{ power = 190, on = { [2] = { 9102 }, [3] = { 9102 }, [4] = { 9102 }, [5] = { 9102, 9103 } } }
expect(p == "Sunder Armor", "one of them a sheep: Sunder", p)
p = wave{ power = 190, shy = { ["Thunder Clap"] = true } }
expect(p == "Sunder Armor", "the clap held back by the party: Sunder", p)
p = wave{ power = 190, foes = { FIVE[1], FIVE[2] }, on = { [1] = { 9102 } } }
expect(p == "Sunder Armor", "two near: Sunder as before", p)

if bad > 0 then error(bad .. " wrong") end
