-- The healer steps out of the sight of what shoots it from afar and stands
-- (dungeon/hide.lua), and only then; every stay ends.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, went, wall, way
local function say(_, s) said[#said + 1] = s end
local function go(_, p) went[#went + 1] = p end
-- A wall along y = 4, x under 20: from beyond it the archers at x = 33 do not see y > 4.
wb = setmetatable({
  sight = function(x, y, z, x2, y2) if x2 > 20 then return not (wall and y > 4) end return true end,
  path = function(x, y) return way or { length = math.sqrt(x * x + y * y), partial = false } end,
}, { __index = function() return function() end end })
local M = include("hide")
local function fresh() memory, said, went, wall, way = {}, {}, {}, true, nil end
local LEAD = { guid = "01", x = 3, y = 0, z = 0, distance = 3, health = 4000, max_health = 4600 }
local function archer(d, extra)
  local u = { guid = "a" .. d, name = "Bleeding Hollow Archer", hostile = true, x = d, y = 0, z = 0, distance = d, targeting_me = true, moving = false, health = 9, max_health = 9 }
  for k, v in pairs(extra or {}) do u[k] = v end
  return u
end
local function tick(t, foes, at, lead, units)
  return M.step({ time = t, tick = t * 4, x = at and at.x or 0, y = at and at.y or 0, z = 0, units = units or foes }, foes, lead or LEAD, say, go)
end
local function run(foes, lead, units) local r for t = 10, 14 do r = r or tick(t, foes, nil, lead, units) end return r end

fresh()
local two = { archer(33), archer(34) }
expect(tick(10, two) == nil and tick(11, two) == nil, "the first two seconds: as before")
expect(tick(12, two) == "go" and went[1] and went[1].y > 4, "then out of their sight", went[1] and went[1].y)
expect(#said == 1 and string.find(said[1], "2 shooting at us from 33 yards", 1, true), "said once", table.concat(said, "|"))
local spot = went[1]
expect(tick(14, two, spot) == "there", "there: heals from there")
expect(tick(20, {}, spot) == "there", "they have lost us: stays while it lasts")
expect(tick(33, two, spot) == nil, "twenty seconds at most", "held")
expect(tick(36, two, spot) == nil and tick(40, two, spot) == nil, "and not again at once")
fresh() run(two)
expect(tick(15, two) == "go" and tick(19, two) == nil, "a walk that does not arrive: five seconds at most")
-- Found again where we hid: two seconds, then back to the tank.
fresh() run(two)
spot = went[1]
expect(tick(14, two, spot) == "there", "hidden: stays")
wall = false
expect(tick(15, two, spot) == "there" and tick(16, two, spot) == "there" and tick(17, two, spot) == nil, "seen again for two seconds: no use staying")
expect(string.find(said[#said], "found again by Bleeding Hollow Archer", 1, true), "said", said[#said])
-- A second one, walking or on another of us, counts for where to hide: here it sees over the wall.
local over_wall = archer(35, { guid = "z", y = 30, moving = true })
fresh()
local sight = wb.sight
wb.sight = function(x, y, z, x2, y2) if y2 == 30 then return true end return sight(x, y, z, x2, y2) end
expect(run({ archer(33), over_wall }) == nil and #said == 0, "hidden from one of two only: not taken", table.concat(said, "|"))
wb.sight = sight
fresh() run(two)
expect(tick(15, { archer(8) }, went[1]) == nil, "one came close: to the tank with it")
fresh() expect(run({ archer(33), archer(5) }) == nil, "one of them close from the start: to the tank")
fresh() expect(run({ archer(33, { moving = true }) }) == nil, "one on its way to us: waited for")
fresh() expect(run({ archer(33, { targeting_me = false }) }) == nil, "shooting at another: nothing")
fresh() expect(run(two, { guid = "01", x = 3, y = 0, z = 0, health = 900, max_health = 4600 }) == nil, "the tank about to fall: heals first")
fresh() wall = false expect(run(two) == nil and #said == 0, "no cover near: as before")
fresh() way = { length = 60, partial = false } expect(run(two) == nil, "cover only a long way round: not taken")
fresh() way = { length = 5, partial = true } expect(run(two) == nil, "cover no way leads to: not taken")
fresh()
expect(run(two, nil, { two[1], two[2], { guid = "c", hostile = true, health = 9, max_health = 9, x = 0, y = 20, z = 0, distance = 20, entry = 17271, unit_flags = 0, level = 61, dead = false, is_player = false } }) ~= "go" or went[1].y < 4, "not into the reach of others", went[1] and went[1].y)
for _, shape in ipairs({ 7, "x", {}, { at = "a" }, { at = 1, spot = 3 }, { at = 1, spot = {} }, { at = 1, since = "b" }, { at = 900, over = true } }) do
  fresh() memory.hide = shape
  local ok, e = pcall(run, two)
  expect(ok, "memory of another shape: no error", e)
end
if bad > 0 then error("failed: " .. bad) end
