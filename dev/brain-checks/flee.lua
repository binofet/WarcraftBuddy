-- The flee when ganked (world/life.lua): three to one runs to a guard; rally's
-- "run" plan runs to its refuge whatever the odds; a defender stands.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, approached, moved, refuse = {}, nil, {}, nil
local escapes, escape_press = {}, nil
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function obs_with(units)
  return { tick = 100, map = 0, x = 0, y = 0, z = 0, level = 20, in_combat = true, moving = false, units = units, objects = {} }
end
local function foe(i) return { guid = "f" .. i, is_player = true, hostile = true, targeting_me = true, level = 20, distance = 10, x = -10, y = 0, z = 0 } end
local function setup()
  inc, memory, said, approached, moved = {}, { life = {} }, {}, nil, {}
  wb = setmetatable({ name = "Dunbel", log = function(t) said[#said + 1] = t end,
    approach = function(g) approached = g return true end,
    move_to = function(x, y, z) moved[#moved + 1] = { x = x, y = y } return refuse == nil or not refuse(x, y) end },
    { __index = function() return function() end end })
  local life = include("life")
  escapes, escape_press = {}, nil
  inc["class"].escape = function(o, chaser, why)          -- The class side is the class files' own check.
    escapes[#escapes + 1] = { chaser = chaser, why = why }
    if escape_press then memory.pressed_at, memory.pressed_spell = o.tick, escape_press return true end
    return false
  end
  return life
end
local life = setup()
local flee = life.flee
expect(flee ~= nil, "life.flee is there to check")
if flee then
  local side = { hubs = { { name = "Town", map = 0, x = 200, y = 0, z = 0, from = 1, to = 60 } } }
  local guard = { guid = "g", is_player = false, hostile = false, level = 60, distance = 120 }
  expect(flee(obs_with({ foe(1) }), side) == false, "one foe: no flight")
  expect(flee(obs_with({ foe(1), foe(2), foe(3), guard }), side) == true and approached == "g", "three to one: to the guard", approached)
  memory.rally = { defending = true }
  expect(flee(obs_with({ foe(1), foe(2), foe(3), guard }), side) == false, "a defender stands")
  life = setup() flee = life.flee
  local walked
  memory.rally = { run = { map = 0, x = 50, y = 0, z = 0, name = "the inn" } }
  expect(flee(obs_with({ foe(1) }), side) ~= nil and has("rally says run") and has("the inn"), "rally says run: to its refuge with one foe", said[1])
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 50, y = 0, z = 0, name = "the inn" } }
  flee(obs_with({ foe(1), guard }), side)
  expect(approached == "g", "rally says run, a guard in sight: the guard first", approached)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 1, x = 50, y = 0, z = 0, name = "elsewhere" } }
  expect(flee(obs_with({ foe(1) }), side) == false, "a refuge on another map: our own rule only")
end
-- One on us when rally says run: everyone runs (the stand arm measured worse, 23 Dec).
local side = { hubs = {} }
for _, n in ipairs({ "Ann", "Bob", "Cid", "Dee" }) do
  life = setup() flee = life.flee
  wb.name = n
  memory.rally = { run = { map = 0, x = 50, y = 0, z = 0, name = "the inn" }, call = { id = "c1" } }
  local o = obs_with({ foe(1) }) o.health, o.max_health = 80, 100
  expect(flee(o, side) ~= false and has("rally says run, 1 on us"), n .. ": one on us, rally says run: runs")
