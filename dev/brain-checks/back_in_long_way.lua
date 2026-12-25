-- Back in by the door after a death, the leader far on: the long way is walked.
-- (The Horde 61s, the Ramparts, 2026-12-25 15:55:00 to 15:56:19.)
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
  on_input("instance ramps")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 543, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 543, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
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


-- The priest at 0, walking, `left` yards to go; the leader `off` yards away; in by the door `ago` ticks before.
local function priest(off, left, ago)
  load_as("Ourmir")
  local stopped = 0
  wb.stop = function() stopped = stopped + 1 end
  memory.arrived, memory.arrived_time = 6000 - ago, (6000 - ago) / 4
  for t = 6001, 6024 do
    local o = base(t, HEAL, 5, 0)
    o.in_combat, o.moving, o.move_remaining, o.health = false, true, left, 600
    add(o, "Ourdan", LEAD, 1, off, 580)
    memory.now = o.time
    on_message("Ourdan", string.format("st ready 543 %.1f 0.0 0.0 none 0.0 0.0 0.0 none 0 0 0", off))
    decide(o)
  end
  for _, s in ipairs(said) do if string.find(s, "long way", 1, true) then return true end end
  return false
end
local function all() return table.concat(said, " | ") end
expect(not priest(166, 703, 200), "in by the door 50 s ago, the leader 166 yards off, 703 to walk: walked", all())
expect(priest(166, 703, 4000), "inside for long: stopped, as before", all())
expect(priest(45, 1200, 200), "the leader 45 yards off and 1200 to walk: stopped, as before", all())
if bad > 0 then error("failed: " .. bad) end
