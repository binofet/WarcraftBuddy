-- A pack on another floor wakes, its way to us through all the rest: out by the
-- portal before they come (dungeon/outrun.lua; Hoxdan's five, Scholomance,
-- 2026-12-28 00:40:22, places, heights and ways by its recording).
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
local PLACES = { { 253, 87 }, { 252, 97 }, { 252, 99 }, { 246, 90 }, { 241, 89 }, { 243, 95 } }   -- the six awake below
local STAND = { { 249, 121 }, { 246, 124 }, { 254, 118 }, { 275, 125 } }                             -- still standing on our floor
local UP = { { 253, 87, 95.9 }, { 233.3, 158.1, 95.9 }, { 213.3, 188.5, 109 }, { 256, 140.3, 109.8 }, { 256, 124, 110 }, { 259.2, 66.1, 110.1 }, { 258, 58, 111 } }
local OUT = { { 258, 58, 111 }, { 251.7, 41.3, 117.3 }, { 205.3, 55.7, 129 }, { 184.8, 128, 141 } }
local function scene(who, ticks, opt)
  opt = opt or {}
  local asked = 0
  base(who, {
    path_from = function() asked = asked + 1 if asked < 3 then return nil, "planning" end
      return { points = UP, length = opt.theirs or 309, partial = opt.partial or false } end,
    path = function(x, y, z) if math.abs(x - 182.3) > 1 then return nil, "no path" end return { points = OUT, length = 154, partial = true } end,
  })
  memory.phase, memory.stop, memory.since = "fight", 1, 50000
  memory.on_map, memory.arrived, memory.arrived_time = 289, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  memory.fighting, memory.expect, memory.plan, memory.anchor = 12490, 4, "far", { x = 258, y = 58, z = 110 }
  memory.outrun = opt.memory
  memory.run.outran = opt.outran
  local mine = who == "Degdan" and ME or "0000000000000401"
  local first, last
  for t = 1, ticks do
    local o = obs_of(50000 + t, mine, who == "Degdan" and 1 or 5, { x = 258, y = 58, z = 110, moving = opt.moving ~= false, power = 0, level = 60, in_combat = not opt.calm })
    if opt.outside and t >= opt.outside then o.map = 0 end
    local function add(guid, entry, name, x, y, z, fights)
      local d = math.sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2)
      o.units[#o.units + 1] = { guid = guid, entry = entry, name = name, x = x, y = y, z = z, distance = d, level = 58, health = 4000, max_health = 4000, hostile = true,
                                target = fights and ME or nil, unit_flags = fights and 0x80000 or 0, in_view = true, reach = 1.5, facing = 0, moving = fights, casting_spell = 0 }
    end
    local unseen = opt.unseen and t >= opt.unseen
    if not unseen then add("F130002D3E000078", opt.boss and 10503 or 11582, "Scholomance Dark Summoner", 256, 62, 110, true) end
    for i, p in ipairs(PLACES) do if not unseen and i <= (opt.awake or 6) then add("F1300028F500000" .. i, 10485, "Risen Aberration", p[1], p[2], opt.level or 96, true) end end
    if opt.barred then add("F1300028EC000099", 10476, "Scholomance Necrolyte", 205, 56, 129, false) end
    if not opt.alone then for i, p in ipairs(STAND) do add("F1300028EC00001" .. i, 10476, "Scholomance Necrolyte", p[1], p[2], 110, false) end end
    for i, n in ipairs({ "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }) do
      if n ~= who then
        o.party[#o.party + 1] = { name = n, guid = n == "Degdan" and ME or string.format("%016X", 0x3FF + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = o.x - (opt.strayed and i == 3 and 160 or 4), y = o.y, z = 110,
                                  health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
      end
      memory.now = o.time
      if n ~= who and who == "Degdan" then on_message(n, string.format("hi 289 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "damage")) end
    end
    if opt.word and t == 14 then on_message(opt.word, "outrun") end
    if opt.back and t == opt.back then on_message("Degdan", "no outrun") end
    decide(o)
    last = memory.branch == "out before they come"
    if not first and memory.branch == "out before they come" then first = t end
  end
  return first, last
end
local function words() local n = {} for _, s in ipairs(told) do local to = string.match(s, "^(%a+): outrun$") if to then n[string.lower(to)] = true end end return n end
local all = function() return table.concat(said, " | ") end

local at = scene("Degdan", 30)
expect(at, "six awake below, their way longer than ours out: the tank goes", all())
expect(has("6 awake on another floor") and has("all of us out by the portal"), "and said", all())
local w = words()
expect(w.degmir and w.degzan and w.degvar and w.degbel, "all four are told", table.concat(told, " | "))
expect(moved and moved.x and math.abs(moved.x - 182.3) < 1, "to the exit", moved and tostring(moved.x))
expect(not scene("Degdan", 30, { awake = 2 }), "two below: we fight on", all())
expect(not scene("Degdan", 30, { level = 110 }), "on our own floor: we fight on", all())
expect(not scene("Degdan", 30, { theirs = 120 }) and has("we fight on"), "nearer to us than we to the exit: we fight on", all())
expect(not scene("Degdan", 30, { alone = true }), "nobody on their way: we fight on", all())
expect(not scene("Degdan", 30, { partial = true }), "no whole way to us: we fight on", all())
expect(not scene("Degdan", 30, { boss = true }), "a boss in the fight: we fight on", all())
expect(memory.run.outruns == nil, "none of these is counted", memory.run.outruns)
expect(not scene("Degdan", 30, { barred = true }) and has("others stand on it"), "somebody stands on our way out: we fight on", all())
expect(not scene("Degdan", 30, { strayed = true }) and has("too far off"), "one of us too far off to be out in time: we fight on", all())
expect(not scene("Degdan", 30, { outran = { ["1"] = true } }) and has("out once already"), "not twice at one stop of a run", all())
expect(scene("Degdan", 30, { outran = { ["2"] = true } }) and memory.run.outruns == 1 and memory.run.outran["1"], "at another stop yes, and counted", all())
expect(scene("Degdan", 30, { outran = "x" }), "of another shape: no error", all())
at = scene("Degdan", 60, { moving = false })
expect(at and memory.branch ~= "out before they come" and has("no step on the way out"), "no step taken: we fight here", all())
expect(scene("Degdan", 30, { memory = "x" }), "memory of another shape: no error", all())
expect(scene("Degmir", 30, { word = "Degdan" }), "the healer goes at the leader's word", all())
expect(not scene("Degmir", 30, { word = "Degbel" }), "not at another's", all())
expect(not scene("Degmir", 30), "nor by themselves", all())
-- To its end (Nordan's five, Scholomance, 28 Dec 2026, 21:23:14 to 21:23:36).
local _, still = scene("Degdan", 120, { unseen = 40 })
expect(still, "none of them in view any more: the tank walks on", all())
_, still = scene("Degmir", 60, { word = "Degdan", calm = true })
expect(still, "the healer out of combat: goes all the same", all())
_, still = scene("Degmir", 60, { word = "Degdan", unseen = 20 })
expect(still, "nor does it stop where it sees none of them", all())
_, still = scene("Degmir", 40, { word = "Degdan", back = 30 })
expect(not still, "the leader's word that we stay: it stays", all())
_, still = scene("Degmir", 100, { word = "Degdan" })
expect(not still, "no word for fifteen seconds: no farther", all())
scene("Degdan", 60, { outside = 40 })
expect(has("the run goes on") and not memory.outrun, "outside: said, and over", all())
if bad > 0 then error("failed: " .. bad) end
