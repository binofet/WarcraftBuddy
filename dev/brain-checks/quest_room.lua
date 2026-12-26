-- The last two places in the bags are kept for an item an open quest wants
-- (camp.lua, M.loot; the residents' Deadmines, 2026-12-25: Sneed's Shredder,
-- entry 642, drops item 7365 for quest 2040).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local opened
wb = setmetatable({ loot = function(g) opened = g end, stop = none,
  -- As the client: nothing at all for a creature it has no description of.
  creature = function(e) if e == 642 then return { name = "Sneed's Shredder", quest_items = { 7365 } } elseif e == 1729 then return { name = "Defias Evoker", quest_items = {} } end end,
}, { __index = function() return none end })
local camp = include("camp")
local MOB, BOSS = "f1300006c1000001", "f130000282000002"
local function body(guid, entry, d) return { guid = guid, entry = entry, dead = true, lootable = true, distance = d, x = d, y = 0, z = 0, hostile = true, health = 0, unit_flags = 0 } end
local function quest(have, extra)
  local q = { id = 2040, complete = false, failed = false, objectives = { { kind = "item", id = 7365, have = have, need = 1, done = have >= 1 } } }
  for k, v in pairs(extra or {}) do q[k] = v end
  return { q }
end
local function loot(free, quests, units)
  memory, opened = {}, nil
  local used = camp.loot({ tick = 1000, time = 250, in_combat = false, moving = false, free_slots = free, quests = quests, x = 0, y = 0, z = 0,
                           units = units or { body(MOB, 1729, 1), body(BOSS, 642, 3) } })
  return opened, used
end
expect(loot(2, quest(0)) == BOSS, "two places, the item wanted: the one that drops it", opened)
expect(loot(1, quest(0)) == BOSS, "one place: the same", opened)
local got, used = loot(2, quest(0), { body(MOB, 1729, 1), body("f130000001000003", 999, 1) })
expect(got == nil and used == false, "no such body near, one not described: none opened, the tick is free", tostring(got) .. " " .. tostring(used))
expect(loot(3, quest(0)) == MOB, "three places: the nearest, as before", opened)
expect(loot(2, quest(1)) == MOB, "the item held: as before", opened)
expect(loot(2, quest(0, { complete = true })) == MOB, "the quest done: as before", opened)
expect(loot(2, quest(0, { failed = true })) == MOB, "the quest failed: as before", opened)
expect(loot(2, { { id = 9, objectives = { { kind = "creature", id = 539, have = 0, need = 15, done = false } } } }) == MOB, "a quest that wants no item: as before", opened)
expect(loot(2, nil) == MOB, "no quests told: as before", opened)
expect(loot(0, quest(0)) == nil, "no place at all: nothing opened, as before", opened)
if bad > 0 then error("failed: " .. bad) end
