-- A door the instance opens on a death is no reason to give up a stop while
-- that creature lives, and a shut door is ours to open only when the stop
-- lies beyond it (dgh in Shadowfang Keep, 2026-12-23 14:57: Arugal's Lair,
-- shut until Nandos falls, cost Fenrus, Nandos and Arugal).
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


local function walk(stop, x, y, door_name, down, z, entry)
  z = z or 155.8
  base("Ragdan")
  on_input("instance sfk")
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 70, kills = 100, down = down or {} }
  memory.stop, memory.phase = stop, "walk"
  memory.on_map, memory.arrived = 33, 0   -- arrived long since
  for tick = 1, 12 do
    local o = obs_of(20000 + tick, "0000000000000156", 1, { map = 33, x = x, y = y, z = z, in_combat = false, moving = true,
                                                           move_remaining = 30, facing = 0 })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = x - 2, y = y, z = z, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0,
                     level = 26, dead = false }
    end
    o.objects = { { guid = "F110000000004A01", entry = entry or 18971, name = door_name, type = 0, ready = true, x = x + 5, y = y, z = z, distance = 5 } }
    decide(o)
  end
end

-- 1. On the way to Fenrus, Arugal's Lair ahead and Nandos alive: walked on.
walk(7, -145.6, 2168.7, "Arugal's Lair")
expect(not has("shut door") and memory.stop == 7, "Arugal's Lair with Nandos alive: no reason to give up Fenrus", table.concat(said, " | "))
-- 2. On the way to Nandos, the same: Nandos is not given up.
walk(8, -130.7, 2162.0, "Arugal's Lair")
expect(not has("shut door") and memory.stop == 8, "nor Nandos himself", table.concat(said, " | "))
-- 3. Nandos dead, Arugal beyond it: now the door is ours to open.
walk(9, -86.8, 2152.4, "Arugal's Lair", { [3927] = true })
expect(has("shut door: Arugal's Lair (18971)"), "Nandos dead: the door is worked, its entry said", table.concat(said, " | "))
-- 4. An ordinary shut door ahead with the stop behind us: walked by.
walk(7, -125.6, 2168.7, "Kitchen Door")
expect(not has("shut door") and memory.stop == 7, "a shut door with the stop behind us: walked by", table.concat(said, " | "))
-- 5. A Cell Door on the prison floor (z 81), Fenrus in its direction but 48
--    yards above: walked by (dgh 01:46: it gave up Fenrus, Nandos, Arugal).
walk(7, -256.2, 2116.4, "Cell Door", nil, 81.2, 18934)
expect(not has("shut door") and memory.stop == 7, "a cell door far below the stop: walked by, Fenrus kept", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
