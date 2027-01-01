-- Waited to the end for a patrol that will not leave the pack, the pull broken off for another
-- beside the way: no second wait at the same place (dungeon/one_wait.lua; Sevdan's five,
-- Scholomance, 2026-12-28 02:35:07 to 02:41).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [6770] = "Sap", [355] = "Taunt", [1161] = "Challenging Shout",
                 [100] = "Charge", [1784] = "Stealth" }
local moved   -- the last place walked to
local function base(name, extra)
  said, kept, told, used, cast, moved = {}, nil, {}, {}, {}, nil
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() if KEPT_BEATS then kept = kept or {} kept.beats = KEPT_BEATS end return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end, approach = function(g) moved = { guid = g } return true end,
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
local function sap_said() for _, s in ipairs(said) do if string.match(s, "^DG [%d.]+ sap: ") then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local ME = "0000000000000300"
local GUARD = 77

-- The walker stands among the pack all the time; `opt.change` alters memory or place after the first pull began.
local function scene(ticks, opt)
  base("Degdan")
  include("field").patrols = function(u) return u.entry == GUARD end
  include("on_way").first = function(obs, unit) for _, u in ipairs(obs.units) do if u.guid ~= unit.guid and u.entry ~= GUARD then return u, 19 end end end
  for _, p in ipairs(include("instances").parties) do p.one_wait_trial = nil end
  memory.phase, memory.stop, memory.since = "ready", 2, -10000
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  memory.waited_out = opt.memory
  local pulls, was, dx = {}, nil, 0
  for tick = 1, ticks do
    local o = obs_of(50000 + tick, ME, 1, { in_combat = false, power = 0, x = dx })
    local function add(guid, entry, name, x, y, moving)
      o.units[#o.units + 1] = { guid = guid, entry = entry, name = name, hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500, x = x, y = y, z = 0,
                                distance = math.sqrt((x - o.x) ^ 2 + y * y), moving = moving, power_type = 1, max_power = 0, power = 0, unit_flags = 0, level = 24, facing = 0 }
    end
    for i = 1, 4 do add("F13000060000002" .. i, 1700 + i, "Summoner " .. i, 24 + 3 * i, i, false) end
    add("F130000600000091", GUARD, "Warden", 30, 4, true)
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = o.x - 4, y = 0, z = 0,
                     health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "damage"))
    end
    decide(o)
    if memory.pulling and memory.phase == "pull" and was ~= "pull" then
      pulls[#pulls + 1] = tick
      if #pulls == 1 and opt.change then dx = opt.change() or dx end
    end
    was = memory.phase
  end
  return pulls
end
local all = function() return table.concat(said, " | ") end
local p = scene(1300, {})
expect(p[1] and p[1] > 470, "the walker stays among them: two minutes waited, then pulled", tostring(p[1]) .. " " .. all())
expect(p[2] and p[2] - p[1] < 200, "broken off for one beside the way: pulled anew without a second wait", tostring(p[1]) .. " " .. tostring(p[2]) .. " " .. all())
p = scene(1300, { change = function() memory.run.pulls = 6 end })
expect(p[2] == nil or p[2] - p[1] > 400, "a fight since then: waited anew", tostring(p[2]))
p = scene(1300, { memory = "x" })
expect(p[1] and p[1] > 470, "memory of another shape: no error", tostring(p[1]))
local M = include("one_wait")
memory.run, memory.waited_out = { pulls = 5 }, nil
local function at(x, map) return { x = x, y = 0, map = map or 34 } end
expect(not M.over(at(0)), "never waited: it may")
M.spent(at(0))
expect(M.over(at(10)) and not M.over(at(20)) and not M.over(at(0, 36)), "ten yards off the same place; twenty, or another map, not")
if bad > 0 then error("failed: " .. bad) end
