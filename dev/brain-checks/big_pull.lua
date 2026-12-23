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
local function healer(share, answer, ticks)
  base("Degmir", {
    items = function() return { POT } end,
    item = function(e) return e == 3385 and { class = 0, subclass = 1, use_spell = 437, required_level = 0 } or nil end,
    spell = function(id) return id == 437 and { name = "Restore Mana", effects = { 30, 0, 0 }, points = { 455, 0, 0 } } or nil end,
  })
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
healer(0.18)
expect(used[1] == POT.guid and has("mana potion drunk at 18%"), "18% in a fight: a mana potion, said when drunk", tostring(used[1]) .. " | " .. table.concat(said, " | "))
local early = false
for _, t in ipairs(told) do if string.find(t, "oom", 1, true) then early = true end end
expect(not early, "18%: no call yet", table.concat(told, " | "))
healer(0.18, "failed", 60)
expect(#used == 1 and has("not again this fight"), "refused as not ready (67): not pressed again this fight",
       #used .. " pressed | " .. table.concat(said, " | "))
healer(0.12)
local called = false
for _, t in ipairs(told) do if t == "degdan: oom" then called = true end end
expect(called and has("out of mana: 12%"), "12%: the tank is told, and it is said", table.concat(told, " | ") .. " | " .. table.concat(said, " | "))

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
if bad > 0 then error("failed: " .. bad) end
