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
                 [100] = "Charge", [1784] = "Stealth", [20773] = "Redemption" }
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
    creature = function(e) return { type = e == 4075 and 8 or 7, rank = 1 } end, sight = function(g) return g ~= "F130000FEB0000C9" end,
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
    if opt.rat then
      add("F130000FEB0000C9", "Rat", 242.4, 184, 110, true)
      local r = o.units[#o.units] r.entry, r.hostile, r.target, r.level, r.health, r.max_health = 4075, false, nil, 1, 8, 8
    end
    if opt.enemy then add("F1300028EC000098", "Scholomance Necrolyte", 299, 184, 110, true) o.units[#o.units].target = nil end
    if opt.acolyte then add("F1300028E7000150", "Scholomance Acolyte", 239, 230, 80, true) end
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
-- A Rat in the wall beside us, given up after thirty seconds (Paxdan's five, 29 Dec 2026, 13:52:54).
at = scene(90, { rat = true })
expect(at and at > 38 and at < 45, "a critter nobody can reach holds us: given up, then out to raise", tostring(at) .. " " .. all())
at = scene(90, { rat = true, dead = false, mana = 400 })
expect(at and at < 45, "the same for one who must drink", tostring(at) .. " " .. all())
expect(not scene(90, { rat = true, dead = false }), "nobody dead and full of mana: we stay", all())
-- One that cannot come, set aside by our own count: the same (Gardan's five, 29 Dec 2026).
at = scene(90, { acolyte = true })
expect(at and at < 60, "an enemy on another floor holds the healer: set aside, then out to raise", tostring(at) .. " " .. all())
expect(not scene(90, { rat = true, enemy = true }), "an enemy fights yet, far off: no walk", all())
expect(scene(60, { memory = "x" }), "memory of another shape: no error", all())
-- All of us at the leader's word: the same one waited for twice in vain (Paxdan's five,
-- Scholomance, 2026-12-28 02:59:53 to 03:21:05). It is in view for four seconds of every 28.
local function vain(opt)
  local first, map, words = nil, 289, 0
  local lead = opt.who == nil
  base(opt.who or "Degdan", {
    spell_count = function() return 1 end, uses = function() return {} end, on_mount = function() return false end,
    spellbook = function() return opt.raises and { { id = 20773, name = "Redemption", level = 60, passive = false } } or {} end,
    path = function(x) if opt.no_way or math.abs(x - 182.3) > 1 then return nil, "no path" end return { points = OUT, length = 90, partial = true } end,
  })
  memory.phase, memory.stop, memory.since, memory.on_map, memory.arrived, memory.arrived_time = "ready", 2, 50000, 289, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {}, vain = opt.vain }
  memory.in_vain, memory.kept_all = opt.memory, opt.memory
  for t = 1, opt.ticks or 400 do
    local o = obs_of(50000 + t, lead and ME or "0000000000000402", lead and (opt.raises and 2 or 1) or 8, { x = 239, y = 184, z = 110, map = map, moving = first ~= nil, power_type = lead and 1 or 0, power = 1000, level = 60,
                                                                                in_combat = map == 289, free_slots = 5 })
    local round = t % 112
    if lead and not opt.raises and round >= 20 and round < 36 then
      local health = opt.hurt and 7000 - t or 6791
      o.units[1] = { guid = "F1300028ED000140", entry = 10477, name = "Scholomance Necromancer", x = 239, y = 210, z = 110, distance = 26, level = 59, health = health, max_health = 7107, hostile = true,
                     target = ME, unit_flags = 0x80000, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
      if opt.two then o.units[2] = {} for k, v in pairs(o.units[1]) do o.units[2][k] = v end o.units[2].guid = "F1300028ED000141" end
    end
    for i, n in ipairs({ "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }) do
      if n ~= (opt.who or "Degdan") then
        o.party[#o.party + 1] = { name = n, guid = n == "Degdan" and ME or string.format("%016X", 0x3FF + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = o.x - 3, y = o.y, z = 110,
                       health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
        local m = o.party[#o.party]
        if opt.raises and (n == "Degmir" and not opt.healer or n == opt.fallen) then m.dead, m.health = true, 0 end
        if opt.raises then
          o.units[#o.units + 1] = { guid = m.guid, name = n, class = n == "Degmir" and 5 or 8, is_player = true, hostile = false, dead = m.dead, x = m.x, y = m.y, z = m.z, distance = 4, health = m.health,
                                    max_health = 900, level = 60, unit_flags = 0, casting_spell = 0 }
          m.unit = #o.units
        end
      end
    end
    memory.now = o.time
    if lead then for _, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do on_message(n, string.format("hi 289 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "damage")) end
    else
      on_message("Degdan", "hi 289 tank 0 0 0 1 0 0 - 0")
      on_message("Degdan", "st ready 289 239.0 184.0 110.0 none 0 0 0 none 0 0 0")
      if t == 20 then on_message(opt.from or "Degdan", "all out") end
    end
    decide(o)
    if not first and memory.branch == "out of a combat with nobody" then first = t end
    if first and t > first + 12 then map = 0 end
  end
  for _, w in ipairs(told) do if string.find(w, ": all out", 1, true) then words = words + 1 end end
  return first, words
end
local n
at, n = vain({})
expect(at and at > 148 and at < 200 and n == 4, "the same one waited for twice in vain: all of us out, the four are told", tostring(at) .. " " .. tostring(n) .. " " .. all())
expect(has("waited for twice in vain") and has("all of us: out by the portal"), "and said", all())
expect(has("in combat no more: in again"), "outside: in again", all())
expect(not vain({ hurt = true }), "it loses health: a fight like any other", all())
expect(not vain({ two = true }), "two of them: a fight like any other", all())
expect(not vain({ vain = { ["2"] = true } }), "not twice at one stop of a run", all())
at, n = vain({ no_way = true })
expect(not at and n == 0 and has("no free way out, we go on as before"), "no way out: nobody is sent", tostring(n) .. " " .. all())
at = vain({ who = "Degzan", ticks = 60 })
expect(at and at < 24, "one of the four goes at the leader's word, full of mana", tostring(at) .. " " .. all())
expect(not vain({ who = "Degzan", from = "Degbel", ticks = 60 }), "not at another's", all())
-- The leader is the only one left who raises, and it is he who is kept (29 Dec 2026).
at, n = vain({ raises = true })
expect(at and at > 100 and at < 140 and n == 4 and has("1 to raise: out by the portal"), "the healer dead, the leader raises and is kept: all of us out", tostring(at) .. " " .. tostring(n) .. " " .. all())
expect(#told > 0 and not string.find(table.concat(told, " | "), "degmir: release", 1, true), "the fallen are not told to release", table.concat(told, " | "))
expect(not vain({ raises = true, healer = true, fallen = "Degbel" }), "a healer lives: hers to go", all())
at, n = vain({ raises = true, vain = { ["2"] = true } })
expect(not at and n == 0 and string.find(table.concat(told, " | "), "degmir: release", 1, true), "a second time at one stop: the dead release", tostring(at) .. " " .. table.concat(told, " | "))
expect(vain({ memory = "x" }), "memory of another shape: no error", all())
if bad > 0 then error("failed: " .. bad) end
