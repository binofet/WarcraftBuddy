-- Lessons over the sea (world/lessons_away.lua): a Horde hunter of 42 in the Eastern Kingdoms, its nearest trainer 9,500 yd
-- off, rides to Orgrimmar, learns what it can pay for and goes home by the stone, or by the ride where that is not ready.
-- errands.lua is the real one; life.lua's ride, the stone and the trainer are stand-ins.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, W, errands, travel
local function all() return table.concat(said, " | ") end
local function has(t) return all():find(t, 1, true) end
local SPELLS = { [8737] = { name = "Mail", effects = { 60 }, auras = {} }, [2643] = { name = "Multi-Shot", effects = { 2 }, auras = {} } }
local FAR_TEACHER, STONARD = 3352, 987
local HOME = { map = 0, x = -900, y = -3500, z = 70 }

local function obs(o)
  local r = { map = W.map, x = W.x, y = W.y, z = 60, tick = W.t, time = 5000 + W.t / 4, level = 42, race = 2, class = 3, money = W.money, units = {}, objects = {}, items = {},
              party = {}, auras = {}, quests = {}, errands = {}, free_slots = 9, health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0, dead = W.dead or false, ghost = false }
  if W.map == 1 and W.x == 2100 and not W.nobody then r.units = { { guid = "T", entry = FAR_TEACHER, name = "Ormak Grimshot", distance = 2, x = 2100, y = -4607, z = 59, npc_flags = 0x31, level = 40 } } end
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
-- A process begins: its memory empty, the kept file as it was.
local function start_up()
  inc, memory = {}, { life = {}, quest = {} }
  errands, travel = include("errands"), include("travel")
  local ride = include("ride")
  ride.allow, ride.side = not W.no_ride, "horde"
  ride.route = function(o, to) if W.no_dock then return nil end return { name = "zeppelin", from = { map = o.map, x = o.map == 1 and 1331 or 2064, y = o.map == 1 and -4649 or 289 }, to = { map = to.map, x = to.map == 1 and 1331 or 2064, y = to.map == 1 and -4649 or 289 } } end
  if W.real then inc.ride = nil local real = include("ride") ride.route = function(...) real.side, real.allow = W.side or "horde", true return real.route(...) end inc.ride = ride end
  ride.resting = function() return false end
  errands.far_gate = function() return not W.shut end
  travel.hot = function() return false end
  travel.flies = function() return false end
  travel.home = function(_, why) if not W.stone then return false end W.stoned = why W.map, W.x, W.y = HOME.map, HOME.x, HOME.y return true end
  travel.to = function(_, p) if W.stuck then return "stuck" end local x = p.x == 2100.6 and 2100 or p.x if W.x == x and W.y == p.y then return "there" end W.x, W.y = x, p.y return "going" end
end
local function world(over)
  said = {}
  W = { t = 1000, map = 0, x = -900, y = -3500, money = 277281, stone = true, known = {}, kept = nil, rides = 0 }
  for k, v in pairs(over or {}) do W[k] = v end
  wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Tartok", kept = function() return W.kept or {} end, keep = function(k) W.kept = k return true end,
    creature_name = function(e) return e == FAR_TEACHER and "Ormak Grimshot" or "trainer " .. e end, spell = function(id) return SPELLS[id] end,
    services = function(flag) if flag ~= 0x20 then return {} end
      if W.map == 1 then return { { entry = FAR_TEACHER, x = 2100.6, y = -4607, z = 59, npc_flags = 0x31, faction = 29 } } end
      return { { entry = STONARD, x = W.near and -900 or -10437, y = W.near and -5000 or -3307, z = 20, npc_flags = 0x31, faction = 29 } } end,
    home = function() return W.bound or 0, HOME.x, HOME.y, HOME.z end, riding = function() return W.aboard end, cooldown = function() return 0 end,
    trainer = function() end, trainer_spells = function() local l = {}
      for id, s in pairs(SPELLS) do l[#l + 1] = { spell = id, name = s.name, cost = id == 8737 and 17100 or 22800, level = 40, state = W.known[id] and "known" or "available" } end
      return { npc = "T", spells = l } end,
    learn = function(id) W.known[id] = true W.money = W.money - (id == 8737 and 17100 or 22800) return true end },
    { __index = function() return function() end end })
  start_up()
