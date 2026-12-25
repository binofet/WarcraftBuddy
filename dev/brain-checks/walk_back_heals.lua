-- The tank walking a pack back has struck few of them: a healer's first heal
-- turned three of four on it, it went forward into them, and the tank walked
-- on past it to the corner (the Alliance 24s, Stockade, 2026-12-25 14:59:05).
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
  on_input("instance stocks")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 34, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 34, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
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

-- The priest at 0, the tank at `lead_x` on its way to the place at `spot`.
local function priest(phase, lead_hp, on, lead_x, spot, mate_hp)
  load_as("Degmir")
  for t = 6001, 6024 do
    local o = base(t, HEAL, 5, 0)
    add(o, "Degdan", LEAD, 1, lead_x, lead_hp)
    add(o, "Degzan", "0000000000000402", 8, -2, mate_hp or 600)
    for i = 1, 3 do foe(o, i, lead_x + 3, on) end
    memory.now = o.time
    on_message("Degdan", string.format("st %s 34 %.1f 0.0 0.0 f1300006ac000001 %.1f 0.0 0.0 none 0 0 0", phase, lead_x, spot))
    decide(o)
  end
end
priest("pull", 460, LEAD, 26, -10)
expect(healed == 0, "the tank at 77% on its way back: no heal yet", healed)
priest("pull", 250, LEAD, 26, -10)
expect(healed > 0, "at 42%: healed", healed)
priest("pull", 460, LEAD, 26, -10, 200)
expect(healed > 0, "another of ours at a third: healed", healed)
priest("pull", 460, HEAL, 26, -10)
expect(healed > 0, "they are on us: our own shield and heals", healed)
priest("fight", 460, LEAD, 10, 6)
expect(healed > 0, "the tank back and fighting: healed as before", healed)

-- Struck during the walk back, nothing left to cast: to the place, not into the pack.
load_as("Degmir")
include("combat").support = function() return false end
for t = 6001, 6024 do
  local o = base(t, HEAL, 5, 0)
  add(o, "Degdan", LEAD, 1, 20, 460)
  for i = 1, 3 do foe(o, i, 12, HEAL) end
  memory.now = o.time
  on_message("Degdan", "st pull 34 20.0 0.0 0.0 f1300006ac000001 -14.0 0.0 0.0 none 0 0 0")
  decide(o)
end
local all = table.concat(went, ", ")
expect(string.find(all, "-14 0", 1, true) and not string.find(all, "to " .. LEAD, 1, true), "struck: to where we fight, not to the tank among the pack", all)

-- The tank at 0 on its way to `spot`, the healer at `x` with foes on `on`.
local function tank(x, spot, on, extra)
  load_as("Degdan")
  memory.phase, memory.stop, memory.since = "pull", 1, 49990
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = spot, y = 0, z = 0 }, 3, { pull = 4 }, 12490
  for k, v in pairs(extra or {}) do memory[k] = v end
  local o = base(50000, LEAD, 1, 0)
  o.moving = true
  add(o, "Degmir", HEAL, 5, x, 500)
  for i = 1, 3 do foe(o, i, x + 2, on) end
  memory.now = o.time
  decide(o)
  for _, s in ipairs(said) do if string.find(s, "beside us", 1, true) then return s end end
end
local line = tank(-5, -30, HEAL)
expect(line and memory.plan == "hold" and memory.phase == "fight" and math.abs(memory.anchor.x) < 1, "three on the healer beside the tank, thirty yards short: fought here", table.concat(said, " | "))
expect(not tank(-5, -30, LEAD) and memory.phase == "pull", "all on the tank: walks on", table.concat(said, " | "))
expect(not tank(-25, -30, HEAL) and memory.phase == "pull", "the healer by the place, 25 yards on: walks on to it", table.concat(said, " | "))
expect(not tank(-5, -7, HEAL), "seven yards short of the place: walks on", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
