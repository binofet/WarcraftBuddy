-- A raid's buffers say when what their group buffs use up runs low.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
memory = {}
local bags, said = {}, {}
wb = setmetatable({
  name = "Hoxmir",
  items = function() return bags end,
  log = function(s) said[#said + 1] = s end,
  auras = function() return {} end,
  spell = function() return nil end,
  spellbook = function() return {} end,
  spell_count = function() return 0 end,
  channeling = function() return nil end,
  roster = function() return { members = {} } end,
  use_item = function() return false end,
}, { __index = function() return function() end end })
local bad = false
local function expect(ok, what, got)
  if not ok then bad = true print("WRONG",  what, got) end
end
local buffs = include("raid/buffs")
local function look(tick, class, fighting)
  return { tick = tick, class = class, guid = "1", x = 0, y = 0, z = 0, health = 4000, max_health = 4000,
           in_combat = fighting or false, presses = {}, units = {}, items = {} }
end
local function run(from, to, class, fighting)
  said = {}
  for tick = from, to do buffs.run(look(tick, class, fighting)) end
  return #said
end

expect(run(1, 200, 2) == 1 and string.find(said[1], "Symbol of Kings 0", 1, true), "a paladin with none says so, once", said[1])
expect(run(201, 480, 2) == 1, "and again after a minute", #said)
memory = {}
bags = { { entry = 21177, count = 4 }, { entry = 21177, count = 5 } }
expect(run(1, 10, 2) == 1 and string.find(said[1], "Symbol of Kings 9", 1, true), "nine in two stacks are few", said[1])
memory = {}
bags = { { entry = 21177, count = 4 }, { entry = 21177, count = 100 } }
expect(run(1, 10, 2) == 0, "a hundred and four are not", said[1])
expect(run(11, 20, 5) == 1 and string.find(said[1], "Sacred Candle 0", 1, true), "a priest needs candles, not symbols", said[1])
memory = {}
expect(run(1, 10, 1) == 0, "a warrior needs none", said[1])
expect(run(11, 20, 8, true) == 0, "nothing in a fight", said[1])
expect(run(21, 30, 8) == 1, "after it", #said)
assert(not bad, "raid_reagents failed")
