-- No pull without the healer, nor with Resurrection Sickness on it or on the
-- tank; and how far a leader through the dungeon's door is (dungeon/whole.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local sick, said = {}, {}
wb = setmetatable({}, { __index = function() return function() end end })
memory = {}
include("camp").aura = function(guid, name) return name == "Resurrection Sickness" and sick[guid] or nil end
local M = include("whole")
local function say(_, s) said[#said + 1] = s end
local PARTY = { "tank", "healer", "rogue", "druid" }
local function lacks(sec, healer, druid)
  memory.heard = memory.heard or {}
  memory.heard.healer = healer ~= false and { time = healer and healer.time or sec, map = healer and healer.map or 543, role = "healer" } or nil
  memory.heard.druid = druid and { time = sec, map = 543, role = "healer" } or nil
  memory.heard.rogue = { time = sec, map = 530, role = "damage" }
  return M.lacks({ guid = "01", time = sec, tick = sec * 4, map = 543, party = { { name = "Healer", guid = "02" }, { name = "Druid", guid = "03" } } }, PARTY, "tank", say)
end
local function fresh() memory, sick, said = {}, {}, {} end

fresh() expect(lacks(10) == nil and #said == 0, "the healer here and well: pull")
fresh() expect(lacks(10, { map = 530 }) == "healer elsewhere" and #said == 1, "the healer on another map: no pull, said", said[1])
expect(lacks(11, { map = 530 }) == "healer elsewhere" and #said == 1, "said once")
expect(lacks(609, { map = 530 }) == "healer elsewhere", "just under ten minutes: still")
expect(lacks(611, { map = 530 }) == nil and lacks(612, { map = 530 }) == nil and #said == 2, "ten minutes: on as we are, said once", #said)
expect(lacks(613) == nil and lacks(614, { map = 530 }) == "healer elsewhere", "whole again between: a fresh ten minutes")
fresh() expect(lacks(10, { map = 530 }, true) == nil, "another healer here: pull")
fresh() expect(lacks(100, { map = 530, time = 10 }) == nil, "a healer not heard from any more: not waited for here")
fresh() sick["01"] = true expect(lacks(10) == "tank sick", "the sickness on the tank: no pull")
fresh() sick["02"] = true expect(lacks(10) == "healer sick", "the sickness on the healer: no pull")
fresh() sick["03"] = true expect(lacks(10) == nil, "on one who does not heal: pull")
for _, shape in ipairs({ 4, "x", {}, { since = "a" }, { since = 9999 } }) do
  fresh() memory.whole = shape
  local ok, why = pcall(lacks, 10, { map = 530 })
  expect(ok and why == "healer elsewhere", "memory of another shape: no error", why)
end

-- After a restart (Jixdan, Zul'Farrak, 30 December 2026): nobody heard yet.
do
  local FIVE = { "tank", "healer", "rogue", healer = "healer" }
  local HERE = { map = 209, stops = {} }
  local function back(sec, group, heard, names)
    memory.heard = heard
    return M.lacks({ guid = "01", time = sec, tick = sec * 4, map = 209, party = group }, names or FIVE, "tank", say, HERE)
  end
  local rogue, off, here = { name = "Rogue", in_view = true }, { name = "Healer", online = false, in_view = false }, { name = "Healer", online = true, in_view = true }
  fresh() expect(back(10, {}, nil) == "nobody with us", "in no group and nobody heard: no pull", back(10, {}, nil))
  fresh() expect(back(10, {}, {}, { "tank", "healer", "rogue" }) == "nobody with us", "a five of our own list: the same")
  fresh() expect(back(10, {}, {}, { "tank" }) == nil, "a party of one: its own business")
  fresh() expect(back(10, {}, { rogue = { time = 9, map = 209, role = "damage" } }) == nil, "one of ours heard: not alone")
  fresh() expect(back(10, { rogue, off }, {}) == "healer elsewhere", "in the group, the healer not back: no pull", back(10, { rogue, off }, {}))
  fresh() expect(back(10, { rogue, here }, {}) == nil, "the healer in view, not heard yet: pull")
  fresh() memory.run = { n = 1, at = 5, pulls = 3 }
  for t = 10, 605 do back(t, {}, nil) end
  expect(memory.run.unhealed == nil, "alone, under ten minutes: we wait")
  local why for t = 606, 615 do why = memory.run.unhealed and why or back(t, {}, nil) end
  expect(memory.run.unhealed == true and why == "nobody with us" and string.find(said[#said], "nobody of ours is here: no pull alone, we come out", 1, true), "ten minutes alone: out, and no pull", said[#said])
end

-- The healer still out there when the wait ends: we come out to it (Guxdan's
-- four in Blackfathom, 2026-12-26).
local HERE = { map = 543, outside = { map = 530 }, stops = { { boss = 1 }, { boss = 2 }, { boss = 3 } } }
local function out(sec, how, o)
  o = o or {}
  if how == "lacks" then
    memory.heard = { healer = { time = sec, map = o.map or 530, role = "healer" }, rogue = { time = sec, map = 543, role = "damage" }, druid = o.druid and { time = sec, map = 543, role = "healer" } or nil }
    return M.lacks({ guid = "01", time = sec, tick = sec * 4, map = 543, party = {} }, PARTY, "tank", say, HERE)
  end
  memory.heard = { healer = { time = sec, map = o.map or 530, role = "healer" }, rogue = { time = sec, map = o.rogue or 543, role = "damage" }, druid = { time = sec, map = 543, role = "damage" } }
  return M.outside({ guid = "01", time = sec, tick = sec * 4, map = 543 }, PARTY, "tank", HERE, say)
end
local function run() fresh() memory.stop, memory.run = 2, { n = 1, at = 5, pulls = 3 } end
run() for t = 10, 605 do out(t, "lacks") end
expect(memory.run.unhealed == nil, "under ten minutes: we wait where we are", memory.stop)
for t = 606, 615 do out(t, "lacks") end
expect(memory.run.unhealed == true and string.find(said[#said], "we come out", 1, true), "ten minutes: out", said[#said])
run() for t = 10, 905 do out(t, "outside") end
expect(memory.run.unhealed == nil, "at the door, under fifteen minutes: we wait", memory.stop)
for t = 906, 915 do out(t, "outside") end
expect(memory.run.unhealed == true, "fifteen minutes: out", memory.stop)
run() for t = 10, 915 do out(t, "outside", { map = 543 }) end
expect(memory.run.unhealed == nil, "the healer in here: nothing of the kind", memory.stop)
run() sick["01"] = true for t = 10, 700 do out(t, "lacks", { map = 543 }) end
expect(memory.run.unhealed == nil, "only the sickness: on, as before", memory.stop)
fresh() memory.stop, memory.run = 2, "x"
local fine = true for t = 10, 615 do fine = fine and pcall(out, t, "lacks") end
expect(fine and memory.run == "x", "no run under way: no error, as before", memory.stop)

-- The yards to the leader: of a real row, the Ramparts' door.
local row = include("instances").instances
row = row and row.ramps or nil
if not row then for _, r in pairs(include("instances").instances or {}) do if type(r) == "table" and r.map == 543 then row = r end end end
expect(row and row.outside and row.outside.door, "the Ramparts' row has a door")
local door = row.outside.door
local function yards(map, lead_map, order_map, frame)
  memory = { heard = { tank = lead_map and { time = 10, map = lead_map } or nil }, orders = order_map and { time = 10, map = order_map } or nil }
  return M.lead_yards({ time = 10, map = map, x = door.x + 30, y = door.y }, row, "tank", frame or { distance = 1745 })
end
expect(math.abs(yards(row.outside.map, 543) - 30) < 0.1, "the leader inside, we thirty yards from the door: thirty", yards(row.outside.map, 543))
expect(math.abs(yards(row.outside.map, 530, 543) - 30) < 0.1, "by his orders inside, last heard outside: thirty")
expect(yards(row.outside.map, row.outside.map, nil, { distance = 900 }) == 900, "on our map: as the frames say")
expect(yards(row.outside.map, 0) == nil, "on some third map: not known")
expect(yards(row.outside.map, nil, nil, {}) == nil, "nothing known: not known")
if bad > 0 then error("failed: " .. bad) end
