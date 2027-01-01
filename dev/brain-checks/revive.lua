-- Getting up (world/life.lua recover): three or more hostiles within 20 yd of
-- the body, of any level, send us to the spirit healer; a death among three
-- or more closes that spot to quests for fifteen minutes, unless a partner is
-- with us (quest.lua deadly).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, reclaimed
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function setup()
  inc, memory, said, reclaimed = {}, { life = {}, stats = { deaths = 0 } }, {}, false
  wb = setmetatable({ name = "Dunnus", log = function(t) said[#said + 1] = t end,
    reclaim = function() reclaimed = true end, spawns = function() return {} end },
    { __index = function() return function() end end })
  inc.graveyards = {}            -- a made-up land: the nearest by wb.spawns (the real one: set_down.lua)
  return include("life"), include("quest")
end
local function mob(n, level)
  local units = {}
  for i = 1, n do units[i] = { guid = "m" .. i, hostile = true, level = level, x = 5 + i, y = 0, z = 0, distance = 5 + i } end
  return units
end
local function body(units)
  return { tick = 500, map = 0, x = 2, y = 0, z = 0, level = 27, ghost = true, errands = {}, party = {}, units = units,
           objects = {}, moving = false, corpse = { x = 0, y = 0, z = 0, distance = 2, same_map = true, wait = 0 } }
end

-- Three farmers of 22 round the body of a 27: the healer, not the body.
local life = setup()
memory.life.ghost_at = 500
life.recover(body(mob(3, 22)))
expect(has("3 hostile within 20 yd of the body") and not reclaimed, "three lower ones by the body: the healer")
expect(memory.life.crowded == true, "set for the rest of this death")
-- Two: up by the body (at the edge of the reach, as before).
life = setup()
memory.life.ghost_at = 500
local o = body(mob(2, 22))
for _, u in ipairs(o.units) do u.x = 40 end
life.recover(o)
expect(not has("hostile within 20 yd") and reclaimed, "two, further off: up by the body")
-- No healer to be had: up by the body whatever stands there.
life = setup()
memory.life.ghost_at, memory.life.no_healer = 500, true
life.recover(body(mob(4, 22)))
expect(not has("hostile within 20 yd"), "no healer to be had: not sent to it")

-- A goal picked before the closing is dropped once its ground is closed; a
-- spot closed among three reaches 150 yd (Dundan at Bael'dun, goal 111 yd off).
do
  local life, quest = setup()
  wb.quest = function() return { level = 26 } end
  wb.quest_poi = function() return { { objective = 0, map = 0, x = 211, y = 100, points = {} } } end
  local o = { tick = 2000, map = 0, x = 300, y = 300, z = 0, level = 26, moving = false, errands = {}, party = {}, objects = {}, items = {}, units = {},
              quests = { { id = 843, objectives = { { kind = "creature", id = 9843, have = 0, need = 10, done = false } } } } }
  quest.round(o, function() return "going" end)
  expect(memory.quest.goal and memory.quest.goal.quest == 843, "the goal picked while open", memory.quest.goal)
  memory.quest.mobbed = { map = 0, x = 100, y = 100, tick = 2001, till = 2001 + 3600 }
  o.tick = 2002
  local went
  quest.round(o, function(_, g) went = g return "going" end)
  expect(not (went and went.quest == 843), "closed after it was picked: not kept", went and went.quest)
  expect(quest.deadly(o, { x = 211, y = 100 }) == true, "111 yd from the spot: closed")
  expect(quest.deadly(o, { x = 260, y = 100 }) == false, "160 yd: open")
end
-- Killed among three: that spot closed fifteen minutes, open with a partner.
local quest
life, quest = setup()
local alive = { tick = 1000, map = 0, x = 100, y = 100, z = 0, level = 27, ghost = false, errands = {}, party = {}, objects = {},
                units = { { hostile = true, x = 105, y = 100 }, { hostile = true, x = 100, y = 108 }, { hostile = true, x = 95, y = 95 } } }
quest.fell(alive, 3)
expect(has("killed among 3"), "the closing logged")
local spot = { x = 120, y = 100 }
alive.tick = 1100
expect(quest.deadly(alive, spot) == true, "closed a minute later")
alive.party = { { in_view = true, dead = false, distance = 20 } }
expect(quest.deadly(alive, spot) == false, "open with a partner beside us")
alive.party = {}
alive.tick = 1000 + 3601
expect(quest.deadly(alive, spot) == false, "open again after fifteen minutes")
-- Killed among two: nothing closed.
life, quest = setup()
quest.fell(alive, 2)
alive.tick = alive.tick + 10
expect(quest.deadly(alive, spot) == false and not has("killed among"), "killed among two: nothing closed")

-- Ten minutes within thirty yards, mostly idle: the hearthstone home.
life = setup()
local used
wb.use_item = function(g) used = g end
wb.cooldown = function() return 0 end
memory.stats.idle = 0
local o = { tick = 1000, map = 1, x = 2427, y = -2955, z = 123, items = { { entry = 6948, guid = "hs" } }, in_combat = false, moving = false }
memory.quest = {}
expect(life.escape(o) == false, "first tick: nothing")
o.tick, memory.stats.idle = 1000 + 2401, 2000
expect(life.escape(o) == true and used == "hs" and has("nowhere to go"), "ten minutes idle on one spot: the hearthstone", used)
-- Ten minutes on one spot but busy (fighting, resting): stays.
life = setup()
used = nil
wb.use_item = function(g) used = g end
wb.cooldown = function() return 0 end
memory.stats.idle, memory.quest = 0, {}
o.tick = 5000 life.escape(o)
o.tick, memory.stats.idle = 5000 + 2401, 300
expect(life.escape(o) == false and not used, "on one spot but busy: stays")
-- Not on watch, answering a call, resting at the inn, or by the hearth's home.
local function idle_ten(prep)
  life = setup()
  used = nil
  wb.use_item = function(g) used = g end
  wb.cooldown = function() return 0 end
  memory.stats.idle, memory.quest = 0, {}
  prep()
  local q = { tick = 9000, map = 1, x = 2427, y = -2955, z = 123, items = { { entry = 6948, guid = "hs" } }, in_combat = false, moving = false }
  life.escape(q)
  q.tick, memory.stats.idle = 9000 + 2401, 2000
  life.escape(q)
  return used
end
expect(not idle_ten(function() memory.rally = {} include("rally").watching = true end), "on watch: stays")
expect(not idle_ten(function() memory.rally = { defending = true } end), "answering a call: stays")
expect(not idle_ten(function() memory.resting = true end), "resting at the inn: stays")
expect(not idle_ten(function() wb.home = function() return 1, 2450, -2950 end end), "by the hearth's home: stays")
expect(idle_ten(function() wb.home = function() return 1, 0, 0 end end) == "hs", "home far off: the hearthstone")
-- The ground round the body is judged for our own side, by race: a human
-- resident with no side set is not judged as the Horde.
do
  local asked
  life = setup()
  wb.ground_levels = function(map, x, y, faction) asked = faction return 20, 20 end
  memory.life.ghost_at = 500
  local o = body({}) o.race = 1
  life.recover(o)
  expect(asked == "alliance", "a human: judged as the Alliance", asked)
  life = setup()
  wb.ground_levels = function(map, x, y, faction) asked = faction return 20, 20 end
  memory.life.ghost_at = 500
  o = body({}) o.race = 2
  life.recover(o)
  expect(asked == "horde", "an orc: judged as the Horde", asked)
end
-- Killed by one now unseen (in stealth): it is taken to stand where it stood,
-- and we get up at the far edge of the reach from it (Duntok, 29, twice
-- killed again by a Wildthorn Lurker by the body, 23 Dec).
do
  local life = setup()
  local moves = {}
  wb.move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end
  local dying = { tick = 400, map = 0, x = 0, y = 0, z = 0, level = 29, dead = true, errands = {}, party = {}, objects = {},
                  units = { { guid = "lurker", hostile = true, level = 29, x = 5, y = 0, z = 0, distance = 5 } } }
  life.recover(dying)
  expect(memory.life.killers and memory.life.killers[1] and memory.life.killers[1].x == 5, "the killer's spot kept at the death")
  memory.life.ghost_at = 500
  local o = body({}) o.level, o.x = 29, 0
  life.recover(o)
  expect(has("what killed us is not in sight") and moves[1] and moves[1].x < -20 and not reclaimed,
         "it unseen: up at the far side from where it stood", moves[1] and moves[1].x)
  -- Seen now, away from the body: as before, it is counted where it is.
  life = setup()
  life.recover(dying)
  memory.life.ghost_at = 500
  o = body({ { guid = "lurker", hostile = true, level = 29, x = 60, y = 0, z = 0, distance = 60 } }) o.level = 29
  life.recover(o)
  expect(not has("not in sight") and reclaimed, "it seen far off: up by the body")
  -- Over five minutes after: not held to its spot.
  life = setup()
  life.recover(dying)
  memory.life.ghost_at = 1700
  o = body({}) o.level, o.tick = 29, 1700
  life.recover(o)
  expect(not has("not in sight") and reclaimed, "five minutes on: up by the body")
end
-- Killed by players: the ghost looks first (Thrall, 24 Dec).
do
  local function foe(x, y) return { guid = "p" .. x, hostile = true, is_player = true, level = 32, x = x, y = y, z = 0, distance = math.sqrt((x - 2) ^ 2 + y ^ 2) } end
  -- One of the other side 40 yd from the body: no getting up, said once.
  local life = setup()
  memory.life.ghost_at, memory.life.by_players = 500, true
  life.recover(body({ foe(40, 0) }))
  life.recover(body({ foe(40, 0) }))
  local n = 0
  for _, l in ipairs(said) do if l:find("waiting as a ghost", 1, true) then n = n + 1 end end
  expect(not reclaimed and n == 1, "a player of the other side 40 yd from the body: the ghost waits", n)
  expect(not memory.life.crowded, "and the healer is not chosen yet: the seven minutes decide")
  -- The same player after a death to creatures: as before, up by the body.
  life = setup()
  memory.life.ghost_at = 500
  life.recover(body({ foe(40, 0) }))
  expect(reclaimed, "not killed by players: a player 40 yd off holds nothing")
  -- In sight at 80 yd, beyond the old ring of 60: waits all the same.
  life = setup()
  memory.life.ghost_at, memory.life.by_players = 500, true
  life.recover(body({ foe(80, 0) }))
  expect(not reclaimed and has("waiting as a ghost"), "a player in sight 80 yd off: the ghost waits")
  -- Gone from sight: not up half a minute on (Dunnus rose after 27 s and
  -- died to the same player), up after the full minute, and says so.
  local o = body({})
  o.tick = 500 + 120
  life.recover(o)
  expect(not reclaimed, "out of sight for half a minute: still waiting")
  o = body({})
  o.tick = 500 + 200
  life.recover(body({ foe(90, 0) }))          -- seen again at tick 500: the minute starts over from the last sighting
  o.tick = 500 + 239
  life.recover(o)
  expect(not reclaimed, "a minute less a tick since the last one seen: still waiting")
  o = body({})
  o.tick = 500 + 240
  local far
  wb.move_to = function(x, y) far = { x = x, y = y } return true end
  life.recover(o)
  expect(not reclaimed and has("a minute with none of the other side in sight") and far and far.x < -30,
         "a full minute with none in sight: first to the point of the reach farthest from the last sighting (east)", far and far.x)
  o = body({})
  o.tick, o.x = 500 + 340, -32
  life.recover(o)
  expect(reclaimed, "there, 32 yd from the body on the far side: up")
  -- Nobody seen at all: twenty seconds by the body first.
  life = setup()
  memory.life.ghost_at, memory.life.by_players = 500, true
  life.recover(body({}))
  expect(not reclaimed, "killed by players, nobody in sight: not up at once")
  o = body({})
  o.tick = 500 + 80
  life.recover(o)
  expect(reclaimed, "twenty seconds by the body with nobody seen: up")
  -- No healer to be had: up by the body with one in sight, at the edge farthest from them.
  life = setup()
  memory.life.ghost_at, memory.life.by_players, memory.life.no_healer = 500, true, true
  local went
  wb.move_to = function(x, y) went = { x = x, y = y } return true end
  life.recover(body({ foe(80, 0) }))
  expect(not reclaimed and went and went.x < -20, "no healer to be had, a player 80 yd east: to the western edge first", went and went.x)
end
-- Eleven minutes a ghost after a death to players, one of them still by the
-- body: no getting up among them; after a death to creatures, up as before.
do
  local function foe() return { guid = "p9", hostile = true, is_player = true, level = 32, x = 40, y = 0, z = 0, distance = 38 } end
  local life = setup()
  memory.life.ghost_at, memory.life.by_players = 500, true
  local o = body({ foe() })
  o.tick = 500 + 2700
  life.recover(o)
  expect(not reclaimed and not has("up by the body"), "eleven minutes, killed by players, one by the body: still no getting up")
  life = setup()
  memory.life.ghost_at = 500
  o = body({ foe() })
  o.tick = 500 + 2700
  life.recover(o)
  expect(reclaimed and has("up by the body"), "eleven minutes after a death to creatures: up by the body, as before")
  life = setup()
  memory.life.ghost_at, memory.life.by_players = 500, true
  o = body({ foe() })
  o.tick = 500 + 7300
  life.recover(o)
  expect(has("up by the body"), "half an hour a ghost: up by the body after all")
end
-- Killed by players and the body in ground far above us (an enemy town's guards): the healer, no wait, no rising there.
do
  local function foe() return { guid = "p9", hostile = true, is_player = true, level = 40, x = 40, y = 0, z = 0, distance = 38 } end
  local life = setup()
  wb.ground_levels = function() return 45, 45 end
  memory.life.ghost_at, memory.life.by_players = 500, true
  local o = body({ foe() }) o.race = 6
  life.recover(o)
  expect(not reclaimed and memory.life.crowded and has("the body lies among creatures of level 45") and not has("waiting as a ghost"),
         "the body among guards of 45 after a death to players: the healer at once", said[1])
  -- Ground of our level: the wait as before.
  life = setup()
  wb.ground_levels = function() return 28, 30 end
  memory.life.ghost_at, memory.life.by_players = 500, true
  o = body({ foe() }) o.race = 6
  life.recover(o)
  expect(not memory.life.crowded and has("waiting as a ghost"), "ground of our level: the ghost waits as before")
  -- The way off: straight away unless it ends in ground far above us, then turned.
  life = setup()
  wb.ground_levels = function(_, x, y) if x < -100 then return 45, 45 end return 28, 30 end   -- an enemy town to the west
  local me = { map = 0, x = 0, y = 0, z = 0, level = 30, race = 6 }
  local x, y, turn = life.off_from(me, 100, 0, 170)       -- the foe to the east: straight away is west
  expect(turn ~= 0 and x > -100, "straight away ends in an enemy town: turned aside", turn)
  x, y, turn = life.off_from(me, -100, 0, 170)            -- the foe to the west: straight away is east
  expect(turn == 0 and math.abs(x - 170) < 1, "straight away is clear: straight", turn)
  wb.ground_levels = nil
  x, y, turn = life.off_from(me, 100, 0, 170)
  expect(turn == 0 and math.abs(x + 170) < 1, "no spawn data: straight away as before", turn)
end
-- The body where we fell twice at this level: the healer, not up in their camp.
do
  local life, quest = setup()
  memory.quest = memory.quest or {}
  quest.fallen({ tick = 1, map = 0, level = 27 }, { map = 0, x = 0, y = 0 })       -- the store made
  memory.quest.falls = { { map = 0, x = 10, y = 0, z = 0, level = 27, times = 2 } }
  wb.spawns = function() return { { x = 400, y = 0, z = 0 } } end
  memory.life.ghost_at = 500
  life.recover(body({}))
  expect(not reclaimed and memory.life.crowded and has("the body lies where we fell before"), "the body 10 yd from where we fell twice: the healer", said[1])
  life, quest = setup()
  quest.fallen({ tick = 1, map = 0, level = 27 }, { map = 0, x = 0, y = 0 })
  memory.quest.falls = { { map = 0, x = 10, y = 0, z = 0, level = 27, times = 1 } }
  memory.life.ghost_at = 500
  life.recover(body({}))
  expect(reclaimed and not memory.life.crowded, "fallen there once: up by the body as before")
  life, quest = setup()
  quest.fallen({ tick = 1, map = 0, level = 27 }, { map = 0, x = 0, y = 0 })
  memory.quest.falls = { { map = 0, x = 10, y = 0, z = 0, level = 27, times = 2 } }
  memory.life.ghost_at, memory.life.no_healer = 500, true
  life.recover(body({}))
  expect(not has("where we fell before"), "no healer to be had: not sent to it")
end
-- The healer only where its place is better than the body's.
do
  local function fell_at(falls, healer, ground)
    local life, quest = setup()
    quest.fallen({ tick = 1, map = 0, level = 27 }, { map = 0, x = 0, y = 0 })
    memory.quest.falls = falls
    wb.spawns = function() return { healer } end
    wb.ground_levels = ground
    memory.life.ghost_at = 500
    local o = body({}) o.race = 2
    life.recover(o)
    return life
  end
  local twice = { map = 0, x = 10, y = 0, z = 0, level = 27, times = 2 }
  fell_at({ twice }, { x = 100, y = 0, z = 0 })
  expect(not has("where we fell before") and reclaimed, "the healer 100 yd from the body: up by the body")
  fell_at({ twice, { map = 0, x = 410, y = 0, z = 0, level = 27, times = 2 } }, { x = 400, y = 0, z = 0 })
  expect(not has("where we fell before") and reclaimed, "the healer's place is where we fell before too: up by the body")
  fell_at({ twice }, { x = 400, y = 0, z = 0 }, function(_, x) if x > 300 then return 45, 45 end return 27, 28 end)
  expect(not has("where we fell before") and reclaimed, "the healer stands among guards of 45: up by the body")
  local life = fell_at({ twice }, { x = 400, y = 0, z = 0 }, function() return 27, 28 end)
  expect(has("where we fell before") and not reclaimed, "the healer 400 yd off on ground of our level: the healer")
  wb.ground_levels = function(_, x) if x > 300 then return 45, 45 end return 27, 28 end
  expect(life.healer_safe({ map = 0, level = 27, race = 2 }, { x = 400, y = 0 }) == false and
         life.healer_safe({ map = 0, level = 27, race = 2 }, { x = 200, y = 0 }) == true, "a healer in an enemy town is no haven")
end
-- In broken gear and killed by creatures: not up beside them, but by the healer where its ground is better (Fenbel, 46, all ten
-- pieces broken, killed five times in 13 minutes by the coyotes round its body, 29 Dec).
do
  local function broken(gear, healer, more)
    local life, quest = setup()
    memory.errands = gear
    quest.fallen({ tick = 1, map = 0, level = 27 }, { map = 0, x = 0, y = 0 })
    inc.healers = { pick = function() local to = { x = healer, y = 0, foe = 0 } return { x = healer + 5, y = 0, z = 0, way = healer, down = to }, to end }
    wb.spawns = function() return { { x = healer + 5, y = 0, z = 0 } } end
    local went
    wb.move_to = function(x) went = x return true end
    memory.life.ghost_at = 470                      -- a few seconds a ghost, and still on the way to the body
    for k, v in pairs(more or {}) do if k ~= "at" then memory.life[k] = v end end
    local o = body({})
    if more and more.at then o.x, o.corpse.distance = more.at, more.at end
    life.recover(o)
    return life, o, went
  end
  local life, o, went = broken({ ragged = true }, 400, { at = 200 })
  expect(has("in broken gear") and memory.life.crowded and not reclaimed and went and went > 200, "in rags, 200 yd from the body: turned round to the healer at once", tostring(went) .. " " .. tostring(said[1]))
  broken({ broken = true }, 400)
  expect(has("in broken gear") and not reclaimed, "the weapon broken: the same", said[1])
  broken({}, 400)
  expect(not has("in broken gear") and reclaimed, "whole gear: up by the body, as before", said[1])
  broken({ ragged = true }, 111)
  expect(not has("in broken gear") and reclaimed, "the healer's ground 111 yd from the body: no better, up by the body", said[1])
  broken({ ragged = true }, 400, { no_healer = true })
  expect(not has("in broken gear"), "no healer to be had: not sent to it", said[1])
  broken({ ragged = true }, 400, { by_players = true })
  expect(not has("in broken gear"), "killed by players: the wait by the body, as before", said[1])
  life, o = broken({ ragged = true }, 400)
  o.ghost, o.health, o.max_health = false, 50, 100
  memory.life.died = true
  for _, k in ipairs({ "quests", "auras", "items", "presses", "bar", "cooldowns", "loot" }) do o[k] = {} end
  o.power, o.max_power, o.power_type, o.class, o.money, o.free_slots, o.in_combat, o.dead = 50, 100, 0, 5, 0, 9, false, false
  memory.stats = setmetatable({}, { __index = function() return 0 end })
  local fine, why = pcall(life.decide, o, { hubs = {} })
  expect(memory.life.ruin_asked == nil and not memory.life.crowded, "up again: asked anew at the next death", fine or why)
end
-- Killed inside a dungeon: the body is not to be had from outside, its point lies over the door (Ransyn, 26 Dec: five hours).
do
  local life = setup()
  local H = { { x = 200, y = 0, z = 0 }, { x = 900, y = 0, z = 0 } }
  local asked, to, wall = {}, nil, {}
  wb.spawns = function(entry, n) assert(entry == 6491) local t = {} for i = 1, math.min(n, #H) do t[i] = H[i] end return t end
  wb.spirit_healer = function(g) asked[#asked + 1] = g end
  wb.move_to = function(x) to = x if wall[x] then return false, "no path" end return true, 1 end
  wb.path = function(x, y, z) if wall[x] then return nil, "no path" end return { length = 100, points = { { x, y, z } } } end
  local function ghost(t, units)
    local o = body(units or {}) o.guid, o.tick, o.map, o.race, o.max_health, o.health = "0x0000000000000a01", t, 1, 5, 1000, 1
    return o
  end
  memory.stats.stuck = 0
  local dead = body({}) dead.ghost, dead.map, dead.tick, dead.race = false, 47, 480, 5
  life.recover(dead)
  life.recover(ghost(500, { { guid = "h", spirit_healer = true, distance = 3, x = 4, y = 0 } }))
  expect(asked[1] == "h" and not reclaimed, "a healer beside us: asked at once, not up the hill to the body", #asked)
  local function out(from, units) for t = from, from + 30 do life.recover(ghost(t, units)) end end
  to = nil out(501) out(532)
  expect(to == 200 and not reclaimed, "none in view: to the nearest", to)
  wb.cooldown = function() return 100 end
  wall[200], memory.travel = true, nil for t = 1000, 1120, 31 do if to ~= 900 then out(t) end end
  expect(to == 900 and has("no way to the spirit healer at 200 0") and not reclaimed, "no way to it: to the next", to)
  -- After a restart nobody knows where we died: the missing answer tells it.
  memory.life, memory.travel, reclaimed = { ghost_at = 100, no_healer = true }, nil, false wall = {} to = nil
  local o = ghost(3000) o.errands = { { kind = "reclaim", stage = "unknown", age = 6 } }
  life.recover(o)
  expect(has("no answer") and not reclaimed and not memory.life.no_healer, "asked for the body and no answer: not again")
  life.recover(ghost(3001))
  expect(to == 200 and not reclaimed, "to a healer instead", to)
  -- One from before this death says nothing.
  memory.life = { ghost_at = 2990, no_healer = true }
  life.recover(o)
  expect(reclaimed, "an answer missing from before this death: up by the body as ever")
end
if bad > 0 then error(bad .. " wrong") end
