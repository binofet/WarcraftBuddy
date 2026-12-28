-- Kept in combat by nobody in view after a fight: out by the portal and in again, for a raiser
-- with one of ours dead and for who would drink (dungeon/kept_in.lua; Hoxmir, Scholomance,
-- 2026-12-28 01:32:58 to 01:40:59).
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



local ME = "0000000000000300"
local OUT = { { 239, 184, 110 }, { 205.3, 155.7, 129 }, { 184.8, 128, 141 } }
-- The healer of five at 239 184, the exit 90 yards off; `opt.until_`: seconds till the combat ends by itself.
local function scene(seconds, opt)
  opt = opt or {}
  local first, map, home = nil, 289, nil
  base(opt.who or "Degmir", {
    spellbook = function() return opt.no_spell and {} or { { id = 2006, name = "Resurrection", level = 60, passive = false } } end, spell_count = function() return 1 end,
    uses = function() return {} end, on_mount = function() return false end,
    path = function(x) if opt.no_way or math.abs(x - 182.3) > 1 then return nil, "no path" end return { points = OUT, length = 90, partial = true } end,
  })
  memory.phase, memory.on_map, memory.arrived, memory.arrived_time = "ready", 289, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  memory.kept_in = opt.memory
  for t = 1, seconds * 4 do
    local o = obs_of(50000 + t, "0000000000000401", 5, { x = 239, y = 184, z = 110, map = map, moving = first ~= nil and not opt.stuck, power_type = 0, power = opt.mana or 1000, level = 60,
                                                       in_combat = map == 289 and not (opt.ends and t > opt.ends * 4), free_slots = 5 })
    local function add(guid, name, x, y, z, fights)
      o.units[#o.units + 1] = { guid = guid, entry = 10476, name = name, x = x, y = y, z = z, distance = math.sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2), level = 58, health = 4000, max_health = 4000, hostile = true,
                                target = fights and ME or nil, unit_flags = fights and 0x80000 or 0, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
    end
    if opt.barred then add("F1300028EC000099", "Scholomance Necrolyte", 205, 156, 129, false) end
    for i, n in ipairs({ "Degdan", "Degzan", "Degvar", "Degbel" }) do
      local dead = opt.dead ~= false and i == 4
      o.party[i] = { name = n, guid = n == "Degdan" and ME or string.format("%016X", 0x401 + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = o.x - 3, y = o.y, z = 110,
                     health = dead and 0 or 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = dead }
    end
    memory.now = o.time
    on_message("Degdan", "hi 289 tank 0 0 0 1 0 0 - 0")
    on_message("Degdan", "st ready 289 239.0 184.0 110.0 none 0 0 0 none 0 0 0")
    decide(o)
    if not first and memory.branch == "out of a combat with nobody" then first = t / 4 end
    if first and opt.gone and t / 4 > first + 3 then map = 0 end
  end
  return first
end
local all = function() return table.concat(said, " | ") end
local function released() local n = 0 for _, s in ipairs(told) do if s == "degbel: release" then n = n + 1 end end return n end

local at = scene(60)
expect(at and at > 25 and at < 33, "one dead and the healer kept: out after as long as the way out and in takes", tostring(at) .. " " .. all())
expect(has("kept in combat") and has("1 to raise: out by the portal"), "and said", all())
expect(moved and moved.x and math.abs(moved.x - 182.3) < 1, "to the exit", moved and tostring(moved.x))
expect(released() == 0, "nobody is told to release", table.concat(told, " | "))
at = scene(60, { gone = true })
expect(has("in combat no more: in again"), "outside: said, and the walk is over", all())
expect(not scene(60, { ends = 20 }), "it ends by itself after twenty seconds: no walk", all())
expect(not scene(60, { dead = false }), "nobody dead and full of mana: no walk", all())
expect(scene(60, { dead = false, mana = 400 }), "nobody dead, mana at 40%: out", all())
at = scene(60, { barred = true })
expect(not at and released() == 1 and has("1 told to release"), "somebody would notice us on the way: the dead are told to release, once", tostring(at) .. " " .. all())
at = scene(60, { no_way = true })
expect(not at and released() == 1, "no way on foot: the same", tostring(at) .. " " .. all())
expect(not scene(60, { barred = true, dead = false, mana = 400 }) and released() == 0, "barred and nobody dead: we stay", all())
at = scene(60, { stuck = true })
expect(at and has("no step on the way out: we stay") and memory.branch ~= "out of a combat with nobody", "no step taken: we stay", all())
expect(scene(60, { memory = "x" }), "memory of another shape: no error", all())
if bad > 0 then error("failed: " .. bad) end