end
-- The run goes by the harness route, straight to the refuge: no high-ground
-- refusal holds it still (Bargor, 23 Dec). Asked again every two seconds.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local o = obs_with({ foe(1) })
  expect(flee(o, side) == true and moved[1] and moved[1].x == 300, "rally says run: moving to the refuge", moved[1] and moved[1].x)
  o.tick, o.moving = 104, true
  flee(o, side)
  expect(#moved == 1, "not asked again while moving", #moved)
  o.tick = 109
  flee(o, side)
  expect(#moved == 2, "asked again after two seconds, moving or not", #moved)
  -- No way to the refuge: forty yards away from them (they stand west of us).
  life = setup() flee = life.flee
  refuse = function(x) return x == 300 end
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local quiet = obs_with({ foe(1) }) quiet.in_combat = false quiet.units[1].targeting_me = false
  expect(flee(quiet, side) == true and moved[2] and moved[2].x > 30 and has("running away from them"), "no way to the refuge, nobody on us: away from them", moved[2] and moved[2].x)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  expect(flee(obs_with({ foe(1) }), side) == false and #moved == 1 and not has("running away"), "no way to the refuge, one on us: no step away, fights", #moved)
  life = setup() flee = life.flee
  wb.move_to = function(x) moved[#moved + 1] = { x = x } return nil, "not moving: the server is moving us" end
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local shoved = obs_with({ foe(1) }) shoved.in_combat = false shoved.units[1].targeting_me = false
  expect(flee(shoved, side) == false and #moved == 1 and not has("running away"), "the server is moving us: no step away", #moved)
  -- No way anywhere: it says so and fights.
  life = setup() flee = life.flee
  refuse = function() return true end
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  expect(flee(obs_with({ foe(1) }), side) == false and has("no way to run"), "no way at all: fights here")
  refuse = nil
  -- A route planned off the loop: nil, "planning: ..." is a yes, not "no way" (Thrall, 23 Dec:
  -- 2,366 of these read as refusals in 15:33-16:13). Not asked again while it is worked out.
  life = setup() flee = life.flee
  local asked = 0
  wb.move_to = function() asked = asked + 1 return nil, "planning: the route is being worked out off the loop; moving when it is ready" end
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local p = obs_with({ foe(1) })
  expect(flee(p, side) == true and has("running to the inn") and not has("no way to run"), "a route being planned: running, not fighting here", said[#said])
  p.tick = p.tick + 6
  flee(p, side)
  expect(asked == 1, "not asked again while the route is worked out (under two seconds)", asked)
  -- Two planned yeses that never set us moving: the plan failed; the step away.
  local where = {}
  wb.move_to = function(x) asked = asked + 1 where[#where + 1] = x return nil, "planning: the route is being worked out off the loop; moving when it is ready" end
  p.tick = p.tick + 4 flee(p, side)     -- the second ask to the inn
  p.tick = p.tick + 10 flee(p, side)    -- still standing: away
  expect(where[#where] == 300 and not has("running away from them") and has("no route came"), "two planned yeses without a step, in combat: no step away, fights", where[#where])
  -- The client after 1efbb17: true, 2 while planning.
  life = setup() flee = life.flee
  wb.move_to = function() return true, 2 end
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  expect(flee(obs_with({ foe(1) }), side) == true and has("running to the inn"), "true, 2 (planning, newer client): running")
  -- A real no: the reason is in the line.
  life = setup() flee = life.flee
  wb.move_to = function() return nil, "no path: off the mesh" end
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  expect(flee(obs_with({ foe(1) }), side) == false and has("no way to run to the inn: no path: off the mesh: fighting here"), "a real refusal says why", said[#said])
end
-- One player four or more levels over us: run from the first hit.
do
  life = setup() flee = life.flee
  local f = foe(1) f.level = 24
  local hub = { hubs = { { map = 0, x = 300, y = 0, z = 0, name = "the inn" } } }
  flee(obs_with({ f }), hub)
  expect(has("outclassed by a player of level 24, 4 over us"), "one player 4 over us: runs, said", said[#said])
  life = setup() flee = life.flee
  f = foe(1) f.level = 23
  expect(flee(obs_with({ f }), hub) == false and not has("outclassed"), "one player 3 over us: stands", said[#said])
  life = setup() flee = life.flee
  local g = foe(2) g.level = 24 g.targeting_me = false g.distance = 60
  expect(flee(obs_with({ g }), hub) == false, "one 4 over us passing by, not on us: stands", said[#said])
  -- The refuge 800 yd off and no guard: stand, said (Tirion: over 600 yd 49%
  -- of such runs died within 90 s, 300-600 yd 9%).
  life = setup() flee = life.flee
  f = foe(1) f.level = 30
  local far = { hubs = { { map = 0, x = 800, y = 0, z = 0, name = "the inn" } } }
  expect(flee(obs_with({ f }), far) == false and has("too far to run: standing") and not has("running to"),
         "outclassed, the refuge 800 yd off: stands, said", said[#said])
  -- 500 yd off: runs.
  life = setup() flee = life.flee
  flee(obs_with({ f }), { hubs = { { map = 0, x = 500, y = 0, z = 0, name = "the inn" } } })
  expect(has("outclassed by a player of level 30") and has("running to the inn") and not has("standing"), "outclassed, the refuge 500 yd off: runs", said[#said])
  -- A guard 120 yd off: still runs to it.
  life = setup() flee = life.flee
  local gd = { guid = "g", is_player = false, hostile = false, level = 60, distance = 120 }
  expect(flee(obs_with({ f, gd }), far) == true and approached == "g", "outclassed, a guard 120 yd off: runs to it", approached)
  -- Outnumbered as well, the refuge far: still runs.
  life = setup() flee = life.flee
  local f2, f3 = foe(2), foe(3) f2.level, f3.level = 30, 30
  flee(obs_with({ f, f2, f3 }), far)
  expect(has("outnumbered by 3 players") and not has("standing"), "outclassed and outnumbered, refuge far: runs", said[#said])
end
-- Dazed or slowed in flight: on the run line, and on the death line.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local o = obs_with({ foe(1) })
  o.auras, o.run_speed = { { spell = 1604 } }, 3.5
  flee(o, side)
  expect(has("(dazed, slowed)"), "dazed and slowed on the run line", said[1])
  memory.stats = { deaths = 0 }
  o.tick, o.dead, o.ghost, o.errands, o.party = 110, true, false, {}, {}
  life.recover(o)
  expect(has("in flight (dazed, slowed)"), "and on the death line")
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local p = obs_with({ foe(1) }) p.run_speed = 7
  flee(p, side)
  expect(not has("slowed") and not has("dazed"), "at full speed: no mark")
end
-- Each flight says how it goes, even to the same refuge as the last; a guard too.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local o = obs_with({ foe(1) })
  flee(o, side)
  local n1 = 0 for _, l in ipairs(said) do if l == "running to the inn" then n1 = n1 + 1 end end
  o.tick = 100 + 400                          -- a later call, after a quiet spell
  flee(o, side)
  local n2 = 0 for _, l in ipairs(said) do if l == "running to the inn" then n2 = n2 + 1 end end
  expect(n1 == 1 and n2 == 2, "a later flight to the same refuge says so again", n2)
  o.tick = o.tick + 4 o.moving = true
  flee(o, side)
  local n3 = 0 for _, l in ipairs(said) do if l == "running to the inn" then n3 = n3 + 1 end end
  expect(n3 == 2, "but not again within the flight", n3)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  flee(obs_with({ foe(1), { guid = "g", name = "Darthalia", is_player = false, hostile = false, level = 60, distance = 40 } }), side)
  expect(has("running to Darthalia (a guard)"), "a guard flight says so", said[#said])
end
-- Slowed, dazed or rooted in flight: class.escape first, told which and how
-- many are on us; a press takes the tick, none lets the flight go on.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local o = obs_with({ foe(1), foe(2) }) o.run_speed = 3.5
  expect(flee(o, side) == true and #escapes == 1 and escapes[1].why.slowed and escapes[1].why.foes == 2 and escapes[1].chaser,
    "slowed: escape asked, with two on us", #escapes)
  expect(#moved == 1, "nothing pressed: the flight goes on the same tick", #moved)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  wb.spell = function(id) return { name = "Sprint" } end
  escape_press = 2983
  local r = obs_with({ foe(1) }) r.rooted = true
  expect(flee(r, side) == true and #moved == 0 and has("breaking free: Sprint (from a player)"), "a press takes the tick, logged once, with the kind", said[#said])
  r.tick = r.tick + 1
  flee(r, side)
  local n = 0 for _, l in ipairs(said) do if l:find("breaking free: Sprint", 1, true) then n = n + 1 end end
  expect(n == 1, "the same spell not logged twice in a flight", n)
  escape_press = nil
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local full = obs_with({ foe(1) }) full.run_speed = 7
  flee(full, side)
  expect(#escapes == 1 and escapes[1].why.struck and not escapes[1].why.slowed, "at full speed, a player on us: escape asked, struck", #escapes)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local cold = obs_with({ foe(1) }) cold.run_speed, cold.in_combat = 7, false
  flee(cold, side)
  expect(#escapes == 0, "at full speed, out of combat: no escape asked", #escapes)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local wolf = { guid = "w", is_player = false, hostile = true, targeting_me = true, level = 20, distance = 2, x = -2, y = 0, z = 0 }
  local beast = obs_with({ wolf }) beast.run_speed = 7
  flee(beast, side)
  expect(#escapes == 0, "at full speed, only a creature on us: no escape asked", #escapes)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  local alone = obs_with({}) alone.run_speed = 4
  flee(alone, side)
  expect(#escapes == 0, "slowed with nobody on us: no escape asked (no chaser to give)", #escapes)
end
-- A guard seen before with no way to it: closed for an hour, the refuge at once.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 900, y = 0, z = 0, name = "the inn" } }
  memory.life.guards = { ["0:-7:0"] = { map = 0, x = -250, y = 0, z = 0 } }
  refuse = function(x) return x == -250 end
  flee(obs_with({ foe(1) }), side)
  expect(has("no way to the guard seen at -250 0") and moved[#moved].x == 900 and has("running to the inn"),
         "no way to it: said, and to the refuge in the same tick", moved[#moved] and moved[#moved].x)
  local n = #moved
  local o = obs_with({ foe(1) }) o.tick = 110
  flee(o, side)
  local tried = false
  for i = n + 1, #moved do if moved[i].x == -250 then tried = true end end
  expect(not tried, "not asked again within the hour")
  expect(life.nearest_guard(o) == nil, "nearest_guard skips it too")
  refuse = nil
end
-- Off the walkable ground: the nearest walkable point instead, and kept there.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 900, y = 0, z = 0, name = "the inn" } }
  memory.life.guards = { ["0:-7:0"] = { map = 0, x = -250, y = 0, z = 10 } }
  refuse = function(x) return x == -250 end
  wb.walkable = function(x, y, z, r) if x == -250 then return -244, 3, 2 end end
  flee(obs_with({ foe(1) }), side)
  expect(has("off the walkable ground: to -244 3 2") and moved[#moved].x == -244 and not has("not asked for an hour"),
         "the walkable point near it: run to that", moved[#moved] and moved[#moved].x)
  expect(memory.life.guards["0:-7:0"].x == -244, "kept there for the next run", memory.life.guards["0:-7:0"].x)
  -- None near: closed for an hour as before.
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 900, y = 0, z = 0, name = "the inn" } }
  memory.life.guards = { ["0:-7:0"] = { map = 0, x = -250, y = 0, z = 10 } }
  wb.walkable = function() return nil end
  flee(obs_with({ foe(1) }), side)
  expect(has("not asked for an hour") and moved[#moved].x == 900, "no walkable point: closed, the refuge", moved[#moved] and moved[#moved].x)
  refuse = nil
end
-- A creature on us counts: chaser and foes, and the kind in the line.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  wb.spell = function() return { name = "Sprint" } end
  escape_press = 2983
  local wolf = { guid = "w", is_player = false, hostile = true, targeting_me = true, level = 20, distance = 2, x = -2, y = 0, z = 0 }
  local o = obs_with({ foe(1), wolf }) o.run_speed = 3.5
  flee(o, side)
  expect(escapes[1] and escapes[1].why.foes == 2 and escapes[1].chaser == wolf and has("(from a creature)"), "a wolf on us: counted, the chaser, named", escapes[1] and escapes[1].why.foes)
  escape_press = nil
end
-- The run line names the nearest guard known: in sight, or seen before here.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 300, y = 0, z = 0, name = "the inn" } }
  flee(obs_with({ foe(1) }), side)
  expect(has("running to the inn, 300 yd, no guard known"), "no guard seen: said", said[#said])
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 900, y = 0, z = 0, name = "the inn" } }
  local o = obs_with({ foe(1) })
  o.tick = 800
  o.units[#o.units + 1] = { guid = "g", name = "Guard", is_player = false, hostile = false, level = 60, distance = 350, x = -350, y = 0, z = 0 }
  flee(o, side)
  expect(has("nearest guard 350 yd"), "a guard in sight past 300 yd: its distance", said[#said])
end
-- The refuge over 600 yd off, a guard seen before within 300: to the guard.
do
  local side = { hubs = {} }
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 900, y = 0, z = 0, name = "the inn" } }
  memory.life.guards = { a = { map = 0, x = -250, y = 0, z = 0 } }
  flee(obs_with({ foe(1) }), side)
  expect(moved[1] and moved[1].x == -250 and has("running to a guard seen before, 250 yd"), "refuge 900 yd, a guard seen 250 yd off: to the guard", moved[1] and moved[1].x)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 500, y = 0, z = 0, name = "the inn" } }
  memory.life.guards = { a = { map = 0, x = -300, y = 0, z = 0 } }
  flee(obs_with({ foe(1) }), side)
  expect(moved[1] and moved[1].x == 500, "refuge 500 yd: the refuge still", moved[1] and moved[1].x)
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 900, y = 0, z = 0, name = "the inn" } }
  memory.life.guards = { a = { map = 0, x = -350, y = 0, z = 0 } }
  flee(obs_with({ foe(1) }), side)
  expect(moved[1] and moved[1].x == 900, "the guard seen 350 yd off: the refuge still", moved[1] and moved[1].x)
  -- Arrived: the guard in sight within 8 yd, we stand beside it.
  life = setup() flee = life.flee
  memory.rally = { run = { map = 0, x = 900, y = 0, z = 0, name = "the inn" } }
  local by = obs_with({ foe(1), { guid = "g", name = "Guard", is_player = false, hostile = false, level = 60, distance = 5, x = 5, y = 0, z = 0 } })
  expect(flee(by, side) == false and #moved == 0, "beside the guard: stands and fights there", #moved)
end
-- The "ride" input: a watched ride now, only when allowed.
life = setup()
local o = obs_with({})
o.in_combat = false
expect(life.ride_now(o) == "not allowed to ride" and memory.life.ride == nil, "ride input: not allowed, nothing set")
wb.transports, wb.board, wb.alight, wb.riding = function() return {} end, function() return true end, function() return true end, function() return nil end
include("ride").allow = { Dunbel = true }
include("ride").side = "horde"
local said_back = life.ride_now(o)
expect(memory.life.ride and memory.life.ride.to.map == 1, "ride input: from map 0 to map 1", said_back)
expect(life.ride_now(o, 530):find("no route", 1, true), "ride input: no route to 530")
-- A stalled character rides, but not again within two hours of a ride, nor
-- while still walking to town from one (Dunbel rode Silverpine-Orgrimmar-
-- Silverpine-... at 17).
local kal = { hubs = { { name = "The Crossroads", map = 1, x = -440, y = -2640, z = 96, from = 10, to = 20 } } }
local function stalled_at(tick)
  memory.life.ride = nil
  memory.life.stalled, memory.life.xp_at, memory.life.xp_level, memory.life.xp_seen = true, tick, 17, 0
  local s = obs_with({}) s.in_combat, s.level, s.tick = false, 17, tick
  return s
end
memory.quest = nil
expect(life.ride_away(stalled_at(1000), kal) and memory.life.ride and memory.life.ride.to.map == 1, "stalled: rides to the Barrens")
memory.life.rode_at = 1000
expect(not life.ride_away(stalled_at(5000), kal) and memory.life.ride == nil, "stalled an hour after a ride: stays")
expect(life.ride_away(stalled_at(1000 + 28801), kal) and memory.life.ride, "stalled two hours after a ride: rides")
memory.life.landed = 30000
expect(not life.ride_away(stalled_at(40000), kal) and memory.life.ride == nil, "walking to town off a ride: stays")
-- Stalled, the destination goes by level: across the sea only when a town
-- there fits our level as well or better than any here.
local both = { hubs = { { name = "The Sepulcher", map = 0, x = 500, y = 1610, z = 126, from = 10, to = 20 },
  { name = "The Crossroads", map = 1, x = -440, y = -2640, z = 96, from = 10, to = 20 },
  { name = "Ratchet", map = 1, x = -1050, y = -3665, z = 24, from = 15, to = 22 } } }
memory.life.landed, memory.life.rode_at = nil, nil
expect(life.ride_away(stalled_at(1000), both) and memory.life.ride and memory.life.ride.to.map == 1, "stalled at 17 in Silverpine: to Kalimdor (Ratchet fits)")
local o1 = stalled_at(1000) o1.map, o1.x, o1.y = 1, -440, -2640
expect(not life.ride_away(o1, both) and memory.life.ride == nil, "stalled at 17 in the Barrens: no ride back")
-- An island and its shore on one map, a boat between: stalled on the island,
-- the shore town that fits our level better is reached by the boat.
local ride = include("ride")
local saved_routes = ride.ROUTES
ride.ROUTES = { { name = "island boat", proven = true, side = "both", a = { map = 1, x = 8534, y = 1018, z = 0, at = "Rut'theran" },
  b = { map = 1, x = 6594, y = 770, z = 0, at = "Auberdine" } } }
local isle = { hubs = { { name = "Dolanaar", map = 1, x = 9800, y = 950, z = 0, from = 5, to = 12 },
  { name = "Auberdine", map = 1, x = 6400, y = 500, z = 0, from = 10, to = 20 } } }
memory.life.landed, memory.life.rode_at = nil, nil
memory.ride = nil
local oi = stalled_at(1000) oi.map, oi.x, oi.y, oi.level = 1, 9800, 950, 12
memory.life.xp_level = 12
expect(life.ride_away(oi, isle) and memory.life.ride and memory.life.ride.name == "island boat", "stalled on an island: the boat to the shore town",
  memory.life.ride and memory.life.ride.name)
local oa = stalled_at(1000) oa.map, oa.x, oa.y, oa.level = 1, 6400, 500, 12
memory.life.xp_level = 12
expect(not life.ride_away(oa, isle) and memory.life.ride == nil, "stalled on the shore at 12: no boat back to the island")
ride.ROUTES = saved_routes
memory.ride = nil
-- Quests taken on the other continent are neither counted nor sought here.
local quest = include("quest")
memory.quest = nil
local oq = stalled_at(1000)
oq.quests = { { id = 375, objectives = {} }, { id = 870, objectives = {} } }
quest.at_hand(oq)
memory.quest.from[375] = { map = 0, x = 500, y = 1600 }
memory.quest.from[870] = { map = 1, x = -440, y = -2640 }
oq.map = 1
expect(quest.at_hand(oq) == 1, "a quest of the other continent is not at hand", quest.at_hand(oq))
-- A full log of the other continent's quests: after twenty minutes here,
-- the lowest unfinished one of them is dropped; finished ones stay.
local dropped = {}
wb.quest_drop = function(id) dropped[#dropped + 1] = id return true end
wb.quest = function(id) return { level = id == 424 and 10 or 15 } end
local full = stalled_at(1000) full.map, full.quests = 1, {}
for i = 1, 11 do full.quests[i] = { id = 400 + i * 2, objectives = {}, complete = (i == 1) } end
full.quests[1].id, full.quests[2].id = 438, 424
for _, qq in ipairs(full.quests) do memory.quest.from[qq.id] = { map = 0, x = 0, y = 0 } end
memory.quest.on_map = nil
quest.make_room(full, memory.quest)
full.tick = 1000 + 4000
expect(not quest.make_room(full, memory.quest) and #dropped == 0, "full log, fifteen minutes here: nothing dropped yet")
full.tick = 1000 + 4801
expect(quest.make_room(full, memory.quest) and dropped[1] == 424, "full log, twenty minutes here: the lowest unfinished dropped", dropped[1])
full.tick = full.tick + 10
expect(not quest.make_room(full, memory.quest) and #dropped == 1, "one a minute")
local five = { map = 1, tick = full.tick + 400, quests = {} }
for i = 1, 5 do five.quests[i] = full.quests[i + 1] end
expect(not quest.make_room(five, memory.quest) and #dropped == 1, "five quests: room enough, nothing dropped")
local six = { map = 1, tick = full.tick + 400, quests = {} }
for i = 1, 6 do six.quests[i] = full.quests[i + 1] end
expect(quest.make_room(six, memory.quest) and #dropped == 2, "six quests: still too many for offers, one dropped")
full.map, full.tick = 489, full.tick + 100000
memory.quest.on_map = { map = 489, since = 0 }
expect(not quest.make_room(full, memory.quest) and #dropped == 2, "in a battleground: nothing dropped")
-- None of another map: work over 1,500 yd off on this map, or grey, is
-- dropped, the lowest first; near work, finished work and what we last
-- worked on stay (Dundan, 24: eleven quests of other zones, none taken).
memory.quest.on_map, memory.quest.room_at, memory.quest.toil = { map = 1, since = 0 }, nil, nil
dropped = {}
local lv = { [501] = 20, [503] = 22, [505] = 15, [507] = 22, [509] = 21 }
wb.quest = function(id) return { level = lv[id] or 20 } end
local where = { [501] = 3000, [503] = 200, [505] = 300, [507] = 3000, [509] = 2500 }
wb.quest_poi = function(id) return { { objective = 0, map = 1, x = where[id] or 0, y = 0, points = {} } } end
local zone = { map = 1, x = 0, y = 0, z = 0, level = 24, tick = 200000, quests = {}, units = {}, objects = {}, party = {} }
for i, id in ipairs({ 501, 503, 505, 507, 509, 511, 513, 515 }) do   -- the finished one (507) takes no room
  zone.quests[i] = { id = id, objectives = {}, complete = (id == 507) } end
where[511], where[513], where[515] = 100, 150, 120
memory.quest.toil = { quest = 509, tick = 199000 }
wb.quest_drop = function(id)
  dropped[#dropped + 1] = id
  for i, qq in ipairs(zone.quests) do if qq.id == id then table.remove(zone.quests, i) break end end
  return true
end
expect(quest.make_room(zone, memory.quest) and dropped[1] == 505, "grey work dropped first (lowest)", dropped[1])
zone.tick = zone.tick + 241
expect(quest.make_room(zone, memory.quest) and dropped[2] == 501, "then work 3,000 yd off", dropped[2])
zone.tick = zone.tick + 241
local third = quest.make_room(zone, memory.quest)
expect(not third and #dropped == 2, "not the finished one, not near work, not what we just worked on", dropped[3])
-- A camp neutral to us: one pulled brings its own faction, hostile flag or not.
local function merc(guid, x, faction)
  return { guid = guid, entry = 9524, name = "Grimtotem Mercenary", level = 14, hostile = false, faction = faction, dead = false,
    is_player = false, x = x, y = 0, z = 0, distance = x, health = 300, max_health = 300, dynamic_flags = 0, unit_flags = 0,
    npc_flags = 0, targeting_me = false, auras = {} }
end
local camp = { tick = 50000, map = 1, x = 0, y = 0, z = 0, level = 18, class = 5, health = 400, max_health = 400, power = 500, max_power = 500,
  power_type = 0, in_combat = false, moving = false, party = {}, auras = {}, quests = {}, objects = {},
  units = { merc("m1", 27, 1), merc("m2", 34, 1), merc("m3", 35, 1), merc("m4", 33, 1) } }
local g = quest.game(camp)
expect(g == nil, "a neutral camp of four: none pulled", g and g.guid)
camp.units = { merc("m1", 27, 1), merc("m2", 34, 2), merc("m3", 35, 2), merc("m4", 33, 2) }
for _, u in ipairs(camp.units) do if u.guid ~= "m1" then u.x, u.distance = u.x + 40, u.x + 40 end end
local alone = quest.game(camp)
expect(alone and alone.guid == "m1", "one of them standing alone: pulled", alone and alone.guid)
-- Home across the sea is no home: at the Crossroads, bound to the Sepulcher,
-- bind here; bound to Ratchet (this map, our level), keep it.
local bound
wb.bind = function(g) bound = g return true end
local hubs = { hubs = { { name = "The Sepulcher", map = 0, x = 500, y = 1610, z = 126, from = 10, to = 20 },
  { name = "The Crossroads", map = 1, x = -440, y = -2640, z = 96, from = 10, to = 20 },
  { name = "Ratchet", map = 1, x = -1050, y = -3665, z = 24, from = 15, to = 22 } } }
local inn = { guid = "inn", name = "Innkeeper Boorand", is_player = false, dead = false, npc_flags = 65536, distance = 2, x = -440, y = -2640, z = 96 }
local at = { tick = 90000, map = 1, x = -440, y = -2640, z = 96, level = 18, in_combat = false, moving = false, units = { inn }, errands = {}, objects = {} }
memory.life.settling, memory.life.settled = nil, nil
wb.home = function() return 0, 500, 1610 end
life.settle(at, hubs)
expect(bound == "inn", "bound across the sea: home made here", bound)
bound, memory.life.settling = nil, nil
wb.home = function() return 1, -1050, -3665 end
life.settle(at, hubs)
expect(bound == nil, "bound on this map, a town of our level: kept")
-- Keeping off a dreaded one: a minute with no ground gained, then on with our
-- work for ten minutes (Jeldan, 2, kept off a Mangy Wolf at 44 yd for eight).
life = setup()
include("quest").dread = function() return { [299] = { name = "Mangy Wolf", level = 6 } } end
local wolf = { guid = "w", entry = 299, name = "Mangy Wolf", level = 6, distance = 44, x = 44, y = 0, z = 0, hostile = true }
local function at(t) memory.stats = memory.stats or { stuck = 0 } return { tick = t, guid = "0x00000000000A1234", map = 0, x = 0, y = 0, z = 0, level = 2, in_combat = false, moving = true, units = { wolf }, objects = {} } end
local walks = 0
wb.move_to = function() walks = walks + 1 return true end
wb.cooldown = function() return 1 end
local t, kept = 1000, 0
while t < 1000 + 400 do if life.shun(at(t)) then kept = kept + 1 end t = t + 1 end
expect(kept > 200 and kept < 260, "a minute keeping off, no further", kept)
expect(has("got nowhere in a minute"), "then said and let be")
expect(life.shun(at(t + 100)) == false, "let be a while after")
expect(life.shun(at(t + 2500)) == true, "kept off again after ten minutes")
life = setup()
include("quest").dread = function() return { [299] = { name = "Mangy Wolf", level = 6 } } end
wb.move_to = function() return true end
wb.cooldown = function() return 1 end
kept = 0
for i = 0, 400 do wolf.distance = 20 + i * 0.05 if life.shun(at(5000 + i)) then kept = kept + 1 end end
expect(kept > 380 and not has("got nowhere"), "ground gained: kept off as long as needed", kept)
-- life.nearest_guard: in sight, or seen before on this map; nil with none.
do
  life = setup()
  expect(life.nearest_guard(obs_with({})) == nil, "no guard known: nil")
  memory.life.guards = { a = { map = 0, x = -200, y = 0, z = 0 }, b = { map = 1, x = 10, y = 0, z = 0 } }
  local g = life.nearest_guard(obs_with({}))
  expect(g and g.x == -200 and math.floor(g.distance) == 200, "seen before on this map: it, 200 yd", g and g.distance)
  local o = obs_with({ { guid = "g", name = "Guard", is_player = false, hostile = false, level = 60, distance = 50, x = 50, y = 0, z = 0 } })
  g = life.nearest_guard(o)
  expect(g and g.guid == "g" and g.distance == 50, "one in sight nearer: it, with its guid", g and g.distance)
end
-- Sick (Resurrection Sickness): an enemy player within 80 yd is run from before it strikes, whatever its level.
do
  local hub = { hubs = { { map = 0, x = 300, y = 0, z = 0, name = "the inn" } } }
  life = setup() flee = life.flee
  local f = foe(1) f.level, f.targeting_me, f.distance = 18, false, 60
  local o = obs_with({ f }) o.in_combat = false
  expect(flee(o, hub) == false, "well, a player of our level 60 yd off and not on us: no run")
  life = setup() flee = life.flee
  o = obs_with({ f }) o.in_combat = false o.auras = { { spell = 15007 } }
  expect(flee(o, hub) == true and has("running to the inn"), "sick, the same player: runs for the inn", said[#said])
  f.distance = 120
  life = setup() flee = life.flee
  o = obs_with({ f }) o.in_combat = false o.auras = { { spell = 15007 } }
  expect(flee(o, hub) == false, "sick, the player 120 yd off: not yet")
  expect(life.sick({ auras = { { spell = 15007 } } }) == true and life.sick({ auras = {} }) == false and life.sick({}) == false, "sick is the aura 15007")
end
-- Driven off again and again, and alive: the ground is left for the hour.
do
  local ratchet = { map = 0, x = 200, y = 0, z = 0, name = "Ratchet", from = 1, to = 60 }
  local function driven(side, every, times, rally)
    life = setup() flee = life.flee
    if rally then memory.rally = { run = { map = 0, x = 50, y = 0, z = 0, name = "the inn" } } end
    for i = 1, times do
      local o = obs_with({ foe(1), foe(2), foe(3) }) o.tick = 1000 + i * every
      flee(o, side)
      memory.life.fleeing = nil                                   -- "no longer outnumbered", and on us again
    end
    return type(memory.life.leave) == "table" and memory.life.leave
  end
  local L = driven({ hubs = { ratchet } }, 100, 12)
  expect(L and L.from == "Ratchet" and L.level == 20 and L.map == 0 and has("driven off 12 times in ten minutes near Ratchet"),
         "twelve flights in five minutes: leaves for the hour", said[#said])
  expect(include("quest").contested({ tick = 2300, map = 0 }, { map = 0, x = 100, y = 0 }), "and the ground there is closed")
  expect(not driven({ hubs = { ratchet } }, 100, 11), "eleven: not yet")
  expect(not driven({ hubs = { ratchet } }, 300, 20), "twenty in twenty-five minutes: play")
  expect(not driven({ hubs = { ratchet }, towns = { ratchet } }, 100, 20), "one with a home to keep: stays")
  expect(not driven({ hubs = { ratchet } }, 100, 20, true), "runs that rally.lua asks for do not count")
  L = driven({ hubs = { { map = 0, x = 3000, y = 0, z = 0, name = "Theramore", from = 1, to = 60 } } }, 100, 12)
  expect(L and L.from == nil and has("near 0 0: leaving"), "its nearest town 3,000 yd off: leaves the place all the same", said[#said])
end
if bad > 0 then error(bad .. " wrong") end
