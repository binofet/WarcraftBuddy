-- Two of a pull turn to others at once: the boss is fetched first, though another is nearer.
-- (Nordan's five, Upper Spire, 2026-12-28 04:43:29, from Normir's recording: General
-- Drakkisath and an Elite Guard turned within half a second, the one Growl went to the
-- Guard, and Drakkisath killed the healer. A wipe.) Both ways the tank looks for them: on
-- the walk back after a pull, and in the fight.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [355] = "Taunt" }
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
    sight = function() return SIGHT end, move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id AT = g end,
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


local BOOK = { { id = 355, name = "Taunt", level = 10, passive = false } }
local cd = 0
local HOLDER   -- whom the server's threat list names for the second Convict; nil: no list
local PRESSES = {}   -- obs.presses for the next walk_back
local moved
local function walk_back(foe_on, extra)
  base("Degdan", { spellbook = function() return BOOK end, spell_count = function() return 1 end,
                   threat = function(g) return HOLDER and g == "f1300006ac000036" and { holder = HOLDER, age = 1 } or nil end,
                   cooldown = function() return cd end, move_to = function() moved = true return true end, path = function() return WAY end })
  moved = false
  memory.phase, memory.stop, memory.since = "pull", 1, 49990
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight = "far", { x = -30, y = 0, z = 0 }, 2, { pull = 4 }
  for k, v in pairs(extra or {}) do memory[k] = v end
  local o = obs_of(50000, "0000000000000300", 1, { in_combat = true, power = 320, moving = true, presses = PRESSES })
  local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 20,
                   x = -25, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
  end
  o.units[1] = { guid = "f1300006ac000049", entry = 1707, name = "Defias Convict", hostile = true, dead = false, health = 900, max_health = 900,
                 x = -4, y = 0, z = 0, distance = 4, target = "0000000000000300", in_combat = true, level = 24, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0 }
  o.units[2] = { guid = "f1300006ac000036", entry = 1707, name = "Defias Convict", hostile = true, dead = false, health = 900, max_health = 900,
                 x = -20, y = 0, z = 0, distance = 20, target = foe_on, in_combat = true, level = 24, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0 }
  for i, m in ipairs(o.party) do o.units[100 + i] = { guid = m.guid, name = m.name, x = m.x, y = 0, z = 0, distance = 20, is_player = true, health = 900, max_health = 900 } end
  o.units[1].x, o.units[1].distance = -16, 16   -- under some 15 yards they count as come, and are not looked at here
  o.units[1].target = o.party[4].guid
  o.units[2].entry, o.units[2].name = BOSS and 1716 or 1707, BOSS and "Bazil Thredd" or "Defias Convict"
  memory.now = o.time
  decide(o)
  return o
end
local function taunted() for _, c in ipairs(cast) do if c == "Taunt" then return true end end return false end


local NEAR, FAR = "f1300006ac000049", "f1300006ac000036"
local HEALER = string.format("%016x", 0x401)
BOSS = true
walk_back(HEALER)
expect(AT == FAR, "walking back: the boss on the healer before the nearer one", tostring(AT))
BOSS, AT = false, nil
walk_back(HEALER)
expect(AT == NEAR, "neither a boss: the nearer, as before", tostring(AT))
BOSS, AT = true, nil
walk_back("0000000000000300")
expect(AT == NEAR, "the boss is on us: the other is fetched", tostring(AT))
HOLDER, AT = "0000000000000300", nil
walk_back(HEALER)
expect(AT == NEAR, "the boss only looks at the healer for a cast, ours by the threat list: the other", tostring(AT))
HOLDER = nil

local function fight(boss_on, boss)
  base("Degdan", { spellbook = function() return BOOK end, spell_count = function() return 1 end })
  local on
  include("combat").fight = function(_, u) on = on or (type(u) == "table" and u.guid) end
  memory.phase, memory.run = "fight", { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  memory.stop, memory.since = 5, -100000
  memory.on_map, memory.arrived = 34, 0
  memory.anchor, memory.plan = { x = 0, y = 0, z = 0 }, "hold"
  for tick = 1, 4 do
    local o = obs_of(50000 + tick, "0000000000000300", 1)
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    local function foe(guid, entry, x, target)
      return { guid = guid, entry = entry, name = "foe " .. entry, hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500,
               x = x, y = 0, z = 0, distance = x, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x80000, in_combat = true, level = 24, target = target }
    end
    o.units[1] = foe(NEAR, 1707, 2, o.party[2].guid)
    o.units[2] = foe(FAR, boss and 1716 or 1707, 4, boss_on or o.guid)
    decide(o)
  end
  return on
end
expect(fight(HEALER, true) == FAR, "in the fight: the tank turns to the boss on the healer")
expect(fight(HEALER, false) == NEAR, "in the fight, no boss: to the nearer, as before")
expect(fight(nil, true) == NEAR, "in the fight, the boss on us: to the other")
if bad > 0 then error("failed: " .. bad) end
