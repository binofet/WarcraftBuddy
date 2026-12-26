-- We who raise in the water, the body level with us behind a wall of it: under
-- the wall to a place with sight of it, and raised from there; not off to dry
-- ground (dungeon/to_body.lua; dg3h, Blackfathom Deeps, 2026-12-26 04:44).
SWIM, MOVED, BREATH, WATER, SWAM, SWIM_NO = false, nil, nil, true, nil, nil
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function base(name, path)
  said = {}
  local t = {
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() APPROACHED = true return true end,
    path = path or function() return { length = 10, points = 2 } end,
    water = WATER and function(x, y, z) if x < -300 then return 9, -56, -65 end end or nil,
    swim_to = WATER and function(x, y, z) if SWIM_NO or (WALL_BELOW and z < -58) then return false, SWIM_NO or "a wall is in the way" end SWAM = { x = x, y = y, z = z } return true end or nil, swimming = function() return SWIM end, breath = function() if BREATH and SWIM then return BREATH[1], BREATH[2] end end,
    move_to = function(x, y, z) MOVED = { x = x, y = y, z = z } return true end, sight = function() return true end, spell = function() return nil end,
  }
  if not WATER then t.water, t.swim_to = nil, nil end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, map, x, y, z)
  return { tick = tick, time = tick / 4, guid = guid, map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 100, power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end


-- Surface -56, bed -76; a wall at x = -340 down to -64.
local function blocked(ax, az, bx, bz)
  if az < -77 or bz < -77 then return true end
  if (ax < -340) == (bx < -340) then return false end
  return az + (bz - az) * ((-340 - ax) / (bx - ax)) > -64
end
local BODY = { x = -334, y = 220, z = -57 }
-- `deep`: the wall goes down to the bed.
local function scene(ticks, deep, ground)
  local at, to = { x = -346, y = 220, z = -57 }, nil
  local r = { far = 0, casts = 0, told = {} }
  local function wall(ax, az, bx, bz) if deep then return (ax < -340) ~= (bx < -340) or az < -77 or bz < -77 end return blocked(ax, az, bx, bz) end
  base("Berbel", function() return { length = 4, partial = true, points = { { -346, 220, -57 } } } end)
  wb.water = function(_, _, z) if z < -55 then return 20, -56, -76 end end
  wb.sight = function(a, _, c, d, _, f)
    if not d then return not wall(at.x, at.z + 2, BODY.x, BODY.z + 2) end
    return not wall(a, c + 2, d, f + 2)
  end
  wb.swimming = function() return true end
  wb.approach = function() return true end
  wb.auras = function() return {} end
  wb.uses = function() return {} end
  wb.button = function() return 0, 0 end
  wb.spellbook = function() return { { id = 2006, name = "Resurrection", level = 10 } } end
  wb.spell_count = function() return 1 end
  wb.spell = function() return { name = "Resurrection", cost = 0, cost_percent = 0, power_type = 0, cast_time = 10000, range = 30, auras = { 0, 0, 0 }, points = { 0, 0, 0 }, effects = { 18, 0, 0 } } end
  wb.tell = function(name, text) if text == "release" then r.told[#r.told + 1] = name .. " " .. text end end
  local press
  wb.cast = function(id)
    if id ~= 2006 then return true end
    local ok = not wall(at.x, at.z + 2, BODY.x, BODY.z + 2)
    press = { id = r.casts + 1, spell = 2006, stage = ok and "launched" or "failed", reason = not ok and 47 or 0, born = NOW }
    if ok then r.raised = r.raised or NOW end
    r.casts = r.casts + 1
    return true
  end
  -- LATE: ticks till an order shows as moving, and a stop or another order takes it back.
  local due
  local function start(x, y, z) if LATE then due = { at = NOW + LATE, x = x, y = y, z = z } to = nil else to = { x = x, y = y, z = z } end return true end
  if LATE then wb.stop = function() due, to = nil, nil return true end end
  wb.move_to = start
  wb.swim_to = function(x, y, z)
    if STAY then return true end
    if wall(at.x, at.z + 1, x, math.min(z + 1, -56)) then return false, "not swimming: a wall is in the way" end
    return start(x, y, z)
  end
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
  on_input("instance bfd")
  if ground then memory.ground = { x = -390, y = 220, z = -56, map = 48 } end
  for t = 1, ticks do
    NOW = 40000 + t
    if due and NOW >= due.at then to, due = { x = due.x, y = due.y, z = due.z }, nil end
    local d = to and math.sqrt((to.x - at.x) ^ 2 + (to.y - at.y) ^ 2 + (to.z - at.z) ^ 2) or 0
    if d > 0.1 then local k = math.min(1, 1.2 / d) at = { x = at.x + (to.x - at.x) * k, y = at.y + (to.y - at.y) * k, z = at.z + (to.z - at.z) * k } end
    local o = obs_of(NOW, "00000000000003a6", 48, at.x, at.y, at.z)
    o.auras, o.class, o.power, o.max_power, o.power_type, o.base_mana = {}, 5, 1000, 1000, 0, 1000
    o.moving = d > 0.1
    if press then press.age = (NOW - press.born) / 4 o.presses[1] = press end
    local gap = math.sqrt((at.x - BODY.x) ^ 2 + (at.y - BODY.y) ^ 2 + (at.z - BODY.z) ^ 2)
    o.party[1] = { name = "Husdan", guid = "0000000000001249", unit = 255, in_view = true, online = true, distance = gap, x = BODY.x, y = BODY.y, z = BODY.z,
                   health = 0, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 23, class = 1, dead = true, is_leader = true }
    wb.roster = function() return { raid = false, members = o.party } end
    if LEADER then   -- the leader up, on our side of the wall; the dead one another of us
      o.party[1].name, o.party[1].guid, o.party[1].is_leader = "Bertok", "000000000000124a", false
      local lg = math.sqrt((at.x - LEADER.x) ^ 2 + (at.y - LEADER.y) ^ 2)
      o.party[2] = { name = "Husdan", guid = "0000000000001249", unit = 255, in_view = true, online = true, distance = lg, x = LEADER.x, y = LEADER.y, z = LEADER.z,
                     health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 23, class = 1, dead = false, is_leader = true }
      r.apart = math.max(r.apart or 0, lg)
    end
    o.party_leader = "0000000000001249"
    memory.now = o.time
    if LEADER then
      if t % 8 == 1 then on_message("Husdan", string.format("st ready 48 %.1f %.1f %.1f none %.1f %.1f %.1f none 0 0 0", LEADER.x, LEADER.y, LEADER.z, LEADER.x, LEADER.y, LEADER.z)) end
    elseif t % 8 == 1 then on_message("Husdan", "st down 48 -334.0 220.0 -57.0 none -334.0 220.0 -57.0 none 0 0 0") end
    decide(o)
    r.far = math.max(r.far, gap)
    if r.raised then break end
  end
  r.at = at
  return r
end
local r = scene(400, false, true)
expect(r.raised, "under the wall to where the body is in sight, and raised", r.casts .. " casts; " .. table.concat(said, " | "))
expect(r.far < 30, "not off to dry ground meanwhile", r.far)
LATE = 3
r = scene(400, false, true)
expect(r.raised, "an order that shows as moving three ticks later: swum all the same", r.casts .. " casts; " .. table.concat(said, " | "))
LATE = nil
-- An accepted order that brings us nowhere: the next place, and said.
STAY = true
r = scene(400, false, true)
local tried, n = {}, 0
for _, l in ipairs(said) do local p = string.match(l, "body is in sight: (.-),") if p and not tried[p] then tried[p] = true n = n + 1 end end
expect(n >= 3 and has("no raise from"), "swims that come to nothing: another place each time, and said", n .. " " .. table.concat(said, " | "))
STAY = nil
r = scene(1400, true, true)
expect(not r.raised and r.far < 30, "a wall down to the bed: we stay by the body", r.far)
expect(#r.told == 1 and r.told[1] == "husdan release", "and it is told to release after four minutes, once", table.concat(r.told, " | "))
-- The leader alive in the same water, on our side of the wall: the body first.
LEADER = { x = -362, y = 220, z = -57 }
r = scene(400, false, false)
expect(r.raised, "the leader up and sixteen yards behind us: under the wall and raised all the same", r.casts .. " casts; " .. table.concat(said, " | "))
expect(not has("dive: a wall before -362") and not has("swim: to -362"), "and not off to the leader first, nor back to him from beside the body", table.concat(said, " | "))
r = scene(1400, true, false)
expect(#r.told == 1 and r.told[1] == "bertok release", "no way to it: told to release as before", table.concat(r.told, " | "))
expect(math.abs(r.at.x - LEADER.x) < 12, "and then to the leader", r.at.x)
LEADER = nil
if bad > 0 then error("failed: " .. bad) end
