-- One out of reach for eight minutes on end is left behind ten minutes,
-- said once; within reach again, waited for as before (dgh at the SFK gate,
-- 2026-12-23 18:45-19:05: Ragsyn on a ledge 21 yards above, the leader going
-- to him every two minutes for twenty).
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


local ROLES = { degmir = "healer", degzan = "damage", degvar = "damage", degbel = "damage" }
local function stand(ticks, bel_far, old, bel_map, stale)
  base("Degdan")
  memory.phase, memory.stop, memory.since = "ready", 1, -10000
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  if old then memory.far_since, memory.left_behind, memory.far_last = "x", 7, "y" end
  if stale then memory.far_since, memory.far_last = { degbel = 0 }, { degbel = 0 } end
  for tick = 1, ticks do
    local o = obs_of(50000 + tick, "0000000000000300", 1, { in_combat = false, power = 0 })
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      local far = n == "Degbel" and bel_far(tick)
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true,
                     distance = far and 31 or 4, x = far and -5 or -4, y = 0, z = far and 21 or 0, health = 900, max_health = 900,
                     power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    memory.now = o.time
    for name, role in pairs(ROLES) do
      local map = name == "degbel" and bel_map and bel_map(tick) or 34
      on_message(name, string.format("hi %d %s 0 0 %d 1 0 0 - 0", map, role, name == "degzan" and 1 or 0))
    end
    decide(o)
  end
end
local function count_said(t) local n = 0 for _, s in ipairs(said) do if string.find(s, t, 1, true) then n = n + 1 end end return n end
local function last_wait()
  local at
  for i, s in ipairs(said) do if string.find(s, "waiting: degbel far", 1, true) then at = i end end
  return at
end

-- 1. Out of reach for good: waited for, then left behind after eight minutes, said once.
stand(2600, function() return true end)
local left = count_said("degbel: out of reach for eight minutes")
local at_left
for i, s in ipairs(said) do if string.find(s, "out of reach for eight minutes", 1, true) then at_left = i end end
expect(count_said("waiting: degbel far") > 0 and left == 1 and at_left and (last_wait() or 0) < at_left,
       "out of reach eight minutes: left behind, said once, not waited for after", table.concat(said, " | "))
-- 2. Back within reach for a while: the clock starts again; not left behind.
stand(2600, function(tick) return tick % 1200 > 200 end)
expect(count_said("out of reach for eight minutes") == 0, "back within reach now and then: not left behind", table.concat(said, " | "))
-- 3. Values of another shape: no error.
local ok, err = pcall(stand, 100, function() return true end, true)
expect(ok, "values of another shape: no error", tostring(err))
-- 4. On another map for good (out of the instance, cut off): waited for, then left behind after eight minutes, said once.
stand(2600, function() return false end, false, function() return 0 end)
local elsewhere = 0
for _, l in ipairs(said) do if string.find(l, "waiting: degbel elsewhere", 1, true) then elsewhere = elsewhere + 1 end end
expect(elsewhere > 0 and count_said("degbel: out of reach for eight minutes, on another map") == 1,
       "on another map eight minutes: left behind, said once", table.concat(said, " | "))
-- 5. An old clock from long ago (no wait since): not left behind at once.
stand(40, function() return true end, false, nil, true)
expect(count_said("out of reach for eight minutes") == 0, "an old clock: starts again, not left at once", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
