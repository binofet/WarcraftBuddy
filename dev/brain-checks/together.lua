-- Not alone where enemy players are about (world/band.lua close and assist;
-- Thrall and Joel, 24 Dec): for ten minutes after an enemy player was in
-- sight, those in a group keep within 40 yd of the one with the lowest
-- guid; an enemy player on one of us is helped against at once.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, went
local function setup()
  inc, memory, said, went = {}, {}, {}, nil
  wb = setmetatable({ log = function(t) said[#said + 1] = t end }, { __index = function() return function() end end })
  return include("band")
end
local function walk(_, place, within) went = { x = place.x, within = within } return "going" end
local function mate(guid, d, level) return { guid = guid, online = true, dead = false, level = level or 30, x = d, y = 0, distance = d, in_view = d < 100 } end
local function foe(target) return { guid = "p", is_player = true, hostile = true, dead = false, level = 38, health = 900, target = target, distance = 30, x = 30, y = 0 } end
local function o(t, guid, party, units)
  return { tick = t, guid = guid, map = 0, x = 0, y = 0, z = 0, level = 30, in_combat = false, party = party or {}, units = units or {} }
end

local band = setup()
expect(band.close(o(8, "b", { mate("a", 120) }), walk) == false and went == nil, "no enemy player seen: each to its own quests, 120 yd apart")
-- One seen: the one with the higher guid comes to the other.
band = setup()
expect(band.close(o(8, "b", { mate("a", 120) }, { foe() }), walk) == true and went and went.x == 120 and went.within == 25, "an enemy player in sight: to the group, 120 yd off", went and went.x)
expect(said[1] and said[1]:find("keeping with the group", 1, true), "said once")
band.close(o(9, "b", { mate("a", 110) }), walk)
expect(#said == 1, "not said again while walking")
-- The lowest guid carries on.
band = setup()
expect(band.close(o(8, "a", { mate("b", 120) }, { foe() }), walk) == false and went == nil, "the lowest guid carries on: the others come to it")
-- Within 40 yd: nothing to do.
band = setup()
expect(band.close(o(8, "b", { mate("a", 35) }, { foe() }), walk) == false, "within 40 yd already: nothing")
-- Ten minutes later, no enemy seen since: each its own way again.
band = setup()
band.close(o(8, "b", { mate("a", 35) }, { foe() }), walk)
went = nil
expect(band.close(o(8 + 2401, "b", { mate("a", 120) }), walk) == false and went == nil, "ten minutes with none seen: its own way again")
expect(band.close(o(8 + 2000, "b", { mate("a", 120) }), walk) == true, "within the ten minutes: still together")
-- In a fight, or the other 300 yd off or eight levels away: not this rule's business.
band = setup()
local f = o(8, "b", { mate("a", 120) }, { foe() }) f.in_combat = true
expect(band.close(f, walk) == false, "in a fight: no walking off")
expect(band.close(o(9, "b", { mate("a", 300) }, { foe() }), walk) == false, "300 yd off: too far to count")
expect(band.close(o(10, "b", { mate("a", 120, 20) }, { foe() }), walk) == false, "ten levels under us: not our company")
-- An enemy player who has struck one of us is helped against, before a creature and whatever its level; one who only
-- has one of us selected is left alone (the Deadmines' mine, 26 Dec 09:37). As life.lua does it: step, then assist.
local FIGHTS = 0x80000
local function meet(before, now, more)                 -- the friend's health, two ticks one after the other
  band = band or setup()
  local got
  for i, health in ipairs({ before, now }) do
    local a = mate("a", 20) a.health = health
    local units = { { guid = "a", is_player = true, hostile = false, dead = false, level = 30, health = health, target = "0", unit_flags = FIGHTS, distance = 20, x = 20, y = 0 } }
    for _, u in ipairs(more) do units[#units + 1] = u end
    local ob = o(100 + i, "b", { a }, units) ob.time, ob.health = 1000 + i / 4, 900
    band.step(ob)
    got = band.assist(ob)
  end
  return got and got.guid
end
local function player(target, flags) local u = foe(target) u.unit_flags = flags return u end
local function wolf(target) return { guid = "w", is_player = false, hostile = true, dead = false, level = 28, health = 10, target = target, distance = 10, unit_flags = FIGHTS } end
local got
band = setup() got = meet(500, 400, { wolf("zz"), player("a", FIGHTS) })
expect(got == "p", "a player of 38 has wounded our friend, no creature on it: helped against", got)
band = setup() got = meet(500, 500, { player("a", FIGHTS) })
-- The flag outlasts the creature: so a war began at the Deadmines' mine between two Defias (2026-12-26 10:01:30).
expect(got == nil, "both in combat and no creature about, nobody wounded: left alone", got)
band = setup() got = meet(500, 400, { player("a", FIGHTS) })
expect(got == "p", "the same, and our friend is wounded: helped against", got)
band = setup() got = meet(500, 500, { player("a", 0) })
expect(got == nil, "it only has our friend selected: left alone", got)
band = setup() got = meet(500, 500, { wolf("zz"), player("a", FIGHTS) })
expect(got == nil, "both in combat, with creatures, nobody wounded: left alone", got)
band = setup() got = meet(500, 400, { wolf("a"), player("a", FIGHTS) })
expect(got == "w", "a wolf on our friend, and the friend wounded: the wolf", got)
band = setup() got = meet(500, 400, { wolf("a"), player("zz", FIGHTS) })
expect(got == "w", "the player on a stranger: the wolf on our friend, as before", got)
-- A company on its hunt (company.lua) by the same rule; one of six levels over us is not gone for, as before.
local function hunt(before, now, player_level, more)
  band = setup()
  wb.name = "Me"
  memory.company = { co = { id = "x", quest = 256, caller = "x", lead = "x", phase = "hunt", at = 1, till = 9000, members = {} } }
  local got
  for i, health in ipairs({ before, now }) do
    local a = mate("a", 20) a.health = health
    local p = player("a", FIGHTS) p.level = player_level
    local ob = o(100 + i, "b", { a }, { { guid = "a", is_player = true, dead = false, level = 30, health = health, unit_flags = FIGHTS, distance = 20 }, p, more }) ob.time, ob.health = 1000 + i / 4, 900
    band.step(ob)
    got = nil
    include("company").fight(ob, function(_, u) got = u.guid return true end)
  end
  return got
end
expect(hunt(500, 400, 33, wolf("zz")) == "p", "on the hunt: a player has wounded one of the company: fought by all")
expect(hunt(500, 500, 33, wolf("zz")) == nil, "on the hunt: it only has one of the company selected: left alone")
expect(hunt(500, 400, 36, wolf("zz")) == nil, "on the hunt: six levels over us: not gone for")
-- Two of them: the weaker, and kept to while it lives.
do
  band = setup()
  local got = {}
  for i, h in ipairs({ { 500, 800, 700 }, { 400, 800, 700 }, { 300, 600, 700 } }) do
    local a = mate("a", 20) a.health = h[1]
    local p, q = player("a", FIGHTS), player("a", FIGHTS) p.health, q.health, q.guid = h[2], h[3], "q"
    local ob = o(100 + i, "b", { a }, { { guid = "a", is_player = true, unit_flags = FIGHTS, distance = 20, health = h[1], level = 30 }, p, q, wolf("zz") }) ob.time = 1000 + i / 4
    band.step(ob)
    local u = band.assist(ob)
    got[i] = u and u.guid or "-"
  end
  expect(table.concat(got, " ") == "- q q", "two of them: the weaker, and that one while it lives", table.concat(got, " "))
end
-- What was lost while nobody looked tells nothing.
do
  band = setup()
  meet(500, 500, { wolf("zz"), player("a", FIGHTS) })
  local a = mate("a", 20) a.health = 300
  local ob = o(400, "b", { a }, { { guid = "a", is_player = true, unit_flags = FIGHTS, distance = 20, health = 300, level = 30 }, wolf("zz"), player("a", FIGHTS) }) ob.time = 1075
  band.step(ob)
  expect(band.assist(ob) == nil, "less health than over a minute ago: no wound of now")
end
-- Refused as "bad target": left alone, till it wounds one of us.
do
  band = setup()
  meet(500, 400, { wolf("zz"), player("a", FIGHTS) })
  local function next_tick(i, health, presses)
    local a = mate("a", 20) a.health = health
    local ob = o(102 + i, "b", { a }, { { guid = "a", is_player = true, unit_flags = FIGHTS, distance = 20, health = health, level = 30 }, wolf("zz"), player("a", FIGHTS) })
    ob.time, ob.presses = 1000.5 + i / 4, presses
    band.step(ob)
    local u = band.assist(ob)
    return u and u.guid
  end
  expect(next_tick(1, 400) == "p", "it wounded one of us a moment ago: still fought")
  expect(next_tick(2, 400, { { id = 1, spell = 355, stage = "failed", reason = 12, age = 0.1 } }) == nil, "the server refuses it as a target: left alone")
  expect(next_tick(3, 400) == nil, "and not taken up again at once")
  expect(next_tick(4, 300) == "p", "till it wounds one of us")
end
-- The look for enemy players is once in two seconds: one seen on an odd tick is seen on the next eighth.
band = setup()
expect(band.close(o(9, "b", { mate("a", 120) }, { foe() }), walk) == false, "tick 9: not looked")
expect(band.close(o(16, "b", { mate("a", 120) }, { foe() }), walk) == true, "tick 16: looked, and to the group")
-- Alone: no look at all.
band = setup()
local units = setmetatable({}, { __index = function() error("units read") end, __len = function() error("units read") end })
expect(pcall(band.close, { tick = 16, guid = "b", party = {}, units = units, in_combat = false }, walk), "alone: the units are not looked at")
-- Alone with enemy players about: two of ours within 300 yd meet where they are.
do
  local board = {}
  local function world(name)
    local band = setup()
    wb.name = name
    wb.post = function(bd, e) board[bd] = board[bd] or {} board[bd][string.lower(name)] = client.board(bd, e) end
    wb.posters = function(bd) local out = {} for n in pairs(board[bd] or {}) do out[#out + 1] = n end table.sort(out) return out end
    wb.posted = function(bd, n) return board[bd] and board[bd][n] or {} end
    return band
  end
  local function alone(t, x) local ob = o(t, "g", {}, {}) ob.x, ob.time = x, 5000 + t / 4 return ob end
  -- Dunbel, wary, posts where it stands; nobody else there: nothing to walk to.
  local band = world("Dunbel")
  memory.life = { sight_at = 0 }
  expect(band.meet(alone(8, 0), walk) == false and board.alonehere.dunbel.x == 0, "alone and wary: posted, nobody to go to")
  -- Dunzin, 200 yd off, wary and alone: its name sorts later, so it walks to Dunbel.
  band = world("Dunzin")
  memory.life = { sight_at = 0 }
  went = nil
  expect(band.meet(alone(16, 200), walk) == true and went and went.x == 0 and said[1]:find("to dunbel, 200 yd off", 1, true), "another alone 200 yd off: walks to it", said[1])
  -- And Dunbel does not walk to Dunzin: one moves, not both.
  band = world("Dunbel")
  memory.life = { sight_at = 0 }
  went = nil
  expect(band.meet(alone(24, 0), walk) == false and went == nil, "the earlier name carries on: one walks, not both")
  -- Not wary: nothing posted, nothing read.
  band = world("Dunzin")
  memory.life = {}
  board.alonehere.dunzin = nil
  expect(band.meet(alone(32, 200), walk) == false and board.alonehere.dunzin == nil, "no enemy seen, not leaving: no post, no walk")
  -- 400 yd off: too far.
  band = world("Dunzin")
  memory.life = { sight_at = 0 }
  expect(band.meet(alone(40, 400), walk) == false, "400 yd off: too far to meet")
  -- A post two minutes old: nobody stands there any more.
  band = world("Dunzin")
  memory.life = { sight_at = 0 }
  board.alonehere.dunbel.time = 5000 - 200
  expect(band.meet(alone(48, 200), walk) == false, "a post over a minute old: not walked to")
  -- Once in a group: the post is taken down, once.
  band = world("Dunzin")
  memory.life = { sight_at = 0 }
  band.meet(alone(56, 200), walk)
  local ob = alone(64, 200) ob.party = { mate("a", 20) }
  expect(band.meet(ob, walk) == false and next(board.alonehere.dunzin) == nil, "in a group: the post taken down")
  -- Come to once: the one who is there is not walked to again while our work leads us off.
  board.alonehere.dunbel.time = 5000 + 300
  band = world("Dunzin")
  memory.life = { sight_at = 1200 }
  local x, was, turns = 200, nil, 0
  for t = 1200, 2000 do
    board.alonehere.dunbel.time = 5000 + t / 4
    local to = band.meet(alone(t, x), function(ob, place, within) return math.abs(place.x - ob.x) <= within and "there" or "going" end) and -1 or 1
    if was and to ~= was then turns = turns + 1 end
    was, x = to, x + to * 1.75
  end
  expect(turns == 1, "two alone: met once, then each to its own work", turns)
  board.alonehere.dunbel.time = 5000
  -- The board is not read on every tick.
  band = world("Dunzin")
  memory.life = { sight_at = 0 }
  local reads = 0
  local was = wb.posters
  wb.posters = function(bd) reads = reads + 1 return was(bd) end
  for t = 72, 72 + 119 do band.meet(alone(t, 200), walk) end
  expect(reads == 1, "the board read once in thirty seconds", reads)
end
-- Begun over 40 yd, the walk carries on to 25, and is said once: not in and out across the line.
band = setup()
said = {}
expect(band.close(o(8, "b", { mate("a", 42) }, { foe() }), walk) == true, "42 yd off: to the group")
went = nil
expect(band.close(o(9, "b", { mate("a", 38) }, {}), walk) == true and went, "38 yd, on the way: carried on")
expect(band.close(o(10, "b", { mate("a", 24) }, {}), walk) == false, "24 yd: there")
expect(band.close(o(11, "b", { mate("a", 38) }, {}), walk) == false, "38 yd, not on the way: left be")
band.close(o(12, "b", { mate("a", 42) }, {}), walk)
expect(#said == 1, "said once in the ten minutes", #said)
-- Come to once, then on with the work: no turning on the line. Our work lies away from the other.
do
  local function about(step, from)
    local x, was, turns, back = from, nil, 0, 0
    for t = 8, 8 + 1200 do
      local to = step(t, x) and -1 or 1                  -- the other at 0, the work far beyond us
      if was and to ~= was then turns = turns + 1 end
      was, x = to, x + to * 1.75
    end
    return turns, x
  end
  local function go(ob, place, within) return math.abs(place.x - ob.x) <= within and "there" or "going" end
  band = setup()
  local turns, x = about(function(t, at) return band.close(o(t, "b", { mate("a", at, nil, 0) }, { foe() }), function() return at <= 25 and "there" or "going" end) end, 60)
  expect(turns == 1 and x > 1000, "to the group once, then to our work", turns .. " turns, at " .. x)
  band = setup()
  local walks = 0
  for t = 8, 400 do if band.close(o(t, "b", { mate("a", 120) }, { foe() }), function() walks = walks + 1 return "stuck" end) then walks = -999 end end
  expect(walks == 1, "no way to the group: asked once", walks)
end
if bad > 0 then error(bad .. " wrong") end
