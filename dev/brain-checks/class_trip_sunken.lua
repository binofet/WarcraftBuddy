-- A class quest whose taker stands under water (world/class_trip.lua with world/sunken.lua): over it, down, handed in, up.
-- 9501's Aqueous: 530 -1110 -11129 -78, the sea's face at 0; the walk ends at the surface over it.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local swam, said, talked, breath, refuse, how = {}, {}, nil, 60, nil, "stuck"
local quest, trip
local function setup()
  inc, swam, said, talked, breath, refuse = {}, {}, {}, nil, 60, nil
  memory = { quest = {}, class_trip = { trip = { head = 9501, handin = 9501, teach = 0, entry = 17275, map = 530, x = -1110, y = -11129, z = -78, at = 0, deaths = 0 } } }
  wb = setmetatable({ log = function(t) said[#said + 1] = t end, water = function() return 80, 0, -80 end, swimming = function() return true end,
    breath = function() return breath, 60 end, swim_to = function(x, y, z) if refuse then return nil, refuse end swam[#swam + 1] = z return true end },
    { __index = function() return function() end end })
  inc["class_chains"] = { shaman = {} }
  quest = include("quest")
  quest.talk_to = function(_, u) talked = u.entry return true end
  trip = include("class_trip")
end
local function obs(t, z, o)
  local u = { guid = "aqueous", entry = 17275, name = "Aqueous", quest = "reward", x = -1110, y = -11129, z = -78, distance = math.abs(z + 78), hostile = false }
  local r = { tick = t, map = 530, x = -1110, y = -11129, z = z, level = 31, class = 7, race = 11, health = 100, max_health = 100, moving = false, quests = { { id = 9501, complete = true, objectives = {} } },
              units = { u }, objects = {}, party = {}, presses = {}, items = {}, errands = {}, auras = {} }
  for k, v in pairs(o or {}) do r[k] = v end
  return r
end
local function go() return how end
setup()
expect(trip.step(obs(10, -1), go) and swam[1] == -77 and not talked, "over it: down, though the walk says stuck", swam[1])
expect(not quest.surface(obs(20, -40)), "on the way down: not up")
expect(trip.step(obs(30, -77), go) and talked == 17275, "beside it: spoken to", talked)
expect(quest.surface(obs(40, -77, { quests = {}, units = {} })) and swam[#swam] > -3, "handed in: up", swam[#swam])
-- From the surface it is out of sight, 77 yd down where obs.units ends at 60: by its place, then to itself.
setup()
local none = { units = {} }
expect(trip.step(obs(10, -1, none), go) and swam[1] == -77, "not in sight from the surface: down by its place", swam[1])
expect(not quest.surface(obs(20, -10, none)), "on the way there: not up")
expect(not quest.surface(obs(30, -20)) and trip.step(obs(31, -20), go) and memory.quest.sunk.guid == "aqueous", "in sight: to itself", memory.quest.sunk and memory.quest.sunk.guid)
expect(trip.step(obs(40, -77), go) and talked == 17275, "and spoken to", talked)
setup()
trip.step(obs(10, -1, none), go)
trip.step(obs(20, -77, none), go)
expect(memory.class_trip.trip == nil and memory.class_trip.noway[17275] and quest.surface(obs(21, -77, none)) and swam[#swam] > -3, "nobody at its place: given up, and up", swam[#swam])
setup()
trip.step(obs(10, -1, none), go)
trip.step(obs(20, -20), go)
breath = 29
quest.surface(obs(30, -60))
quest.surface(obs(40, -1, none))
local dives = #swam
trip.step(obs(50, -1, none), go)
expect(#swam == dives and memory.class_trip.trip == nil, "up for breath from itself: not down again by its place", #swam - dives)
setup()
trip.step(obs(10, -1, none), go)
expect(quest.surface(obs(20, -40, { units = {}, quests = {} })), "the quest gone on the way: up")
setup()
trip.step(obs(10, -1), go)
breath = 29
expect(quest.surface(obs(20, -60)) and swam[#swam] > -3, "half the breath gone: up", swam[#swam])
quest.surface(obs(30, -1))
local n = #swam
trip.step(obs(40, -1), go)
expect(#swam == n and memory.class_trip.trip == nil and memory.class_trip.noway[17275], "and not down again: given up for hours", #swam - n)
setup()
refuse = "a wall is in the way"
for t = 10, 40 do if memory.class_trip.trip then trip.step(obs(t, -1), go) end end
expect(memory.class_trip.trip == nil and said[#said]:find("no way down to the ender", 1, true), "refused: given up, with the reason", said[#said])
setup()
how = "going"
expect(trip.step(obs(10, -1, { x = -1300 }), go) and #swam == 0, "far off yet: the walk goes on")
if bad > 0 then error(bad .. " wrong") end
