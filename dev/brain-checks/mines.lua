-- No walk over a mine that lies armed (dg4a, Gnomeregan, 2026-12-25 23:43:20).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc, said, walks, stops = {}, "", 0, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
wb = setmetatable({ name = "Guxdan", log = function(t) said = said .. t .. "\n" end, kept = function() return nil end, spellbook = function() return {} end,
  spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  move_to = function() walks = walks + 1 return true end, approach = function() walks = walks + 1 return true end,
  stop = function() stops = stops + 1 end }, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local M = include("mines")
local ROW = { not_foes = { [8035] = true } }
local time = 100
local function look(units, t)
  time = time + 0.25
  local o = { time = time, tick = time * 4, map = 90, x = 0, y = 0, z = 0, moving = false, units = units or {}, objects = {} }
  for k, v in pairs(t or {}) do o[k] = v end
  M.note(o, ROW)
end
local function mine(x, y, t)
  local u = { guid = "m" .. x .. y, entry = 8035, name = "Dark Iron Land Mine", hostile = true, dead = false, x = x, y = y }
  for k, v in pairs(t or {}) do u[k] = v end
  return u
end
local at
local function walk(x, y) walks = 0 at = nil local ok = wb.move_to(x, y, 0) return walks, ok end
local function anew() memory.mines, memory.round_mine, memory.fighting = nil, nil, nil said = "" stops = 0 end
local function lain(units, seconds, t) look(units, t) for _ = 1, seconds * 4 do look(units, t) end end
-- A corridor: no way beside the straight one, unless said.
local narrow = true
wb.raw_move_to = function(x, y) if narrow and math.abs(y) > 5 and math.abs(y) < 20 then return false end walks = walks + 1 at = { x = x, y = y } return true end
wb.raw_approach = function() walks = walks + 1 return true end

lain({ mine(20, 0) }, 7)
local n, ok = walk(40, 0)
expect(n == 0 and ok == true, "an armed mine on the way, no way round: not begun, and no refusal", n)
expect(string.find(said, "lies in the way at 20 0", 1, true), "said", said)
expect(walk(40, 40) == 1, "past it by fourteen yards: walked", walks)
expect(walk(15, 0) == 0 and walk(10, 0) == 1, "up to eight yards from it, no nearer", walks)
memory.seen_units = { { guid = "foe", x = 30, y = 2, distance = 30, hostile = true, dead = false, name = "Dark Iron Agent" } }
walks = 0 wb.approach("foe", 2.5)
expect(walks == 0, "nor after an enemy beyond it", walks)
look({ mine(20, 0) }, { moving = true }) walk(40, 0)
expect(stops > 0, "walking already: stopped", stops)
narrow = false
n = walk(40, 0)
expect(n == 1 and at.x == 20 and math.abs(at.y) == 10, "room beside it: the way round", at and at.x .. " " .. at.y)
look({ mine(20, 0) }, { moving = true })
expect(walk(40, 0) == 0, "on that way: not asked anew each tick", walks)
look({ mine(20, 0) }, { moving = true, x = 20, y = 10 }) memory.round_mine = nil
expect(walk(40, 0) == 1 and at.x == 40, "beside it: on to where we were going", at and at.x)
narrow = true
anew() lain({ mine(20, 0) }, 7) memory.fighting = 100
expect(walk(40, 0) == 1 and at.x == 40, "the tank in a fight is never made to stand", at and at.x)
anew() lain({ mine(20, 0) }, 2)
expect(walk(40, 0) == 1, "laid two seconds ago, not armed yet: over it", walks)
anew() lain({ mine(3, 0) }, 7)
expect(walk(-20, 0) == 1, "beside it: away from it is free", walks)
expect(walk(20, 0) == 0, "and over it is not", walks)
M.free = true local f = walk(20, 0) M.free = false
expect(f == 1, "the step off one is never held", f)
anew() lain({ mine(50, 0) }, 7) for _ = 1, 80 do look() end
expect(walk(80, 0) == 0, "out of sight twenty seconds: it still lies there", walks)
anew() lain({ mine(20, 0) }, 7) for _ = 1, 16 do look() end
expect(walk(40, 0) == 1, "gone from close by: it burst, walk on", walks)
anew() lain({ mine(20, 0) }, 77)
expect(walk(40, 0) == 1, "there after seventy-five seconds: a part of the place, no standing for ever", walks)
anew() lain({ mine(20, 0, { entry = 6212 }) }, 7)
expect(walk(40, 0) == 1, "an enemy is no mine", walks)
local function bomb(name) return { objects = { { guid = "o", type = 6, name = name, x = 20, y = 0 } } } end
anew() look({}, bomb("Proximity Bomb"))
expect(walk(40, 0) == 0, "a bomb just thrown is one", walks)
lain({}, 9, bomb("Proximity Bomb"))
expect(walk(40, 0) == 1, "nine seconds on it has burst, though it is still listed (dg5a, 00:05:21)", walks)
anew() look({}, bomb("Freezing Trap"))
expect(walk(40, 0) == 1, "a hunter's trap is not", walks)
memory.mines = "x" memory.round_mine = "x" lain({ mine(20, 0) }, 7)
expect(walk(40, 0) == 0, "another shape in memory: no error", walks)
if bad > 0 then error("failed: " .. bad) end
