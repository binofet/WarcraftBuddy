-- In a raid a pet is on passive, goes only at what a tank has, and comes back
-- when we stop fighting; class.pet_back calls it at once, anywhere. In a
-- dungeon and outside it is as before. (Uther, 26 Dec: Paxsyn held in combat
-- by a pet left behind with a scorpion.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function world(kind, roster)
  inc, memory = { bars = false }, {}
  local did, now = {}, { kind = kind, pet = "wolf" }
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 0 end, spellbook = function() return {} end, spell = none, creature = function() return { type = 7, rank = 3 } end,
    pet = function() return now.pet end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    auras = function() return {} end, map_kind = function() return now.kind end, roster = function() return { members = roster or {} } end,
    pet_mode = function(m) did[#did + 1] = m end, pet_follow = function() did[#did + 1] = "follow" end, pet_attack = function(g) did[#did + 1] = "bite " .. g end,
  }, { __index = function() return none end })
  local class = include("class")
  local function o(t, units)
    return { guid = "me", class = 3, map = 409, tick = t, time = t / 4, level = 60, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, base_mana = 500,
             x = 0, y = 0, z = 0, in_combat = true, attacking = false, units = units, auras = {}, presses = {}, items = {}, moving = false, party = {} }
  end
  local function all() local s = table.concat(did, ", ") for i = #did, 1, -1 do did[i] = nil end return s end
  return class, o, all, now
end
local function foe(target) return { guid = "boss", entry = 7, name = "boss", level = 63, hostile = true, dead = false, health = 5000, max_health = 5000, is_player = false, x = 20, y = 0, z = 0,
                                    distance = 20, bearing = 0, target = target, targeting_me = target == "me" } end
local function mate(guid, class, power) return { guid = guid, name = guid, class = class, power_type = power, level = 60, hostile = false, dead = false, health = 900, max_health = 900, is_player = true,
                                                 in_party = true, x = 22, y = 0, z = 0, distance = 22, bearing = 0 } end
local function fight(class, o, from, to, target, others)
  for t = from, to do
    local e = foe(target)
    local list = { e }
    for _, m in ipairs(others or {}) do list[#list + 1] = m end
    class.fight(o(t, list), e)
  end
end
local war, mage = mate("war", 1, 1), mate("mage", 8, 0)
local got
do
  local class, o, all = world("raid")
  fight(class, o, 1, 20, "mage", { war, mage })
  got = all()
  expect(got == "passive", "a raid, the boss on a mage: the pet on passive and at our side", got)
  fight(class, o, 21, 30, "war", { war, mage })
  got = all()
  expect(got == "bite boss", "the boss on the warrior: sent", got)
  fight(class, o, 31, 38, "mage", { war, mage })
  got = all()
  expect(not got:find("follow", 1, true), "it looks at a mage for two seconds: the pet stays at it", got)
  fight(class, o, 39, 60, "mage", { war, mage })
  got = all()
  -- The order to bite is given again every forty ticks, and tick 40 is still in the three seconds.
  expect(got == "bite boss, follow", "it stays on the mage: called back, once", got)
end
do
  local class, o, all = world("raid", { { guid = "far", class = 1, power_type = 1, dead = false } })
  fight(class, o, 1, 10, "far")
  got = all()
  expect(got:find("bite boss", 1, true), "a tank not among the nearest 24: known by the roster", got)
  for t = 11, 17 do class.taming(o(t, { foe("far") })) end
  got = all()
  expect(got == "", "no fight for under two seconds: not called", got)
  for t = 18, 40 do class.taming(o(t, { foe("far") })) end
  got = all()
  expect(got == "follow", "a retreat, nothing fought for two seconds: called back, once", got)
  fight(class, o, 41, 45, "far")
  got = all()
  expect(got == "bite boss", "the fight goes on: sent again", got)
end
do
  local class, o, all, now = world("raid")
  local cat, bear = mate("druid", 11, 3), mate("druid", 11, 1)
  fight(class, o, 1, 5, "druid", { cat })
  got = all()
  expect(got == "passive", "on a cat: not sent", got)
  fight(class, o, 6, 9, "druid", { bear })
  got = all()
  expect(got == "bite boss", "on a bear: sent", got)
  now.pet = "other"
  class.taming(o(10, {}))
  got = all()
  expect(got:find("passive", 1, true), "another pet: on passive too", got)
  now.kind = "world"
  class.taming(o(11, {}))
  got = all()
  expect(got == "defensive", "out of the raid: on defensive again", got)
end
for _, kind in ipairs({ "dungeon", "world" }) do
  local class, o, all = world(kind)
  fight(class, o, 1, 10, "mage", { war, mage })
  for t = 11, 40 do class.taming(o(t, {})) end
  got = all()
  expect(got == "defensive, bite boss" or kind == "world" and got:find("defensive", 1, true) and not got:find("passive", 1, true), kind .. ": as before, sent at once and not called by us", got)
  expect(class.pet_back(o(41, {})) == true and not class.pet_back(o(42, {})), kind .. ": pet_back calls it, once in five seconds")
  got = all()
  expect(got == "follow", kind .. ": one call", got)
end
do
  local class, o, all = world("raid")
  memory.pet_leash, memory.pet_fought, memory.pet_tanked, memory.pet_on, memory.pet_back = 5, "x", 7, "boss", "y"
  fight(class, o, 1, 3, "war", { war })
  got = all()
  expect(got:find("passive", 1, true) and got:find("bite boss", 1, true), "memory of another shape: no error", got)
end
if bad > 0 then error("failed: " .. bad) end
