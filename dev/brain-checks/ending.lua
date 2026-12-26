-- When a life would end (world/ending.lua): a dry run. The range begins where a
-- share of those that had the chance finished; and whatever happens, nothing is
-- pressed, sent, said or left: only a line in the log.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"), "no file " .. n)() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, other = {}, {}
local READ = { map_kind = true, home = true }
wb = setmetatable({ log = function(t) said[#said + 1] = t end, map_kind = function(m) return m == 489 and "battleground" or "world" end, home = function() return 0, 100, 100, 0 end },
                  { __index = function(_, k) return function() other[#other + 1] = k end end })
memory = {}
local ending = include("ending")

local lives = {}
for i = 1, 100 do lives[i] = { age = 1000, finished = i <= 40 and i * 10 or nil } end
expect(ending.start(lives, 0.25, 30) == 250, "a quarter of a hundred: the age of the 25th", ending.start(lives, 0.25, 30))
expect(ending.start(lives, 0.50, 30) == nil, "a half, with four in ten finishing: never", ending.start(lives, 0.50, 30))
for i = 101, 300 do lives[i] = { age = 5 } end
expect(ending.start(lives, 0.25, 30) == 250, "two hundred just born: they change nothing", ending.start(lives, 0.25, 30))
for i = 301, 400 do lives[i] = { age = 245 } end
expect(ending.start(lives, 0.25, 30) == 250, "nor those a little younger than that", ending.start(lives, 0.25, 30))
expect(ending.start({ { age = 9, finished = 5 }, { age = 9 } }, 0.25, 30) == nil, "two lives: too few to say")
expect(ending.start({}, 0.25, 30) == nil, "nobody: nothing")
expect(ending.age_at(0, { start = 1000, width = 0.25 }) == 1000 and ending.age_at(0.5, { start = 1000, width = 0.25 }) == 1125, "each its own place in the range")

local function rec(played) return { life = { guid = "00000000000001ff", generation = 0 }, record = { age = played, played = 60, endgame = { [15990] = 1 } } } end
local function obs(over)
  local o = { tick = 1, level = 80, map = 0, x = 100, y = 100, dead = false, ghost = false, in_combat = false, party = {}, battlefields = {}, units = {} }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
ending.step(obs(), rec(1e9))
expect(#said == 0, "no range measured: nobody's time has come, at any age", said[1])
ending.ranges = { [0] = { start = 360000, width = 0.25 } }
ending.step(obs(), rec(359000))
expect(#said == 0, "younger than the range: nothing", said[1])
ending.step(obs(), rec(nil))
expect(#said == 0, "played time not known: nothing", said[1])
local late = rec(460000)
late.record.played = 1000
ending.step(obs(), late)
expect(#said == 1, "its record began late: the whole life counts", #said)
said, memory = {}, {}
late.record.age, late.record.played = nil, 460000
ending.step(obs(), late)
expect(#said == 0, "only the time since its record began is known: nothing", said[1])
for what, over in pairs({ ["in a fight"] = { in_combat = true }, ["in a group"] = { party = { {} } }, ["in a battleground"] = { map = 489 }, ["away from the inn"] = { x = 900 }, dead = { dead = true },
                          ["waiting for a battleground"] = { battlefields = { { status = "queued" } } } }) do
  said, memory = {}, {}
  ending.step(obs(over), rec(460000))
  expect(#said == 1 and said[1]:find("would wait: " .. what, 1, true), "due, but " .. what .. ": it would wait", said[1])
end
said, memory = {}, {}
for _ = 1, 600 do ending.step(obs({ x = 900 }), rec(460000)) end
expect(#said == 1, "due for ten hours: said once", #said)
ending.step(obs(), rec(460000))
expect(#said == 2 and said[2]:find("dry run, nothing happens", 1, true) and said[2]:find("would say farewell", 1, true), "at the inn: what it would do", said[2])
for _ = 1, 600 do ending.step(obs(), rec(460000)) ending.step(obs({ x = 900 }), rec(460000)) end
expect(#said == 2, "in and out for ten hours: not said again", #said)
expect(#other == 0, "and in all this nothing was pressed, sent or left", table.concat(other, " "))
if bad > 0 then error(bad .. " wrong") end