end
local function tick(o)
  W.t = W.t + 1
  local now = obs(o)
  errands.see(now)
  if now.dead then return end
  local life = memory.life
  if life.ride and not W.dock then W.rides = W.rides + 1 W.map, W.x, W.y = life.ride.to.map, life.ride.to.map == 1 and 1331 or 2064, life.ride.to.map == 1 and -4649 or 289 life.ride, life.landed = nil, W.t return end
  return errands.step(now, {}, 100)
end
local function run(n, stop, o) for _ = 1, n do tick(o) if stop and stop() then return true end end return stop == nil end
local function far() return memory.errands.far end

world()
expect(run(60, far) and memory.life.ride and has("to trainer 3406 by the zeppelin, level 42, money 277281"), "no trainer within reach: to the one nearest the tower in Orgrimmar", all())
expect(far().from == 0 and W.kept.errands.training.far, "written down, and kept", all())
local at_sea = false
expect(run(400, function() at_sea = at_sea or W.map == 1 return at_sea and not far() end), "out and home again", all())
expect(W.known[8737] and W.known[2643], "all it could pay for is learned", all())
expect(W.stoned and W.rides == 1 and W.map == 0, "home by the hearthstone", W.rides)
expect(has("lessons away: over after") and has("home again, 2 lessons"), "and it is said", all())
expect(memory.life.landed == nil, "off the ride it was sent to no town", memory.life.landed)
W.x, W.y = HOME.x, HOME.y
expect(not run(600, far), "not again at this level", all())
expect(W.kept.errands.training.far == nil, "nothing left in the kept file")

world({ stone = false })
expect(run(500, function() return W.rides == 2 end) and W.map == 0 and has("home by the zeppelin"), "the stone not ready: by the ride", all())
run(2) expect(not far(), "home: over", all())
world({ bound = 1 })
expect(run(500, function() return W.rides == 2 end) and not W.stoned, "the stone bound elsewhere: by the ride", all())

-- As the zeppelin changes maps we stand at the map's middle for a moment: who is nearest there is not who is nearest the tower.
world()
local BLUFF = 3031
local listed = wb.services
wb.services = function(flag, ...)
  if flag == 0x20 and W.map == 1 and math.abs(W.x) < 100 then return { { entry = BLUFF, x = -980, y = 270, z = 138, npc_flags = 0x31, faction = 104 } } end
  return listed(flag, ...)
end
W.dock = true
run(60, far)
W.map, W.x, W.y, W.aboard = 1, -1.5, -13.1, "zeppelin" run(3)
W.x, W.y = 1269, -4899 run(20)
expect(not has("landed"), "aboard, on the other map: not landed yet", all())
W.x, W.y, W.aboard = 1331, -4649, nil memory.life.ride = nil run(5)
expect(has("landed") and memory.errands.job and memory.errands.job.entry == FAR_TEACHER, "set down: to the one nearest the tower", all())
expect(memory.errands.job.trip.flew, "set down by the ship: what can be walked in the time is worth it, as after a flight (training_trip.lua)")

