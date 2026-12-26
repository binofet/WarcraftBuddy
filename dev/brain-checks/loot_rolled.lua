-- A corpse with an item left under a group's roll is no sign of full bags (life.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Fexnus", log = function() end }, { __index = function() return function() end end })
local life = include("life")
local pack = {}
for i = 23, 38 do pack[#pack + 1] = { bag = 255, slot = i, entry = i, guid = "i" .. i, count = 1 } end
wb.items = function() return pack end
local function loot(id, party, free)
  memory.bags_full = nil
  life.loot({ tick = id * 10, map = 0, x = 0, y = 0, z = 0, level = 19, race = 3, class = 2, units = {}, objects = {}, items = pack, quests = {}, auras = {}, errands = {}, presses = {},
    party = party, free_slots = free, health = 1, max_health = 1, loot = { id = id, stage = "done", age = 1, guid = "c" .. id, left = 1, taken = 0 } })
  return memory.bags_full ~= nil
end
expect(not loot(1, { {}, {} }, 9), "in a group, nine slots free, one item left: not full")
expect(loot(2, { {}, {} }, 1), "in a group with one slot free: full")
expect(loot(3, {}, 9), "alone, the backpack packed and something left: full, whatever the count says (a quiver)")

-- More than 64 things held: obs.items ends at 64, and the mark must go all the same once something is sold.
do
  local all, first = {}, {}
  for i = 1, 66 do all[i] = pack[i] or { bag = 19, slot = i, entry = 100 + i, guid = "b" .. i, count = 1 } end
  local tick = 1000
  local function look(n, id)
    local held = {}
    for i = 1, n do held[i] = all[i] end
    first = {}
    for i = 1, math.min(n, 64) do first[i] = held[i] end
    wb.items = function() return held end
    tick = tick + 10
    life.loot({ tick = tick, map = 0, x = 0, y = 0, z = 0, level = 19, race = 3, class = 2, units = {}, objects = {}, items = first, quests = {}, auras = {}, errands = {}, presses = {},
      party = {}, free_slots = 9, health = 1, max_health = 1, loot = { id = id, stage = "done", age = 1, guid = "c" .. id, left = 1, taken = 0 } })
    return memory.bags_full ~= nil
  end
  memory.bags_full = nil
  expect(look(66, 20) and look(66, 20), "66 things held and one left behind: full, and stays so")
  expect(not look(65, 20), "one sold, 65 held: no longer full", memory.bags_full)
  memory.bags_full = 64                                     -- the mark as it was made before
  expect(look(66, 20) and not look(65, 20), "an old mark of 64 with 66 held goes too once one is sold", memory.bags_full)
end
if bad > 0 then error(bad .. " wrong") end
