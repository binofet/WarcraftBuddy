-- A thing under water that takes a finished quest (world/sunken.lua): down, handed in, up; up at half the breath. 280's charge
-- at the dam of Loch Modan: 284.9, the water's face 297.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local swam, used, said, breath, swims, refuse = {}, {}, {}, nil, true, nil
memory = {}
wb = setmetatable({ log = function(t) said[#said + 1] = t end, quest = function() return { level = 18, needs = {} } end,
  quests_of = function(e, kind) return e == 1585 and kind == "object" and { { quest = 280, ender = true } } or {} end,
  water = function(x, y, z) return 20, 297, 277 end, swimming = function() return swims end,
  breath = function() if breath then return breath, 60 end end,
  swim_to = function(x, y, z) if refuse then return nil, refuse end swam[#swam + 1] = { x = x, y = y, z = z } return true end,
  use_object = function(g) used[#used + 1] = g return 1 end, dialog = function() end, approach = function() return true end },
  { __index = function() return function() end end })
local quest = include("quest")
local CHARGE = { x = -4750.57, y = -3389.01, z = 284.88 }
local log = { { id = 280, complete = true, objectives = {} } }
local function obs(t, x, z, o)
  local r = { tick = t, map = 0, x = x, y = -3389, z = z, level = 20, race = 1, class = 1, moving = false, units = {}, party = {}, presses = {}, errands = {}, items = {}, quests = log, free_slots = 5,
              objects = { { guid = "charge", entry = 1585, type = 2, distance = math.abs(x - CHARGE.x), x = CHARGE.x, y = CHARGE.y, z = CHARGE.z, name = "Explosive Charge" } } }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
quest.round(obs(1, 0, 0, { quests = {}, objects = {} }), function() return "going" end)
expect(not quest.talk(obs(10, -4790, 296)) and #swam == 0 and #used == 0, "forty yards off: the walk goes on")
expect(quest.talk(obs(20, -4751, 296)) and #swam == 1 and math.abs(swam[1].z - 285.88) < 0.1 and #used == 0, "over it: down, not pressed from above", #swam)
expect(not quest.surface(obs(21, -4751, 292)), "on the way down: not up")
quest.talk(obs(30, -4751, 286))
expect(used[1] == "charge", "beside it: opened", #used)
log = {}
expect(quest.surface(obs(40, -4751, 286)) and swam[#swam].z > 295, "handed in: up", swam[#swam].z)
expect(not quest.surface(obs(50, -4751, 295.6)) and memory.quest.sunk == nil, "at the top: over")
log = { { id = 280, complete = true, objectives = {} } }
quest.talk(obs(60, -4751, 296))
breath = 29
expect(quest.surface(obs(70, -4751, 288, { in_combat = true })) and swam[#swam].z > 295, "half the breath gone, in a fight: up")
breath = nil
quest.surface(obs(80, -4751, 295.6))
local n = #swam
expect(not quest.talk(obs(90, -4751, 296)) and #swam == n, "and not down again at once")
memory.quest.no_take, refuse = nil, "a wall is in the way"
for t = 100, 111 do quest.talk(obs(t, -4751, 296)) end
expect(said[#said] == "no way down: a wall is in the way" and not quest.talk(obs(112, -4751, 296)), "refused for three seconds: said, let be", said[#said])
-- Under a ledge: clear only from the south (as at the dam). Along the surface to there, then down.
memory.quest.no_take, memory.quest.sunk, refuse = nil, nil, nil
wb.sight = function(x, y, z, x2, y2, z2) return z2 > 290 or y < -3393 end
quest.talk(obs(113, -4751, 296))
local way = swam[#swam]
expect(way.y < -3393 and way.z > 295, "a ledge over it: along the surface to a clear line", way.y .. " " .. way.z)
quest.talk(obs(114, way.x, 295.8, { y = way.y }))
expect(math.abs(swam[#swam].z - 285.88) < 0.1, "and down from there", swam[#swam].z)
wb.sight, memory.quest.no_take, memory.quest.sunk = nil, nil, nil
n = #swam
swims, refuse, memory.quest.no_take, memory.quest.sunk = false, nil, nil, 5
expect(not quest.surface(obs(120, -4751, 300)) and memory.quest.sunk == nil, "another shape in the memory: no error")
expect(not quest.talk(obs(130, -4751, 300)) and #swam == n, "standing on dry ground over it: no dive")
if bad > 0 then error(bad .. " wrong") end
