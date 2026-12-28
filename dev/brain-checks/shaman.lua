-- A shaman alone against a creature: its own heal under half health before
-- the next bolt, the weapon swinging in melee, and the last of the mana kept
-- for heals. (22 Dec, hw: a shaman 15 lost to a raptor 14 in 17 s from full
-- health, four heals in 130 presses, never a swing.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local KIT = { "Lightning Bolt", "Healing Wave", "Earth Shock", "Flame Shock", "Lightning Shield" }
local function run(how)
  inc, memory = {}, {}
  local names, book, pressed = {}, {}, {}
  for i, name in ipairs(KIT) do names[100 + i] = name; book[i] = { id = 100 + i, name = name, level = 10 } end
  local none = function() return true end
  local last
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = 20, cost_percent = 0, power_type = 0, cooldown = 0,
                                              cast_time = 0, range = 30, range_min = 0, range_friend = 40, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end, auras = function() return {} end,
    item = function() return nil end, channeling = function() return false end,
    attack = function(g) pressed[#pressed + 1] = "swing " .. g end,
    cast = function(id, guid) pressed[#pressed + 1] = names[id]; last = { id = #pressed, spell = id, stage = "launched" } return #pressed end },
    { __index = function() return none end })
  local class = include("class")
  for t = 1, how.ticks or 24 do
    local foe = { guid = "foe", hostile = true, dead = false, health = 600, max_health = 1000, x = how.d or 3, y = 0, z = 0, distance = how.d or 3, bearing = 0,
                  targeting_me = true, target = "me", moving = false, is_player = false, level = 14 }
    local units = { foe }
    if how.friend then units[2] = { guid = "pal", is_player = true, hostile = false, dead = false, health = 300, max_health = 300, distance = 10, x = 10, y = 0, z = 0 } end
    class.fight({ guid = "me", class = 7, tick = t, time = t / 4, level = 15, health = (how.hp or 0.9) * 160, max_health = 160,
                  power = (how.mana or 0.6) * 270, max_power = 270, power_type = 0, base_mana = 270, x = 0, y = 0, z = 0, in_combat = true,
                  attack_target = "foe", units = units, auras = {}, presses = { last }, items = {} }, foe)
  end
  return table.concat(pressed, ", ")
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local p = run({ hp = 0.4, ticks = 1 })
expect(p:find("Healing Wave", 1, true) and not p:find("Lightning Bolt", 1, true), "at 40% on a tick with no support turn: the heal, not a bolt", p)
p = run({ hp = 0.9, mana = 0.6 })
expect(p:find("swing foe", 1, true) and p:find("Lightning Bolt", 1, true), "a creature in melee: the weapon swings, bolts go on", p)
p = run({ hp = 0.9, mana = 0.2 })
expect(p:find("swing foe", 1, true) and not p:find("Lightning Bolt", 1, true), "alone at 20% mana: no bolts, the swing", p)
p = run({ hp = 0.9, mana = 0.2, friend = true })
expect(p:find("Lightning Bolt", 1, true) ~= nil, "with a friend near at 20% mana: bolts", p)
p = run({ hp = 0.9, mana = 0.6, d = 20 })
expect(not p:find("swing", 1, true) and p:find("Lightning Bolt", 1, true), "the creature at 20 yd: bolts, no swing", p)
-- The healer of a five (memory.healing): a heal once all of it is wanted, not only under half; nobody struck.
local function mends(healing, tank, mana, me)
  inc, memory = {}, { healing = healing }
  local names, pressed = { [101] = "Healing Wave", [102] = "Lesser Healing Wave", [103] = "Lightning Bolt" }, {}
  local gives, none = { [101] = 370, [102] = 250, [103] = 0 }, function() return nil end
  local book = {}
  for id, name in pairs(names) do book[#book + 1] = { id = id, name = name, level = 28 } end
  wb = setmetatable({ spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = 100, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0, range_friend = 40,
                                              effects = { i < 103 and 10 or 2, 0, 0 }, points = { gives[i], 0, 0 }, auras = { 0, 0, 0 }, targets = { 21, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end, auras = function() return {} end, item = function() return nil end,
    channeling = function() return false end, cast = function(id, guid) pressed[#pressed + 1] = names[id] .. ">" .. tostring(guid) return #pressed end }, { __index = function() return none end })
  include("class").support({ guid = "me", class = 7, tick = 1, time = 1, level = 28, health = me or 1000, max_health = 1000, power = mana or 900, max_power = 1000, power_type = 0, base_mana = 700,
    x = 0, y = 0, z = 0, in_combat = true, units = { { guid = "tank", is_player = true, hostile = false, dead = false, health = tank, max_health = 1500, distance = 20, x = 20, y = 0, z = 0 } },
    auras = {}, presses = {}, items = {} })
  return table.concat(pressed, ", ")
end
p = mends(true, 1100)
expect(p == "Healing Wave>tank", "the healer: a tank who lacks 400, the heal gives 370: pressed", p)
p = mends(true, 1200)
expect(p == "", "he lacks 300: some of it would be lost, not yet", p)
p = mends(nil, 1100)
expect(p == "", "no healer of a five: only under half, as before", p)
p = mends(true, 600)
expect(p == "Lesser Healing Wave>tank", "under half: the quick one", p)
p = mends(true, 1100, nil, 600)
expect(p == "Healing Wave>me", "ourselves worse off than the tank: us", p)
if bad > 0 then error("failed: " .. bad) end
