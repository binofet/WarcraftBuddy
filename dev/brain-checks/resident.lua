-- A resident wakes beside the brawl field, its hearthstone set to its race's
-- first inn. It takes the nearest friendly inn as its town, walks there, binds
-- once the innkeeper is in reach, and does not ask again once home has moved.
-- world/resident.lua against a stand-in for the harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local INN = { entry = 2352, x = -857, y = -570, z = 11 }
local home = { 0, -8867, 673, 97 }                    -- Stormwind's inn.
local binds, moves, flags = {}, {}, 0
local none = function() end
wb = setmetatable({
  name = "Sordan",
  services = function(flags) if flags == 0x10000 then return { { entry = INN.entry, x = INN.x, y = INN.y, z = INN.z, distance = 450 } } end return {} end,
  creature = function() return { name = "Innkeeper Anderson" } end,
  home = function() return home[1], home[2], home[3], home[4], 1 end,
  bind = function(guid) binds[#binds + 1] = guid return true end,
  move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } return true end,
  path = function(x, y, z) return { length = 450, points = { { x, y, z } }, partial = false } end,
  set_pvp = function() flags = flags + 1 end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  sellers = function() return {} end, spawns = function() return {} end, cooldown = function() return 0 end,
  xp = function() return 0, 100 end, quest_givers = function() return {} end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/world/resident.lua"))()

local function at(tick, x, y, units, errands)
  return { tick = tick, time = tick / 4, guid = "0000000000000169", map = 0, x = x, y = y, z = 50, facing = 0, race = 1,
           health = 834, max_health = 834, power = 0, max_power = 100, power_type = 1, level = 30, class = 1,
           money = 0, free_slots = 12, items = {}, units = units or {}, party = {}, errands = errands or {}, presses = {},
           auras = {}, quests = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end

-- Far from the inn: it sets off toward it, and raises the PvP flag.
for tick = 1, 12 do decide(at(tick, -436, -690)) end
local last = moves[#moves]
expect(last ~= nil, "a resident far from its inn walks", "no move")
expect(flags >= 1, "and raises its PvP flag", flags)
expect(#binds == 0, "and binds nothing yet", #binds)
expect(memory.resident.inn and memory.resident.inn.entry == INN.entry, "its town is the nearest friendly inn",
       memory.resident.inn and memory.resident.inn.entry)

-- Beside the innkeeper: it binds, once, while the answer is awaited.
local keeper = { guid = "f130000930000aa1", entry = INN.entry, x = INN.x + 2, y = INN.y, z = INN.z, distance = 2.5,
                 dead = false, is_player = false, hostile = false, health = 100, max_health = 100, level = 30, npc_flags = 0x10000,
                 unit_flags = 0, bearing = 0 }
for tick = 13, 30 do decide(at(tick, INN.x, INN.y, { keeper })) end
expect(#binds == 1 and binds[1] == keeper.guid, "beside the innkeeper it binds there once", #binds)

-- Bound: home is the inn; it never asks again.
home = { 0, INN.x + 1, INN.y + 1, INN.z }
for tick = 31, 200 do decide(at(tick, INN.x, INN.y, { keeper }, { { id = 5, kind = "bind", stage = "done", code = 0, age = 1 } })) end
expect(#binds == 1, "once home is the inn it binds no more", #binds)
expect(memory.resident.bound == true, "and knows it is bound", memory.resident.bound)

if bad > 0 then error(bad .. " wrong") end
