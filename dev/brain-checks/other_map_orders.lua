-- Orders are for the leader's own map: attacked outside while he is inside,
-- we fight, and are not sent to his place on another map (the Horde 62s
-- before the Blood Furnace, 2026-12-25 20:46-20:48).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, cast, moved = {}, {}, {}
local none = function() end
local LEAD, FOE = "000000000000015B", "F130000600000041"
local SPELLS = { [133] = "Fireball", [116] = "Frostbolt" }
local LEAD_MAP, OUR_MAP = 90, 90   -- where the leader is, and we
local worn_bow   -- set: the member wears a bow, with no arrows in the bags
local function scene(name, class, foe_x, foe_hp, lead_x, foe_on)
  lead_x, foe_on = lead_x or 1, foe_on or LEAD
  said, cast, moved = {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = name,
    log = function(t) said[#said + 1] = t end,
    keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
    item = function(e) return worn_bow and e == 19561 and { class = 2, subclass = 2 } or nil end,
    approach = function(g) moved[#moved + 1] = g return true end, move_to = function(x) moved[#moved + 1] = x return true end,
    cast = function(id, g) cast[#cast + 1] = g return true end, attack = function(g) cast[#cast + 1] = g return true end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 10, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 2, range = 35, range_min = 0,
                              range_friend = 0, effects = { 2, 0, 0 }, points = { 50, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } } or nil
    end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  include("combat").fight = function(_, e) cast[#cast + 1] = e and e.guid return true end
  on_input("instance gnomer")
  memory.woke, memory.inside = "used", LEAD_MAP == OUR_MAP
  for tick = 1, 30 do
    local t = tick + 6000
    local o = { tick = t, time = t / 4, guid = "0000000000000162", map = OUR_MAP, x = 2, y = 0, z = 0, facing = 0,
                health = 900, max_health = 900, power = 900, max_power = 1000, power_type = class == 4 and 3 or 0, base_mana = 300, level = 28,
                class = class, money = 10000, free_slots = 20,
                items = worn_bow and { { guid = "w", entry = 19561, worn = true, slot = 17, inventory_type = 15, count = 1 } } or {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
                objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = FOE, entry = 7849, name = "Mobile Alert System", hostile = true, dead = false, is_player = false,
                   health = foe_hp, max_health = 1000, x = foe_x, y = 0, z = 0, distance = foe_x - 2, unit_flags = 0, target = foe_on,
                   targeting_me = false, moving = false }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = lead_x, y = 0, z = 0, distance = math.abs(lead_x - 2),
                   health = 900, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = LEAD_MAP == OUR_MAP, online = true, distance = math.abs(lead_x - 2), x = lead_x, y = 0, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 28, dead = false }
    o.party[2] = { name = "Degmir", guid = "0000000000000401", unit = 3, in_view = true, online = true, distance = 4, x = -2, y = 0, z = 0,
                   health = 900, max_health = 900, power = 900, max_power = 1000, power_type = 0, level = 28, dead = false }
    o.units[3] = { guid = "0000000000000401", name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = -2, y = 0, z = 0, distance = 4,
                   health = 900, max_health = 900 }
    memory.now = o.time
    on_message("Degdan", string.format("st %s %d %.1f 0.0 0.0 none 300.0 0.0 0.0 none 0 0 0", LEAD_MAP == OUR_MAP and "fight" or "ready", LEAD_MAP, lead_x))
    decide(o)
  end
end
local function has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end

local HEALER = "0000000000000401"
local function to_him() for _, m in ipairs(moved) do if type(m) == "number" and m > 290 then return m end end end
LEAD_MAP, OUR_MAP = 90, 0
scene("Degzan", 8, 15, 1000, 500, HEALER)
expect(#cast > 0, "he inside, a fresh one on our healer: the mage fights", table.concat(said, " | "))
expect(not to_him(), "and is not sent to his place", to_him())
scene("Degbel", 4, 6, 1000, 500, HEALER)
expect(#cast > 0, "the rogue too", table.concat(said, " | "))
expect(not to_him(), "nor the rogue sent there", to_him())
LEAD_MAP, OUR_MAP = 90, 90
scene("Degzan", 8, 15, 1000, 1, HEALER)
expect(#cast == 0, "on one map a fresh one is left to the tank first, as before", #cast)
if bad > 0 then error(bad .. " wrong") end
