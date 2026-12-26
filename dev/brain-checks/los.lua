-- Foes that stand and shoot (dungeon/los.lua): learned in a fight, kept over
-- a restart, pulled round a corner no one sees from afar; with no such
-- corner those with range kill them first.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, sees, asked = {}, nil, nil, 0
local function say(_, s) said[#said + 1] = s end
wb = setmetatable({
  keep = function(k) kept = k return true end, kept = function() return kept end,
  sight = function(x, y, z, x2, y2) asked = asked + 1 return sees(x, y, x2, y2) end,
}, { __index = function() return function() end end })
local M = include("los")
local function fresh() memory, said, asked = {}, {}, 0 end
local function mob(guid, x, y, extra)
  local u = { guid = guid, entry = 17270, name = "Bleeding Hollow Archer", hostile = true, dead = false, is_player = false, unit_flags = 0, level = 61,
              x = x, y = y, z = 0, distance = math.sqrt(x * x + y * y), moving = false, health = 100, max_health = 100, target = "0A" }
  for k, v in pairs(extra or {}) do u[k] = v end
  return u
end
local function obs_of(sec, units, extra)
  local o = { guid = "01", time = sec, tick = sec * 4, map = 543, x = 0, y = 0, z = 0, units = units, party = { { guid = "0A", name = "Tank" } } }
  o.units[#o.units + 1] = { guid = "0A", is_player = true, x = 1, y = 0, z = 0, health = 9, distance = 1 }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function fight(u, from, to, sleeper) for sec = from, to do M.watch(obs_of(sec, { u }), { u }, sleeper, say) end end

-- Learned.
kept = { own_bars = 7 }
fresh() fight(mob("a", 33, 0), 1, 4)
expect(not M.known({ entry = 17270 }), "three seconds of it: not yet")
fight(mob("a", 33, 0), 5, 9)
expect(M.known({ entry = 17270 }) and #said == 1, "four seconds, 32 yards from its target: known, said once", #said)
expect(kept.own_bars == 7 and kept.shooters["17270"] == "Bleeding Hollow Archer", "kept, what else is kept left alone")
fresh() expect(M.known({ entry = 17270 }), "known after a restart")
local function not_learned(what, u, sleeper) kept = nil fresh() fight(u, 1, 12, sleeper) expect(not M.known(u), what) end
not_learned("one that comes: not", mob("a", 33, 0, { moving = true }))
not_learned("one twelve yards off: not", mob("a", 12, 0))
not_learned("one asleep: not", mob("a", 33, 0), "a")
not_learned("one that fights nobody of ours: not", mob("a", 33, 0, { target = "77" }))
kept = nil fresh()
do   -- in melee with one of ours who is far from us: the distance is to its target
  local u = mob("a", 40, 0, { target = "0B" })
  for sec = 1, 12 do
    local o = obs_of(sec, { u }) o.party[2] = { guid = "0B" } o.units[#o.units + 1] = { guid = "0B", is_player = true, x = 38, y = 0, z = 0, health = 9 }
    M.watch(o, { u }, nil, say)
  end
  expect(not M.known(u), "in melee with one of ours forty yards from us: not")
end

-- The corner. We came along y = 0 from x = -60 to us at 0; the pack is at x = 35.
local function trail() local t = { map = 543 } for x = -60, -4, 4 do t[#t + 1] = { x = x, y = 0, z = 0 } end return t end
local pack = { mob("a", 35, 0), mob("b", 36, 2, { entry = 1 }) }
kept = { shooters = { ["17270"] = "Archer" } }
fresh() memory.trail = trail()
sees = function(x, _, x2) return math.abs(x - x2) <= 10 end   -- winding: ten yards of view at most
local at = M.pull(obs_of(1, {}), pack, {}, say)
expect(at and at.x == -12, "a winding way: the first corner twelve yards back", at and at.x)
expect(string.find(said[1] or "", "1 of 2 stand and shoot", 1, true), "said", said[1])
fresh() memory.trail = trail()
sees = function(x, _, x2) return x2 < 30 end   -- the pack does not see it, but whoever steps halfway to us does, from thirty yards
expect(M.pull(obs_of(1, {}), pack, {}, say) == nil, "hidden from the pack, but seen down a long passage: not taken (the old rule's fault)", memory.los_pull.at and memory.los_pull.at.x)
fresh() memory.trail = trail()
sees = function() return true end
expect(M.pull(obs_of(1, {}), pack, {}, say) == nil and string.find(said[1], "no corner to hide behind", 1, true), "open ground: none, said", said[1])
local before = asked
for t = 2, 4 do M.pull(obs_of(t, {}), pack, {}, say) end
expect(asked == before and #said == 1, "not asked again every tick", asked - before)
fresh() memory.trail = trail()
sees = function(x, _, x2) return math.abs(x - x2) <= 10 end
at = M.pull(obs_of(1, {}), pack, { mob("c", -12, 15, { target = nil }) }, say)
expect(at == nil or at.x < -25, "not beside others not in the fight", at and at.x)
fresh() memory.trail = trail()
expect(M.pull(obs_of(1, {}), { pack[2] }, {}, say) == nil and asked == 0 and #said == 0, "a pack with no shooter: as before, nothing asked")

-- Killed first by those with range.
local anchor = { x = -4, y = 0, z = 0 }
local a, b = mob("a", 30, 0), mob("b", 31, 0, { health = 40 })
sees = function() return true end   -- open ground
fresh() fight(a, 1, 1) memory.los_still.at.b = 1
local one, two = M.first(obs_of(1, { a, b }), { a, b }, anchor)
expect(one == b and two == a, "the lowest first, the other for the pets", one and one.guid)
expect(M.first(obs_of(1, { a, b }), { a, b }, anchor, "b") == a, "never the sleeper")
expect(M.first(obs_of(1, { a, b }, { x = -40 }), { a, b }, anchor) == nil, "we are far from our ground: back first")
memory.los_still.at = {}
expect(M.first(obs_of(1, { a, b }), { a, b }, anchor) == nil, "known, but it is not standing off now: the tank's target")
fresh()
local close = mob("a", 6, 0) memory.los_still = { time = 1, at = { a = 1 } }
expect(M.first(obs_of(9, { close }), { close }, anchor) == nil, "come to our ground: the tank's target")
-- Round a corner from them (the Blood Furnace's imps, 2026-12-25 19:38:51).
fresh() memory.los_still = { time = 1, at = { a = 1 } }
local imp = mob("a", 25, 0)
sees = function(x) return x > -2 end   -- our ground sees nothing, we, some steps out, do
expect(M.first(obs_of(9, { imp }), { imp }, anchor) == imp, "in sight and reach from where we stand: shot at")
imp = mob("a", 34, 0)
expect(M.first(obs_of(9, { imp }), { imp }, anchor) == nil, "out of reach, and our ground does not see it: not gone after")
sees = function() return false end
imp = mob("a", 25, 0)
expect(M.first(obs_of(9, { imp }), { imp }, anchor) == nil, "out of sight: not gone after")
sees = function() return true end
imp = mob("a", 34, 0)
expect(M.first(obs_of(9, { imp }), { imp }, anchor) == imp, "open ground: some steps nearer, as before")
for _, shape in ipairs({ 3, "x", {}, { time = 1 }, { time = "a", at = 4 }, { guid = "a", tick = "b" }, { guid = "a", tick = 4, at = 9 } }) do
  kept = { shooters = shape == 3 and 3 or { x = 1, ["17270"] = 5 } }
  fresh() memory.trail = trail() memory.los_still, memory.los_pull = shape, shape
  local ok, e = pcall(function() fight(mob("a", 33, 0), 1, 7) M.pull(obs_of(1, {}), pack, {}, say) M.first(obs_of(8, { a }), { a }, anchor) end)
  expect(ok, "memory of another shape: no error", e)
end
if bad > 0 then error("failed: " .. bad) end