-- When nobody sails.
world({ shut = true }) expect(not run(200, far), "the gate shut: nobody", all())
world() errands.far_gate = nil expect(not run(200, far), "no gate set: nobody", all())
local asked = 0
world({ near = true }) errands.far_gate = function() asked = asked + 1 return true end run(200)
expect(asked == 0, "the gate is asked last: not where no trip would begin", asked)
world({ near = true }) expect(not run(200, far), "a trainer 1,500 yd off: no ride", all())
world({ money = 900 }) expect(not run(200, far), "no money for a lesson: not yet", all())
world({ no_ride = true }) expect(not run(200, far) and has("due, but no ride to a trainer"), "rides not allowed: said, and not gone", all())
world() expect(not run(200, far, { party = { { guid = "x" } } }), "in a party: not now", all())
world({ real = true, side = "alliance" }) expect(not run(200, far, { race = 3 }), "a dwarf: not to Orgrimmar", all())
world() expect(not run(200, far, { class = 1 }), "a warrior: has trainers on both sides", all())
world() memory.mount = { trip = {} } expect(not run(200, far), "on the way to a mount: that first", all())

-- One that is switched on says what holds it, each reason once.
local function count(t) local n = 0 for _, l in ipairs(said) do if l:find(t, 1, true) then n = n + 1 end end return n end
world() memory.far_lessons = true
run(200, nil, { party = { { guid = "x" } } })
expect(count("lessons away: not yet: in a group") == 1, "in a group: said, once", all())
run(200, nil, { health = 70 })
expect(count("not yet: health under four fifths") == 1, "hurt: said", all())
memory.life.leave = {} run(100)
expect(count("not yet: life.leave") == 1, "leaving a town: said", all())
memory.life.leave = nil
expect(run(60, far), "and then it goes", all())
world() memory.far_lessons = true
local lent = { gated = function() return true end, due = function() return true end, near = function() return { entry = STONARD } end }
W.t = 2000
include("lessons_away").step(obs(), { looked = true }, lent, true)
expect(count("not yet: a trainer on this map, trainer " .. STONARD) == 1, "a trainer in reach: who", all())
world({ money = 900 }) memory.far_lessons = true run(200)
expect(count("not yet: Mail wants ") == 1, "too poor: for what, and how much", all())

-- The raise is pressed only in a five or a raid: no trip of its own over the sea, and paid with what one does go for.
local function shaman(money, level) world({ money = money }) memory.far_lessons = true return run(200, far, { class = 7, level = level }) end
expect(not shaman(4709, 51) and has("not yet: Mail wants 15401 copper"), "a shaman with money for the raise alone: waits for Mail, the raise and what is kept back", all())
expect(not shaman(14900, 51), "with money for Mail but not for both: waits", all())
expect(shaman(15401, 51), "with money for both: goes", all())
expect(not shaman(5000, 30) and has("too little money for the lessons"), "at 30 the raise alone: waits for a purse for lessons", all())
expect(shaman(9000, 30), "with that purse: goes", all())
world() expect(errands.trip_due(obs({ class = 7, level = 51, money = 4709 }), { trained = 50, trip_reset = 1 }) == true, "to a trainer on this map the raise is still reason enough")
world() memory.far_lessons = true
run(1) memory.errands.job = { entry = 77, name = "a grocer", since = W.t, wanted = { food = true } } run(5)
expect(count("not yet: an errand first") == 1, "an errand on: said, once", all())
world() run(200, nil, { party = { { guid = "x" } } })
expect(count("not yet") == 0, "one not switched on: not a word", all())

-- What goes wrong.
world({ nobody = true })
expect(run(3000, function() return W.stoned end) and has("no trainer to be had here: home"), "no trainer found over there: home all the same", all())
world() run(60, far) W.dock = true memory.life.ride = nil tick() memory.life.ride = nil tick()
expect(not far() and has("no ride") and memory.errands.trip_failed, "the ride failed twice: over, an hour's rest", all())
world() W.dock = true run(60, far)
W.dead = true tick() tick() W.dead = false tick() W.dead = true tick() W.dead = false tick()
expect(not far() and has("died twice on the way") and memory.life.ride == nil, "died twice on the way: over, no ride left behind", all())
world() W.dock = true run(60, far) W.t = W.t + 9700 tick()
expect(not far() and has("forty minutes"), "forty minutes and not aboard: over", all())
world() W.dock = true run(60, far) W.aboard = "z" W.t = W.t + 9700 tick()
expect(far(), "aboard: seen through", all())
world() run(60, far) run(3) W.stone = false W.dock = true W.dead = true tick() W.dead = false tick() W.dead = true tick() W.dead = false tick() tick()
expect(far() and far().home and has("died twice: home"), "died twice over there: home", all())

