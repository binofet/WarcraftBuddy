-- One dead and up again by a soulstone within a tick is a death of the run (Nusbel at Doan,
-- the Library, 2026-12-27 03:20:20.267: "run 3 end ... deaths=0", "nobody dead").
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

-- The leader, forty ticks; `at[tick]`: what comes from Degmir then, or "frame" / "up": as the frames show it.
local function run(at)
  base("Degdan")
  memory.phase, memory.run = "ready", { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  memory.stop, memory.since = 5, 1000
  local dead = false
  on_message("degmir", "hi 34 healer 0 0 0 1 0 0 - 0")
  for tick = 1, 40 do
    local o = obs_of(50000 + tick, "0000000000000300", 1, { in_combat = false })
    if at[tick] == "frame" then dead = true elseif at[tick] == "up" then dead = false elseif at[tick] then on_message("degmir", at[tick]) end
    o.party[1] = { name = "Degmir", guid = "0000000000000401", unit = 101, in_view = true, online = true, distance = 4, x = -4, y = 0, z = 0, health = 900,
                   max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = dead }
    decide(o)
  end
  return memory.run.deaths or 0
end
local UP, DOWN = "hi 34 healer 0 0 0 1 0 0 - 0", "hi 34 healer 1 0 0 1 0 0 - 0"
local n = run({ [5] = "fell 34", [12] = UP })
expect(n == 1, "dead and up within a tick: counted by the dead one's own word", n)
n = run({ [5] = "fell 34", [6] = "frame", [9] = DOWN, [20] = "up", [24] = UP })
expect(n == 1, "the word, then the frame, then hi: once", n)
n = run({ [5] = "frame", [6] = "fell 34", [9] = DOWN, [20] = "up", [24] = UP })
expect(n == 1, "the frame first: once", n)
n = run({ [5] = DOWN, [6] = "fell 34", [7] = "frame", [20] = "up", [24] = UP })
expect(n == 1, "hi first: once", n)
n = run({ [5] = "fell 34", [12] = UP, [20] = "fell 34", [30] = UP })
expect(n == 2, "dead twice: two", n)
n = run({ [5] = "fell 0", [12] = UP })
expect(n == 0, "outside: not the run's", n)
n = run({ [5] = "frame", [9] = DOWN, [20] = "up", [24] = UP })
expect(n == 1, "an older member says no such word: as before", n)
-- The member's side.
base("Degmir")
memory.phase, memory.on_map, memory.arrived, memory.now = "ready", 34, 0, 12500
for tick = 1, 6 do decide(obs_of(50000 + tick, "0000000000000401", 5, { dead = tick >= 2, health = tick >= 2 and 0 or 900, in_combat = false })) end
local words = 0
for _, t in ipairs(told) do if string.find(string.lower(t), "degdan: fell 34", 1, true) then words = words + 1 end end
expect(words == 1, "the dead one tells the leader, once", table.concat(told, " | "))

-- All dead while nothing came from the realm, and ghosts at the graveyard of another map when it does (Degdan's five,
-- Zul'Farrak, 2026-12-30 14:02:38: "deaths=1 wipes=0").
n = run({ [5] = "hi 0 healer 1 0 0 0 0 0 - 0", [6] = "fell 34" })
expect(n == 1, "last heard alive inside, now dead outside: the run's, once", n)
n = run({ [5] = "fell 34", [6] = "hi 0 healer 1 0 0 0 0 0 - 0" })
expect(n == 1, "the word first: once", n)
n = run({ [5] = "hi 0 healer 0 0 0 0 0 0 - 0", [12] = "hi 0 healer 1 0 0 0 0 0 - 0", [13] = "fell 0" })
expect(n == 0, "walked out alive and died there: not the run's", n)
local function away(name, class, from)
  base(name)
  memory.phase, memory.on_map, memory.arrived, memory.now = "fight", from, 0, 12500
  memory.run = { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  memory.stop, memory.since, memory.fighting = 5, 1000, 12400
  local other = name == "Degdan" and "Degmir" or "Degdan"
  on_message(string.lower(other), "hi " .. from .. " healer 0 0 0 1 0 0 - 0")
  for tick = 1, 30 do
    local o = obs_of(50000 + tick, name == "Degdan" and "0000000000000300" or "0000000000000401", class, { map = 0, ghost = true, health = 1, in_combat = false })
    o.party[1] = { name = other, guid = "0000000000000402", in_view = false, online = true, health = 1, max_health = 900, power = 0, max_power = 1500, power_type = 0, level = 25, dead = true }
    if tick == 16 then on_message(string.lower(other), "fell " .. from) end
    decide(o)
  end
end
away("Degdan", 1, 34)
expect(memory.run.deaths == 2, "the leader and the healer, both seen dead outside: two deaths", memory.run.deaths)
expect(memory.run.wipes == 1, "all down: one wipe", memory.run.wipes)
away("Degmir", 5, 34)
expect(table.concat(told, "|"):lower():find("degdan: fell 34", 1, true), "the member tells the map it fell on", table.concat(told, " | "))
if bad > 0 then error("failed: " .. bad) end
