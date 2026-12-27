-- A fight in which nothing happens is not kept up (dungeon/quiet.lua; the
-- Deadmines, five residents, 2026-12-25 21:21:09: a Defias Taskmaster fifty
-- yards off that neither shot nor came, 124 seconds).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL, FOE = "0000000000000300", "0000000000000401", "f130001141000011"
local said, x, moved, sight

local function start()
  said, x, moved = {}, -207, nil
  for k in pairs(inc) do inc[k] = nil end
  sight = function() return true end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function(...) return sight(...) end,
    move_to = function(to) moved = to return true end, stop = function() moved = nil return true end,
    approach = function(g) if g == FOE then moved = -145 end return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 34, 0
  memory.phase, memory.stop, memory.since = "pull", 1, 49990
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = -207, y = 0, z = 0 }, 1, { pull = 4 }, 12490
  memory.target = FOE
  memory.los_kinds = { [4417] = "Defias Taskmaster" }
  memory.trail = {}
  for i = 0, 10 do memory.trail[i + 1] = { x = -210 + 4 * i, y = 0, z = 0 } end   -- up to -170, 25 yards from it: where he had pulled from
end
-- The leader's fight for `ticks`; `by`: idle ones about the Taskmaster at
-- these places, seen from within `view` yards. `step(t, foe)` alters it.
local function run(ticks, by, view, step)
  local turns, last, first, near = 0, nil, nil, nil
  for t = 50001, 50000 + ticks do
    if moved then
      local d = math.max(-1.75, math.min(1.75, moved - x))
      if last and d * last < 0 then turns = turns + 1 end
      if d ~= 0 then last = d end
      x = x + d
    end
    local o = { tick = t, time = t / 4, guid = LEAD, map = 34, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 0, max_power = 1000,
      power_type = 1, base_mana = 300, level = 20, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
      auras = {}, objects = {}, in_combat = true, moving = moved ~= nil, move_remaining = 0, dead = false, ghost = false }
    local d = math.abs(-207 - x)
    o.units[1] = { guid = HEAL, name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = -207, y = 0, z = 0, distance = d, health = 500, max_health = 600,
      unit_flags = 0x80000 }
    o.party[1] = { name = "Degmir", guid = HEAL, unit = 1, in_view = true, online = true, distance = d, x = -207, y = 0, z = 0, health = 500, max_health = 600,
      power = 900, max_power = 1000, power_type = 0, level = 20, dead = false }
    local function foe(guid, name, at, on)
      local u = { guid = guid, entry = on and 4417 or 634, name = name, hostile = true, dead = false, health = 900, max_health = 900, x = at, y = 0, z = 0,
        distance = math.abs(at - x), target = on, targeting_me = on == LEAD, in_combat = on ~= nil, level = 19, unit_flags = on and 0x80000 or 0, npc_flags = 0,
        dynamic_flags = 0, faction = 16, power = 0, max_power = 0, moving = false }
      o.units[#o.units + 1] = u
      return u
    end
    local f = foe(FOE, "Defias Taskmaster", -145, LEAD)
    if step then step(t - 50000, f, o) end
    for i, at in ipairs(by) do if math.abs(at - x) <= view then foe("f1300011400000a" .. i, "Defias Strip Miner", at) end end
    memory.now = o.time
    decide(o)
    if not first and x > -200 then first = (t - 50000) / 4 end
    if not near or x > near then near = x end
  end
  return { turns = turns, first = first, near = near, log = table.concat(said, " | ") }
end

-- 1. As it was: three stand by it, the third seen only from nearer.
start()
local r = run(240, { -140, -138, -130 }, 68)
expect(r.first and r.first <= 14, "nothing happens, it stands and shoots: another place within some ten seconds", tostring(r.first) .. " " .. r.log)
expect(-145 - x <= 30 and -145 - x >= 20, "the place: within its thirty yards, on our own way", x)
expect(r.near <= -165, "and not in among them", r.near)
expect(string.find(r.log, "no blow on either side", 1, true), "said", r.log)
expect(memory.phase == "shoot", "it stands in sight: those with range shoot it", memory.phase)
-- 2. No setting out and turning back.
start()
memory.trail = {}
r = run(400, { -140, -138, -130 }, 68)   -- the third in view only from seven yards further on
expect(r.turns <= 3 and r.near < -190, "no place for it and three by it: no to and fro, not into the room", r.turns .. " " .. r.near)
expect(string.find(r.log, "no place to fight it from", 1, true), "said", r.log)
-- 3. A place out of its sight comes first.
start()
sight = function(a, _, _, b) if b == nil then return true end return not (a and a <= -180 and b == -145) end
memory.trail[1] = { x = -120, y = 0, z = 0 }
memory.trail[2] = { x = -169, y = 5, z = 0 }
local at, hidden = include("quiet").place({ x = -207, y = 0, z = 0 }, { x = -145, y = 0, z = 0 }, {}, 20)
expect(at and not hidden, "all in sight: the nearest on our way", tostring(at and at.x))
sight = function(a, b) return b ~= 5 end
at, hidden = include("quiet").place({ x = -207, y = 0, z = 0 }, { x = -145, y = 0, z = 0 }, {}, 20)
expect(at and at.y == 5 and hidden, "one it does not see: that one", tostring(at and at.x))
at = include("quiet").place({ x = -207, y = 0, z = 0 }, { x = -145, y = 0, z = 0 }, { { x = -176, y = 0, z = 0, guid = "f13", health = 5, max_health = 5, hostile = true, level = 20, distance = 9, unit_flags = 0, dynamic_flags = 0, npc_flags = 0 } }, 20)
expect(at == nil, "another stands by it: not there", tostring(at and at.x))   -- nor the one at -120, past it
-- 4. Two by it and no place: to it.
start()
memory.trail = {}
r = run(160, { -140, -138 }, 90)
expect(r.near > -160, "two by it and no place: to it", r.near .. " " .. r.log)
-- 4b. The same, "moving" and never nearer: on one spot, or to and fro on it. The
-- wait for one that comes to us (wake.lua) does not hold us then. (The
-- Deadmines, 2026-12-26 20:06 to 20:36, "to it" said 113 times.)
for what, by in pairs({ ["on one spot"] = 0, ["to and fro on it"] = 0.4 }) do
  start()
  memory.trail = {}
  r = run(200, { -140, -138 }, 90, function(t, f) f.moving = true f.x = f.x + (t % 2) * by end)
  expect(r.near > -160, "two by it, moving " .. what .. ": to it", r.near .. " " .. r.log)
end
-- 5. While blows fall, or they come, the plan stands.
start()
r = run(100, { -140, -138, -130 }, 90, function(t, f) f.health = 900 - t end)
expect(not string.find(r.log, "no blow", 1, true), "it loses health: the plan stands", r.log)
start()
r = run(100, { -140, -138, -130 }, 90, function(t, f, o) f.x = -145 - 0.4 * t f.distance = math.abs(f.x - o.x) end)
expect(not string.find(r.log, "no blow", 1, true), "it comes: the plan stands", r.log)
-- 6. Any other kind: fifteen seconds.
start()
memory.los_kinds = {}
r = run(44, { -140, -138, -130 }, 90, function(_, f) f.moving = true end)
expect(not string.find(r.log, "no blow", 1, true), "another kind: not after eleven seconds", r.log)
r = run(100, { -140, -138, -130 }, 90, function(_, f) f.moving = true end)
expect(string.find(r.log, "no blow", 1, true), "but after fifteen", r.log)
-- 7. Memory of another shape.
start()
memory.no_blow = { hp = 7, since = "x" }
r = run(20, { -140 }, 90)
expect(type(memory.no_blow) == "table" and type(memory.no_blow.hp) == "table", "memory of another shape: begun anew", type(memory.no_blow))
-- 8. The last of them gone and we still in combat: the fight is closed after
-- four seconds, no fault (2026-12-25 21:36 to 21:38: a table under a name
-- party.lua keeps a time in, an error each tick).
for _, old in ipairs({ false, true }) do
  start()
  run(20, { -140 }, 90)
  if old then memory.quiet = { hp = {} } end
  local ok, why = pcall(function()
    for t = 50021, 50060 do
      local o = { tick = t, time = t / 4, guid = LEAD, map = 34, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 0, max_power = 1000,
        power_type = 1, base_mana = 300, level = 20, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
        auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
      memory.now = o.time
      decide(o)
    end
  end)
  expect(ok and memory.fighting == nil, old and "a table left there by the version before: no fault" or "nobody left and still in combat: the fight is closed", tostring(why))
end
if bad > 0 then error("failed: " .. bad) end
