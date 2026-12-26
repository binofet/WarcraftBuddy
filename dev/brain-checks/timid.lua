-- However timid a life was born, one lone creature of its own level is not too much for it
-- while it is whole; nothing else changes (world/quest.lua, strength and reach).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
wb = setmetatable({ name = "Ann", creature = function() return { type = 1, rank = 0 } end, spawns = function() return {} end }, { __index = function() return function() end end })
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local quest = include("quest")
local function wolf(guid, x, level) return { guid = guid, entry = 299, name = "Wolf", level = level or 1, hostile = true, distance = x, x = x, y = 0, z = 0, health = 40, max_health = 40,
  npc_flags = 0, unit_flags = 0, dynamic_flags = 0, faction = 32 } end
local function picks(nerve, units, more)
  memory = { genes = nerve and { nerve = nerve } or nil }
  local o = { tick = 100, time = 25, level = 1, class = 5, race = 5, map = 0, x = 0, y = 0, z = 0, health = 60, max_health = 60, power = 100, max_power = 100, power_type = 0,
    units = units, objects = {}, party = {}, auras = {}, items = {}, presses = {}, errands = {}, free_slots = 10,
    quests = { { id = 1, objectives = { { kind = "creature", id = 299, have = 0, need = 8 } } } } }
  for k, v in pairs(more or {}) do if k == "errands_memory" then memory.errands = v else o[k] = v end end
  local t = quest.target(o)
  return t and t.guid
end
for _, class in ipairs({ 5, 1 }) do
  for _, nerve in ipairs({ 0.05, 0.3, 0.6, 1 }) do
    local got = picks(nerve, { wolf("A", 20) }, { class = class, power_type = class == 5 and 0 or 1 })
    expect(got == "A", "class " .. class .. ", nerve " .. nerve .. ": one lone wolf of its level is taken", got)
  end
end
expect(picks(0.3, { wolf("A", 20), wolf("B", 28) }) == nil, "timid: not one with another beside it")
expect(picks(0.3, { wolf("A", 20, 2) }) == nil, "nor one a level higher")
expect(picks(1, { wolf("A", 20, 2) }) == "A", "the usual one takes it")
expect(picks(0.3, { wolf("A", 20) }, { health = 40 }) == nil, "nor any while hurt")
expect(picks(1, { wolf("A", 20) }, { health = 40 }) == "A", "the usual one does")
expect(picks(0.3, { wolf("A", 20) }, { errands_memory = { broken = true } }) == nil, "nor with a broken weapon")
expect(picks(0.3, { wolf("A", 20) }, { auras = { { spell = 15007 } } }) == nil, "nor with Resurrection Sickness")
for _, case in ipairs({ { 1, 2, 1 }, { 1, 3, 1 }, { 2, 3, 1 }, { 10, 1, 10 }, { 10, 3, 8 } }) do
  memory = {} quest.fair({ level = 1, tick = 1, units = {}, party = {} }, { dead = true })
  memory.quest = { beaten = case[2] }
  local got = quest.reach({ level = case[1] })
  expect(got == case[3], "level " .. case[1] .. " beaten " .. case[2] .. " times: pulls up to " .. case[3], got)
end
if bad > 0 then error(bad .. " wrong") end
