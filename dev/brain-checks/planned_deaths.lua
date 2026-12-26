-- Killed on a way over enemy ground, as planned: nothing is learned from it (world/quest.lua, fell and fought).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
wb = setmetatable({ name = "Ann" }, { __index = function() return function() end end })
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local quest = include("quest")
local function die(on)
  memory = { enemy_ground = on and { stage = "bare" } or nil, life = {} }
  local o = { tick = 1000, time = 250, map = 0, x = 10, y = 20, z = 0, level = 23, class = 1, race = 2, health = 0, max_health = 100, power = 0, max_power = 100, power_type = 1, dead = true,
    units = { { guid = "g", entry = 1423, name = "Guard", level = 55, hostile = true, x = 12, y = 20, z = 0, distance = 2, health = 100, max_health = 100, npc_flags = 0, unit_flags = 0, dynamic_flags = 0, faction = 11 } },
    objects = {}, party = {}, auras = {}, items = {}, quests = {}, presses = {}, errands = {} }
  quest.fell(o, 1, nil) quest.fought(o, false, 1)
  local q = memory.quest or {}
  return #(q.falls or {}), q.beaten or 0, q.nerve
end
local falls, beaten, nerve = die(false)
expect(falls == 1 and beaten == 1 and nerve and nerve < 1, "any other death: the place, the loss and the nerve", falls .. " " .. beaten .. " " .. tostring(nerve))
falls, beaten, nerve = die(true)
expect(falls == 0 and beaten == 0 and (nerve == nil or nerve == 1), "a planned one: none of them", falls .. " " .. beaten .. " " .. tostring(nerve))
if bad > 0 then error(bad .. " wrong") end
