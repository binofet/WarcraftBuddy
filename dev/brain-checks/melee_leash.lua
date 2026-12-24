-- A melee member does not follow its enemy more than 25 yards from the tank;
-- it goes back to him, and says so. Near the tank it fights as before.
-- (Degbel in the Stockade, 2026-12-23 11:08: 30 yards ahead after a running
-- Prisoner, three more joined, and the tank died running after them.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, toward = {}, nil, {}
local none = function() end
local LEAD, FOE = "000000000000015B", "F130000600000041"
local function scene(foe_x, entry, name, cls, who)
  said, kept, toward = {}, nil, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = who or "Degbel",
    log = function(t) said[#said + 1] = t end,
    keep = function(t) kept = t return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
    approach = function(g) toward[#toward + 1] = g return true end, move_to = function() return true end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
  for tick = 1, 30 do
    local t = tick + 6000
    local o = { tick = t, time = t / 4, guid = "0000000000000162", map = 36, x = cls == 5 and 3 or foe_x - 2, y = 0, z = 0, facing = 0,
                health = 900, max_health = 900, power = cls == 5 and 95 or 60, max_power = 100, power_type = cls == 5 and 0 or 3, level = 25, class = cls or 4,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = FOE, entry = entry or 1707, name = name or "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 1000, max_health = 1400,
                   x = foe_x, y = 0, z = 0, distance = cls == 5 and foe_x - 3 or 2, unit_flags = 0, target = cls == 5 and LEAD or o.guid, targeting_me = cls ~= 5, moving = true }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 0, y = 0, z = 0, distance = cls == 5 and 3 or foe_x - 2,
                   health = 900, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = foe_x - 2, x = 0, y = 0, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 36 0.0 0.0 0.0 %s 0.0 0.0 0.0 none 0 0", FOE))
    decide(o)
  end
end
local function said_has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end
scene(32)
expect(said_has("not following Defias Prisoner") and toward[1] == LEAD, "32 yards from the tank: back to him, said",
       table.concat(said, " | ") .. " | toward " .. tostring(toward[1]))
scene(10)
expect(not said_has("not following"), "10 yards from the tank: fights it", table.concat(said, " | "))
-- A summoner the leader named, 32 yards from the tank: gone for at once, no
-- leash (Thrall 13:28; dga Gnomeregan 13:24:10: "not following Mobile Alert
-- System: 32 yards from the tank").
scene(32, 7849, "Mobile Alert System")
expect(not said_has("not following") and toward[1] ~= LEAD, "a summoner the leader named, 32 yards from the tank: gone for, not leashed",
       table.concat(said, " | ") .. " | toward " .. tostring(toward[1]))
-- The healer does not run in with the others: she keeps her own range (Thrall, 13:40).
scene(32, 7849, "Mobile Alert System", 5, "Degmir")
local went = false
for _, g in ipairs(toward) do if g == FOE then went = true end end
expect(not went, "the healer, a summoner named 32 yards from the tank: not walked to", table.concat(toward, ","))

-- A hunter with its pet on a Prisoner 32 yards from the tank: the pet is
-- called back, the hunter does not open on it, said.
local follows = 0
local function hunter(foe_x, biter)
  said, kept, toward, follows = {}, nil, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = "Degvar",
    log = function(t) said[#said + 1] = t end,
    keep = function(t) kept = t return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
    approach = function(g) toward[#toward + 1] = g return true end, move_to = function() return true end,
    pet = function() return { guid = "F140000000000777", health = 500, max_health = 500 } end,
    pet_follow = function() follows = follows + 1 end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside, memory.pet_on = "used", true, FOE
  for tick = 1, 30 do
    local t = tick + 7000
    local o = { tick = t, time = t / 4, guid = "0000000000000163", map = 36, x = -5, y = 0, z = 0, facing = 0,
                health = 800, max_health = 800, power = 600, max_power = 700, power_type = 0, base_mana = 300, level = 25, class = 3,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = FOE, entry = 1707, name = "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 1000, max_health = 1400,
                   x = foe_x, y = 0, z = 0, distance = foe_x + 5, unit_flags = 0, target = "0000000000000163", targeting_me = true, moving = true }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 0, y = 0, z = 0, distance = 5,
                   health = 900, max_health = 900 }
    o.units[3] = { guid = "F140000000000777", name = "Cat", hostile = false, dead = false, is_player = false, x = foe_x - 1, y = 0, z = 0,
                   distance = foe_x + 4, health = 500, max_health = 500, unit_flags = 0 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 5, x = 0, y = 0, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    if biter then
      -- The tank's target runs far off; a Worg bites us, and the Prisoner is on someone else.
      o.units[1].target, o.units[1].targeting_me = LEAD, false
      o.units[4] = { guid = "F130000600000099", entry = 1766, name = "Slavering Worg", hostile = true, dead = false, is_player = false,
                     health = 900, max_health = 900, x = -6, y = 0, z = 0, distance = 1, unit_flags = 0, target = o.guid, targeting_me = true }
    end
    memory.now = o.time
    on_message("Degdan", string.format("st fight 36 0.0 0.0 0.0 %s 0.0 0.0 0.0 none 0 0", FOE))
    decide(o)
  end
end
hunter(32, true)
expect(not said_has("not after"), "a Worg on the hunter, the tank's target far off: the hunter fights the Worg", table.concat(said, " | "))
hunter(32)
expect(follows >= 1 and said_has("not after Defias Prisoner"), "a pet after a Prisoner 32 yards from the tank is called back, said",
       follows .. " follow | " .. table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
