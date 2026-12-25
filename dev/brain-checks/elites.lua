-- An elite counts as five levels higher where life.lua asks what is too strong
-- for one alone, and no fight is begun as a dreaded one walks by.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moved = {}, 0
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
memory = {}
wb = setmetatable({ name = "Gurnus", log = function(t) said[#said + 1] = t end,
  creature = function(e) return e == 16245 and { rank = 1, type = 6 } or e == 16246 and { rank = 4, type = 6 } or { rank = 0, type = 6 } end,
  move_to = function() moved = moved + 1 return true end, path = function(x, y, z) return { points = { { x, y, z } }, length = 10 } end,
  ground_levels = function() return 5, 5 end, stop = function() end }, { __index = function() return function() end end })
local life, quest = include("life"), include("quest")
expect(life.might({ entry = 16245, level = 21 }) == 26 and life.might({ entry = 1, level = 21 }) == 21 and life.might({ entry = 16246, level = 21 }) == 21,
  "an elite of 21 counts as 26; a plain or a rare one as 21")
local function unit(guid, entry, level, x) return { guid = guid, entry = entry, name = "one", level = level, x = x, y = 0, z = 0, distance = math.abs(x), hostile = true, dead = false,
  health = 400, max_health = 400, unit_flags = 0, npc_flags = 0 } end
local function obs(t, level, units) return { tick = t, map = 530, x = 0, y = 0, z = 0, level = level, race = 10, class = 2, units = units, objects = {}, quests = {}, party = {}, auras = {}, items = {},
  health = 500, max_health = 500, power = 100, max_power = 100, in_combat = false, moving = false, guid = "0x01", presses = {}, errands = {} } end
life.shun(obs(1, 19, {}))
quest.searching(obs(1, 19, {}))
memory.quest.dread, memory.quest.kin = { [16245] = { name = "Luzran", level = 21 }, [77] = { name = "Ghoul", level = 21 } }, nil
expect(life.shun(obs(10, 19, { unit("L", 16245, 21, 40) })) == true, "at 19, a dreaded elite of 21 at 40 yd: off", said[#said])
expect(life.shun(obs(20, 24, { unit("L", 16245, 21, 40) })) == false, "at 24: no more")
expect(life.shun(obs(30, 19, { unit("G", 77, 21, 40) })) == false, "a plain one of 21 at 19: as before")
-- Walking by.
local prey = unit("P", 5, 18, 20)
expect(not life.walker_near(obs(100, 19, { prey, unit("L", 16245, 21, 70) }), prey), "seen for the first time: not known to walk")
expect(life.walker_near(obs(120, 19, { prey, unit("L", 16245, 21, 60) }), prey), "ten yards on and 40 from our prey: it walks by")
expect(life.engage(obs(121, 19, { prey, unit("L", 16245, 21, 60) }), prey) == false and has("no fight begun"), "no fight begun", said[#said])
expect(not life.walker_near(obs(140, 19, { prey, unit("L", 16245, 21, 140) }), prey), "120 yd from it: no matter")
memory.life.walkers, memory.life.walkers_at = nil, nil
for t = 200, 260, 20 do life.walker_near(obs(t, 19, { prey, unit("L", 16245, 21, 60) }), prey) end
expect(not life.walker_near(obs(280, 19, { prey, unit("L", 16245, 21, 60) }), prey), "one that stands still: no matter")
memory.life.walkers = 3
expect(pcall(life.walker_near, obs(300, 19, { prey }), prey), "an odd value in memory: no fault")
if bad > 0 then error(bad .. " wrong") end
