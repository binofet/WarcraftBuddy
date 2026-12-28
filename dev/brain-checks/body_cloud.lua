-- A creature that leaves a cloud on the ground as it dies: known by the spell's own data, no row, and
-- nobody stands in it (dungeon/mines.lua; a Diseased Ghoul, Scholomance, 2026-12-28 01:32:29).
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
  on_input("instance scholo")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function sap_said() for _, s in ipairs(said) do if string.match(s, "^DG [%d.]+ sap: ") then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 289, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local ME, GHOUL = "0000000000000401", "F1300028FF0000A5"
local CLOUD = { name = "Cloud of Disease", range = 0, range_min = 0, range_friend = 0, duration = 20, radius = 5, cost = 0, cost_percent = 0, cast_time = 0, cooldown = 0,
                effects = { 27, 0, 0 }, auras = { 3, 0, 0 }, points = { 350, 0, 0 }, periods = { 1, 0, 0 }, targets = { 18, 0, 0 } }
local F
local function look(time, opt)
  opt = opt or {}
  local obs = { time = time, tick = time * 4, map = opt.map or 289, x = 239, y = 184, z = 110, health = opt.health or 5000, power_type = 0, moving = false, objects = {}, party = {}, in_combat = opt.fight or false,
                units = { { guid = GHOUL, entry = 10495, name = "Diseased Ghoul", hostile = not opt.dead, dead = opt.dead ~= false, is_player = opt.player or false, health = 0, max_health = 4000,
                            x = 239, y = 180, z = 110, distance = 4, unit_flags = 0, moving = false },
                          opt.fight and { guid = "F130000000000099", entry = 1, name = "Risen Guard", hostile = true, dead = false, is_player = false, health = 100, max_health = 100, target = "me", targeting_me = true,
                            x = 239, y = 190, z = 110, distance = 6, unit_flags = 0x80000, moving = false } or nil } }
  obs.guid = "me"
  include("mines").note(obs, include("instances").instances.scholo)
  return include("mines").laid(obs, {})
end
local function fresh(data, went)
  base("Degmir", { casts = function(g) return g == GHOUL and { { spell = 17742, went = went ~= false, ago = 0.2 } } or {} end, spell = function(id) return id == 17742 and data or nil end })
  memory.laid = nil
end
local function with(t) local r = {} for k, v in pairs(CLOUD) do r[k] = v end for k, v in pairs(t) do r[k] = v end return r end
fresh(CLOUD)
local l = look(100)
expect(#l == 1 and l[1].x == 239 and l[1].y == 180 and string.find(l[1].name, "Diseased Ghoul's Cloud of Disease", 1, true), "the ghoul dead: its cloud lies where it fell", #l)
expect(#look(101) == 1, "the same cast seen again: the same cloud", #l)
wb.casts = function() return {} end
expect(#look(119) == 1, "nineteen seconds on it still lies")
expect(#look(121) == 0, "after its twenty seconds it is gone")
fresh(CLOUD) look(100) wb.casts = function() return {} end
expect(#look(101, { map = 0 }) == 0, "on another map: none")
fresh(CLOUD)
expect(#look(100, { fight = true, health = 5000 }) == 1, "in a fight, and it takes more than we have: minded")
fresh(CLOUD)
expect(#look(100, { fight = true, health = 9000 }) == 0, "in a fight, and it takes less than we have: we fight on")
fresh(with({ points = { 20, 0, 0 } }))
expect(#look(100) == 1, "a small one out of a fight: no reason to stand in it")
for what, data in pairs({ ["cast at a distance: not known where it lies"] = with({ range = 30 }), ["no area on the ground"] = with({ effects = { 6, 0, 0 } }), ["one that does no damage"] = with({ auras = { 8, 0, 0 } }) }) do
  fresh(data)
  expect(#look(100) == 0, what)
end
fresh(CLOUD, false)
expect(#look(100) == 0, "a cast only begun")
fresh(CLOUD)
expect(#look(100, { player = true }) == 0, "a player's")
fresh(CLOUD) memory.laid = { { x = 1, y = 2, at = 99, till = 130 }, "x" }
expect(#look(100) == 1, "remembered in another shape: no error")
-- The healer of five, resting four yards from the body.
local function rest(seconds)
  local x, y, drank = 239, 184, nil
  fresh(CLOUD)
  wb.move_to = function(mx, my) local d = math.sqrt((mx - x) ^ 2 + (my - y) ^ 2) if d > 0.1 then local s = math.min(1.7, d) x, y = x + (mx - x) * s / d, y + (my - y) * s / d end return true end
  wb.casts = function(g) return g == GHOUL and T and T <= 8 and { { spell = 17742, went = true, ago = T / 4 } } or {} end
  memory.on_map, memory.arrived, memory.arrived_time = 289, 0, 0
  local inside = 0
  for t = 1, seconds * 4 do
    T = t
    local o = obs_of(50000 + t, ME, 5, { x = x, y = y, z = 110, in_combat = false, level = 60, health = 5000, max_health = 5000 })
    o.units[1] = { guid = GHOUL, entry = 10495, name = "Diseased Ghoul", hostile = true, dead = true, is_player = false, health = 0, max_health = 4000, x = 239, y = 180, z = 110,
                   distance = math.sqrt((x - 239) ^ 2 + (y - 180) ^ 2), unit_flags = 0, moving = false }
    o.party[1] = { name = "Degdan", guid = "000000000000015B", unit = 2, in_view = true, online = true, distance = 4, x = 239, y = 188, z = 110, health = 5000, max_health = 5000, power = 0, max_power = 1000,
                   power_type = 1, level = 60, dead = false, is_leader = true }
    o.units[2] = { guid = "000000000000015B", name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 239, y = 188, z = 110, distance = 4, health = 5000, max_health = 5000 }
    memory.now = o.time
    on_message("Degdan", "st ready 289 239.0 188.0 110.0 none 0 0 0 none 0 0 0")
    decide(o)
    if t > 12 and math.sqrt((x - 239) ^ 2 + (y - 180) ^ 2) < 6 then inside = inside + 1 end
  end
  return inside, x, y
end
local n, x, y = rest(18)
expect(n == 0, "resting by the body: out of the cloud within three seconds, and not in again", n .. " ticks inside, at " .. string.format("%.0f %.0f", x, y) .. " " .. table.concat(said, " | "))
expect(has("off Diseased Ghoul's Cloud of Disease"), "and said", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
