-- A place fills again only when one stands there, not when one walks over it
-- (dga, Stockade run 8, 2026-12-23 15:33:50: a Defias Insurgent walked over
-- Hamhock's floor six seconds after his death, and stops 3 and 4 were given
-- up, Bazil Thredd with them).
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


local KEY = string.format("%d:%d", math.floor(121 / 5), math.floor(-75 / 5))
local function scene(moving, since_boss, walked_before)
  base("Degdan")
  memory.run = { n = 8, at = 0, last_fight = 0, pulls = 30, kills = 40, down = { [1696] = true, [1666] = true, [1717] = true },
                 fell = { [KEY] = { [29] = true, [30] = true } }, emptied = { [KEY] = 2 } }
  memory.stop, memory.phase = 3, "ready"
  memory.on_map, memory.arrived = 34, 0
  for tick = 1, 16 do
    local o = obs_of(40000 + tick, "0000000000000300", 1, { x = 130, y = -67, z = -35, in_combat = false })
    if tick == 1 then
      memory.run.boss_at = o.time - since_boss
      if walked_before then memory.run.walked = { ["F130000600000077"] = true } end
    end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = 128, y = -67, z = -35, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0,
                     level = 25, dead = false }
    end
    o.units[1] = { guid = "F130000600000077", entry = 1708, name = "Defias Insurgent", hostile = true, dead = false, is_player = false,
                   health = 1200, max_health = 1200, x = 121, y = -75, z = -35, distance = 12, moving = moving, power_type = 1,
                   max_power = 0, power = 0, unit_flags = 0, level = 25 }
    decide(o)
  end
end

-- 1. The 15:33:50 case: walking over Hamhock's floor six seconds after his death.
scene(true, 6)
expect(not has("refilling") and not has("fills again") and memory.stop <= 4, "walking over Hamhock's floor just after his death: no stop given up",
       table.concat(said, " | "))
-- 2. Standing there, but seen walking before: a walker, not a refill.
scene(false, 120, true)
expect(not has("refilling"), "one seen walking before, standing there now: no refill", table.concat(said, " | "))
-- 3. Standing there, a minute after the boss, never seen walking: the place fills again.
scene(false, 60)
expect(has("refilling: Defias Insurgent stands where we killed in 2 fights"), "standing there, never seen walking: a refill as before",
       table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
