-- One we set out to pull and cannot reach: half a minute left alone, the
-- third time ten minutes, said each time (dgh in Shadowfang Keep, 2026-12-23
-- 12:36-13:30: two Moonwalkers in turn for fifty-four minutes, not a line).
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
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {},
              party = { { name = "Ragbol", guid = "0000000000000404", in_view = true, online = true, distance = 3, x = 0, y = 0, z = 0,   -- one of ours: nobody pulls alone (whole.lua)
                          health = 900, max_health = 900, power = 100, max_power = 100, power_type = 3, level = 25, dead = false } }, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end


local MW = "F130000F0D00003D"
base("Ragdan")
on_input("instance sfk")
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop = 2
-- A kept entry from before this change: no count.
memory.skip = { [MW] = { tick = 100, distance = 34 } }
local tick = 20000
for round = 1, 3 do
  memory.phase, memory.pulling, memory.since = "pull", MW, tick
  for i = 1, 104 do
    tick = tick + 1
    -- Pacing, as live: six yards further each round (so no "stalled").
    local o = obs_of(tick, "0000000000000157", 1, { map = 33, x = -180 + 6 * round, y = 2225, z = 77, in_combat = false })
    o.units[1] = { guid = MW, entry = 3853, name = "Shadowfang Moonwalker", hostile = true, dead = false, is_player = false, health = 1212,
                   max_health = 1212, x = -150, y = 2240, z = 90, distance = 34, moving = false, power_type = 0, max_power = 500, power = 500,
                   unit_flags = 0 }
    memory.now = o.time
    decide(o)
    if memory.phase ~= "pull" then break end
  end
end
local s = memory.skip[MW]
expect(s and s.n == 3 and s.long, "three times not reached: left alone for ten minutes", s and tostring(s.n))
expect(has("not pulling Shadowfang Moonwalker (not reached in 25 s), 1 time") and has("3 times: left alone ten minutes"),
       "each time said, the third with the ten minutes", table.concat(said, " | "))
-- Left for a shut door: only while it is shut (Ragdan's five, the Cathedral, 2026-12-27
-- 13:22:58: Fairbanks for ten minutes, his door opened eleven seconds later).
local function at_door(shut, ticks, begin, aside)   -- `aside`: every other tick we stand where the straight line passes the door by
  for i = 1, ticks do
    tick = tick + 1
    if begin and memory.phase ~= "pull" then memory.phase, memory.pulling, memory.since = "pull", MW, tick end
    local o = obs_of(tick, "0000000000000157", 1, { map = 33, x = -165, y = aside and tick % 2 == 0 and 2290 or 2240, z = 90, in_combat = false })
    o.units[1] = { guid = MW, entry = 3853, name = "Shadowfang Moonwalker", hostile = true, dead = false, is_player = false, health = 1212,
                   max_health = 1212, x = -150, y = 2240, z = 90, distance = 15, moving = false, power_type = 0, max_power = 500, power = 500,
                   unit_flags = 0 }
    o.objects[1] = { guid = "F110000000000001", entry = 1, name = "Cell", type = 0, ready = shut, flags = 0, x = -157, y = 2240, z = 90, distance = 8 }
    memory.now = o.time
    decide(o)
    if not begin and memory.phase == "pull" and memory.pulling == MW then return true end
  end
  return false
end
memory.skip = {}
at_door(true, 3, true)
s = memory.skip[MW]
expect(s and s.long and has("not pulling Shadowfang Moonwalker (behind a door), 3 times: left alone ten minutes"), "behind a shut door three times: ten minutes", s and tostring(s.n))
memory.phase = "ready"
expect(not at_door(true, 200), "still shut: left alone")
expect(at_door(false, 200), "the door open: pulled, the ten minutes over with it", table.concat(said, " | "))
memory.phase = "ready"
memory.skip = { [MW] = { tick = tick, distance = 15, n = 3, long = true } }
expect(not at_door(false, 200), "left for another reason: an open door changes nothing")
-- The same door shut, seen past it from a step aside: the count goes on (Degdan's five,
-- Shadowfang Keep, 2026-12-27 15:47:27 and on: "1 time" over and over).
said, memory.phase, memory.skip = {}, "ready", {}
at_door(true, 3, true)
memory.phase = "ready"
expect(memory.skip[MW] and memory.skip[MW].long and not at_door(true, 200, nil, true) and memory.skip[MW].long, "shut, and we stand aside of it now and then: still left alone", table.concat(said, " | "))
memory.phase, memory.skip = "ready", { [MW] = { tick = tick, distance = 15, n = 3, long = true, door = true } }
expect(at_door(false, 200), "an entry of the older kind, the door open: pulled", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
