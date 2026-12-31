-- raid/rebirth.lua: the leader names one druid for one of the dead, the druid
-- does it and says why when it cannot; a healer first when no other lives.
local inc = {}
local answer, asked = { true }, nil
local bodies = {}
function include(n)
  if n == "class" then return { raise_in_fight = function(_, guid) asked = guid if not guid then return true end return answer[1], answer[2], answer[3] end } end
  if n == "raid/allies" then return { find = function(_, g) return bodies[g] end } end
  error("unexpected include " .. n)
end
memory = {}
wb = setmetatable({}, { __index = function() return function() end end })
local R = assert(loadfile(BRAINS .. "/raid/rebirth.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local told, said, tick, boss = {}, {}, 0, true
local people = {}
local function p(name, role, x, word) local one = { name = name, role = role, guid = "g" .. name, x = x, y = 0, z = 0, dead = false, ghost = false, word = word } people[#people + 1] = one people[name] = one return one end
p("t1", "tank", 0) p("h1", "healer", 5) p("t2", "tank", 10) p("dr1", "healer", 40, "yes") p("d1", "damage", 0) p("dr2", "healer", 12, "yes")
local function lead(n)
  told, said = {}, {}
  for _ = 1, n or 4 do
    tick = tick + 1
    R.lead({ tick = tick }, { boss = boss, people = people, tell = function(who, t) told[who] = t end, log = function(t) said[#said + 1] = t end })
  end
end
local function heard(q) for _, t in ipairs(said) do if string.find(t, q) then return t end end end

lead()
expect(next(told) == nil, "nobody dead, no order")
people.d1.dead = true lead()
expect(next(told) == nil, "none for one who deals damage")
people.h1.dead, people.t2.dead = true, true lead()
expect(told.dr2 and string.find(told.dr2, "^rz gt2 t2 10") and not told.dr1, "a tank before a healer, by the nearest druid", told.dr2)
lead()
expect(told.dr2 ~= nil and #said == 0, "the order is said again, the log line is not", said[1])
people.dr2.word = "no_seed" lead()
expect(heard("given up: dr2 for t2, no_seed"), "a druid who cannot is let go", said[1])
lead()
expect(told.dr1 and string.find(told.dr1, "^rz gt2"), "and the other is named", told.dr1)
people.dr1.word = "cooldown" lead()
expect(heard("cast by dr1 on t2"), "its cooldown says it was cast", said[1])
people.dr2.word = "yes" lead()
expect(told.dr2 and string.find(told.dr2, "^rz gh1"), "the next one is another body, not the same again", told.dr2)
people.t2.dead = false lead()
expect(heard("t2 is up again"), "the log says when it is up", said[1])
people.t2.dead = true lead()
expect(heard("t2 is dead again after 1 s"), "and how long it lived", said[1])
people.h1.ghost = true lead() lead()
expect(told.dr2 and string.find(told.dr2, "^rz gt2"), "no ghost is raised", told.dr2)
boss = false lead()
expect(next(told) == nil and memory.rebirth == nil, "none once no boss is fought")
boss = true people.h1.ghost, people.dr1.dead = false, true lead()
expect(told.dr2 and string.find(told.dr2, "^rz gh1"), "with one healer left, a healer before a tank", told.dr2)
boss = false lead() boss = true
people.dr2.word = "barred:gh1" lead()
people.dr2.word = "yes" lead()
expect(told.dr2 and not string.find(told.dr2, "gh1"), "a body with no way to it is not that druid's again", told.dr2)

-- The druid.
memory = {}
local went, stood
local at = { tick = 100, guid = "me", x = 40, y = 0, z = 0, moving = false }
local s = { go = function(q) went = q end, stand = function() stood = true end, log = function(t) said[#said + 1] = t end }
local function run() at.tick = at.tick + 1 went, stood = nil, nil return R.run(at, s) end
local function order() local w = {} for one in string.gmatch("rz gt2 t2 10.0 0.0 0.0", "%S+") do w[#w + 1] = one end R.heard(w, at.tick) end
expect(R.word(at) == "yes" and not run(), "without an order it goes on healing")
order() answer = { false, "far", 45 } said = {}
expect(run() and went and went.x == 10 and heard("far, 45 yards"), "too far: to the body, and the distance is in the log", said[1])
at.moving, bodies.gt2 = true, { dead = true, distance = 20 } asked = nil order()
expect(run() and stood and asked == nil, "in reach and still walking: stands before it casts", tostring(asked))
at.moving, answer = false, { false, "busy" } at.casting_spell = 25297 order()
expect(run() and not went, "busy: its own cast runs out and no other is begun")
at.casting_spell, said = nil, {} order()
expect(not run() and not run() and heard("I heal on"), "refused and put aside, no cast running: it heals on", said[1])
answer = { true } order()
expect(run(), "and raises as soon as it can")
answer = { true } order()
expect(run(), "at it: nothing else that tick")
answer = { false, "cooldown" } order()
expect(not run(), "cast: back to healing")
for _ = 1, 40 do run() end
expect(memory.rebirth_order == nil, "an order not said again for ten seconds is over")
order() answer = { false, "unseen" } s.bars = function(b) return b.distance == 30 end
expect(not run() and R.word(at) == "barred:gt2", "lava in between: it does not walk, and says so", R.word(at))
at.dead = true
expect(R.word(at) == "no" and not run(), "the dead raise nobody")
memory.rebirth_order, memory.rebirth = nil, nil
R.heard({ "rz", "x" }, 5)
expect(memory.rebirth_order == nil, "half an order is none")
if bad > 0 then error(bad .. " wrong") end
