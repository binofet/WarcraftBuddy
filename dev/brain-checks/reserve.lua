-- A priest or druid alone at low mana keeps the rest for heals: the staff once
-- the creature is at it, not Smite or Wrath (22 Dec, aw and hw: they spent
-- their mana down to 1% and died with no heal left).
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local function run(class_id, KIT, how)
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
    class.fight({ guid = "me", class = class_id, tick = t, time = t / 4, level = 15, health = (how.hp or 0.9) * 160, max_health = 160,
                  power = (how.mana or 0.6) * 270, max_power = 270, power_type = 0, base_mana = 270, x = 0, y = 0, z = 0, in_combat = true,
                  attack_target = "foe", units = units, auras = {}, presses = { last }, items = {} }, foe)
  end
  return table.concat(pressed, ", ")
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local PRIEST = { "Smite", "Mind Blast", "Lesser Heal" }
local DRUID = { "Wrath", "Healing Touch" }
local p = run(5, PRIEST, { mana = 0.2 })
expect(p:find("swing foe", 1, true) and not p:find("Smite", 1, true) and not p:find("Mind Blast", 1, true), "priest alone at 20% mana, a creature at it: the staff, no Smite", p)
p = run(5, PRIEST, { mana = 0.6 })
expect(p:find("Mind Blast", 1, true) ~= nil and not p:find("swing", 1, true), "priest alone at 60% mana: spells, no swing", p)
p = run(5, PRIEST, { mana = 0.2, friend = true })
expect(p:find("Mind Blast", 1, true) ~= nil and not p:find("swing", 1, true), "priest with a friend at 20% mana: spells, no swing", p)
p = run(11, DRUID, { mana = 0.2 })
expect(p:find("swing foe", 1, true) and not p:find("Wrath", 1, true), "druid alone at 20% mana, a creature at it: the staff, no Wrath", p)
p = run(11, DRUID, { mana = 0.2, friend = true })
expect(p:find("Wrath", 1, true) ~= nil, "druid with a friend at 20% mana: Wrath", p)
p = run(11, DRUID, { mana = 0.2, d = 20 })
expect(p:find("Wrath", 1, true) ~= nil, "druid alone at 20% mana, the creature still away: Wrath", p)
if bad > 0 then error("failed: " .. bad) end
