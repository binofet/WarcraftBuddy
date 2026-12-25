-- A new town is gone to within 4,000 yd, and once on the way it stays the goal
-- past that line: eight of ours paced on it, a new way each tick (25 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = { life = {} }
wb = setmetatable({}, { __index = function() return function() end end })
local life = include("life")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local side = { hubs = { { name = "Lakeshire", map = 0, x = 0, y = 0, z = 0, from = 15, to = 25 }, { name = "Darkshire", map = 0, x = 0, y = 9000, z = 0, from = 15, to = 25 } } }
local function at(x, y, tick) return { map = 0, x = x, y = y, z = 0, tick = tick, level = 18, race = 1, units = {}, objects = {}, items = {}, quests = {}, errands = {}, party = {} } end
local function name(x, y, tick) local h = life.next_hub(at(x, y, tick), side, true) return h and h.name end
expect(name(3995, 0, 1000) == "Lakeshire", "inside the line: gone to", name(3995, 0, 1000))
expect(name(4015, 0, 1000) == nil, "outside, never set out: not", name(4015, 0, 1000))
memory.life.bound = { name = "Lakeshire", map = 0, at = 1000 }
expect(name(4015, 0, 1004) == "Lakeshire", "on the way and over the line again: still the goal", name(4015, 0, 1004))
expect(name(4900, 0, 1004) == nil, "carried far off: not", name(4900, 0, 1004))
expect(name(4015, 0, 1000 + 1201) == nil, "five minutes without a step to it: not", name(4015, 0, 2201))
-- Two towns, the other 200 yd nearer: the one we are on the way to.
side.hubs[2].y = 7000
expect(name(0, 3600, 1010) == "Lakeshire", "a little nearer is no reason to turn", name(0, 3600, 1010))
memory.life.bound = nil
expect(name(0, 3600, 1010) == "Darkshire", "not on the way yet: the nearer", name(0, 3600, 1010))
memory.life.bound = { name = "Lakeshire" }
expect(name(4015, 0, 1004) == nil, "a broken store is passed over")
memory.life.bound = 7
expect(name(3995, 0, 1004) == "Lakeshire", "and a stranger one")
if bad > 0 then error(bad .. " wrong") end
