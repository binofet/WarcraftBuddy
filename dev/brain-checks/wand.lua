-- Casters out of mana: the wand, once, and no Life Tap while something hits us.
-- (21 Dec, aw and hw: priests spent their mana and then stood while a creature
-- killed them; a warlock pressed Life Tap four times with two creatures on it.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local WAND = { guid = "wand", entry = 5071, worn = true, slot = 17, inventory_type = 26 }
local function run(class_id, kit, how)
  inc, memory = {}, {}
  local names, book, pressed = {}, {}, {}
  for i, name in ipairs(kit) do names[100 + i] = name; book[i] = { id = 100 + i, name = name, level = 10 } end
  local none = function() return true end
  local last
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = names[i] == "Shoot" and 0 or 50, cost_percent = 0, power_type = 0, cooldown = 0,
                                              cast_time = 0, range = 30, range_min = 0, range_friend = 40, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end, auras = function() return {} end,
    item = function() return nil end, channeling = function() return false end,
    attack = function(g) pressed[#pressed + 1] = "swing " .. g end,
    stop = function() pressed[#pressed + 1] = "stop" end,
    cast = function(id, guid) pressed[#pressed + 1] = names[id]; last = { id = #pressed, spell = id, stage = "launched" } return #pressed end },
    { __index = function() return none end })
  local class = include("class")
  for t = 1, 24 do
    local foe = { guid = "foe", hostile = true, dead = false, health = 600, max_health = 1000, x = how.d or 20, y = 0, z = 0, distance = how.d or 20, bearing = 0,
                  targeting_me = how.on_me or false, target = how.on_me and "me" or nil, moving = false, is_player = false, level = 13 }
    class.fight({ guid = "me", class = class_id, tick = t, time = t / 4, level = 13, health = (how.hp or 0.7) * 300, max_health = 300,
                  power = (how.mana or 0.05) * 500, max_power = 500, power_type = 0, base_mana = 500, x = 0, y = 0, z = 0, in_combat = true, moving = how.moving ~= nil and t <= how.moving,
                  attack_target = "foe", units = { foe }, auras = {}, presses = { last }, items = how.wand == false and {} or { WAND } }, foe)
  end
  return table.concat(pressed, ", ")
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function count(s, name) return select(2, s:gsub(name, "")) end
local PRIEST = { "Smite", "Shoot", "Lesser Heal", "Renew" }
local p = run(5, PRIEST, { mana = 0.1, hp = 0.9 })
expect(count(p, "Shoot") == 1 and not p:find("Smite", 1, true), "priest alone at 10% mana: the wand, pressed once, no Smite", p)
p = run(5, PRIEST, { mana = 0.1, hp = 0.9, wand = false })
expect(not p:find("Shoot", 1, true), "priest with no wand: no Shoot", p)
p = run(5, PRIEST, { mana = 0.05, hp = 0.9, wand = false, on_me = true, d = 3 })
expect(p:find("swing foe", 1, true) and count(p, "swing") <= 3 and not p:find("Smite", 1, true), "priest with no wand and no mana, a creature at it: swings, not every tick", p)
p = run(5, PRIEST, { mana = 0.05, hp = 0.9, wand = false, on_me = true, d = 15 })
expect(not p:find("swing", 1, true), "priest with no wand, the creature still away: no swing", p)
p = run(5, PRIEST, { mana = 0.6, hp = 0.9 })
expect(not p:find("Shoot", 1, true) and p:find("Smite", 1, true), "priest with mana: Smite, not the wand", p)
local LOCK = { "Shadow Bolt", "Life Tap", "Shoot" }
p = run(9, LOCK, { mana = 0.1, hp = 0.6, on_me = true, d = 5 })
expect(not p:find("Life Tap", 1, true) and p:find("Shoot", 1, true), "warlock at 60% with a creature on it: no Life Tap, the wand", p)
p = run(9, LOCK, { mana = 0.1, hp = 0.6, on_me = false })
expect(p:find("Life Tap", 1, true) ~= nil, "warlock at 60% with nothing on it: Life Tap", p)
p = run(8, { "Frostbolt", "Shoot" }, { mana = 0.05, hp = 0.9 })
expect(p:find("Shoot", 1, true) ~= nil, "mage out of mana: the wand", p)
p = run(5, PRIEST, { mana = 0.1, hp = 0.9, moving = 24 })
expect(not p:find("Shoot", 1, true), "priest out of mana, on the move all along: no Shoot (a step breaks it)", p)
p = run(5, PRIEST, { mana = 0.1, hp = 0.9, moving = 6 })
expect(count(p, "Shoot") == 1 and p:find("stop", 1, true) and p:find("stop", 1, true) < p:find("Shoot", 1, true), "priest out of mana, moving then standing: stops, then one Shoot", p)
if bad > 0 then error("failed: " .. bad) end