-- A restart in the middle, over there: it goes on, and home.
world() run(60, far) run(3)
expect(W.map == 1 and far().there, "landed", all())
start_up()
expect(run(400, function() return W.stoned end) and W.known[8737], "a restart over there: the lessons, and home", all())
world() W.kept = { errands = { training = { far = { from = 0, there = true } } } } start_up()
expect(pcall(run, 30) and not (far() and far().to == nil), "a kept table of another shape: left aside", all())
-- Every class and both sides, by the published trainers and the real rides (class_trainers/, ride.lua).
local function goes(race, class, level, map, x, y, side)
  world({ real = true, side = side, map = map, x = x, y = y, money = 900000 })
  wb.services, wb.transports, wb.board, wb.alight = function() return {} end, function() return {} end, function() end, function() end
  -- (Ours to teach at once: what we lack is not the question here.)
  memory.errands, memory.far_lessons = nil, true
  run(80, far, { race = race, class = class, level = level })
  local l = all()
  return l:match("to (trainer %d+) by the [^,]+") and l:match("to (trainer %d+ by the [^,]+)") or l:match("due, but no ride") or l:match("not yet: ([^|]+)") or l
end
local function sent(what, want, ...) local got = goes(...) expect(got == want, what, got) end
sent("a hunter by the Undercity: Orgrimmar", "trainer 3406 by the Undercity-Orgrimmar zeppelin", 2, 3, 42, 0, 1900, 300)
sent("a shaman there: Orgrimmar", "trainer 3344 by the Undercity-Orgrimmar zeppelin", 2, 7, 42, 0, 1900, 300)
sent("a druid there: Thunder Bluff is up a lift", "trainer 3064 by the Undercity-Orgrimmar zeppelin", 6, 11, 42, 0, 1900, 300)
sent("an Alliance priest in Darkshore: Stormwind, not Darnassus", "trainer 11397 by the Auberdine-Stormwind boat", 1, 5, 42, 1, 6400, 500, "alliance")
sent("an Alliance shaman of 42 in Darkshore: by boat to the Exodar, the nearest", "trainer 17520 by the Azuremyst-Auberdine boat", 11, 7, 42, 1, 6400, 500, "alliance")
sent("a hunter in Tanaris, 6,100 yd from Bloodhoof: that is no further than a ride", "a trainer on this map is no further than one over the sea", 2, 3, 42, 1, -7200, -3800)
-- A craft's first lesson (trades.lua, "trade jewelcrafting"): the Alliance's only teacher this side of Outland is in the Exodar.
local FARII, APPRENTICE = 19778, 25245
local function jeweller(over, skills)
  world({ real = true, side = "alliance", map = 1, x = 6400, y = 500, money = 149400, bound = 1, skills = skills or { { id = 393, value = 90, max = 150 } } })
  for k, v in pairs(over or {}) do W[k] = v end
  HOME = { map = 1, x = 6400, y = 500, z = 8 }
  wb.services, wb.sellers, wb.transports, wb.board, wb.alight = function() return {} end, function() return {} end, function() return {} end, function() end, function() end
  wb.skills = function() return W.skills end
  wb.recipes = function() return {} end
  wb.spellbook = function() return {} end
  wb.creature_name = function(e) return e == FARII and "Farii" or "creature " .. e end
  wb.trainer = function() W.shown = true end
  wb.trainer_spells = function() return W.shown and { npc = "F", spells = { { spell = APPRENTICE, name = "Apprentice Jewelcrafter", cost = 10, level = 5, state = #W.skills > 1 and "known" or "available" } } } or nil end
  wb.learn = function(id) if id == APPRENTICE then W.skills[#W.skills + 1] = { id = 755, value = 1, max = 75 } W.money = W.money - 10 end return true end
  W.trades = include("trades")
  W.trades.picks = not W.closed
  errands.far_gate = nil                                  -- class lessons over the sea are another matter
end
-- One tick; the ride sets down where the real route says.
local function step(n, stop)
  for _ = 1, n do
    W.t = W.t + 1
    local there = W.map == 530 and math.abs(W.x + 3781.6) < 1 and not W.nobody
    local now = obs({ race = 3, class = 1, level = 39, units = there and { { guid = "F", entry = FARII, name = "Farii", distance = 2, x = W.x, y = W.y, z = -134, npc_flags = 0x51, level = 50 } } or {} })
    errands.see(now)
    local life = memory.life
    if not now.dead then
      if life.ride and not W.dock then
        W.rides, W.back_home = W.rides + 1, life.ride.hand_in
        W.map, W.x, W.y, W.by = life.ride.to.map, life.ride.to.x, life.ride.to.y, life.ride.name life.ride = nil
      else errands.step(now, {}, 100) end
    end
    if stop and stop() then return true end
  end
  return stop == nil
end
local function learnt() for _, s in ipairs(W.skills) do if s.id == 755 then return true end end end
jeweller() step(200)
expect(not far() and W.rides == 0, "no order: nobody sails for a craft", all())
expect(W.trades.input("trade jewelcrafting") and W.kept.trades.craft == 755, "by order: the craft is ours to learn, and kept", all())
expect(step(60, far) and far().craft == 755 and memory.life.ride.name == "Azuremyst-Auberdine boat" and has("for a craft to Farii"), "from Darkshore: the boat", all())
expect(W.kept.errands.training.far.craft == 755, "kept", "")
expect(step(900, function() return not far() end) and learnt() and W.stoned and W.map == 1, "to Farii, the first lesson, and home by the stone", all())
expect(has("the craft is learnt: home") and W.back_home == true and memory.trades.abroad == nil, "said; no new home over there", all())
W.x, W.y = 6400, 500 step(400)
expect(not far() and W.rides == 1, "once", all())
jeweller({ stone = false }) W.trades.input("trade jewelcrafting")
expect(step(1500, function() return W.rides == 2 and not far() end) and learnt() and W.map == 1, "the stone not ready: home by the boat", all())
jeweller({ nobody = true }) W.trades.input("trade jewelcrafting")
expect(step(9000, function() return W.rides > 0 and not far() end) and not learnt() and has("was not to be had: home"), "nobody there: three tries, and home", all())
jeweller() W.trades.input("trade jewelcrafting") step(60, far) step(3)
start_up() W.trades = include("trades") W.trades.picks = true
expect(step(900, function() return not far() end) and learnt() and W.map == 1, "a restart over there: the lesson, and home", all())
jeweller() memory.trades = { job = { craft = "Alchemy", lesson = "Apprentice Alchemist", need = "learn", line = 171, entry = 11042, at = { entry = 11042, map = 1, x = 6900, y = 500, z = 8 }, since = W.t } }
W.trades.input("trade jewelcrafting")
expect(step(1500, function() return W.rides > 0 and not far() end) and learnt() and has("Alchemy is no craft of ours now"), "on the way to another craft's teacher as the order comes: that way is left", all())
jeweller({ map = 0, x = -900, y = -3500 }) W.trades.input("trade jewelcrafting") step(200)
expect(not far() and has("the craft waits: no ride to a teacher from here"), "north of the Burning Steppes, no flight known and no tunnel: no ride, said", all())
-- From the Eastern Kingdoms by two boats, a change at Auberdine.
local function east(over, x, y)
  jeweller(over) W.map, W.x, W.y, W.bound = 0, x or -9000, y or 400, 0
  HOME = { map = 0, x = W.x, y = W.y, z = 60 }
  W.trades.input("trade jewelcrafting")
end
local function tunnel() travel.tunnels = true travel.flies = function(o, p) return travel.by_tunnel(o, p) ~= nil end end      -- (start_up: no flights)
local ways = {}
local function sailed(n) ways = {} local was = 0 return step(n, function() if W.rides > was then was = W.rides ways[was] = W.by end return was > 0 and not far() end) end
east()
expect(sailed(3000) and learnt() and table.concat(ways, ", ") == "Auberdine-Stormwind boat, Azuremyst-Auberdine boat" and W.map == 0 and W.stoned, "from Elwynn: two boats, the lesson, and home by the stone", all())
expect(has("by the Auberdine-Stormwind boat and another") and has("half way, on by the next ride") and W.back_home == true, "said; no new home on the way", all())
east({ stone = false })
expect(sailed(3000) and learnt() and W.rides == 4 and ways[3] == "Azuremyst-Auberdine boat" and ways[4] == "Auberdine-Stormwind boat" and W.map == 0, "the stone not ready: home by the same two", table.concat(ways, ", ") .. all())
east({}, -900, -2500) tunnel()
expect(sailed(3000) and learnt() and ways[1] == "Auberdine-Stormwind boat", "from Arathi's side, the tunnel's door in reach: to Stormwind's pier first", all())
east({ stone = false }, -900, -2500) tunnel()
expect(sailed(3000) and learnt() and W.rides == 4 and W.map == 0, "and home the same way, though Stormwind is not on our side of the mountains", all())
east({}, 2000, -3500) tunnel() step(200)
expect(not far() and has("no ride to a teacher"), "over a trip from the tunnel's door and no flight: no", all())
east({}, 2000, -3500) tunnel() travel.by_air = function() return true end
expect(step(60, far) and memory.life.ride.from.x == -8650.2, "a flight there known: goes", all())
east({}, -3600, -900) step(200) expect(not far(), "in Menethil, no flight: not to Theramore, 11,700 yd from the other pier", all())
-- Wrong at the change: home from there, not left standing.
local function half() east() step(200, function() return W.rides == 1 end) end
half() W.dock = true step(5) memory.life.ride = nil step(5) memory.life.ride = nil W.stone = false step(8)
expect(far() and far().home and has("no ride, half way: home") and memory.errands.trip_failed, "no second boat, twice: home", all())
expect(memory.life.ride and memory.life.ride.name == "Auberdine-Stormwind boat", "the stone not ready: by the boat we came with", all())
W.dock = nil step(40)
expect(not far() and W.map == 0 and not learnt(), "and there it is over", all())
W.x, W.y = -9000, 400 step(200) expect(not far(), "and not again within the hour", all())
half() W.dock = true W.stone = false step(5) W.t = W.t + 9500 step(1)
expect(not far().home, "forty minutes are counted from the change", all())
W.t = W.t + 200 step(1) expect(far().home and has("forty minutes on the way, half way: home"), "and then: home", all())
half() W.dock = true step(5) start_up() W.trades = include("trades") W.trades.picks, W.dock = true, nil
expect(step(900, function() return not far() end) and learnt() and W.map == 0, "a restart at Auberdine: on, and home", all())
east() W.dock = true step(60, far) W.t = W.t + 9700 step(1)
expect(not far() and has("over after") and memory.life.ride == nil, "forty minutes and never aboard: over, no ride left behind", all())
-- Saving for riding: a first lesson is coppers, and waits behind no savings (Wyndan, 27 Dec).
jeweller({ money = 51099 }) errands.put_by = function() return 600000 end W.trades.input("trade jewelcrafting")
expect(step(1500, function() return W.rides > 0 and not far() end) and learnt(), "5 gold and saving 60 for riding: goes, and learns", all())
jeweller({ money = 51099 }) errands.put_by = function() return 600000 end errands.repair_estimate = function() return 51000 end W.trades.input("trade jewelcrafting") step(200)
expect(not far() and has("the craft waits: too little money"), "the repair comes first all the same", all())
jeweller({ money = 100 }) W.trades.input("trade jewelcrafting") step(200)
expect(not far() and has("the craft waits: too little money"), "no money: said", all())
jeweller(nil, { { id = 393, value = 1, max = 75 }, { id = 186, value = 1, max = 75 } }) W.trades.input("trade jewelcrafting") step(200)
expect(not far() and not (W.kept.trades or {}).craft and has("no, no free profession slot"), "two professions: refused", all())
jeweller({ closed = true }) W.trades.input("trade jewelcrafting") step(200)
expect(not far() and has("no craft is taken up here"), "where the policy opens no crafts: refused", all())
jeweller({ map = 530, x = -1516, y = -10993 }) W.trades.input("trade jewelcrafting") step(200)
expect(not far() and W.rides == 0 and not has("the craft waits"), "on the Exodar's islands already: no ride, and none missed", all())
-- The next rank (Farii: skill 50, level 10, 5 silver; 125, 20, 50 silver; 200, 35, 5 gold), without an order.
local function ranked(value, max, over)
  jeweller(over, { { id = 755, value = value, max = max } })
  W.kept, W.trades.ranks = { trades = { craft = 755 } }, true
  local cost = ({ [75] = 500, [150] = 5000, [225] = 50000 })[max] or 100000
  wb.recipes = function() return over and over.recipe and { { spell = 9, name = "Ring", skill = 755, colour = over.recipe, makes = 5, reagents = {} } } or {} end
  wb.spell = function(id) return id == 9 and { name = "Ring", effects = { 24 }, auras = {} } or SPELLS[id] end
  wb.item = function() return { buy_price = 1, name = "tool" } end
  wb.items = function() return { { entry = 20815, count = 1 } } end
  wb.trainer_spells = function() return W.shown and { npc = "F", spells = { { spell = 99, name = "Next rank", cost = W.asks or cost, level = 5, state = W.skills[1].max > max and "known" or "available" } } } or nil end
  wb.learn = function() W.skills[1].max, W.money, W.got = max + 75, W.money - (W.asks or cost), true return true end
end
local function round(n) return step(n or 1500, function() return W.rides > 0 and not far() end) end
ranked(60, 75, { money = 3000 })
expect(step(300, far) and far().craft == 755 and far().price == 500 and has("for a craft's next rank to Farii"), "skill 60 of 75: to Farii for the next rank", all())
expect(W.kept.errands.training.far.max == 75 and errands.purse(obs({ level = 39 }), memory.errands) <= 2500, "its price put by on the way, and kept", errands.purse(obs({ level = 39 }), memory.errands))
expect(round() and W.got and W.map == 1 and has("the next rank is learnt: home"), "learnt, and home", all())
W.x, W.y = 6400, 500 step(400) expect(not far() and W.rides == 1, "once: 60 is far from 150", all())
ranked(60, 75, { money = 3000 }) step(300, far) step(3) start_up() W.trades = include("trades") W.trades.picks = true      -- (shut meanwhile: who is on the way goes on)
expect(round() and W.got and W.map == 1, "a restart over there: the rank all the same", all())
ranked(200, 225, { money = 50550 + 95 }) expect(step(300, far) and round() and W.got, "the last one, 5 gold, the money just there: paid", all())
local function stays(what, value, max, over, first) ranked(value, max, over) if first then first() end step(400) expect(not far() and W.rides == 0, what, all()) end
-- Who may: the residents' policy says so, others by name.
expect(include("trades").ranks == true and assert(loadfile(BRAINS .. "/world/trades.lua"))().ranks == false, "shut unless a policy opens it", "")
stays("where the policy leaves it shut: not", 60, 75, { money = 3000 }, function() W.trades.ranks = false end)
expect(W.trades.input("trade ranks on") and W.kept.trades.ranks == "on" and W.kept.trades.craft == 755 and step(300, far), "\"trade ranks on\": goes", all())
ranked(60, 75, { money = 3000 }) W.trades.input("trade ranks on") start_up() W.trades = include("trades") W.trades.picks = true
expect(step(300, far), "and after a restart too", all())
stays("\"trade ranks off\": not, whatever the policy says", 60, 75, { money = 3000 }, function() W.trades.input("trade ranks off") end)
jeweller() W.trades.ranks = false W.trades.input("trade jewelcrafting") expect(step(60, far), "a first lesson by order: as ever", all())
stays("skill 49 of 75: not yet", 49, 75, { money = 3000 })
stays("the price there and the flights not: waits", 60, 75, { money = 800 })
expect(has("the craft waits: too little money for the next rank"), "said", all())
stays("saving for riding: waits", 60, 75, { money = 51099 }, function() errands.put_by = function() return 600000 end end)
stays("a recipe that still teaches: made first", 60, 75, { money = 3000, recipe = "orange" })
stays("300: the teacher has no more", 300, 300, { money = 900000 })
stays("a teacher on this map: no ship", 60, 75, { money = 3000 }, function()
  wb.services = function() return { { entry = 77, x = 6000, y = 500, z = 8 } } end
  wb.creature = function() return { subname = "Jewelcrafting Trainer" } end
  W.trades.open = function() return true end W.stuck = true
end)
-- A prize ordered of us (29 Dec): skilled enough for it, its recipe not learnt, another still orange: to Farii for that one.
local function prized(value, order)
  ranked(value, 75, { money = 3000, recipe = "orange" })
  W.trades.ranks = false
  W.kept.prize = order
  wb.recipe = function(s) return { spell = s, skill = 755, makes = 21934, name = "Necklace", reagents = {} } end
  local ring = wb.recipes()[1]
  wb.recipes = function() return W.got and { ring, { spell = 26928, name = "Necklace", skill = 755, colour = "orange", makes = 21934, reagents = {} } } or { ring } end
  local spell = wb.spell
  wb.spell = function(id) return id == 26928 and { name = "Necklace", effects = { 24 }, auras = {} } or spell(id) end
  wb.spell_count = function() return W.got and 9 or 8 end
  wb.trainer_spells = function() return W.shown and { npc = "F", spells = { { spell = 26928, name = "Necklace", cost = 50, level = 5, state = W.got and "known" or "available" } } } or nil end
  wb.learn = function() W.money, W.got = W.money - 50, true return true end
end
prized(42, { spell = 26928, also = {}, asks = 30 })
expect(step(300, far) and far().lesson == 26928 and has("a prize's recipe, to Farii"), "a prize's recipe lacking: to Farii, though the policy opens no ranks", all())
expect(W.kept.errands.training.far.lesson == 26928, "kept", "")
expect(round() and W.got and W.map == 1 and has("the recipe is learnt: home"), "learnt, and home", all())
W.x, W.y = 6400, 500 step(400) expect(not far() and W.rides == 1, "once", all())
prized(29, { spell = 26928, also = {}, asks = 30 }) step(400) expect(not far() and W.rides == 0, "a point short of it: not yet", all())
prized(42, { spell = 26928, also = {} }) step(400) expect(not far() and W.rides == 0, "an order from before, without the skill it asks for: as it was", all())
wb.recipe = nil
ranked(60, 75, { money = 3000, asks = 90000 })
expect(round() and not W.got and W.map == 1 and has("the next rank was not to be had: home"), "dearer than we thought: one visit, and home", all())
W.x, W.y = 6400, 500 step(400) expect(W.rides == 1, "and not off again at once", all())
-- Too dear at the last visit, and only the money has come since: with the flights paid and the price put by, no turning round before Farii.
ranked(60, 75, { money = 1120 }) memory.trades = { want = {}, keep = {}, later = {}, taught = { ["755"] = { value = 60, dear = 500 } } }
step(300, far) W.money = W.money - 420
expect(round() and W.got, "the money has come: flights paid, and learnt", all())
if bad > 0 then error("failed: " .. bad) end
