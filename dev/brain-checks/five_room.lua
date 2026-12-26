-- Room for what is rolled for in a dungeon five's full bags (room.lua, M.five):
-- old conjured water and cheap grey things go, a roll is passed on only when no
-- slot is free. (Degzan, 2026-12-26: 319 rolls passed on, 63 Fresh Water in the bags.)
local bad = 0
local modules = { keep = { keep = function(_, item) return item.kept == true end }, wanted = { by_quests = function() return { [900] = true } end } }
function include(n) return modules[n] end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local gone, passed
local function drink(item) return item.water == true end
local function run(o)
  gone, passed = {}, {}
  memory = { rolls = o.due, rolls_later = o.later }
  local items = o.items
  local free = o.free or 0
  wb = { log = function() end, item = function() return { sell_price = o.offered or 1000 } end,
    destroy = function(g) gone[#gone + 1] = g free = free + 1 for i = #items, 1, -1 do if items[i].guid == g then table.remove(items, i) end end end }
  local room = assert(loadfile(BRAINS .. "/dungeon/room.lua"))()
  for t = 1, o.ticks or 40 do
    if not room.five then return end
    room.five({ tick = t, level = 36, free_slots = free, in_combat = o.fight or false, dead = false, ghost = false }, items, drink, 30, function(r) passed[#passed + 1] = r.item end)
  end
end
local function water(guid, rank, count, more)
  local w = { guid = guid, entry = rank, water = true, required_level = rank, count = count, sell_price = 0, quality = 1 }
  for k, v in pairs(more or {}) do w[k] = v end
  return w
end
local function bags() return { water("fresh", 5, 20), water("fresh3", 5, 3), water("spring", 15, 20), water("pure", 25, 35), water("nectar", 35, 20, { sell_price = 50 }) } end
local function list() return table.concat(gone, " ") .. " / passed " .. table.concat(passed, " ") end
run({ later = { { item = 1 } }, items = bags() })
expect(list() == "fresh3 / passed ", "one waits, no slot: the smallest stack of the oldest water, and no more", list())
run({ later = { { item = 1 }, { item = 2 }, { item = 3 }, { item = 4 } }, items = bags(), ticks = 80 })
expect(list() == "fresh3 fresh spring / passed ", "four wait: what is older than a run's worth of better; the best stay", list())
run({ later = { { item = 1 } }, items = { water("fresh", 5, 20), water("pure", 25, 10) } })
expect(list() == " / passed ", "too little of the better: the old water stays", list())
run({ later = { { item = 1 } }, items = { water("fresh", 5, 20), water("star", 45, 60) } })
expect(list() == " / passed ", "the better is above our level: the old water stays", list())
run({ later = { { item = 1 } }, items = { water("unknown", 5, 20, { sell_price = false }), water("bought", 5, 20, { sell_price = 6 }), water("pure", 25, 40) } })
expect(list() == " / passed ", "bought water, or water not yet described: stays", list())
run({ later = { { item = 1 } }, items = { { guid = "claw", entry = 5, quality = 0, sell_price = 45, count = 1 }, { guid = "dear", entry = 6, quality = 0, sell_price = 2000, count = 1 },
  { guid = "quest", entry = 900, quality = 0, sell_price = 1, count = 1 }, { guid = "kept", entry = 7, quality = 0, sell_price = 1, count = 1, kept = true }, { guid = "worn", entry = 8, quality = 0, sell_price = 1, count = 1, worn = true } } })
expect(list() == "claw / passed ", "a grey thing worth less than what is offered; not a dearer one, a quest's, a kept or a worn one", list())
run({ later = { { item = 1 } }, items = bags(), fight = true })
expect(list() == " / passed ", "in a fight: nothing thrown away", list())
run({ later = nil, items = bags() })
expect(list() == " / passed ", "nothing rolled for: nothing thrown away", list())
run({ due = { { item = 1 }, { item = 2 } }, items = {}, free = 1, ticks = 1 })
expect(list() == " / passed 2" and #memory.rolls == 1, "one slot, two due: one is rolled for, one passed on", list())
if bad > 0 then error("failed: " .. bad) end
