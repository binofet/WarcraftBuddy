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
bags = { { entry = 5140, count = 20 } }
expect(run(1, 10, 4) == 0, "a rogue with twenty Flash Powder says nothing", said[1])
memory, bags = {}, {}
expect(run(1, 10, 4) == 1 and string.find(said[1], "Flash Powder 0", 1, true), "a rogue without says so", said[1])
memory = {}
expect(run(11, 20, 8, true) == 0, "nothing in a fight", said[1])
expect(run(21, 30, 8) == 1, "after it", #said)
-- A hunter: only what fits the weapon counts.
do
  local facts = { [1] = { class = 2, subclass = 3 }, [2] = { class = 2, subclass = 2 },      -- a gun, a bow
                  [11] = { class = 6, subclass = 3, required_level = 40 }, [12] = { class = 6, subclass = 2, required_level = 40 } }
  wb.item = function(id) return facts[id] end
  local function low(weapon, bullets, arrows)
    local o = look(1, 3)
    o.level = 60
    bags = { { entry = weapon, worn = true, slot = 17 }, { entry = 11, count = bullets }, { entry = 12, count = arrows } }
    o.items = bags
    local name, n = buffs.low(o)
    return name and name .. " " .. n or "enough"
  end
  expect(low(1, 0, 800) == "bullets 0", "arrows are nothing to a gun", low(1, 0, 800))
  expect(low(1, 1600, 0) == "enough", "bullets are", low(1, 1600, 0))
  expect(low(2, 800, 399) == "arrows 399", "nor bullets to a bow", low(2, 800, 399))
  expect(low(2, 0, 400) == "enough", "four hundred will do", low(2, 0, 400))
  -- Asked for aloud while there are some, once, and again only after there were enough.
  local few, was = {}, buffs.few
  buffs.few = function(name, n) few[#few + 1] = name .. " " .. n end
  local tick = 100000
  local function count(n)
    local o = look(1, 3)
    tick = tick + 300
    o.level, o.tick = 60, tick
    bags = { { entry = 1, worn = true, slot = 17 }, { entry = 11, count = n } }
    o.items = bags
    buffs.run(o)
  end
  memory = {}
  count(900) expect(#few == 0, "with nine hundred nobody asks", few[1])
  count(392) expect(#few == 1 and few[1] == "bullets 392", "below four hundred it is said aloud", few[1])
  count(300) expect(#few == 1, "and not again and again", #few)
  count(3000) count(390) expect(#few == 2, "after a new supply, once more", #few)
  buffs.few = was
end
-- Everybody else asks aloud too: at half of the last filling, once, and once more after the next.
do
  local few, was, tick = {}, buffs.few, 200000
  buffs.few = function(name, n) few[#few + 1] = name .. " " .. n end
  local function count(n)
    tick = tick + 300
    bags = { { entry = 21177, count = n } }
    buffs.run(look(tick, 2))
  end
  memory = {}
  count(200) count(101) expect(#few == 0, "above half nobody asks", few[1])
  count(98) expect(#few == 1 and few[1] == "Symbol of Kings 98", "at half of the filling it is said aloud", few[1])
  count(60) count(9) expect(#few == 1, "and not again and again", #few)
  count(200) expect(#few == 1, "filled up, nobody asks", #few)
  count(90) expect(#few == 2, "half gone once more, said once more", #few)
  memory = {}
  count(9) expect(#few == 3, "nine from the start are few", #few)
  memory = {}
  count(0) expect(#few == 3, "of nothing it is the other call that speaks", #few)
  buffs.few = was
end
assert(not bad, "raid_reagents failed")
