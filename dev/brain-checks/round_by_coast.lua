-- A town with one way in, by a point (via.only: Revantusk Village by the
-- coast): the point first, though the straight way ends short of the town
-- (world/life.lua, to_town and leave_zone).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, last, refuse = {}, nil, false
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local cut = { points = { { -870, -4015, 148 } }, partial = true }
wb = setmetatable({ log = function(t) said[#said + 1] = t end,
  path = function(x, y) return cut end,
  move_to = function(x) last = x if refuse then return false, "no path" end return true end }, { __index = function() return function() end end })
memory = { quest = {}, stats = { idle = 0 }, life = {} }
local life = include("life")
local lard = { name = "Lard", map = 0, x = -622, y = -4583, z = 12, from = 30, to = 45, via = { map = 0, x = -2302, y = -2895, z = 4, only = true } }
local side = { hubs = { { name = "Hammerfall", map = 0, x = -912, y = -3525, z = 72, from = 30, to = 45 }, lard } }
local function obs(t, x, y) return { tick = t, map = 0, x = x, y = y, z = x < -2000 and 4 or 50, level = 39, race = 2, in_combat = false, moving = false, units = {}, party = {}, objects = {}, quests = {}, items = {},
  errands = {}, presses = {}, auras = {}, health = 100, max_health = 100 } end
local function leave(t) memory.life.leave = { till = t + 14400, map = 0, from = "Hammerfall", level = 36 } end
leave(1000)
expect(life.leave_zone(obs(1000, -912, -3525), side) == true and last == -2302 and not has("ends short"), "from Hammerfall: to the point on the coast, not refused", last)
cut = { points = { { -622, -4583, 12 } }, partial = false }
for t = 2000, 2010 do life.leave_zone(obs(t, -2300, -2894), side) end
expect(memory.life.leave.to and memory.life.leave.to.name == "Lard" and last == -622, "there: on to the village", last)
last = nil
for t = 3500, 3510 do life.leave_zone(obs(t, -1838, -4101), side) end
expect(last == -622, "and not back to the point on the way", last)
-- Another time, the point again.
memory.life.leave = nil leave(20000)
life.leave_zone(obs(20000, -912, -3525), side)
expect(last == -2302, "an hour and more later: by the point again", last)
-- Without one the straight way decides, as before.
memory.life, said = {}, {}
lard.via, cut = nil, { points = { { -870, -4015, 148 } }, partial = true }
leave(1000)
life.leave_zone(obs(1000, -912, -3525), side)
expect(has("the way ends short of Lard"), "no such point: passed over, as before", said[#said])
if bad > 0 then error(bad .. " wrong") end
