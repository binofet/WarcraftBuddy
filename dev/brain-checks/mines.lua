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
local function walk(x, y) walks = 0 local ok = wb.move_to(x, y, 0) return walks, ok end
local function anew() memory.mines = nil said = "" stops = 0 end

look({ mine(20, 0) })
local n, ok = walk(40, 0)
expect(n == 0 and ok == true, "a mine on the way: not begun, and no refusal (three would call the place unreachable)", n)
expect(string.find(said, "lies in the way at 20 0", 1, true), "said", said)
expect(walk(40, 40) == 1, "past it by fourteen yards: walked", walks)
expect(walk(15, 0) == 0 and walk(10, 0) == 1, "up to eight yards from it, no nearer", walks)
memory.seen_units = { { guid = "foe", x = 30, y = 2, distance = 30, hostile = true, dead = false, name = "Dark Iron Agent" } }
walks = 0 wb.approach("foe", 2.5)
expect(walks == 0, "nor after an enemy beyond it", walks)
look({ mine(20, 0) }, { moving = true }) walk(40, 0)
expect(stops > 0, "walking already: stopped", stops)
anew() look({ mine(3, 0) })
expect(walk(-20, 0) == 1, "beside it: away from it is free", walks)
expect(walk(20, 0) == 0, "and over it is not", walks)
M.free = true local f = walk(20, 0) M.free = false
expect(f == 1, "the step off one is never held", f)
anew() look({ mine(50, 0) }) for _ = 1, 80 do look() end
expect(walk(80, 0) == 0, "out of sight twenty seconds: it still lies there", walks)
anew() look({ mine(20, 0) }) for _ = 1, 16 do look() end
expect(walk(40, 0) == 1, "gone from close by: it burst, walk on", walks)
anew() for _ = 1, 310 do look({ mine(20, 0) }) end
expect(walk(40, 0) == 1, "there after seventy-five seconds: a part of the place, no standing for ever", walks)
anew() look({ mine(20, 0, { entry = 6212 }) })
expect(walk(40, 0) == 1, "an enemy is no mine", walks)
anew() look({}, { objects = { { guid = "o", type = 6, name = "Proximity Bomb", x = 20, y = 0 } } })
expect(walk(40, 0) == 0, "a bomb among the objects is one", walks)
anew() look({}, { objects = { { guid = "o", type = 6, name = "Freezing Trap", x = 20, y = 0 } } })
expect(walk(40, 0) == 1, "a hunter's trap is not", walks)
memory.mines = "x" look({ mine(20, 0) })
expect(walk(40, 0) == 0, "another shape in memory: no error", walks)
if bad > 0 then error("failed: " .. bad) end
