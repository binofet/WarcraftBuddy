-- elsewhere.lua: a party not placed after a short wait takes the next dungeon it can reach (Thrall, 28 Dec:
-- Degdan's five stood at Southshore for fifteen hours, ordered to Zul'Farrak over the sea).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function gap(a, x, y) return math.sqrt((a.x - x) ^ 2 + (a.y - y) ^ 2) end
local rows = include("instances").instances
local partial, hot, planning, asked
wb = setmetatable({ name = "Degdan", log = function() end,
  path = function(x, y)
    asked = asked + 1
    if planning and asked % 3 ~= 0 then return nil, "planning" end
    for k in pairs(partial) do local m = rows[k].outside.meet if gap(m, x, y) < 1 then return { points = {}, partial = true } end end
    return { points = { { x, y, 0 } }, to = { x, y } }
  end }, { __index = function() return function() end end })
local function top(_, way) for k, n in pairs(hot) do local m = rows[k].outside.meet if gap(m, way.to[1], way.to[2]) < 1 then return n end end return 20 end
local said, took, clock
local function fresh() memory, said, took, clock, partial, hot, planning, asked = {}, {}, nil, 5000, {}, {}, false, 0 inc.elsewhere = nil end
local short
local function run(seconds, key, o, busy)
  local E = include("elsewhere")
  for _ = 1, seconds * 4 do
    clock = clock + 0.25
    local obs = { tick = clock * 4, time = clock, map = 0, x = -857, y = -571, z = 11, level = 42, race = 1, party = {}, in_combat = false }
    for k, v in pairs(o or {}) do obs[k] = v end
    if E.step(obs, key, { instances = rows, way_top = top, say = function(_, t) said[#said + 1] = t end, take = function(k) took = k end, busy = busy, short = function() return short end }) then return true end
  end
  return false
end
fresh()
expect(not run(299, "zf") and took == nil, "five minutes are waited", took)
expect(run(5, "zf") and rows[took].outside.map == 0 and 42 <= rows[took].levels[2], "then one on our own map for our level", took)
local first = took
expect(memory.given_up.zf == true, "and the one we could not reach is not the next one taken")
fresh() partial[first] = true run(310, "zf")
expect(took and took ~= first, "no whole way there: another", took)
fresh() hot[first] = 50 run(310, "zf")
expect(took and took ~= first, "ground eight levels above us on the way: another", took)
fresh() hot[first] = 49 run(310, "zf")
expect(took == first, "seven: walked", took)
fresh() planning = true run(320, "zf")
expect(took == first, "still planning: waited for", took)
fresh() run(400, "zf", nil, true)
expect(took == nil, "not in the middle of a shop round", took)
fresh() run(400, "zf", { in_combat = true })
expect(took == nil, "nor in a fight", took)
fresh() run(400, "zf", { dead = true })
expect(took == nil, "nor dead", took)
fresh() short = true run(400, "zf")
expect(took == nil, "one of us short of something: not asked yet, no wait begun", took)
short = false run(290, "zf")
expect(took == nil, "it begins when we are fit", took)
run(20, "zf")
expect(took == first, "and ends in the next dungeon", took)
-- Never what only a placement reaches, the raid team's, or the other side's.
for _, side in ipairs({ 1, 2 }) do
  for level = 17, 60 do
    fresh()
    run(310, "zf", { race = side, level = level })
    local r = took and rows[took]
    if r and (r.outside.cut_off or r.outside.untried or r.team or r.land and r.land ~= (side == 1 and "alliance" or "horde") or r.levels[1] > level) then expect(false, "level " .. level .. " race " .. side, took) end
    if not took then expect(level < 22, "level " .. level .. " race " .. side .. ": some dungeon", took) end
  end
end
-- None at all: said once, asked on, looked again.
fresh() run(1000, "zf", { level = 10 })
expect(took == nil and #said == 1, "none for one of ten: said once", #said)
-- One after another given up: begun again from the start, never out of dungeons.
fresh()
local key, seen, n = "zf", {}, 0
for _ = 1, 12 do if run(310, key) then n = n + 1 key = took end end
expect(n == 12, "twelve that cannot be reached one after another: always a next", n)
-- Values of another shape.
fresh() memory.asked_since, memory.given_up = 5, "x"
expect(pcall(run, 310, "zf") and took ~= nil, "values of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
