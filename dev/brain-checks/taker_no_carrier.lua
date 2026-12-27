-- "Bring 12 Essential Artificials to Klockmort Spannerspan": the one the text names takes the quest, it does not carry
-- what is wanted. Two such quests were walked and flown between without end (world/quest.lua, guess).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
local texts = { [288] = "Buy First Mate Fitzsimmons a Flagon of Mead.", [2924] = "Bring 12 Essential Artificials to Klockmort Spannerspan in Ironforge.",
                [40] = "Bring 5 Gnoll Paws to Marshal Dughan." }
local names = { [2594] = "Flagon of Mead", [9278] = "Essential Artificial", [725] = "Gnoll Paw" }
local stands = { [1239] = { x = -3792, y = -840, z = 10 }, [6169] = { x = -4812, y = -1251, z = 502 }, [97] = { x = -4000, y = -900, z = 10 } }
wb = setmetatable({ name = "Jixgor", log = function() end,
  quest = function(id) return { level = 27, objectives = texts[id] } end,
  item_name = function(id) return names[id] end,
  creature = function() return { quest_items = {} } end,
  quest_poi = function() return {} end,
  spawns = function(e) return stands[e] and { stands[e] } or {} end,
  quest_givers = function(id)
    if id == 288 then return { { kind = "creature", entry = 1239, ender = false }, { kind = "creature", entry = 1239, ender = true } } end
    if id == 2924 then return { { kind = "creature", entry = 6169, ender = true } } end
    return {}
  end },
  { __index = function() return function() end end })
local quest = include("quest")
local function goal(tick, id, item)
  local o = { tick = tick, map = 0, x = -4300, y = -1000, z = 0, level = 29, moving = false, units = {}, objects = {}, party = {}, items = {},
              quests = { { id = id, objectives = { { kind = "item", id = item, have = 0, need = 12, done = false } } } } }
  memory.quest.goal = nil
  quest.round(o, function() return "going" end)
  return memory.quest.goal
end
quest.round({ tick = 1, map = 0, x = 0, y = 0, z = 0, level = 29, units = {}, objects = {}, party = {}, items = {}, quests = {} }, function() return "going" end)
memory.quest.spots = { [1239] = { name = "First Mate Fitzsimmons", { map = 0, x = -3792, y = -840, z = 10 } },
                       [6169] = { name = "Klockmort Spannerspan", { map = 0, x = -4812, y = -1251, z = 502 } },
                       [97] = { name = "Riverpaw Gnoll", { map = 0, x = -4000, y = -900, z = 10 } } }
local a, b, c = goal(10, 288, 2594), goal(20, 2924, 9278), goal(30, 40, 725)
expect(a == nil, "unfinished: not to the giver who also takes it", a and a.x)
expect(b == nil, "unfinished: not to the taker the text names", b and b.x)
expect(c and c.x == -4000, "a creature the text or the item names is still gone to", c and c.x)
if bad > 0 then error(bad .. " wrong") end
