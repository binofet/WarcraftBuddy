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
-- The enemy gone for twenty seconds: done, won; the caller logs the outcome.
for t = 13, 120 do tick = t step(nearer) end
deliver()
expect(nearer.memory.rally.answer == nil and nearer.memory.rally.defending == nil, "with the place quiet the answer ends", "")
local told = false
for _, l in ipairs(said) do if string.find(l, "victim: rally: call victim:1: 1 arrived, won, we lived", 1, true) then told = true end end
expect(told, "the caller logs who came and how it ended", said[#said])
-- A defender answers at most once in five minutes.
tick = 130
step(victim, { units = gankers, in_combat = true })
local asked = 0
for _, m in ipairs(queue) do if string.find(m.text, "^rally help") then asked = asked + 1 end end
expect(asked == 0, "the caller calls at most once a minute", asked)
queue = {}
tick = 400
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

if bad > 0 then error(bad .. " wrong") end
