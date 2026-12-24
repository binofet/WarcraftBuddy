-- "fight N over" tells how far from the anchor the tank fought, after six
-- seconds to get there (dga fight 42, 2026-12-23 18:18: 31 yards out a second
-- in, walking back, and nothing after to say whether he got there).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [355] = "Taunt", [7386] = "Sunder Armor" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local function fight(at_x, plan)
  base("Degdan")
  memory.phase, memory.run = "fight", { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  memory.stop, memory.since = 5, -100000
  memory.on_map, memory.arrived = 34, 0
  memory.anchor, memory.plan = { x = 20, y = 0, z = 0 }, plan
  for tick = 1, 120 do
    local o = obs_of(50000 + tick, "0000000000000300", 1, { power = 250, max_power = 1000, x = at_x, in_combat = tick <= 60 })
    if tick <= 60 then
      o.units[1] = { guid = "F130000600000081", entry = 1707, name = "Defias Captive", hostile = true, dead = false, is_player = false, health = 1500,
                     max_health = 1500, x = at_x + 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0,
                     unit_flags = 0, target = o.guid }
    end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = at_x - 4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    decide(o)
  end
end

-- 1. Fought 20 yards from the anchor (the walk back over): told.
fight(0, "far")
local over = has("fight 49 over")
expect(over and string.find(over, "anchor_gap=20", 1, true), "fought away from the anchor: the gap on the over line", over or table.concat(said, " | "))
-- 2. Fought at the anchor: told as 0.
fight(20, "far")
over = has("fight 49 over")
expect(over and string.find(over, "anchor_gap=0", 1, true), "fought at the anchor: 0", over or table.concat(said, " | "))
-- 3. A hold plan (no walk back): nothing added.
fight(0, "hold")
over = has("fight 49 over")
expect(over and not string.find(over, "anchor_gap", 1, true), "a hold: nothing added", over or table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
