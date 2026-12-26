-- An enemy just out of sight still closes its way for a minute: forgotten at
-- once, two walked eight yards to and fro between two ways (Guxgor, 25 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local told, times = {}, 0
wb = setmetatable({ avoid = function(list) told = list times = times + 1 end }, { __index = function() return function() end end })
local travel = include("travel")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function at(x, tick) return { map = 1, x = x, y = 0, z = 0, tick = tick, level = 19, race = 1, units = {}, objects = {}, items = {} } end
local function has(x) for _, c in ipairs(told) do if math.abs(c[1] - x) < 0.5 then return true end end return false end
local foe = { 85, 0, 20 }
-- To and fro, seen from 8 and not from 0: told once, and never taken back.
travel.beware(at(8, 1000), { foe })
expect(has(85), "seen: closed", #told)
for i = 1, 10 do
  travel.beware(at(i % 2 == 1 and 0 or 8, 1000 + 8 * i), i % 2 == 1 and {} or { foe })
  if not has(85) then expect(false, "out of sight: still closed", i) end
end
expect(times == 1, "the way is not asked for anew at each step", times)
-- A minute out of sight: open again.
travel.beware(at(0, 1080 + 239), {})
expect(has(85), "closed for a minute")
travel.beware(at(0, 1080 + 241), {})
expect(not has(85), "and open after it", #told)
-- In sight of the place and not there: gone at once.
travel.beware(at(8, 2000), { foe })
travel.beware(at(30, 2008), {})
expect(not has(85), "near its place and not seen: gone", #told)
-- Walked on: one circle, not a trail of them.
travel.beware(at(0, 3000), { { 78, 0, 20 } })
travel.beware(at(0, 3008), { { 78, 12, 20 } })
expect(#told == 1, "one that walks is one", #told)
-- Another map: nothing is carried over.
local o = at(0, 3016) o.map = 0 o.x = 5000 o.y = 5000
travel.beware(o, {})
expect(not has(78), "not on another map")
-- An old or broken store does no harm.
memory.travel.lately = { 5, { 1, 2 }, { "a", 1, 2, map = 1, at = 1 } }
travel.beware(at(0, 4000), { foe })
expect(has(85), "a broken store is passed over")
-- quest.shun: an enemy on another floor closes nothing, one up a slope does.
local quest = include("quest")
local function unit(x, z) return { x = x, y = 0, z = z, level = 19, hostile = true, guid = "u" .. x, distance = math.sqrt(x * x + z * z) } end
local function shunned(x, z) local ob = at(0, 5000) ob.units = { unit(x, z) } return #quest.shun(ob, nil) == 1 end
expect(shunned(45, 0), "on our level: shunned")
expect(shunned(45, 20), "up a slope: shunned")
expect(not shunned(45, -55), "in the mine under us: not")
expect(not shunned(20, 40), "on the storey over us: not")
if bad > 0 then error(bad .. " wrong") end
