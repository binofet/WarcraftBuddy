-- Money is not earned, nor creatures of our level hunted, where the other side's guards stand (world/guarded.lua, quest.graze);
-- and earning with broken gear pauses only for a finished quest (life.lua, earn). The real table is asked.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local places = {}
wb = setmetatable({ name = "Vokfay", log = function() end, spawns = function(e) return e == 77 and places or {} end, ground_levels = function() end }, { __index = function() return function() end end })
memory = {}
local guarded = include("guarded")
expect(guarded.at(0, -720, -525, "horde"), "Southshore, for the Horde: guarded (Vokfay)")
expect(guarded.at(0, -677, -593, "horde"), "its other side too")
expect(not guarded.at(0, -720, -525, "alliance"), "not for the Alliance")
expect(guarded.at(0, -20, -960, "alliance") and not guarded.at(0, -20, -960, "horde"), "Tarren Mill: for the Alliance only")
expect(not guarded.at(0, -1291, -2422, "horde"), "the open land of Arathi: not")
expect(not guarded.at(0, -577, 119, "horde"), "Hillsbrad's Footmen are no town guards: hunted as before")
expect(not guarded.at(33, 0, 0, "horde") and not guarded.at(0, 0, 0, nil), "a map or a side not known: not")
local quest, life = include("quest"), include("life")
local function obs(t, over)
  local o = { guid = "0000000000000001", tick = t, map = 0, x = -900, y = -900, z = 0, level = 47, class = 9, race = 2, health = 100, max_health = 100, power = 100, max_power = 100, units = {}, objects = {}, quests = {}, party = {}, presses = {},
              items = {}, errands = {}, auras = {}, moving = false, move_remaining = 0, in_combat = false }
  for k, v in pairs(over or {}) do o[k] = v end
  return o
end
local function ground(race)
  memory = { quest = {} }
  quest.contest(obs(1), 9e5, 9e5, 1, 1)
  memory.quest.spots = { [77] = { level = 45 } }
  local to
  quest.graze(obs(1000, { race = race }), function(_, g) to = g return "going" end, true)
  return to
end
places = { { x = -720, y = -525, z = 0 }, { x = -1291, y = -2422, z = 0 } }
local to = ground(2)
expect(to and to.y == -2422, "the ground in the open, though the one at Southshore is nearer", to and to.y)
to = ground(1)
expect(to and to.y == -525, "one of the Alliance: the nearer", to and to.y)
-- The pause.
places = { { x = -1291, y = -2422, z = 0 } }
local function earns(at, quests)
  memory = { quest = {}, life = { earning = 1000 }, errands = { ragged = true }, stats = { deaths = 0, idle = 0 } }
  quest.contest(obs(1), 9e5, 9e5, 1, 1)
  memory.quest.spots = { [77] = { level = 45 } }
  return life.earn(obs(at, { quests = quests }), {})
end
expect(earns(1100) == true, "in rags: earning")
expect(earns(1000 + 3000) == true, "after ten minutes, nothing finished: on")
expect(earns(1000 + 3000, { { id = 1, complete = false, objectives = {} } }) == true, "nor for one not finished")
expect(earns(1000 + 3000, { { id = 1, complete = true, objectives = {} } }) == false, "a finished one: the quests' turn")
expect(earns(1000 + 5000, { { id = 1, complete = true, objectives = {} } }) == true, "and earning again after it")
if bad > 0 then error(bad .. " wrong") end
