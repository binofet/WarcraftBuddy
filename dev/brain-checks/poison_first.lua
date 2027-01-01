-- A poison of the last fight still on the tank: waited out before the next
-- pull (dungeon/whole.lua; the Blood Furnace, 2026-12-25 18:43:02).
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



local function lead(auras, ticks, opt)
  opt = opt or {}
  load_as("Degdan")
  wb.auras = function(g) return g == LEAD and auras or {} end
  wb.spell = function(id)
    if id == 34969 then return { id = id, name = "Poison", auras = { 3, 0, 0 }, points = { 36, 0, 0 }, effects = { 6 }, cost = 0, cost_percent = 0, cast_time = 0 } end
    if id == 16071 then return { id = id, name = "Curse of the Firebrand", auras = { 3, 0, 0 }, points = { 657, 0, 0 }, effects = { 6 }, periods = opt.told and { 60, 0, 0 } or nil, cost = 0, cost_percent = 0, cast_time = 0 } end
    if id == 71 then return { id = id, name = "Weakened", auras = { 22, 0, 0 }, points = { -50, 0, 0 }, effects = { 6 }, cost = 0, cost_percent = 0, cast_time = 0 } end
  end
  memory.phase, memory.stop = "walk", 1
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  if opt.shape then memory.poison_wait = opt.shape end
  local pulled
  for t = 50001, 50000 + ticks do
    local o = base(t, LEAD, 1, 0)
    o.in_combat = false
    for i, m in ipairs({ { "Degmir", HEAL, 5 }, { "Degzan", "0000000000000402", 8 }, { "Degvar", "0000000000000403", 9 }, { "Degbel", "0000000000000404", 4 } }) do
      add(o, m[1], m[2], m[3], -2 - i, 600)
      memory.heard[string.lower(m[1])] = { time = o.time, map = 34, role = i == 1 and "healer" or "dps", close = true }
    end
    foe(o, 1, 24, nil)
    local u = o.units[#o.units]
    u.target, u.unit_flags, u.in_combat = nil, 0, false
    memory.now = o.time
    decide(o)
    if not pulled and (memory.pulling or memory.phase == "pull" or memory.phase == "fight") then pulled = t - 50000 end
  end
  return pulled, table.concat(said, " | ")
end
local HARD = { { spell = 34969, harmful = true, stacks = 5, remaining = 25 } }
local before, t = lead({}, 200)
expect(before, "nothing on him: he pulls", t)
local at
at, t = lead(HARD, 150)
expect(not at and string.find(t, "Poison on us", 1, true), "the poison on him: no pull, said", tostring(at) .. " " .. t)
at, t = lead(HARD, 420)
expect(at and at >= 160, "forty seconds at most", tostring(at) .. " " .. t)
at = lead({ { spell = 34969, harmful = true, stacks = 1, remaining = 3 } }, 200)
expect(at == before, "a little of it: as before", tostring(at))
at = lead({ { spell = 71, harmful = true, stacks = 5, remaining = 25 } }, 200)
expect(at == before, "one that does no damage: as before", tostring(at))
at = lead({ { spell = 34969, harmful = true, stacks = 5, remaining = -1 }, { spell = 5, harmful = true } }, 200)
expect(at == before, "one without an end, or not known: as before", tostring(at))
-- One strike a minute: the forty seconds would spare us none that we know of (Maldan, the
-- Lower Spire, 2026-12-28 01:57:11, "about 49022 damage still to come").
local BURN = { { spell = 16071, harmful = true, stacks = 1, remaining = 224 } }
at, t = lead(BURN, 200)
expect(at == before, "one strike a minute: no wait", tostring(at) .. " " .. t)
at, t = lead(BURN, 200, { told = true })
expect(at == before, "the client telling the minute: the same", tostring(at) .. " " .. t)
local ok, err = pcall(lead, HARD, 20, { shape = { since = "x" } })
expect(ok, "memory of another shape: no error", err)
if bad > 0 then error("failed: " .. bad) end
