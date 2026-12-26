-- A big pull (dga, Kam Deepfury's block in the Stockade, 2026-12-23 11:26: one
-- of five pulled, four more over forty seconds, the healer dry, a wipe):
-- fought round a corner on cleared ground; the sheep on the second to arrive;
-- the healer's mana potion at 20% and her call at 15%, on which the tank uses
-- what he keeps; a wipe counted only when all five are down.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal" }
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

-- 1. The corner: the first crumb back that we cannot see from here.
base("Degdan", { sight = function(x, y, z) return x > -18 end })
local field = include("field")
memory.trail = { map = 34 }
for i = 12, 1, -1 do memory.trail[#memory.trail + 1] = { x = -4 * i, y = 0, z = 0 } end
local c = field.corner and field.corner({ x = 0, y = 0, z = 0, map = 34 }, 12, 35)
expect(c and c.x == -20, "a corner: the first crumb 12 to 35 yards back out of our sight", c and c.x)
-- 1b. Not one within the notice of another lot (the Alliance 36s, the
--     Cathedral, 2026-12-26 06:17:55: eighteen yards from a Centurion; five
--     more joined within ten seconds, a wipe): the next one back, else none.
local function centurion(x, y) return { { guid = "F130000600000077", name = "Scarlet Centurion", hostile = true, dead = false, health = 100, max_health = 100, x = x, y = y, z = 0, level = 38, unit_flags = 0 } } end
c = field.corner({ x = 0, y = 0, z = 0, map = 34, level = 36 }, 12, 35, nil, centurion(-14, 17))
expect(c and c.x < -20, "a corner in the notice of another lot: the next one back", c and c.x)
c = field.corner({ x = 0, y = 0, z = 0, map = 34, level = 36 }, 12, 35, nil, centurion(-28, 10))
expect(c == nil, "every corner in their notice: none", c and c.x)
c = field.corner({ x = 0, y = 0, z = 0, map = 34, level = 36 }, 12, 35, nil, centurion(20, 30))
expect(c and c.x == -20, "another lot far from it: the corner as before", c and c.x)
wb.sight = function() return true end
expect(field.corner and field.corner({ x = 0, y = 0, z = 0, map = 34 }, 12, 35) == nil, "no corner when all of it is in sight", "")

-- 2. The sheep on the second to arrive, on a big pull.
local function sleeper_with(big)
  base("Degdan")
  memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since, memory.big = 2, 1000, big
  for tick = 1, 12 do
    local o = obs_of(2000 + tick, "0000000000000300", 1)
    memory.fighting = memory.fighting or o.time - 5
    memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
    for i = 1, 2 do
      o.units[i] = { guid = "F13000060000000" .. i, entry = 1700 + i, name = "Defias " .. i, hostile = true, dead = false, is_player = false,
                     health = 1500, max_health = 1500, x = 2 + i, y = 0, z = 0, distance = 2 + i, moving = false,
                     power_type = 1, max_power = 0, power = 0, unit_flags = 0, target = o.guid }
    end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5,
                     x = -5, y = 0, z = 0, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degzan" and 1 or 0))
    end
    decide(o)
  end
  return memory.sleeper
end
expect(sleeper_with(true) ~= nil, "a big pull: two in, one is put to sleep", "none")
expect(sleeper_with(nil) == nil, "an ordinary pull: two in, nobody put to sleep (as before)", "one")

-- 3. The healer: a mana potion at 18%, the call at 12%.
local POT = { guid = "4000000000000099", entry = 3385 }
local function healer(share, answer, ticks, left)
  base("Degmir", {
    items = function() return { POT } end,
    item = function(e) return e == 3385 and { class = 0, subclass = 1, use_spell = 437, required_level = 0 } or nil end,
    spell = function(id) return id == 437 and { name = "Restore Mana", effects = { 30, 0, 0 }, points = { 455, 0, 0 } } or nil end,
  })
  memory.mana_pot = left
  local LEAD = "000000000000015B"
  local presses = {}
  for tick = 1, ticks or 6 do
    local o = obs_of(3000 + tick, "000000000000015C", 5, { power = share * 1500, max_power = 1500 })
    -- The server's answer to each potion pressed, a tick later.
    local n = #used
    o.presses = presses
    o.units[1] = { guid = "F130000600000031", entry = 1707, name = "Defias Inmate", hostile = true, dead = false, is_player = false,
                   health = 1400, max_health = 1400, x = 6, y = 0, z = 0, distance = 6, unit_flags = 0, target = LEAD }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 3, y = 0, z = 0, distance = 3,
                   health = 800, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 3, x = 3, y = 0, z = 0,
                   health = 800, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 34 3.0 0.0 0.0 %s 3.0 0.0 0.0 none 0 0", o.units[1].guid))
    decide(o)
    if #used > n then
      presses = { { id = 100 + tick, spell = 437, stage = answer or "launched", reason = answer == "failed" and 67 or nil, age = 0 } }
    end
  end
end
-- A reload from #279 leaves a tick number where the potion's table goes.
-- A reload from #279 leaves a tick number where the potion's table goes.
local ok, err = pcall(healer, 0.30, nil, 6, 1234)
expect(ok and used[1] == POT.guid, "a number left in memory.mana_pot by #279 does not break the healer", err)
healer(0.40)
local early = false
for _, t in ipairs(told) do if string.find(t, "oom", 1, true) then early = true end end
expect(#used == 0 and not early, "40% in a fight: no potion, no call", #used .. " | " .. table.concat(told, " | "))
healer(0.30)
expect(used[1] == POT.guid and has("mana potion drunk at 30%"), "30%: a mana potion, said when drunk", tostring(used[1]) .. " | " .. table.concat(said, " | "))
local called = false
for _, t in ipairs(told) do if t == "degdan: oom" then called = true end end
expect(called and has("low on mana: 30%"), "30%: the tank is told, and it is said", table.concat(told, " | ") .. " | " .. table.concat(said, " | "))
healer(0.30, "failed", 60)
expect(#used == 1 and has("not again this fight"), "refused as not ready (67): not pressed again this fight",
       #used .. " pressed | " .. table.concat(said, " | "))

-- 4. The tank told "oom" in a fight presses what he keeps for the worst.
base("Degdan", { spellbook = function() return { { id = 12975, name = "Last Stand", level = 20 } } end, spell_count = function() return 1 end })
memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
for tick = 1, 6 do
  local o = obs_of(4000 + tick, "0000000000000300", 1)
  memory.fighting = memory.fighting or o.time - 5
  memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
  o.units[1] = { guid = "F130000600000001", entry = 1701, name = "Defias", hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500,
                 x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0, target = o.guid }
  memory.now = o.time
  if tick == 2 then on_message("Degmir", "oom") end
  decide(o)
end
local stood = false
for _, s in ipairs(cast) do if s == "Last Stand" then stood = true end end
expect(stood and has("the healer is dry: Last Stand"), "told the healer is dry: Last Stand", table.concat(cast, ",") .. " | " .. table.concat(said, " | "))

-- 5. Wipes: the tank alone down is a tank death; all five down is a wipe.
base("Degdan")
memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
local function dead_tick(tick, others_dead)
  local o = obs_of(5000 + tick, "0000000000000300", 1, { dead = true, health = 0 })
  for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5,
                   x = -5, y = 0, z = 0, health = others_dead and 0 or 900, max_health = 900, power = 900, max_power = 900, power_type = 0,
                   level = 25, dead = others_dead }
  end
  memory.now = o.time
  decide(o)
end
for tick = 1, 8 do dead_tick(tick, false) end
expect((memory.run.tank_deaths or 0) == 1 and (memory.run.wipes or 0) == 0, "the tank alone down: a tank death, no wipe",
       (memory.run.tank_deaths or 0) .. " tank deaths, " .. (memory.run.wipes or 0) .. " wipes")
for tick = 9, 16 do dead_tick(tick, true) end
expect((memory.run.wipes or 0) == 1 and has("wipe: all five down"), "then all five down: one wipe", (memory.run.wipes or 0) .. " wipes")

-- 6. Netted short of the anchor in sight of what is not pulled: he fights
-- there while held, and walks on to the anchor when free; never "we fight here".
local moved = {}
base("Degdan", { sight = function(g) return g == "F130000600000077" end,
                 move_to = function(x, y, z) moved[#moved + 1] = { x = x, y = y } return true end })
memory.phase, memory.run = "pull", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since, memory.plan, memory.big = 2, 6000, "far", true
memory.anchor = { x = -13, y = 0, z = 0 }
for tick = 1, 40 do
  -- Free from tick 25, walking a yard a tick toward the anchor when asked.
  local o = obs_of(6000 + tick, "0000000000000300", 1, { rooted = tick <= 24, x = #moved > 0 and tick > 24 and math.max(-13, 24 - tick) or 0 })
  memory.fighting = memory.fighting or o.time - 3
  o.units[1] = { guid = "F130000600000001", entry = 1701, name = "Defias Convict", hostile = true, dead = false, is_player = false, health = 1500,
                 max_health = 1500, x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0,
                 target = o.guid }
  o.units[2] = { guid = "F130000600000077", entry = 1666, name = "Kam Deepfury", hostile = true, dead = false, is_player = false, health = 1500,
                 max_health = 1500, x = 20, y = 5, z = 0, distance = 21, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0 }
  memory.now = o.time
  decide(o)
end
local went = false
for _, m in ipairs(moved) do if m.x == -13 then went = true end end
expect(has("in sight of 1 not yet pulled: on to it when free") and not has("we fight here") and went,
       "held short in sight of Kam: fights there, then on to the anchor", tostring(went) .. " | " .. table.concat(said, " | "))

-- 7. The healer with no sight of the tank steps up from the fight's start.
local toward = {}
base("Degmir", { sight = function() return false end, approach = function(g) toward[#toward + 1] = g return true end })
for tick = 1, 8 do
  local LEAD = "000000000000015B"
  local o = obs_of(7000 + tick, "000000000000015C", 5, { power = 1400, max_power = 1500 })
  o.units[1] = { guid = "F130000600000031", entry = 1707, name = "Defias Inmate", hostile = true, dead = false, is_player = false,
                 health = 1400, max_health = 1400, x = 16, y = 0, z = 0, distance = 16, unit_flags = 0, target = LEAD }
  o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 14, y = 0, z = 0, distance = 14,
                 health = 800, max_health = 900 }
  o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 14, x = 14, y = 0, z = 0,
                 health = 800, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
  memory.now = o.time
  on_message("Degdan", string.format("st fight 34 14.0 0.0 0.0 %s 14.0 0.0 0.0 none 0 0", o.units[1].guid))
  decide(o)
end
expect(has("no sight of the tank, 14 yards: stepping up") and toward[1] == "000000000000015B", "no sight of the tank: she steps up before any heal fails",
       table.concat(said, " | "))

-- 7a. Shot at from 33 yards by one that stands there: out of its sight, not
--     to the tank, whom it does not follow (dg5a Ramparts, 2026-12-25 13:03).
local aside
toward = {}
base("Degmir", { sight = function(x, y, z, x2) if x2 and x2 > 20 then return y <= 4 end return true end,
                 path = function(x, y) return { length = math.sqrt(x * x + y * y), partial = false } end,
                 move_to = function(x, y) aside = aside or { x = x, y = y } return true end,
                 approach = function(g) toward[#toward + 1] = g return true end })
for tick = 1, 16 do
  local LEAD = "000000000000015B"
  local o = obs_of(7200 + tick, "000000000000015C", 5, { power = 1400, max_power = 1500 })
  o.units[1] = { guid = "F130000600000031", entry = 17270, name = "Bleeding Hollow Archer", hostile = true, dead = false, is_player = false,
                 health = 1400, max_health = 1400, x = 33, y = 0, z = 0, distance = 33, unit_flags = 0, moving = false, target = o.guid, targeting_me = true }
  o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 3, y = 0, z = 0, distance = 3,
                 health = 900, max_health = 900 }
  o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 3, x = 3, y = 0, z = 0,
                 health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
  memory.now = o.time
  on_message("Degdan", string.format("st fight 34 3.0 0.0 0.0 %s 3.0 0.0 0.0 none 0 0", o.units[1].guid))
  decide(o)
end
expect(has("1 shooting at us from 33 yards: out of their sight") and aside and aside.y > 4, "shot at from afar: she steps out of its sight",
       tostring(aside and aside.y) .. " | " .. table.concat(said, " | "))

-- 7a2. The mage, the tank on one beside him, another standing 28 yards off and
--     shooting: after four seconds of it that one is killed first (los.lua).
local LEAD7 = "000000000000015B"
base("Degzan", {})
for tick = 1, 40 do
  local o = obs_of(7300 + tick, "000000000000015D", 8, { power = 1400, max_power = 1500 })
  o.units[1] = { guid = "F130000600000031", entry = 1707, name = "Defias Inmate", hostile = true, dead = false, is_player = false,
                 health = 1400, max_health = 1400, x = 4, y = 0, z = 0, distance = 4, unit_flags = 0, moving = false, target = LEAD7 }
  o.units[2] = { guid = LEAD7, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 3, y = 0, z = 0, distance = 3,
                 health = 900, max_health = 900 }
  o.units[3] = { guid = "F130000600000032", entry = 17270, name = "Bleeding Hollow Archer", hostile = true, dead = false, is_player = false,
                 health = 1400, max_health = 1400, x = 28, y = 0, z = 0, distance = 28, unit_flags = 0, moving = false, target = LEAD7 }
  o.party[1] = { name = "Degdan", guid = LEAD7, unit = 2, in_view = true, online = true, distance = 3, x = 3, y = 0, z = 0,
                 health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
  memory.now = o.time
  on_message("Degdan", string.format("st fight 34 3.0 0.0 0.0 %s 3.0 0.0 0.0 none 0 0", o.units[1].guid))
  decide(o)
end
expect(has("Bleeding Hollow Archer shoots at us from 28 yards: killed first"), "one that stands and shoots: the mage kills it first", table.concat(said, " | "))

-- 7b. The tank 8 yards down in deep water (dgh BFD 05:45, Ragdan under a
--     Threshfin): she swims to him, not a walk along the bank above.
local function under(water)
  local swam
  toward = {}
  base("Degmir", { sight = function() return false end, approach = function(g) toward[#toward + 1] = g return true end,
                   water = water and function(x, y, z) return 12, 0, -14 end or nil,
                   swim_to = function(x, y, z) swam = { x = x, y = y, z = z } return true end, path = function() return { length = 14 } end })
  if not water then wb.water = nil end
  for tick = 1, 8 do
    local LEAD = "000000000000015B"
    local o = obs_of(7100 + tick, "000000000000015C", 5, { power = 1400, max_power = 1500 })
    o.units[1] = { guid = "F130000600000031", entry = 1707, name = "Defias Inmate", hostile = true, dead = false, is_player = false,
                   health = 1400, max_health = 1400, x = 16, y = 0, z = -8, distance = 18, unit_flags = 0, target = LEAD }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 14, y = 0, z = -8, distance = 16,
                   health = 800, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 16, x = 14, y = 0, z = -8,
                   health = 800, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 34 14.0 0.0 -8.0 %s 14.0 0.0 -8.0 none 0 0", o.units[1].guid))
    decide(o)
  end
  return swam
end
local swam = under(true)
expect(swam and swam.x == 14 and swam.z == -8 and has("swim: to 14 0 -8"), "the tank down in deep water out of sight: she swims to him",
       tostring(swam and swam.x) .. " | " .. table.concat(said, " | "))
expect(not under(false) and toward[1] == "000000000000015B", "no water there: she steps up on foot as before", table.concat(said, " | "))

-- 7c. The tank's body 8 yards down in deep water, the Resurrection refused
--     for want of sight (dgh BFD 05:46-06:00): she swims to the body.
do
  local swam
  base("Degmir", { water = function() return 12, 0, -14 end, swim_to = function(x, y, z) swam = { x = x, y = y, z = z } return true end,
                   path = function() return { length = 14 } end })
  local LEAD = "000000000000015B"
  memory.on_map, memory.arrived = 34, 0
  for tick = 1, 12 do
    local o = obs_of(7200 + tick, "000000000000015C", 5, { power = 1400, max_power = 1500, in_combat = false })
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 7, x = 3, y = 0, z = -6.5,
                   health = 0, max_health = 900, power = 0, max_power = 1000, power_type = 1, level = 25, dead = true, is_leader = true }
    o.party_leader = LEAD
    memory.hidden = { [LEAD] = 7200 }
    memory.now = o.time
    on_message("Degdan", "st ready 34 3.0 0.0 -6.5 none 3.0 0.0 -6.5 none 0 0")
    decide(o)
  end
  expect(swam and swam.z == -6.5, "the body down in deep water out of sight: she swims to it", table.concat(said, " | "))
end

-- 7d. The raise refused for want of sight three minutes, the swim refused
--     too (dgh BFD 05:46-06:07): she tells him to release, and says why.
local function unraised(ticks)
  base("Degmir", { water = function() return 12, 0, -14 end, swim_to = function() return false, "a wall is in the way" end,
                   path = function() return { length = 14 } end })
  local LEAD = "000000000000015B"
  memory.on_map, memory.arrived = 34, 0
  for i = #told, 1, -1 do told[i] = nil end
  for tick = 1, ticks do
    local o = obs_of(9000 + tick, "000000000000015C", 5, { power = 1400, max_power = 1500, in_combat = false })
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 7, x = 3, y = 0, z = -6.5,
                   health = 0, max_health = 900, power = 0, max_power = 1000, power_type = 1, level = 25, dead = true, is_leader = true }
    o.party_leader = LEAD
    memory.hidden = memory.hidden or {}
    memory.hidden[LEAD] = 9000 + tick - 2
    memory.now = o.time
    on_message("Degdan", "st ready 34 3.0 0.0 -6.5 none 3.0 0.0 -6.5 none 0 0")
    decide(o)
  end
end
local function releases() local n = {} for _, t in ipairs(told) do if string.find(t, ": release$") then n[#n + 1] = t end end return n end
unraised(700)
expect(#releases() == 0, "under three minutes of it: no release told", table.concat(releases(), " | "))
unraised(760)
local said_why = has("cannot reach Degdan's body")
expect(#releases() == 1 and releases()[1] == "degdan: release" and said_why, "three minutes of it: told to release, said why",
       table.concat(releases(), " | ") .. " || " .. tostring(said_why))

-- 7e. Something planted at our feet mid-fight, two seconds watched (dga Gnomeregan 06:03:31: three
--     Dark Iron Land Mines 2-3 yards off Degmir): off it, nine yards; one that
--     walked in from far off is fought where it is.
local function planted(first_at, by_tank, reach, rooted, kind, idle, entry)   -- reach: the row knows it, and it stays where it came; kind: it is on the tank, and of this type
  local went
  base("Degmir", { move_to = function(x, y, z) went = { x = x, y = y } return true end,
                   creature = function(e) return { type = e == (entry or 7527) and (kind or 9) or 7, rank = 1 } end })
  local LEAD = "000000000000015B"
  include("instances").instances.stocks.planted = reach and { [7527] = reach } or nil
  for tick = 1, 16 do
    local o = obs_of(9500 + tick, "000000000000015C", 5, { power = 1400, max_power = 1500, rooted = rooted })
    local d = (tick <= 10 or reach) and first_at or 2
    local mx = by_tank and (tick <= 12 and 13 or 6) or -d     -- beside the tank (14 0): we 13 yards off, then come up to 6
    o.units[1] = { guid = "F130000600000031", entry = 1707, name = "Defias Inmate", hostile = true, dead = false, is_player = false,
                   health = 1400, max_health = 1400, x = 16, y = 0, z = 0, distance = 16, unit_flags = 0, target = LEAD }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 14, y = 0, z = 0, distance = 14,
                   health = 800, max_health = 900 }
    if tick >= 10 then
      o.units[3] = { guid = "F130000600000099", entry = entry or 7527, name = "Goblin Land Mine", hostile = true, dead = false, is_player = false,
                     health = 500, max_health = 500, x = by_tank and 13 or -d, y = 0, z = 0, distance = by_tank and mx or d, moving = tick == 10 and first_at > 6 and not reach, unit_flags = kind and 0 or 0x20004, target = kind and not idle and LEAD or nil }
      if by_tank then o.x = 13 - mx end
    end
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 14, x = 14, y = 0, z = 0,
                   health = 800, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 34 14.0 0.0 0.0 %s 14.0 0.0 0.0 none 0 0", o.units[1].guid))
    decide(o)
  end
  return went
end
local went7e = planted(2)
expect(went7e and went7e.x > 6 and has("off Goblin Land Mine, planted 2 yards from us: out of their reach"), "planted at our feet mid-fight: out of its reach, said",
       tostring(went7e and went7e.x) .. " | " .. table.concat(said, " | "))
-- 7e1. Sneed out of his Shredder, VanCleef's Blackguards: they come into being
--      beside us and stand, and fight one of us. 953 steps off such by 26 December.
went7e = planted(2, false, nil, nil, 7)
expect(not has("off Goblin Land Mine"), "on the tank and no totem: it fights, we stay", table.concat(said, " | "))
went7e = planted(2, false, nil, nil, 7, true)
expect(not has("off Goblin Land Mine"), "one that can walk and strike and looks at none of us just now (it casts): not stepped off", table.concat(said, " | "))
went7e = planted(2, false, nil, nil, 6, true, 10383)
expect(went7e and has("off Goblin Land Mine"), "a Broken Cadaver, which blows up: stepped off, though it can walk", table.concat(said, " | "))
went7e = planted(2, false, nil, nil, 11)
expect(has("off Goblin Land Mine"), "a totem, its target one of us: off it all the same", table.concat(said, " | "))
went7e = planted(2, false, nil, nil, 10)
expect(has("off Goblin Land Mine"), "a bomb by its type, the same", table.concat(said, " | "))
went7e = planted(2, false, 15, nil, 7)
expect(has("off Goblin Land Mine"), "its reach is in the row: off it, whatever its target", table.concat(said, " | "))
went7e = planted(20)
expect(not has("off Goblin Land Mine"), "one that walked in from twenty yards: not taken for planted", table.concat(said, " | "))
expect(not has("off Defias Inmate"), "one beside us from the first look (a load, a door): not taken for planted", table.concat(said, " | "))
-- 7e2. How far it reaches is in the row (Mennu's totems, the Slave Pens,
--      2026-12-26 06:17:12: Fire Nova to 15 yards, all five 12 yards off and
--      struck for 2,006 to 2,660 each).
went7e = planted(13, false, 15)
expect(went7e and went7e.x + 13 >= 15 and has("off Goblin Land Mine, planted 13 yards"), "one that reaches 15 yards, we at 13: off it, beyond the fifteen",
       tostring(went7e and went7e.x) .. " | " .. table.concat(said, " | "))
went7e = planted(2, false, 0)
expect(not has("off Goblin Land Mine"), "one that harms nobody: we stay", table.concat(said, " | "))
went7e = planted(2, false, 15, true)
expect(not has("off Goblin Land Mine") and not (went7e and went7e.x > 10), "rooted: no walk off it is ordered, the tick is for the fight",
       tostring(went7e and went7e.x) .. " | " .. table.concat(said, " | "))
include("instances").instances.stocks.planted = nil
-- 7f. Planted at the tank's feet while we stood 13 yards back (dga 07:46: the
--     healer came up to the tank and died on the mines): off it when we come near.
went7e = planted(2, true)
expect(went7e and went7e.x < 7 and has("off Goblin Land Mine, planted 6 yards from us: out of their reach"),
       "planted beside the tank while we stood back: off it when we come near", tostring(went7e and went7e.x) .. " | " .. table.concat(said, " | "))

-- 7g. The tank too, when they plant at his feet (dga 07:46): off them, and
--     what is at him follows.
local function tank_mine(IDLE, check)
  local went
  base("Degdan", { move_to = function(x, y, z) went = { x = x, y = y } return true end })
  memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since, memory.on_map, memory.arrived = 2, 1000, 34, 0
  for tick = 1, 16 do
    local o = obs_of(9700 + tick, "0000000000000300", 1)
    memory.fighting = memory.fighting or o.time - 5
    memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
    for i = 1, 2 do
      o.units[i] = { guid = "F13000060000000" .. i, entry = 1700 + i, name = "Dark Iron Agent " .. i, hostile = true, dead = false, is_player = false,
                     health = 1500, max_health = 1500, x = 2 + i, y = 0, z = 0, distance = 2 + i, moving = false,
                     power_type = 1, max_power = 0, power = 0, unit_flags = 0, target = o.guid }
    end
    if tick >= 10 then
      o.units[3] = { guid = "F130000600000098", entry = 8035, name = "Dark Iron Land Mine", hostile = true, dead = false, is_player = false,
                     health = 500, max_health = 500, x = -1.5, y = 0.5, z = 0, distance = 1.6, moving = false, power_type = 1, max_power = 0, power = 0,
                     unit_flags = 0x20004, target = o.guid }
    end
    if IDLE then
      o.units[4] = { guid = "F130000600000077", entry = 6229, name = "Mechanized Guardian", hostile = true, dead = false, is_player = false,
                     health = 2000, max_health = 2000, x = 26, y = 0, z = 0, distance = 26, moving = false, power_type = 1, max_power = 0, power = 0,
                     unit_flags = 0 }
    end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 14,
                     x = -14, y = 0, z = 0, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degzan" and 1 or 0))
    end
    decide(o)
  end
  check(went)
end
tank_mine(false, function(went)
  expect(went and (went.x - -1.5) ^ 2 + (went.y - 0.5) ^ 2 >= 100 and has("off Dark Iron Land Mine, planted 2 yards from us: out of their reach"),
         "the tank, a mine planted at his feet: off it out of its reach, said", tostring(went and went.x) .. " " .. tostring(went and went.y) .. " | " .. table.concat(said, " | "))
end)
-- 7g. One we have not woken stands 26 yards off the way straight away from
--     the mine: the step is not toward it (dga Gnomeregan 16:07:49-16:09:10,
--     five steps off mines into the next packs; a wipe).
tank_mine(true, function(went)
  expect(went and (went.x - -1.5) ^ 2 + (went.y - 0.5) ^ 2 >= 100 and (went.x - 26) ^ 2 + went.y ^ 2 >= 24 * 24,
         "a pack not woken on the straight way off the mine: out of its reach, not nearer the pack",
         tostring(went and went.x) .. " " .. tostring(went and went.y))
end)

-- 8. A sleeper marked before the pull is kept until it comes, with one foe in.
base("Degdan")
memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since, memory.big = 2, 1000, true
memory.sleeper, memory.slept_at = "F130000600000009", 8001
for tick = 1, 60 do
  local o = obs_of(8000 + tick, "0000000000000300", 1)
  memory.fighting = memory.fighting or o.time - 3
  memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
  o.units[1] = { guid = "F130000600000001", entry = 1701, name = "Defias Convict", hostile = true, dead = false, is_player = false, health = 1500,
                 max_health = 1500, x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0,
                 target = o.guid }
  o.units[2] = { guid = "F130000600000009", entry = 1709, name = "Defias Insurgent", hostile = true, dead = false, is_player = false, health = 1500,
                 max_health = 1500, x = 25, y = 0, z = 0, distance = 25, moving = false, power_type = 0, max_power = 500, power = 500, unit_flags = 0 }
  for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5,
                   x = -5, y = 0, z = 0, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 25, dead = false }
    memory.now = o.time
    on_message(n, string.format("hi 34 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degzan" and 1 or 0))
  end
  decide(o)
end
expect(memory.sleeper == "F130000600000009", "the marked sleeper is kept while it has not come", tostring(memory.sleeper))

-- The leader's opening on one that summons ("st shoot", no fight yet): a
-- shooter goes for it; the healer does not; on "st pull" nobody does.
local function opening_member(name, class, phase)
  local SUMMONER = "F130001EA9000041"
  local at = {}
  local function to(kind) return function(a, b) if a == SUMMONER or b == SUMMONER then at[#at + 1] = kind end return true end end
  base(name, { approach = to("approach"), attack = to("attack"), cast = to("cast"), target = to("target"), shoot = to("shoot"), spell = function() return nil end })
  memory.on_map, memory.arrived = 34, 0
  for tick = 1, 8 do
    local LEAD = "000000000000015B"
    local o = obs_of(9000 + tick, "000000000000015D", class, { power = 1400, max_power = 1500, in_combat = false })
    o.units[1] = { guid = SUMMONER, entry = 7849, name = "Mobile Alert System", hostile = true, dead = false, is_player = false, in_combat = false,
                   health = 700, max_health = 700, x = 30, y = 0, z = 0, distance = 30, unit_flags = 0, target = "0000000000000000" }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 2, y = 0, z = 0, distance = 2,
                   health = 900, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 2, x = 2, y = 0, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st %s 34 2.0 0.0 0.0 %s 2.0 0.0 0.0 none 0 0", phase, SUMMONER))
    decide(o)
  end
  return #at, table.concat(at, " ")
end
local n8, how8 = opening_member("Degzan", 8, "shoot")
expect(n8 > 0, "the opening: the mage goes for the summoner", how8 .. " | " .. tostring(memory.branch) .. " | " .. table.concat(said, " | "))
local n5 = opening_member("Degmir", 5, "shoot")
expect(n5 == 0, "the opening: the healer does not", tostring(n5))
local n8p = opening_member("Degzan", 8, "pull")
expect(n8p == 0, "an ordinary pull: the mage does not shoot first", tostring(n8p))
if bad > 0 then error("failed: " .. bad) end
