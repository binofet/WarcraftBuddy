-- A wound that only full health ends (Grievous Wound 31956; Rokmar, both
-- fives, 2026-12-26 06:48): the healer closes it before loot and before a drink,
-- one already begun included. Without the wound all goes as before.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local NAMES = { [2061] = "Flash Heal", [25213] = "Greater Heal", [433] = "Drink", [31956] = "Grievous Wound", [900] = "Rend" }
local TANK, ME, CORPSE = "000000000000015b", "000000000000015c", "f1300044a7000001"
local did, on
local none = function() end
local function base(tank_aura, mine)
  for k in pairs(inc) do inc[k] = nil end
  did, on = {}, { [TANK] = { tank_aura }, [ME] = mine or {} }
  wb = setmetatable({ name = "Oulmir", log = none, spell_count = function() return 2 end,
    spellbook = function() return { { id = 2061, name = "Flash Heal", level = 20 }, { id = 25213, name = "Greater Heal", level = 60 } } end,
    spell = function(id) return NAMES[id] and { name = NAMES[id], cost = 0, cost_percent = 0, power_type = 0, cast_time = 2, cooldown = 0, range_min = 0, range = 40,
      range_friend = 40, points = { id == 2061 and 900 or 1966, 0, 0 }, auras = { 0, 0, 0 }, effects = { 10, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end,
    auras = function(g) local t = {} for _, id in ipairs(on[g] or {}) do t[#t + 1] = { spell = id, mine = true } end return t end,
    cast = function(id) did[#did + 1] = NAMES[id] or tostring(id) return true end,
    use_item = function() did[#did + 1] = "drink" return true end, loot = function() did[#did + 1] = "loot" return true end,
    approach = function(g) did[#did + 1] = g == CORPSE and "to the corpse" or "walk" return true end, move_to = none,
    item = function() return { class = 0, subclass = 5 } end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 0 } end, uses = function() return {} end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance slave")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 547, 0
end
local function obs(t, hp)
  local o = { tick = 1000 + t, time = 250 + t / 4, guid = ME, map = 547, x = 0, y = 0, z = 0, facing = 0, health = 5000, max_health = 5000, power = 1500, max_power = 5000,
              power_type = 0, base_mana = 2000, level = 64, class = 5, money = 0, free_slots = 9, errands = {}, auras = {}, objects = {}, presses = {},
              items = { { guid = "water", name = "Filtered Draenic Water", entry = 28399, count = 20, slot = 30, use_spell = 433, required_level = 60 } },
              in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false,
              units = { { guid = TANK, name = "Ouldan", class = 1, is_player = true, in_party = true, hostile = false, dead = false, health = hp * 9000, max_health = 9000, x = 4, y = 0, z = 0,
                          distance = 4, bearing = 0, entry = 0, level = 64, power_type = 1, unit_flags = 0 },
                        { guid = CORPSE, name = "Coilfang Observer", entry = 17938, hostile = true, dead = true, lootable = true, health = 0, max_health = 9000, x = 2, y = 0, z = 0,
                          distance = 2, bearing = 0, level = 63, unit_flags = 0 } },
              party = { { name = "Ouldan", guid = TANK, unit = 1, online = true, in_view = true, x = 4, y = 0, z = 0, distance = 4, health = hp * 9000, max_health = 9000,
                          power = 0, max_power = 100, power_type = 1, level = 64, dead = false } } }
  memory.now = o.time
  return o
end
local function first(aura, hp, mine)
  base(aura, mine)
  for t = 1, 12 do decide(obs(t, hp)) if #did > 0 then break end end
  return tostring(did[1])
end
if include("instances").instances.slave == nil then error("no row slave") end
local heal = { ["Flash Heal"] = true, ["Greater Heal"] = true }
local a = first(31956, 0.95)
expect(heal[a], "wounded, at 95%, a corpse to loot and the healer at 30% mana: healed first", a)
a = first(31956, 0.6, { 433 })
expect(heal[a], "wounded, the healer already drinking: up, and heals", a)
a = first(900, 0.95)
expect(a ~= "nil" and not heal[a], "another bleed, 95%: loot or drink as before", a)
a = first(31956, 1)
expect(a ~= "nil" and not heal[a], "at full health: loot or drink as before", a)
base(31956)
expect(include("camp").consume(obs(1, 0.95)) == true and heal[did[1]], "camp.consume, as the raid calls it: the wound before the drink", did[1])
base(900)
local low = obs(1, 0.6) low.power = 4000
expect(include("camp").care(low, "healer") and did[1] == "Greater Heal", "camp.care, no wound, at 60%: Greater Heal, at Heal's own cost", did[1])
if bad > 0 then error("failed: " .. bad) end
