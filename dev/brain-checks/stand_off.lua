-- Awake, not coming, and we do not get at them: the end of that wait (dungeon/stand_off.lua;
-- Nordan's five, Scholomance, 28 Dec 2026, 21:25:38 to 21:29:15, places from the log;
-- Zigris in the wall, Paxdan's five, 16:12:02).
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



local ME, FOE = "0000000000000300", "F1300028F5000001"
local OUT = { { 195, 125, 135 }, { 182, 126, 141 } }
-- opt.by: how many stand about it, on its floor; opt.wall: it stands on ours, out of reach and sight;
-- opt.barred: one stands by the way out; opt.no_way; opt.apart: one of us out of view;
-- opt.late: the one by the way shows itself at that tick; opt.outside: we are out at that tick.
local STONE = { entry = 6948, guid = "4000000000044429", count = 1 }
local function scene(ticks, opt)
  opt = opt or {}
  local stones, began, now = nil, {}, 0
  local ours = opt.home or { 1, -7000, -3800 }
  local x, y, z = 215, 120, 135
  local fx, fy, fz = 235, 119, 110
  if opt.wall then fx, fy, fz = 235, 119, 135 end
  base("Degdan", {
    path_from = function(ax, ay, az, bx) if opt.no_way then return nil, "no path" end return { points = OUT, length = 30, partial = true } end,
    path = function(bx, by, bz)
      if math.abs(bx - 182.3) < 1 then if opt.no_way then return nil, "no path" end return { points = OUT, length = 30, partial = true } end
      return { points = { { opt.wall and bx - 8.2 or bx, by, bz } }, length = 60, partial = opt.wall or false }
    end,
    home = function() return ours[1], ours[2], ours[3], 0 end, cooldown = function(id) return id == 8690 and opt.cd or 0 end,
    items = function() return opt.no_stone and {} or { STONE } end, use_item = function(g) if g == STONE.guid then stones = stones or now end return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s
      if s == "hs fight" then began[string.lower(to)] = began[string.lower(to)] or now end
      if s == "homes" and not opt.apart_homes then on_message(to, string.format("home %d %d %d 0", ours[1], ours[2], ours[3])) end
      if s == "homes" and opt.apart_homes then on_message(to, "home 0 -9000 100 0") end
    end,
    sight = function(g) if g == FOE and opt.wall then return false end return true end,
  })
  memory.phase, memory.stop, memory.since = "pull", 1, 50000
  memory.on_map, memory.arrived, memory.arrived_time = 289, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {}, stood_off = opt.been }
  memory.fighting, memory.expect, memory.plan, memory.anchor = 12000, 4, "far", { x = x, y = y, z = z }
  memory.leash = { ticks = opt.ticks or 720, stand_off = opt.memory }
  memory.outrun = { judged = true }
  local out, near, last = nil, 99, false
  for _, p in ipairs(include("instances").parties) do if p[1] == "degdan" then p.raid = true end end   -- the raid's five goes home from anywhere
  for t = 1, ticks do
    now = t
    local o = obs_of(50000 + t, ME, 1, { x = x, y = y, z = z, moving = out ~= nil, items = opt.no_stone and {} or { STONE }, health = opt.blow and 900 - math.floor(t / opt.blow) or 900, power = 0, level = 60, map = opt.outside and t >= opt.outside and 0 or 289 })
    local function add(guid, entry, name, ux, uy, uz, fights)
      o.units[#o.units + 1] = { guid = guid, entry = entry, name = name, x = ux, y = uy, z = uz, distance = math.sqrt((ux - x) ^ 2 + (uy - y) ^ 2 + (uz - z) ^ 2), level = 58, health = 4000, max_health = 4000,
                                hostile = true, target = fights and ME or nil, unit_flags = fights and 0x80000 or 0, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
    end
    add(FOE, 10485, "Risen Aberration", fx, fy, fz, true)
    for i = 1, opt.by or 13 do add(string.format("F1300028EC0001%02d", i), 10476, "Diseased Ghoul", fx + i % 5, fy + 3 + i % 4, opt.wall and 110 or fz, false) end
    if opt.barred or opt.late and t >= opt.late then add("F1300028EC000099", 10476, "Scholomance Necrolyte", 184, 126, 140, false) end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = not (opt.apart and i == 3), online = true, distance = 4, x = x - 4, y = y, z = z,
                     health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
      memory.now = o.time
      local k = string.lower(n)
      local gone = began[k] and t >= began[k] + 40
      if gone then o.party[i].in_view, o.party[i].unit = false, nil
      elseif began[k] then
        o.units[#o.units + 1] = { guid = o.party[i].guid, name = n, is_player = true, hostile = false, x = x - 4, y = y, z = z, distance = 4, level = 60, health = 900, max_health = 900,
                                  unit_flags = 0, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 8690 }
        o.party[i].unit = #o.units
      end
      if opt.dead and i == 4 then o.party[i].dead, o.party[i].health = true, 0 end
      if gone then on_message(n, "hi 1 damage 0 0 0 1 0 0 - 0") else
      on_message(n, string.format("hi 289 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "damage")) end
    end
    decide(o)
    last = memory.branch == "out before they come"
    if last and not out then out = t end
    if moved and moved.x then near = math.min(near, math.sqrt((moved.x - fx) ^ 2 + (moved.y - fy) ^ 2)) end
    if moved and moved.guid == FOE then near = 0 end
  end
  return out, near, last, stones
end
local all = function() return table.concat(said, " | ") end
local function word(w) for _, s in ipairs(told) do if string.find(s, ": " .. w, 1, true) then return true end end return false end

local out, near = scene(20)
expect(out and has("13 others by Risen Aberration") and word("outrun"), "thirteen by it: all of us out by the portal", tostring(out) .. " " .. all())
expect(near > 10, "and not to them", near)
out, near = scene(20, { by = 5 })
expect(not out and not has("waited in vain") and near == 0, "five by it: to it, as before", near .. " " .. all())
out, near = scene(20, { ticks = 300 })
expect(not out and near > 10 and not has("waited in vain"), "the wait not over: we wait", all())
for what, opt in pairs({ ["one stands by the way"] = { barred = true }, ["no way on foot"] = { no_way = true }, ["one of us out of view"] = { apart = true } }) do
  out, near = scene(100, opt)
  local n = 0
  for _, s in ipairs(said) do if string.find(s, "no free way out", 1, true) then n = n + 1 end end
  expect(not out and near > 10 and n == 1, what .. ": we stand, said once", tostring(out) .. " " .. near .. " " .. n .. " " .. all())
end
out = scene(20, { by = 2, wall = true })
expect(out and has("out of our reach and sight"), "one in a wall: out, though few stand by", tostring(out) .. " " .. all())
local _, _, still = scene(60, { late = 30 })
expect(not still and has("not on to the exit: Scholomance Necrolyte stands by the way") and word("no outrun"), "one shows itself by the way: not a step farther, and the others are told", all())
scene(60, { outside = 40 })
expect(type(memory.run.stood_off) == "table" and memory.run.stood_off["1"] == 1 and memory.stop == 1, "outside: counted, the same stop again", all())
scene(60, { outside = 40, been = { ["1"] = 1 } })
expect(memory.stop == 2 and has("for the second time"), "the second time: on past that stop", tostring(memory.stop) .. " " .. all())
-- Not for ever (Thrall): three more minutes without a blow, and home by the stone.
local s
out, near, _, s = scene(700, { barred = true })
expect(not s and not has("home by the hearthstone"), "three minutes not over: we stand", all())
out, near, _, s = scene(860, { barred = true })
expect(s and s > 720 and word("hs fight") and has("home by the hearthstone, the 5 of us here") and near > 10, "no free way and no blow: home by the stone, the leader last", tostring(s) .. " " .. all())
expect(type(memory.run.stood_off) == "table" and memory.run.stood_off["1"] == 1, "counted like the way by the portal", all())
_, _, _, s = scene(860, { barred = true, blow = 100 })
expect(not s, "blows fall: no stone", tostring(s))
_, _, _, s = scene(860, { barred = true, dead = true })
expect(s and word("release") and has("the 4 of us here"), "one dead: told to release, the four go", tostring(s) .. " " .. all())
_, _, _, s = scene(860, { barred = true, cd = 600 })
expect(not s and has("ready in 10 minutes"), "the stone not ready: said, and we wait for it", all())
out, _, _, s = scene(860, { barred = true, apart_homes = true })
expect(out and not s and has("lead apart") and has("though Scholomance Necrolyte stands by the way"), "homes apart: out though one stands by the way", tostring(out) .. " " .. all())
out, near, _, s = scene(860, { no_way = true, no_stone = true })
expect(not out and not s and near == 0 and has("no way out at all"), "no stone and no way: to them, as before", tostring(near) .. " " .. all())
expect(scene(20, { memory = "x", been = "x" }), "memory of another shape: no error", all())
-- One of the others at that word: in combat too, but not while it is struck.
local function member(text, struck)
  local used, cancelled
  base("Degmir", { home = function() return 1, -7000, -3800, 0 end, items = function() return { STONE } end, cooldown = function() return 0 end,
                   use_item = function(g) if g == STONE.guid then used = true end return true end, cancel = function() cancelled = true end })
  memory.on_map, memory.arrived, memory.arrived_time = 289, 0, 0
  for t = 1, 30 do
    local o = obs_of(50000 + t, "0000000000000401", 5, { x = 211, y = 120, z = 135, level = 60, items = { STONE }, casting_spell = used and 8690 or 0, health = struck and t > 20 and 700 or 900 })
    o.party[1] = { name = "Degdan", guid = ME, unit = 100, in_view = true, online = true, distance = 4, x = 215, y = 120, z = 135, health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 60, dead = false }
    memory.now = o.time
    on_message("Degdan", "hi 289 tank 0 0 0 1 0 0 - 0")
    if t >= 10 then on_message("Degdan", text) end
    decide(o)
  end
  return used, cancelled
end
expect(member("hs fight"), "the word out of a fight: the stone is used in combat", all())
expect(not member("hs"), "the word to go shopping: not in combat, as before", all())
local _, off = member("hs fight", true)
expect(off and has("struck: not home"), "struck: the cast is broken off", all())
if bad > 0 then error("failed: " .. bad) end
