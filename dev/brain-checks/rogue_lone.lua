-- A rogue alone does not pull one of two that stand together (world/quest.lua, choose and lone); on trial for half of them.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
wb = setmetatable({ name = "Korvash", log = function(s) said[#said + 1] = s end, spawns = function() return {} end }, { __index = function() return function() end end })
memory = { stats = {} }
local quest = include("quest")
local function wolf(guid, x, level, more)
  local u = { guid = guid, entry = 77, name = "Wolf " .. guid, level = level or 16, hostile = true, faction = 3, x = x, y = 0, z = 0, distance = x, bearing = 0, health = 300, max_health = 300,
              dynamic_flags = 0, unit_flags = 0, npc_flags = 0 }
  for k, v in pairs(more or {}) do u[k] = v end
  return u
end
local function chosen(units, more)
  local o = { tick = (more and more.tick) or 100, guid = "0000000000000901", map = 1, x = 0, y = 0, z = 0, level = 18, class = 4, race = 2, health = 300, max_health = 300, power_type = 3, power = 100, max_power = 100,
              units = units, objects = {}, quests = {}, party = {}, presses = {}, items = {}, auras = {}, errands = {} }
  for k, v in pairs(more or {}) do o[k] = v end
  local u = quest.game(o)
  return u and u.guid
end
local pair = { wolf("a", 20), wolf("b", 28) }                       -- eight yards apart, two levels under us: 0.5 and 1
expect(chosen(pair, { guid = "0000000000000902" }) == "a", "an even one: as before", chosen(pair, { guid = "0000000000000902" }))
expect(chosen(pair) == nil, "an odd one: neither of the pair", chosen(pair))
expect(#said == 1 and said[1]:find("stands by", 1, true), "and says so, once", #said)
chosen(pair, { tick = 14600 })
expect(#said == 2, "an hour on: again", #said)
expect(chosen({ wolf("a", 10), wolf("b", 18), wolf("c", 42) }) == "c", "one that stands alone farther off: that one")
expect(chosen({ wolf("a", 20), wolf("b", 34) }) == "a", "fourteen yards apart: it does not come along")
expect(chosen({ wolf("a", 20), wolf("b", 28, 11) }) ~= nil, "the other one grey: no matter")
expect(chosen({ wolf("a", 20), wolf("b", 28, 16, { dead = true }) }) == "a", "or dead")
expect(chosen(pair, { class = 1 }) == "a", "a warrior: as before")
expect(chosen(pair, { party = { { in_view = true, distance = 10, guid = "x" } } }) == "a", "with one of ours beside it: as before")
memory.genes = { nerve = 1 }
expect(chosen(pair, { guid = "0000000000000902" }) == nil, "an heir, whatever its guid: neither")
memory.genes = nil
quest.LONE = false
expect(chosen(pair) == "a", "switched off: as before")
quest.LONE = true
expect(chosen(pair, { guid = "0000000000000902" }) == nil, "for all")
if bad > 0 then error(bad .. " wrong") end
