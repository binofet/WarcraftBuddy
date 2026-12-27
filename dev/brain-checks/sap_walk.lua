-- The rogue's Sap (dungeon/sap_walk.lua): the way looked at anew each tick, the pack
-- turned away by a Distract where none is unseen, still when one turns, gone by a Vanish
-- when seen, and never begun without the powder for it. (The owner, 2026-12-27.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local SPELLS = { [2070] = { name = "Sap", range = 5, cost = 65 }, [1784] = { name = "Stealth" }, [1725] = { name = "Distract", range = 30, cost = 30 },
                 [1856] = { name = "Vanish" }, [26888] = { name = "Vanish" } }
local BOOK, COOL, AURAS, REACT = {}, {}, {}, {}
local said, went, cast, thrown, stops
wb = setmetatable({
  log = function(t) said[#said + 1] = t end,
  spell = function(id) local f = SPELLS[id] if not f then return nil end
    local t = { cost = 0, cost_percent = 0, power_type = 3, cast_time = 0, range = 0, effects = { 0, 0, 0 }, auras = { 0, 0, 0 }, points = { 0, 0, 0 }, targets = { 0, 0, 0 } }
    for k, v in pairs(f) do t[k] = v end return t end,
  spellbook = function() local t = {} for id in pairs(BOOK) do t[#t + 1] = { id = id, name = SPELLS[id].name, level = 1, passive = false } end return t end,
  spell_count = function() local n = 0 for _ in pairs(BOOK) do n = n + 1 end return n end,
  cooldown = function(id) return COOL[id] or 0 end,
  auras = function(g) return AURAS[g] or {} end,
  reaction = function(g) if REACT[g] then return "alert", REACT[g] end end,
  cast = function(id) cast[#cast + 1] = SPELLS[id].name return true end,
  cast_at = function(id, x, y) thrown = { id = id, x = x, y = y } return true end,
  stop = function() stops = stops + 1 return true end,
}, { __index = function() return function() return nil end end })
local ME, A, B = "0000000000000404", "F130000600000021", "F130000600000022"
local walk
local function anew(book)
  BOOK = {} for _, id in ipairs(book or { 2070, 1784, 1725, 1856 }) do BOOK[id] = true end
  COOL, AURAS, REACT, memory = {}, { [ME] = { { spell = 1784 } } }, {}, {}
  said, went, cast, thrown, stops = {}, nil, {}, nil, 0
  for k in pairs(inc) do inc[k] = nil end
  walk = include("sap_walk")
end
local function say(_, t) said[#said + 1] = t end
local function go(_, p, why) went = { x = p.x, y = p.y, why = why } end
local function mob(guid, x, y, facing, extra)
  local u = { guid = guid, entry = 1700, name = guid == A and "Guardsman" or "Conjuror", hostile = true, dead = false, is_player = false, x = x, y = y, z = 0,
              facing = facing, level = 60, health = 100, max_health = 100, unit_flags = 0 }
  for k, v in pairs(extra or {}) do u[k] = v end
  return u
end
local function look(t, x, y, units, extra)
  for _, u in ipairs(units) do u.distance = math.sqrt((u.x - x) ^ 2 + (u.y - y) ^ 2) end
  local o = { tick = t, time = t / 4, guid = ME, class = 4, level = 60, x = x, y = y, z = 0, power = 100, max_power = 100, power_type = 3, base_mana = 0, units = units,
              presses = {}, items = {}, party = {}, moving = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function lines() return table.concat(said, " | ") end
local function has(t) return string.find(lines(), t, 1, true) ~= nil end

-- What it says of itself.
anew()
local powder = { items = { { entry = 5140, count = 20 } } }
expect(walk.word(look(1, 0, 0, {}, powder)) == 2, "Vanish, powder, Distract: it can, with a Distract")
expect(walk.word(look(1, 0, 0, {})) == 0, "no Flash Powder: no Sap")
COOL[1856] = 90 expect(walk.word(look(1, 0, 0, {}, powder)) == 0, "Vanish cooling: no Sap") COOL = {}
COOL[1725] = 9 expect(walk.word(look(1, 0, 0, {}, powder)) == 1, "Distract cooling: it can, without one")
anew({ 2070, 1784 }) expect(walk.word(look(1, 0, 0, {}, powder)) == 0, "Vanish not learned: no Sap")

-- Its back to us: straight in, and pressed from Sap's own reach.
anew()
local try = { guid = A, tick = 1 }
local a = mob(A, 20, 0, 0)
expect(walk.step(look(1, 0, 0, { a }), a, try, say, go) == true and went and math.abs(went.x - 15.5) < 0.1 and math.abs(went.y) < 0.1, "its back to us: straight behind it", went and went.x)
expect(walk.step(look(2, 15.2, 0, { a }, { moving = true }), a, try, say, go) == "press" and stops == 1, "4.8 yards off: stood still, and the press", "")
-- One turns while we are on the way: the way is looked at anew.
anew() try = { guid = A, tick = 1 }
a = mob(A, 20, 0, 0)
local b = mob(B, 14, 8, 0.5)
walk.step(look(1, 0, 0, { a, b }), a, try, say, go)
local first = went
b.facing = -math.pi / 2   -- it looks across our way now
went = nil
walk.step(look(2, 2, 0, { a, b }), a, try, say, go)
expect(first and math.abs(first.y) < 0.1 and not (went and went.x == first.x and went.y == first.y), "another turns to look across our way: not on along it", went and (went.x .. " " .. went.y))

-- Both face us, one on each side of the way: no lane, so a Distract beyond them, then in.
anew() try = { guid = A, tick = 1 }
a = mob(A, 20, 0, math.pi)
b = mob(B, 20, 4, math.pi)
local c = mob("F130000600000023", 20, -4, math.pi)
local far = mob("F130000600000024", 20, 5.5, math.pi)
local far2 = mob("F130000600000025", 20, -5.5, math.pi)
local pack = { a, b, c, far, far2 }
local lane = walk.lane(a, look(1, 0, 0, pack), 60, pack)
local got = walk.step(look(1, 0, 0, pack), a, try, say, go)
if lane then expect(false, "the scene: no way without a Distract", lane[1].x .. " " .. lane[1].y) end
expect(got == true and thrown and thrown.id == 1725 and thrown.x > 20 and has("sap: Distract at"), "all face us: a Distract beyond them", lines())
went = nil
expect(walk.step(look(2, 0, 0, pack), a, try, say, go) == true and not went, "they are turning: still")
for _, u in ipairs(pack) do u.facing = math.atan2(thrown.y - u.y, thrown.x - u.x) end
walk.step(look(6, 0, 0, pack), a, try, say, go)
expect(went and went.x < 20 and has("sap way"), "turned away: in, behind it", lines())
-- It is resisted: they face us still. Five seconds, then no more of it.
anew() try = { guid = A, tick = 1 }
for _, u in ipairs(pack) do u.facing = math.pi end
local out
for t = 1, 60 do out = walk.step(look(t, 0, 0, pack), a, try, say, go) if try.no then break end end
expect(try.no and has("sap given up: no way in unseen") and went == nil, "the Distract does nothing: not walked in, given up, said", lines())
-- Not energy enough for both: waited for.
anew() try = { guid = A, tick = 1 }
walk.step(look(1, 0, 0, pack, { power = 60 }), a, try, say, go)
expect(not thrown, "sixty energy: no Distract yet, the Sap has to be paid too")

-- One turns to us on the way: out of its sight, still while its alert runs, then on.
anew() try = { guid = A, tick = 1 }
a = mob(A, 20, 0, 0) b = mob(B, 8, 9, 0)
walk.step(look(1, 0, 0, { a, b }), a, try, say, go)
b.facing, REACT[B] = math.atan2(-9, 0), 0.2
walk.step(look(2, 8, 0, { a, b }), a, try, say, go)
expect(went and went.why == "sap: out of its eyes" and went.y < 0 and has("before the eyes of Conjuror") and has("alert from Conjuror"), "one turns to us: away from it, said", lines() .. (went and went.y or ""))
went, REACT[B] = nil, 2
expect(walk.step(look(8, 8, -4, { a, b }), a, try, say, go) == true and not went, "out of its sight, its alert not over: still")
REACT[B], b.facing = 6, 0
walk.step(look(26, 8, -4, { a, b }), a, try, say, go)
expect(went and went.why == "sap: round behind", "it has turned back: on", lines())
b.facing, went = math.atan2(-13, 0), nil
walk.step(look(40, 8, 0, { a, b }), a, try, say, go)
expect(try.no and has("a second one turned to us"), "turned to us a second time: given up", lines())
went = nil
expect(walk.after(look(41, 12, 0, { a, b }), try, "pull", say, go) and went and went.why == "sap: out by the way we came", "given up: out by the way we came", lines())

-- On us: Vanish, then out by the way we came; with none, as before.
anew() try = { guid = A, tick = 10, trail = { { x = 0, y = 0, z = 0 }, { x = 6, y = 0, z = 0 } } }
AURAS[ME] = {}
a = mob(A, 12, 0, 0, { target = ME })
expect(walk.after(look(11, 9, 0, { a }), try, "fight", say, go) and cast[1] == "Vanish" and has("Vanish, and out by the way we came"), "seen, one on us: Vanish", lines())
AURAS[ME] = { { spell = 26888 } } a.target = nil
expect(walk.after(look(16, 9, 0, { a }), try, "fight", say, go) and went and went.x == 6, "hidden again: to where we came from", went and went.x)
walk.after(look(20, 6, 0, { a }), try, "fight", say, go)
expect(went.x == 0, "and on along it", went.x)
expect(walk.after(look(30, 1, 0, { a }), try, "fight", say, go) == false and has("out again, unseen"), "out: the fight's rules again", lines())
anew() AURAS[ME] = {} COOL[1856] = 100 try = { guid = A, tick = 10, trail = { { x = 0, y = 0, z = 0 } } } a.target = ME
expect(walk.after(look(11, 9, 0, { a }), try, "fight", say, go) == false and #cast == 0, "Vanish cooling: as before, to the tank")
-- It holds: out too.
anew() AURAS[A] = { { spell = 2070 } } try = { guid = A, tick = 10, trail = { { x = 0, y = 0, z = 0 } } } a.target = nil
expect(walk.after(look(11, 15, 0, { a }), try, "sap", say, go) and went and went.x == 0, "it holds: out by the same way, hidden", went and went.x)
for _, odd in ipairs({ 7, "x", {}, { trail = 1 }, { trail = {}, tick = "x" } }) do expect(pcall(walk.after, look(11, 15, 0, { a }), odd, "fight", say, go), "memory of another shape: no error") end
-- What the server says of a press.
anew() try = { guid = A, tick = 1 } a = mob(A, 4.9, 0, 0)
walk.step(look(1, 0, 0, { a }, { presses = { { id = 9, spell = 2070, stage = "failed", reason = 97, age = 0.2 } } }), a, try, say, go)
expect(has("sap pressed: refused, reason 97, 4.9 yards off"), "a refused press is said, with how far off", lines())

-- What it costs at the most: twenty-four of them about, every face to us.
do
  anew()
  local many = {}
  for i = 1, 24 do many[i] = mob(string.format("F1300006000001%02d", i), 24 + (i % 5) * 4, (i - 12) * 2, math.pi) end
  local n = 0
  local sight = include("stealth_sight")
  local real = sight.sees
  sight.sees = function(...) n = n + 1 return real(...) end
  for i = 1, 5 do walk.lane(many[i], { x = 0, y = 0, z = 0 }, 60, many) walk.throw(many[i], { x = 0, y = 0, z = 0 }, 60, many) end
  sight.sees = real
  print("asked", n)
  expect(n < 45000, "twenty-four about, five to choose from: not too dear", n)
end
if bad > 0 then error("failed: " .. bad) end
