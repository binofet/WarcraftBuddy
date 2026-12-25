-- The melee fight a boss from behind, the tank excepted. (Herod, 2026-12-25
-- 15:44:00: six Cleaves on Ragbol, 49 to 85 degrees from the tank.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL = "0000000000000300", "0000000000000401"
local said, went, healed
local keep

local function load_as(name)
  said, went, healed = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  if not keep then memory = {} end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smarm")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 189, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 189, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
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


local ROGUE = "0000000000000160"
-- Herod at 0,0 on the tank at 4,0; the rogue at `deg` degrees from the tank, 4 yards out.
local function rogue(deg, o2)
  o2 = o2 or {}
  load_as("Ragbol")
  for t = 6001, 6001 + (o2.ticks or 23) do
    local o = base(t, ROGUE, 4, 4 * math.cos(math.rad(deg)))
    o.y, o.power_type, o.power = 4 * math.sin(math.rad(deg)), 3, 100
    add(o, "Ragdan", LEAD, 1, 4, 580)
    o.units[1].x, o.units[1].y, o.units[1].distance = 4, 0, 2
    o.units[2] = { guid = "f130000f870000f6", entry = o2.entry or 3975, name = "Herod", hostile = true, dead = false, health = 9000, max_health = 12000, x = 0, y = 0,
      z = 0, distance = 4, target = o2.on or LEAD, targeting_me = o2.on == ROGUE, in_combat = true, level = 40, unit_flags = 0x80000, npc_flags = 0,
      dynamic_flags = 0, faction = 67, power = 0, max_power = 0, moving = o2.moves or false }
    if o2.sleeper then
      o.units[3] = { guid = "f130000f87000099", entry = 4286, name = "Scarlet Soldier", hostile = true, dead = false, health = 900, max_health = 900, x = -8, y = 2,
        z = 0, distance = 9, target = "0000000000000000", level = 35, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 67, power = 0, max_power = 0 }
    end
    memory.now = o.time
    on_message("Ragdan", "st fight 189 4.0 0.0 0.0 f130000f870000f6 4.0 0.0 0.0 none 0 0 0")
    decide(o)
  end
  for _, s in ipairs(said) do if string.find(s, "behind Herod", 1, true) then return s end end
end
local function all() return table.concat(said, " | ") .. " / " .. table.concat(went, ", ") end
expect(rogue(70), "seventy degrees from the tank: goes behind", all())
expect(went[1] == "-3 2" or went[1] == "-3 1", "to 150 degrees, three yards out, on its own side", all())
expect(rogue(-70) and (went[1] == "-3 -2" or went[1] == "-3 -1"), "on the other side: round that way", all())
expect(not rogue(150), "behind already: stays", all())
expect(not rogue(70, { on = ROGUE }), "the boss on us: no", all())
expect(not rogue(70, { moves = true }), "the boss walking: no", all())
expect(not rogue(70, { entry = 4286 }), "no boss of a stop: as before", all())
expect(not rogue(70, { sleeper = true }), "one not in the fight by the spot: no", all())
rogue(70, { ticks = 40 })
local n = 0
for _, w in ipairs(went) do if w == "-3 2" or w == "-3 1" then n = n + 1 end end
expect(n > 0 and n <= 17, "it cannot get there: four seconds, then it fights", n)
keep = true
memory.behind_boss = "old"
expect(pcall(rogue, 70), "an old shape in memory: no error", all())
if bad > 0 then error("failed: " .. bad) end
