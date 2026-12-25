-- The tank walks with somebody who is struck: it fights beside him. (The
-- Horde 19s, the Disciple of Naralex, 2026-12-25 15:27:12: back about 35 yards,
-- and he was dead at 15:27:50 among those that had joined.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL = "0000000000000300", "0000000000000401"
local said, went, healed

local function load_as(name)
  said, went, healed = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance wcd")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 43, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 43, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
           power_type = class == 1 and 1 or 0, base_mana = 300, level = 24, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function add(o, name, guid, class, x, hp)
  local d = math.abs(x - o.x)
  o.units[#o.units + 1] = { guid = guid, name = name, class = class, is_player = true, hostile = false, dead = false, x = x, y = 0, z = 0, distance = d,
                            health = hp, max_health = 600, unit_flags = 0x80000 }
  o.party[#o.party + 1] = { name = name, guid = guid, unit = #o.units, in_view = true, online = true, distance = d, x = x, y = 0, z = 0, health = hp,
                            max_health = 600, power = 900, max_power = 1000, power_type = 0, level = 24, dead = false }
end
local function foe(o, i, x, on)
  o.units[#o.units + 1] = { guid = "f1300006ac00000" .. i, entry = 1707, name = "Defias Captive", hostile = true, dead = false, health = 900, max_health = 900,
    x = x, y = 0, z = 0, distance = math.abs(x - o.x), target = on, targeting_me = on == o.guid, in_combat = true, level = 23, unit_flags = 0x80000,
    npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0, moving = false }
end


local HIM = "f130000e5e000089"
-- The tank at 0 with its place at `spot`; he at `x`, three foes beside him on `on`.
local function tank(x, spot, on, o2)
  o2 = o2 or {}
  load_as("Degdan")
  memory.phase, memory.stop, memory.since = "pull", 1, 49990
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = spot, y = 0, z = 0 }, 3, { pull = 4 }, 12490
  memory.chore = { name = "the Disciple of Naralex's walk", tries = 1, walk = 0, chosen = 49000, following = not o2.alone and HIM or nil }
  local o = base(50000, LEAD, 1, 0)
  add(o, "Degmir", HEAL, 5, -3, 500)
  if not o2.gone then
    o.units[#o.units + 1] = { guid = HIM, entry = 3678, name = "Disciple of Naralex", hostile = false, dead = o2.dead or false, health = o2.dead and 0 or 900,
      max_health = 1299, x = x, y = 0, z = 0, distance = math.abs(x), level = 20, unit_flags = 0x80000, npc_flags = 1, dynamic_flags = 0, faction = 35 }
  end
  for i = 1, 3 do foe(o, i, x + 2, on) end
  memory.now = o.time
  decide(o)
  for _, s in ipairs(said) do if string.find(s, "beside them", 1, true) then return s end end
end
local function all() return table.concat(said, " | ") .. " / " .. table.concat(went, ", ") .. " / " .. tostring(memory.plan) .. " " .. tostring(memory.anchor and memory.anchor.x) end
expect(tank(25, -30, HIM) and memory.plan == "hold" and memory.anchor.x == 25, "three on him, our place 55 yards back: the place is where he is", all())
expect(table.concat(went, ", "):find("25 0", 1, true), "and the tank goes there", all())
expect(tank(4, -30, HIM) and memory.phase == "fight" and #went == 0 or not table.concat(went, ","):find("-30", 1, true), "he beside the tank: fought here, no step back", all())
expect(not tank(25, 22, HIM) and memory.anchor.x == 22, "our place three yards from him: kept", all())
expect(not tank(25, -30, LEAD) and memory.anchor.x == -30, "all on the tank, none on him: as before", all())
expect(not tank(25, -30, HIM, { dead = true }), "he is dead: as before", all())
expect(not tank(25, -30, HIM, { gone = true }), "he is not in view: as before", all())
expect(not tank(25, -30, HIM, { alone = true }), "we walk with nobody: as before", all())
if bad > 0 then error("failed: " .. bad) end
