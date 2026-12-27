-- A log of eleven, most of them finished, takes nothing (quest.lua, LOG_FULL): one of another map is dropped for room.
-- Dunnus held six finished quests for takers it could not reach and five of Kalimdor in the Arathi Highlands (26 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local dropped = {}
memory = { stats = { idle = 0, stuck = 0 } }
wb = setmetatable({ name = "Dunnus", log = function() end, kept = function() return {} end, quest = function(id) return { level = id } end,
                    quest_drop = function(id) dropped[#dropped + 1] = id return true end }, { __index = function() return function() end end })
local quest = include("quest")
local o = { tick = 10000, map = 0, x = -970, y = -3642, z = 0, race = 10, class = 2, level = 37, quests = {}, units = {}, objects = {}, party = {}, items = {}, errands = {}, auras = {} }
local q = { from = {}, givers = {}, spots = {}, drops = {}, cells = {}, skip = {}, opened = {}, done = 0, wrong = {}, put_back = {}, on_map = { map = 0, since = 1000 } }
memory.quest = q
local function log(finished, open)
  o.quests = {}
  for i = 1, finished do o.quests[i] = { id = 100 + i, complete = true, objectives = {} } end
  for i = 1, open do o.quests[#o.quests + 1] = { id = 30 + i, objectives = {} } q.from[30 + i] = { map = 1, x = 0, y = 0, z = 0 } end
end
log(6, 5)
expect(quest.make_room(o, q) == true and dropped[1] == 31, "eleven, six finished: the lowest of the other map goes", dropped[1])
log(6, 4) o.tick = o.tick + 1000
expect(quest.make_room(o, q) == false and #dropped == 1, "ten, six finished: room, nothing more goes", #dropped)
log(11, 0) o.tick = o.tick + 1000
expect(quest.make_room(o, q) == false and #dropped == 1, "all finished: none of them goes", #dropped)
if bad > 0 then error(bad .. " wrong") end
