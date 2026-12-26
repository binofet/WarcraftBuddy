-- A life that gains nothing shows it: how long since the last experience, how often it
-- died meanwhile, and a line when that is more than ever before (world/lineage.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local kept, said, clock, have, tick = {}, {}, 0, 100, 0
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end
wb = setmetatable({ log = function(t) said[#said + 1] = t end, xp = function() return have, 1000 end, played = function() return clock end, map_kind = function() return "world" end,
  skills = function() return {} end, keep = function(t) kept = copy(t) return true end, kept = function() return copy(kept) end }, { __index = function() return function() end end })
memory = { stats = { idle = 0 }, quest = { done = 0 } }
local function step(more)
  tick = tick + 1
  local o = { tick = tick, guid = "00000000000001ff", race = 4, class = 3, level = 2, money = 0, map = 1, x = 0, y = 0, z = 0, dead = false, ghost = false, units = {}, party = {} }
  for k, v in pairs(more or {}) do o[k] = v end
  include("lineage").step(o)
end
local function minute(seconds, more) clock = clock + seconds for _ = 1, 241 do step(more) end end
local function die(more) local m = copy(more or {}) m.dead = true step(m) step(more) end
local function lines() local n, last = 0, nil for _, l in ipairs(said) do if l:find("nothing gained since", 1, true) then n, last = n + 1, l end end return n, last end
local function dry() return kept.lineage.record.dry end

minute(60)
minute(3600)
expect(dry().now - dry().from == 3600 and dry().deaths == 0, "an hour without experience: an hour", dry().now - dry().from)
die()
expect(lines() == 0, "one death: nothing to say")
die()
die()
local n, last = lines()
expect(n == 2 and last == "lineage: 3 deaths and nothing gained since, 1.0 h at level 2", "the second and the third: said", last)
minute(60)
expect(dry().deaths == 3, "and counted", dry().deaths)
have = 101
minute(60)
expect(dry().now == dry().from and dry().deaths == 0 and dry().most == 3, "a little experience: from the beginning, and the most it had is kept", dry().most)
die() die() die()
expect(select(1, lines()) == 2, "three again: no news")
die()
expect(select(1, lines()) == 3, "a fourth: more than ever")
minute(60)                                 -- (What the last minute before a restart held is lost, as with every count.)
memory = { stats = { idle = 0 }, quest = { done = 0 } }
inc.lineage = nil
minute(60)
minute(600)
expect(dry().deaths == 4 and dry().now - dry().from >= 600, "a restart does not begin it anew", dry().deaths)
local before = dry().deaths
local from = dry().now - dry().from
for _ = 1, 4 do minute(60, { map = 489 }) die({ map = 489 }) end
minute(60)
expect(dry().deaths == before and dry().now - dry().from <= from + 120, "a battleground: neither its deaths nor its time", dry().now - dry().from - from)
kept.lineage.record.dry = nil
memory.lineage = nil
minute(60)
expect(dry() and dry().deaths == 0, "a record from before this: begins now")
for _, l in ipairs(said) do if l:find("cannot count", 1, true) then expect(false, "no error in the counting", l) end end
if bad > 0 then error(bad .. " wrong") end
