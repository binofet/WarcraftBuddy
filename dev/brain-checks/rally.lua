-- A call for help (world/rally.lua) between three characters of one faction and
-- one of the other: the ganked one calls, defenders near enough offer, the
-- nearest are chosen, ride there, fight, and tell how it ended. The far one,
-- the busy one and the other faction do not come.
local inc = {}
local fights = {}
inc.combat = { fight = function(obs, enemy) fights[#fights + 1] = { who = wb.name, enemy = enemy.guid } end }
inc.travel = { to = function(obs, place, within) moves = (moves or 0) + 1 return "going" end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- Each character: its own memory, kept table and name; one rally module each (as in separate processes).
local kept, shared, chars, queue, said = {}, {}, {}, {}, {}
local big_reads = 0
local none = function() end
local function make(name, race, level, x, y, defends)
  local c = { name = name, memory = {}, race = race, level = level, x = x, y = y }
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = name .. ": " .. t end }, { __index = function() return none end })
  memory = c.memory
  c.rally = assert(loadfile(BRAINS .. "/world/rally.lua"))()
  c.rally.defends = defends
  chars[name] = c
  return c
end
local function enter(c)
  memory = c.memory
  wb = setmetatable({
    name = c.name,
    log = function(t) said[#said + 1] = c.name .. ": " .. t end,
    tell = function(peer, text) queue[#queue + 1] = { from = c.name, to = peer, text = text } return true end,
    keep = function(t) kept[c.name] = t return true end,
    kept = function(n) if n then big_reads = big_reads + 1 end local t = kept[n or c.name] or {} local copy = {} for k, v in pairs(t) do copy[k] = v end return copy end,
    keep_shared = function(t) shared[c.name] = t return true end,
    kept_shared = function(n) local t = shared[n or c.name] or {} local copy = {} for k, v in pairs(t) do copy[k] = v end return copy end,
    kept_list = function() local l = {} for n in pairs(kept) do l[#l + 1] = n end return l end,
    is_ours = function() return true end,
    player_name = function(guid) if guid == "g1" then return "Dunfay" end end,
  }, { __index = function() return none end })
end
local tick = 0
local function obs(c, extra)
  local o = { tick = tick, guid = c.name, race = c.race, level = c.level, map = 0, x = c.x, y = c.y, z = 0,
              health = 1000, max_health = 1000, dead = false, ghost = false, in_combat = false, units = {}, party = {} }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function step(c, extra) enter(c) return c.rally.step(obs(c, extra)) end
local function deliver()
  while #queue > 0 do
    local m = table.remove(queue, 1)
    local c = chars[m.to]
    if c then enter(c) c.rally.heard(m.from, m.text) end
  end
end

local victim = make("victim", 2, 30, 0, 0, false)          -- orc
local near = make("near", 5, 31, 300, 0, true)              -- undead, 300 yd
local nearer = make("nearer", 6, 32, 100, 0, true)          -- tauren, 100 yd
local far = make("far", 8, 30, 2000, 0, true)               -- troll, too far
local busy = make("busy", 10, 30, 50, 0, true)              -- blood elf, in a fight
local other = make("other", 1, 30, 20, 0, true)             -- human: the other side
-- Ten ticks each before anything: everyone publishes itself and reads the others,
-- one kept table a tick (all at once cost 78 ms of a tick).
tick = -3000
for _, c in pairs(chars) do step(c) end           -- Everyone's kept table is there.
local reads, most = 0, 0
for t = -10, -1 do
  tick = t
  for _, c in pairs(chars) do
    enter(c)
    local real = wb.kept
    rawset(wb, "kept", function(n) if n then reads = reads + 1 end return real(n) end)
    reads = 0
    c.rally.step(obs(c))
    if reads > most then most = reads end
  end
end
deliver()
expect(most <= 1, "the others' kept tables are read one a tick", most)
expect(big_reads == 0 and shared.victim and shared.victim.rally and kept.victim.rally,
       "published in the small shared file (and the big one); read from the small one", big_reads)

-- Two enemy players on the victim: it calls.
local gankers = { { guid = "g1", is_player = true, hostile = true, targeting_me = true, dead = false, level = 31, x = 2, y = 0, distance = 2 },
                  { guid = "g2", is_player = true, hostile = true, targeting_me = true, dead = false, level = 30, x = 3, y = 0, distance = 3 } }
tick = 1
step(victim, { units = gankers, in_combat = true })
local helps = {}
for _, m in ipairs(queue) do if string.find(m.text, "^rally help") then helps[m.to] = true end end
expect(helps.near and helps.nearer and helps.far and helps.busy and not helps.other and not helps.victim,
       "the call goes to every defender of its own faction, not the other's", "")
-- Offers: the near ones; not the far one, not the busy one.
memory = busy.memory
for _, c in pairs(chars) do if c ~= victim then step(c, c == busy and { in_combat = true } or nil) end end
deliver()
local offers = {}
for _, o in ipairs(victim.memory.rally.call.offers) do offers[o.name] = true end
expect(offers.near and offers.nearer and not offers.far and not offers.busy, "the near ones offer; the far and the busy do not", "")
-- Choosing after two seconds: both (need = 2 attackers + 1).
for t = 2, 10 do tick = t step(victim, { units = gankers, in_combat = true }) end
deliver()
expect(near.memory.rally.answer and nearer.memory.rally.answer, "both are chosen and answer", "")
-- They ride; on arrival they say so and fight the enemy players there.
tick = 11
moves = 0
enter(near) expect(near.rally.step(obs(near)) == true and moves == 1, "a chosen defender rides to the place", moves)
nearer.x = 10
tick = 12
local there = { { guid = "g1", is_player = true, hostile = true, targeting_me = false, dead = false, level = 31, x = 2, y = 0, distance = 8 } }
expect(step(nearer, { units = there }) == true and fights[#fights].who == "nearer" and fights[#fights].enemy == "g1",
       "arrived: it fights the enemy player at the place", fights[#fights] and fights[#fights].enemy)
deliver()
expect(victim.memory.rally.call.arrived == 1, "and the caller hears it arrived", victim.memory.rally.call.arrived)
-- The caller runs (life.lua's flee): every 20 s while attacked it says where it is,
-- and a defender on its way follows; one there and the flag for life.lua stays.
victim.x = 200
for t = 13, 92 do tick = t step(victim, { units = gankers, in_combat = true }) end
local wheres = 0
for _, m in ipairs(queue) do if string.find(m.text, "^rally where victim:1 0 200 0") then wheres = wheres + 1 end end
expect(wheres >= 1, "a caller still attacked says where it is now", wheres)
deliver()
expect(near.memory.rally.answer.x == 200, "and the defender on its way heads there", near.memory.rally.answer.x)
expect(near.memory.rally.defending == true, "a defender on a call is marked defending, for life.lua not to flee", near.memory.rally.defending)
nearer.memory.rally.answer.x, nearer.memory.rally.answer.arrived = 0, 12
victim.x = 0
-- An attacker of the call lies dead: one line from the caller, with its name, level, place and who came.
local fallen = { { guid = "g1", is_player = true, hostile = true, targeting_me = false, dead = true, level = 31, x = 2, y = 0, distance = 2 },
                 { guid = "g9", is_player = true, hostile = true, targeting_me = false, dead = true, level = 33, x = 5, y = 0, distance = 5 } }
victim.memory.rally.call.seen = 7                  -- A call kept from before the line, or of another shape: no error.
tick = 92 expect(pcall(step, victim, { units = gankers, in_combat = true }), "a call whose seen is of another shape: no error")
tick = 93 step(victim, { units = fallen, in_combat = true })
tick = 94 step(victim, { units = fallen, in_combat = true })
local deaths, wrong_one = 0, false
for _, l in ipairs(said) do
  if string.find(l, "victim: rally: player Dunfay (level 31) died at 2 0, with us: ", 1, true) and string.find(l, "nearer", 1, true) then deaths = deaths + 1 end
  if string.find(l, "(level 33) died", 1, true) then wrong_one = true end
end
expect(deaths == 1 and not wrong_one, "an attacker of the call seen dead: one line with name, level, place and who came; a dead player who never attacked us: none", deaths)
-- The enemy gone for twenty seconds: done, won; the caller logs the outcome.
for t = 13, 120 do tick = t step(nearer) end
deliver()
expect(nearer.memory.rally.answer == nil and nearer.memory.rally.defending == nil, "with the place quiet the answer ends", "")
for t = 100, 185 do tick = t step(victim) end      -- Nobody on the caller for twenty seconds: its call is over.
local told = 0
for _, l in ipairs(said) do
  if string.find(l, "victim: rally: outcome victim:1 plan=fight attackers=2 coming=2 arrived=1 arrived_alive=1 defenders_dead=0 caller=lived", 1, true) then told = told + 1 end
end
expect(told == 1, "the caller logs one outcome for the call: plan, who came, who arrived, defenders dead, lived", said[#said])
-- A defender answers at most once in five minutes.
tick = 200
step(victim, { units = gankers, in_combat = true })
local asked = 0
for _, m in ipairs(queue) do if string.find(m.text, "^rally help") then asked = asked + 1 end end
expect(asked == 0, "the caller calls at most once a minute", asked)
queue = {}
tick = 500
step(victim, { units = gankers, in_combat = true })
for _, c in pairs(chars) do if c ~= victim then step(c) end end
deliver()
local again = {}
for _, o in ipairs(victim.memory.rally.call.offers) do again[o.name] = true end
expect(not again.nearer and not again.near, "a defender that answered five minutes ago does not offer again", "")
-- Never from a battleground.
tick = 2000
queue = {}
step(victim, { units = gankers, in_combat = true })
nearer.memory.rally.answered_at = nil
step(nearer, { map = 489 })
deliver()
local from_bg = false
for _, o in ipairs(victim.memory.rally.call.offers) do if o.name == "nearer" then from_bg = true end end
expect(not from_bg, "never from inside a battleground", "")

-- Outmatched even with help: the caller runs to its refuge and the defender meets it there.
local function fresh(c) c.memory.rally.answer, c.memory.rally.answered_at, c.memory.rally.offer = nil, nil, nil end
for _, c in pairs(chars) do fresh(c) end
victim.memory.rally.call, victim.memory.rally.called_at = nil, nil
victim.rally.refuge = function() return { x = -300, y = 0, name = "the inn" } end
local strong = { { guid = "h1", is_player = true, hostile = true, targeting_me = true, dead = false, level = 32, x = 2, y = 0, distance = 2 },
                 { guid = "h2", is_player = true, hostile = true, targeting_me = true, dead = false, level = 32, x = 3, y = 0, distance = 3 },
                 { guid = "h3", is_player = true, hostile = true, targeting_me = true, dead = false, level = 33, x = 4, y = 0, distance = 4 } }
tick = 3000
queue = {}
step(victim, { units = strong, in_combat = true })
-- Only "nearer" is free (the others are hurt): one defender and the caller against three.
for _, c in pairs(chars) do if c ~= victim then step(c, c ~= nearer and { health = 300 } or nil) end end
deliver()
for t = 3001, 3010 do tick = t step(victim, { units = strong, in_combat = true }) end
local meets = 0
for _, m in ipairs(queue) do if string.find(m.text, "^rally meet victim:%d+ 0 %-300 0") then meets = meets + 1 end end
expect(meets == 1 and victim.memory.rally.call.plan == "run", "outmatched even with help: plan run, the defender told to meet it at its refuge",
       victim.memory.rally.call.plan)
expect(victim.memory.rally.run and victim.memory.rally.run.x == -300, "and memory.rally.run names the refuge, for life.lua's flee", "")
deliver()
nearer.x = -300
tick = 3011
expect(step(nearer) == true and nearer.memory.rally.answer.hold, "the defender waits at the refuge", "")
-- The caller dies: one outcome, died; the run is over; the defender is let go.
tick = 3020
step(victim, { dead = true })
local died = false
for _, l in ipairs(said) do if string.find(l, "plan=run attackers=3 coming=1 arrived=0 arrived_alive=0 defenders_dead=0 caller=died", 1, true) then died = true end end
expect(died and victim.memory.rally.run == nil, "the caller dies: outcome died, run cleared", said[#said])
deliver()
tick = 3021
step(nearer)
expect(nearer.memory.rally.answer == nil, "and the defender waiting for it is let go", "")

-- Level floor: never against an attacker 10 or more levels above the defender (3 until the caller
-- weighed its defenders together, rally_weigh.lua); and not while sick.
for _, c in pairs(chars) do fresh(c) end
victim.memory.rally.call, victim.memory.rally.called_at = nil, nil
local high = { { guid = "k1", is_player = true, hostile = true, targeting_me = true, dead = false, level = 34, x = 2, y = 0, distance = 2 } }
tick = 4000
queue = {}
step(victim, { units = high, in_combat = true })
nearer.level, near.level = 24, 32
step(nearer)
step(near, { auras = { { spell = 15007 } } })
deliver()
expect(#victim.memory.rally.call.offers == 0, "no offer against an attacker 10 levels over, nor while sick", #victim.memory.rally.call.offers)

-- Calling early: one enemy player, level with us, but health falling fast (6% a second).
for _, c in pairs(chars) do fresh(c) end
victim.memory.rally.call, victim.memory.rally.called_at, victim.memory.rally.hp = nil, nil, nil
nearer.level, near.level = 32, 31
local one = { { guid = "m1", is_player = true, hostile = true, targeting_me = true, dead = false, level = 30, x = 2, y = 0, distance = 2 } }
queue = {}
for t = 6000, 6008 do tick = t step(victim, { units = one, in_combat = true, health = 1000 - (t - 6000) * 15 }) end
local early = 0
for _, m in ipairs(queue) do if string.find(m.text, "^rally help") then early = early + 1 end end
expect(early > 0, "one attacker, but health falling fast: the call goes out early", early)
-- The only help is 300 yd away (45 s) and the caller has about 15 s left at this rate: run, not fight.
nearer.x, near.x = 300, 2000
for _, c in pairs(chars) do if c ~= victim then step(c, c ~= nearer and { health = 300 } or nil) end end
deliver()
for t = 6009, 6018 do tick = t step(victim, { units = one, in_combat = true, health = 1000 - (t - 6000) * 15 }) end
expect(victim.memory.rally.call.plan == "run", "help that cannot get there before the caller falls: plan run", victim.memory.rally.call.plan)
local why = false
for _, l in ipairs(said) do if string.find(l, "plan run (nearest 300 yd/45 s, ", 1, true) then why = true end end
expect(why, "and the call's line says why: the nearest's distance and time, the time left", said[#said])
-- Help 70 yd away (10 s), the caller with about 12 s left: in time by the raw estimate, but
-- not within 0.6 of it (callers fall at a median 0.67-0.78 of the estimate): run.
local function again(yards, t0)
  victim.memory.rally.call = nil
  nearer.x, near.x = yards, 2000
  queue = {}
  for t = t0, t0 + 8 do tick = t step(victim, { units = one, in_combat = true, health = 1000 - (t - t0) * 15 }) end
  for _, c in pairs(chars) do if c ~= victim then step(c, c ~= nearer and { health = 300 } or nil) end end
  deliver()
  for t = t0 + 9, t0 + 18 do tick = t step(victim, { units = one, in_combat = true, health = 1000 - (t - t0) * 15 }) end
  return victim.memory.rally.call and victim.memory.rally.call.plan
end
local p70 = again(70, 6400)
expect(p70 == "run", "help due in 10 s of about 12 s left: not within the 0.6 margin, run", p70)
for _, c in pairs(chars) do if c.memory.rally then c.memory.rally.answer = nil c.memory.rally.answered = nil end end
local p20 = again(20, 6800)
expect(p20 == "fight", "help due in 3 s of about 12 s left: within the margin, fight", p20)

-- Answering another's call when our own call says run: the answer is dropped ("left"),
-- so flee is not held by defending (Rexxar, 23 Dec: 17 run calls never reached flee).
do
  local d = make("busy", 2, 30, 0, 0, true)
  d.memory.rally = { n = 0, offers = {}, said = {}, stat = { calls = 0, answered = 0, arrived = 0, lived = 0, offered = 0 },
                     answer = { id = "other:1", peer = "other", map = 0, x = 100, y = 0, at = tick },
                     run = { map = 0, x = 500, y = 0, z = 0, name = "the inn" } }
  queue = {}
  local busy = step(d)
  local told = false
  for _, m in ipairs(queue) do if m.to == "other" and m.text == "rally done other:1 left" then told = true end end
  expect(d.memory.rally.answer == nil and not d.memory.rally.defending and not busy and told,
         "our own call says run: the answer to another's is dropped, the caller told, defending off", tostring(d.memory.rally.answer))
end

-- A call made by the code before #190 (memory survives a reload): it ends without an error.
victim.memory.rally.call = { id = "victim:old", sent = 4000, need = 2, offers = {}, arrived = 0, chosen = { "near" } }
tick = 5100
enter(victim)
local ok = pcall(victim.rally.step, obs(victim))
expect(ok and victim.memory.rally.call.ended, "a call from before the reload ends without an error", ok)

-- After a restart (no directory yet) a pass reads eight names a tick; later passes one a tick.
do
  local w = make("warm", 2, 30, 0, 0, true)
  for i = 1, 40 do kept["filler" .. i] = {} end
  w.memory.rally = { n = 0, offers = {}, said = {}, stat = { calls = 0, answered = 0, arrived = 0, lived = 0, offered = 0 },
                     roster_v = 2, read_at = -100000 }
  local names = 0
  for _ in pairs(kept) do names = names + 1 end
  local ticks = 0
  while not w.memory.rally.dir and ticks < 200 do step(w) ticks = ticks + 1 end
  expect(w.memory.rally.dir and ticks <= math.ceil(names / 8) + 2, "no directory yet: a pass of " .. names .. " names takes about names/8 ticks", ticks)
  w.memory.rally.read_at = -100000
  step(w)
  local p = w.memory.rally.scan
  step(w)
  expect(p and w.memory.rally.scan and w.memory.rally.scan.i == 2, "with a directory: one name a tick", w.memory.rally.scan and w.memory.rally.scan.i)
  for i = 1, 40 do kept["filler" .. i] = nil end
end

if bad > 0 then error(bad .. " wrong") end
