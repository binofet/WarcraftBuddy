-- Low levels against creatures: a hunter with no pet slows what comes at it; a
-- rogue with two on it presses Evasion at once and Gouges the one it is not killing.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local BOOK = { [3] = { "Auto Shot", "Arcane Shot", "Serpent Sting", "Raptor Strike", "Concussive Shot", "Aspect of the Hawk" },
               [4] = { "Sinister Strike", "Eviscerate", "Evasion", "Gouge", "Sprint" },
               [2] = { "Holy Light", "Hammer of Justice", "Judgement of Wisdom", "Seal of Righteousness" } }
local function run(class_id, units, how)
  inc, memory = {}, {}
  local names, pressed, used = {}, {}, {}
  local book = {}
  for i, name in ipairs(BOOK[class_id]) do names[100 + i] = name; book[i] = { id = 100 + i, name = name, level = 10 } end
  local none = function() return true end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 35, range_min = 0,
                                              effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    combo_points = function() return 0 end, cooldown = function(id) return used[id] and 10 or 0 end, mounted = function() return false end,
    pet = function() return how.pet and "pet" or nil end, auras = function() return {} end, item = function() return nil end,
    cast = function(id, guid) used[id] = true; pressed[#pressed + 1] = names[id] .. " on " .. tostring(guid) return #pressed end }, { __index = function() return none end })
  local class = include("class")
  for t = 1, 24 do
    local list = {}
    for _, u in ipairs(units) do
      list[#list + 1] = { guid = u.guid, hostile = true, dead = false, health = 100, max_health = 100, x = u.d, y = 0, z = 0, distance = u.d, bearing = 0,
                          targeting_me = true, moving = u.d > 5, is_player = false, level = 8 }
    end
    if how.pet then list[#list + 1] = { guid = "pet", hostile = false, dead = false, health = 100, max_health = 100, x = 15, y = 0, z = 0, distance = 15, bearing = 0 } end
    class.fight({ guid = "me", class = class_id, tick = t, time = t / 4, level = 11, health = 200 * (how.hp or 1), max_health = 200, power = 100, max_power = 100,
                  power_type = class_id == 4 and 3 or 0, base_mana = 100, x = 0, y = 0, z = 0, in_combat = true, attack_target = list[1].guid, attacking = true,
                  units = list, auras = {}, presses = {},
                  items = { { guid = "bow", entry = 1, worn = true, slot = 17, inventory_type = 15 } } }, list[1])
  end
  return table.concat(pressed, ", ")
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local p = run(3, { { guid = "boar", d = 20 } }, {})
expect(p:find("Concussive Shot on boar", 1, true) ~= nil, "hunter with no pet: Concussive Shot on the creature coming at it", p)
p = run(3, { { guid = "boar", d = 20 } }, { pet = true })
expect(p:find("Concussive Shot", 1, true) == nil, "hunter whose pet holds it: no Concussive Shot on a creature", p)
p = run(4, { { guid = "gnome", d = 2 }, { guid = "bear", d = 3 } }, {})
expect(p:find("Evasion", 1, true) ~= nil and p:find("Gouge on bear", 1, true) ~= nil, "rogue with two on it: Evasion, and Gouge on the second", p)
p = run(4, { { guid = "gnome", d = 2 } }, {})
expect(p:find("Evasion", 1, true) == nil and p:find("Gouge", 1, true) == nil, "rogue with one on it, unhurt: neither", p)
p = run(2, { { guid = "bear", d = 2 } }, { hp = 0.35 })
local hoj, heal = p:find("Hammer of Justice on bear", 1, true), p:find("Holy Light on me", 1, true)
expect(hoj ~= nil and heal ~= nil and hoj < heal, "paladin at 35% with a creature on it: Hammer of Justice on it, then Holy Light", p)
p = run(2, { { guid = "bear", d = 2 } }, { hp = 0.9 })
expect(p:find("Hammer of Justice", 1, true) == nil, "paladin unhurt: no Hammer of Justice on a creature", p)
-- A unit the server refuses as no target of ours is reported to the policy as avoided.
do
  inc, memory = {}, {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 101, name = "Sinister Strike", level = 10 } } end,
    spell = function(i) return i == 101 and { name = "Sinister Strike", cost = 0, cost_percent = 0, power_type = 3, cooldown = 0, cast_time = 0, range = 5,
                                              range_friend = 5, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end, combo_points = function() return 0 end,
    cast = function() return 1 end }, { __index = function() return none end })
  local class = include("class")
  local raptor = { guid = "raptor", hostile = true, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0, targeting_me = false }
  local function o(t, presses)
    return { guid = "me", class = 4, tick = t, time = t / 4, level = 12, health = 200, max_health = 200, power = 100, max_power = 100, power_type = 3, base_mana = 0,
             x = 0, y = 0, z = 0, in_combat = false, units = { raptor }, items = {}, auras = {}, presses = presses or {} }
  end
  class.fight(o(1), raptor)
  class.fight(o(2, { { id = 1, spell = 101, stage = "failed", reason = 12 } }), raptor)
  expect(class.avoided(o(3), "raptor") == true, "refused as a bad target: avoided, for the policy to pass over")
  expect(class.avoided(o(3000), "raptor") == false, "and not for ever")

  -- Our own pet, or a pet left over that is not hostile, is never fought.
  local pressed = {}
  local was = wb.cast
  wb.cast = function(id, g) pressed[#pressed + 1] = tostring(g) return 1 end
  wb.pet = function() return "f1400000a7000342", 3 end
  wb.stop_attack = function() pressed[#pressed + 1] = "stop" end
  local function try(u)
    pressed = {}
    local w = { guid = "me", class = 4, tick = 10, time = 2.5, level = 12, health = 200, max_health = 200, power = 100, max_power = 100, power_type = 3, base_mana = 0,
                x = 0, y = 0, z = 0, in_combat = true, attack_target = u.guid, attacking = true, units = { u }, items = {}, auras = {}, presses = {} }
    local held = class.fight(w, u)
    return held, table.concat(pressed, ","), class.avoided(w, u.guid)
  end
  local function unit(g, hostile) return { guid = g, hostile = hostile, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0 } end
  local held, p, av = try(unit("f1400000a7000342", false))
  expect(held and p == "stop" and av, "our pet as the enemy: no strike, the swing stopped, avoided", p)
  held, p, av = try(unit("f1400000a6000438", false))
  expect(held and p == "stop" and av, "an old pet of ours, not hostile: no strike, avoided", p)
  held, p, av = try(unit("f1400000b1000999", true))
  expect(p ~= "stop" and not av, "an enemy's hostile pet is fought", p)
  wb.cast = was
end
if bad > 0 then error("failed: " .. bad) end
