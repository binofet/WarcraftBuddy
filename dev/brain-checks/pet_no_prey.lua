-- A player's pet standing about is no prey (quest.lua fair): not for experience, not for a quest that wants its kind.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ name = "Valtok", log = function() end }, { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local function unit(over)
  local u = { guid = "f13000000a000001", entry = 299, name = "Ragged Young Wolf", level = 50, x = 5, y = 0, z = 0, distance = 5, health = 100, max_health = 100,
              npc_flags = 0, unit_flags = 0, dynamic_flags = 0, faction = 32, hostile = true }
  for k, v in pairs(over or {}) do u[k] = v end
  return u
end
local function obs(u) return { tick = 100, map = 1, x = 0, y = 0, z = 0, level = 52, race = 1, class = 3, health = 100, max_health = 100, power = 1, max_power = 1,
                               power_type = 0, party = {}, items = {}, quests = {}, units = { u } } end
expect(quest.fair(obs(unit()), unit()), "a wild wolf: prey")
expect(quest.game(obs(unit())) ~= nil, "taken for experience")
for what, over in pairs({ ["player controlled"] = { unit_flags = 0x8 }, ["with other flags beside"] = { unit_flags = 0x80008 }, ["a pet by its guid"] = { guid = "f14000009f004d36" } }) do
  local u = unit(over)
  expect(not quest.fair(obs(u), u) and quest.game(obs(u)) == nil, what .. ": no prey")
end
expect(quest.fair(obs(unit()), unit({ unit_flags = 0x80000 })), "a wild one in a fight: as before")
if bad > 0 then error(bad .. " wrong") end
