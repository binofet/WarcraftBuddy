-- A leader that paces is no better than one that stands (dgh in Shadowfang
-- Keep, 2026-12-23 12:36-13:40: an hour pacing eleven yards, not one line):
-- ten minutes inside with no pull, kill or stop passed is said with what we
-- are about, and dealt with. And what kept it there: four spare bags put on
-- every minute with all four bag slots taken, and twenty level 83 "[DND]"
-- markers counted as foes.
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


-- 1. Bags: with four on, a spare stays in the pack; with three, it goes on.
local function bags(worn)
  local items = { { guid = "spare", entry = 5575, name = "Large Green Sack", bag = 255, slot = 25, inventory_type = 18, count = 1 } }
  for i = 1, worn do items[#items + 1] = { guid = "b" .. i, entry = 4245, name = "Small Silk Pack", bag = 255, slot = 18 + i, inventory_type = 18, count = 1 } end
  local equipped = {}
  base("Ragdan", { items = function() return items end, equip = function(g) equipped[#equipped + 1] = g return true end })
  local camp = include("camp")
  for tick = 3, 3 + 8 * 10, 8 do camp.room(obs_of(tick, "0000000000000156", 1, { in_combat = false, items = items, free_slots = 7 })) end
  return equipped
end
local four, three = bags(4), bags(3)
expect(#four == 0, "four bags on: no spare put on (the server refuses it)", table.concat(four, ","))
expect(three[1] == "spare", "three bags on: the spare goes on", table.concat(three, ","))

-- 2. A "[DND]" marker is no foe.
base("Ragdan")
local field = include("field")
local o = obs_of(100, "0000000000000156", 1, { in_combat = false })
for i = 1, 5 do
  o.units[i] = { guid = "F130008EB20000B" .. i, entry = 36530, name = "[DND] Valentine Boss - Vial Bunny", hostile = true, dead = false, is_player = false,
                 health = 13945, max_health = 13945, x = 5 + i, y = 0, z = 0, distance = 5 + i, unit_flags = 0, level = 83 }
end
expect(field.crowd(o, 45) == 0, "five [DND] markers: a crowd of none", field.crowd(o, 45))
-- 2b. Another player's pet, its master not flagged for fighting (0x8 without
-- 0x1000), is no foe; flagged, it is; a creature's own guardian (no 0x8) is.
do
  local function pet(flags) return { guid = "F14000028100131E", entry = 1863, name = "Succubus", hostile = true, dead = false, is_player = false,
                                     health = 779, max_health = 779, level = 21, distance = 2, x = 1, y = 0, z = 0, unit_flags = flags } end
  expect(field.real(pet(0x8)) == false, "a player's pet, not flagged for fighting: no foe")
  expect(field.real(pet(0x1008)) == true, "a player's pet flagged for fighting: a foe")
  expect(field.real(pet(0)) == true, "a creature's own guardian: a foe")
end

-- 3. Pacing eleven yards with nothing pulled for ten minutes: said, with
-- what we were about, and the stop given up the second time.
base("Ragdan")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 30, kills = 40, down = {} }
memory.stop, memory.phase = 2, "ready"
local alarm_at, gave_up
for tick = 1, 4 * 1300 do
  local x = (math.floor(tick / 12) % 2 == 0) and 0 or 11
  local o = obs_of(tick, "0000000000000156", 1, { in_combat = false, x = x, moving = true, move_remaining = 50 })
  for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = x - 3, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
  end
  memory.stop = 2   -- the stop never passed
  memory.run.pulls = 30
  decide(o)
  if not alarm_at and has("no progress for 10 min (1 time)") then alarm_at = tick end
  if not gave_up and has("no progress for 10 min (2 times)") then gave_up = tick end
end
expect(alarm_at and alarm_at >= 2400 and alarm_at < 2420, "ten minutes pacing with no progress: the alarm", tostring(alarm_at))
expect(has("phase=") and has("stop=2"), "the alarm says what we were about", has("no progress") or table.concat(said, " | "))
expect(gave_up and has("giving up"), "the second time: the stop given up", tostring(gave_up))

-- 3b. In a fight that does not end: who is still in it is said (Naxdan's five, Wailing Caverns, 2026-12-26: two hours, no word).
base("Ragdan")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 30, kills = 40, down = {} }
memory.stop, memory.phase, memory.inside, memory.woke = 2, "fight", true, "used"
memory.progress, memory.fighting, memory.fought = nil, 0, {}
memory.anchor = { x = 0, y = 0, z = 0, map = 34 }
for tick = 1, 2440 do
  local o = obs_of(tick, "0000000000000156", 1)
  o.party[1] = { name = "Degmir", guid = "0000000000000401", unit = 101, in_view = true, online = true, distance = 3, x = -3, y = 0, z = 0,
                 health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
  o.units[1] = { guid = "F130000F500000C1", entry = 3920, name = "Druid of the Fang", hostile = true, dead = false, is_player = false, health = 450, max_health = 900,
                 x = 30, y = 0, z = 0, distance = 30, unit_flags = 0x80000, level = 20, target = "0000000000000401", power_type = 0, max_power = 0, power = 0, moving = false, npc_flags = 0, dynamic_flags = 0, faction = 16 }
  memory.run.pulls, memory.run.kills = 30, 40
  decide(o)
end
expect(has("no progress for 10 min (1 time)") and has("in this fight still, ") and has("Druid of the Fang 30 yards off at 30 0 0, 50% health"), "a fight ten minutes old: who is in it, and where", has("in this fight") or has("no progress") or said[#said])

-- 4. A kept progress record of another shape is started again, not trusted.
base("Ragdan")
memory.progress = 12
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 30, kills = 40, down = {} }
memory.stop, memory.phase = 2, "ready"
local ok, err = true, nil
for tick = 1, 60 do
  local o = obs_of(tick, "0000000000000156", 1, { in_combat = false })
  o.party[1] = { name = "Degmir", guid = "0000000000000401", unit = 101, in_view = true, online = true, distance = 3, x = -3, y = 0, z = 0,
                 health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
  if tick == 1 or tick == 30 then memory.progress = 12 end
  local fine, e = pcall(decide, o)
  if not fine then ok, err = false, e end
end
expect(ok and type(memory.progress) == "table", "an old progress value: started again", tostring(err or memory.progress))

-- 5. Pacing two yards (dg4h, Shadowfang Keep, 2026-12-25 12:24-12:34): after
-- a minute it is said and the orders are traced for fifteen seconds; once
-- in ten minutes. Standing still a minute is not pacing. A pace mark of
-- another shape is started again.
local function pace(ticks, moving, seed)
  base("Ragdan")
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 30, kills = 40, down = {} }
  memory.stop, memory.phase = 2, "ready"
  if seed ~= nil then memory.pace = seed end
  local fine, e = true, nil
  for tick = 1, ticks do
    local x = moving and ((math.floor(tick / 12) % 2 == 0) and 0 or 2) or 0
    local o = obs_of(tick, "0000000000000156", 1, { in_combat = false, x = x, moving = moving, move_remaining = moving and 35 or 0 })
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = x - 3, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    memory.stop = 2
    local ok2, e2 = pcall(decide, o)
    if not ok2 then fine, e = false, e2 end
  end
  local n = 0
  for _, l in ipairs(said) do if string.find(l, "pacing: a minute within six yards", 1, true) then n = n + 1 end end
  return n, fine, e
end
local n, fine, e = pace(260, true)
expect(fine and n == 1 and type(memory.trace_till) == "number" and memory.trace_till >= 260, "a minute pacing two yards: said, the orders traced", tostring(n) .. " " .. tostring(e))
n = pace(1000, true)
expect(n == 1, "said once in ten minutes", n)
n = pace(260, false)
expect(n == 0, "a minute standing still is not pacing", n)
n, fine, e = pace(260, true, 12)
expect(fine and n == 1, "a pace mark of another shape: started again, no error", tostring(n) .. " " .. tostring(e))
n, fine, e = pace(260, true, { x = "a", tick = {}, moved = false })
expect(fine and n == 1, "a pace table of another shape: started again, no error", tostring(n) .. " " .. tostring(e))
if bad > 0 then error("failed: " .. bad) end
