-- A player's pet teaches no hunting ground (world/quest.lua): its kind lives elsewhere and at another level.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, t = {}, 1000
wb = setmetatable({ name = "Valmir", log = function(s) said[#said + 1] = s end, spawns = function(e) return { { x = e == 3098 and 5000 or 9000, y = 0, z = 0 } } end },
                  { __index = function() return function() end end })
local function obs(units) return { tick = t, map = 1, x = 0, y = 0, z = 0, level = 54, class = 2, race = 1, health = 100, max_health = 100, units = units or {}, objects = {}, quests = {}, party = {}, presses = {}, items = {}, auras = {}, errands = {}, money = 0 } end
local function unit(guid, entry, level, flags) return { guid = guid, entry = entry, name = "k" .. entry, level = level, unit_flags = flags, hostile = true, dead = false, npc_flags = 0, distance = 50, x = 50, y = 0, z = 0, health = 100 } end
memory = {}
local quest = include("quest")
quest.see(obs({ unit("f130a", 3098, 54, 8), unit("f140b", 3099, 54, 0) }))
expect(memory.quest.spots[3098] == nil and memory.quest.spots[3099] == nil, "pets are not remembered as wild")
quest.see(obs({ unit("f130c", 5000, 54, 0) }))
local s = memory.quest.spots[5000]
expect(s and s.level == 54 and s.wild == true, "a wild one is, with its level", s and s.level)
-- Kept from before: the boar with a pet's level, and a kind whose ground is refused although it was seen in the wild.
memory.quest.spots = { [3098] = { name = "Mottled Boar", level = 54 }, [5000] = { name = "k5000", level = 54, wild = true } }
local went = {}
for _ = 1, 40 do t = t + 1 quest.graze(obs(), function() return "stuck" end) end
expect(memory.quest.spots[3098].level == 54, "no way to it from where we stand: nothing forgotten", memory.quest.spots[3098].level)
t = t + 14400
for _ = 1, 40 do t = t + 1 quest.graze(obs(), function(_, g)
  went[#went + 1] = g.x
  memory.travel = { too_hot = { map = 1, x = g.x, y = g.y, at = t } }
  return "stuck"
end) end
memory.travel = nil
expect(went[1] == 5000 and memory.quest.spots[3098].level == nil, "a pet's level from before: the way among such as are over us: forgotten", memory.quest.spots[3098].level)
expect(memory.quest.spots[5000].level == 54, "a kind seen in the wild keeps its level")
t = t + 14400
went = {}
quest.graze(obs(), function(_, g) went[#went + 1] = g.x return "going" end)
expect(went[1] == 9000, "and is the ground from then on", went[1])
if bad > 0 then error(bad .. " wrong") end
