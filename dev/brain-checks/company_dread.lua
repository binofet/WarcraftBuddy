-- A company's target is an elite we dread (life.lua, #1043): struck and not
-- kept off on the hunt, and on the hunt alone (company.lua).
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
  creature = function(e) return e == 1210 and { rank = 1, type = 6 } or e == 16246 and { rank = 4, type = 6 } or { rank = 0, type = 6 } end,
  move_to = function() moved = moved + 1 return true end, path = function(x, y, z) return { points = { { x, y, z } }, length = 10 } end,
  ground_levels = function() return 5, 5 end, stop = function() end }, { __index = function() return function() end end })
local life, quest = include("life"), include("quest")
local function unit(guid, entry, level, x) return { guid = guid, entry = entry, name = "one", level = level, x = x, y = 0, z = 0, distance = math.abs(x), hostile = true, dead = false,
  health = 400, max_health = 400, unit_flags = 0, npc_flags = 0 } end
local function obs(t, level, units) return { tick = t, map = 0, x = 0, y = 0, z = 0, level = level, race = 1, class = 2, units = units, objects = {}, quests = {}, party = {}, auras = {}, items = {},
  health = 500, max_health = 500, power = 100, max_power = 100, in_combat = false, moving = false, guid = "0x01", presses = {}, errands = {} } end
life.shun(obs(1, 19, {}))
quest.searching(obs(1, 19, {}))
memory.quest.dread, memory.quest.kin = { [16245] = { name = "Luzran", level = 21 }, [77] = { name = "Ghoul", level = 21 } }, nil
-- Walking by.
local prey = unit("P", 5, 18, 20)
memory.quest.dread, memory.quest.kin = { [1210] = { name = "Chok'sul", level = 22 } }, nil
local boss = unit("B", 1210, 22, 20)
boss.kin = nil
local company = include("company")
local function in_company(phase)
  memory.company = phase and { co = { id = "x1", quest = 256, caller = "ann", lead = "ann", phase = phase, at = 1, till = 99999, heard = 1, members = {} } } or nil
end
in_company(nil)
expect(life.engage(obs(50, 19, { boss }), boss) == false and life.shun(obs(60, 19, { boss })) == true, "alone at 19: neither struck nor stayed by")
in_company("meet")
expect(life.engage(obs(70, 19, { boss }), boss) == false, "on the way to the meeting: not struck")
in_company("hunt")
expect(company.hunting() and life.engage(obs(80, 19, { boss }), boss) == true, "on the hunt: struck")
-- It walks by our common prey: on the hunt that is no reason to stand idle.
local prey = unit("P", 5, 18, 10)
in_company(nil)
local walked = unit("B", 1210, 22, 60)
life.walker_near(obs(200, 19, { prey, boss }), prey)
expect(life.engage(obs(220, 19, { prey, walked }), prey) == false, "alone, with it walking by: no fight begun")
in_company("hunt")
expect(life.engage(obs(230, 19, { prey, walked }), prey) == true, "on the hunt: begun")
if bad > 0 then error(bad .. " wrong") end
