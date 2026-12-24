-- Cloth and hides (artisan_hunt.lua): only grey creatures, never somebody's
-- or a farmer; looted and skinned; and what the cloth is for: bolts and bags,
-- the recipe learned and the knife bought with its own money.
local inc, fought = {}, {}
inc.combat = { fight = function(_, u) fought[#fought + 1] = u.guid end, upkeep = function() return false end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local bag, skills, recipes, said, looted, moves, casts, learned, bought = {}, {}, {}, {}, {}, {}, {}, {}, {}
local highest = 12
local KIND = { [1236] = { type = 7, rank = 0 }, [525] = { type = 1, rank = 0 }, [99] = { type = 7, rank = 1 }, [11] = { type = 7, rank = 0, subname = "Tailoring Trainer" } }
local lessons, shown
wb = setmetatable({
  name = "Sewer", log = function(t) said[#said + 1] = t end, items = function() return bag end, skills = function() return skills end,
  recipes = function() return recipes end, creature = function(e) return KIND[e] end, xp = function() return 0, 1000 end,
  ground_levels = function() return highest, highest end, friendly = function() return false end,
  item_sources = function(i) return i == 2589 and { { kind = "creature", entry = 1236, chance = 50 } } or i == 2672 and { { kind = "creature", entry = 525, chance = 80 } } or {} end,
  spawns = function(e) return e == 1236 and { { x = 500, y = 0, z = 0 } } or e == 525 and { { x = -400, y = 0, z = 0 } } or {} end,
  spell = function(id) return ({ [3757] = { name = "Woolen Bag" }, [2964] = { name = "Bolt of Woolen Cloth" } })[id] end,
  loot = function(g) looted[#looted + 1] = g end, move_to = function(x, y) moves[#moves + 1] = x return true end,
  cast = function(id) casts[#casts + 1] = id return true end,
  services = function(f) return f == 0x40 and { { entry = 11, x = 3, y = 0, z = 0 } } or {} end,
  sellers = function(i) return i == 7005 and { { entry = 12, x = 3, y = 0, z = 0 } } or {} end,
  trainer = function(g) lessons = { npc = g, spells = { { spell = 3758, name = "Woolen Bag", state = "available", cost = 200 }, { spell = 5, name = "Red Shirt", state = "available", cost = 5 } } } end,
  trainer_spells = function() return lessons end, learn = function(id) learned[#learned + 1] = id end,
  vendor = function(g) shown = { npc = g, items = { { entry = 7005, price = 82, stack = 1, available = 0 } } } end,
  vendor_items = function() return shown end, buy = function(e, n) bought[#bought + 1] = e end,
}, { __index = function() return none end })
memory = {}
local hunt, work = include("artisan_hunt"), include("artisan_work")

-- The grey line of 3.3.5.
expect(hunt.grey(56) == 44 and hunt.grey(60) == 51 and hunt.grey(39) == 31 and hunt.grey(5) == 0, "the grey line", hunt.grey(56))

local tick, went = 0, nil
local s = { made = {}, failed = {}, later = {}, stat = {} }
local function go(_, p) went = p return "going" end
local function look(units, extra)
  tick = tick + 1
  local o = { tick = tick, time = tick / 4, guid = "me", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30, health = 100, max_health = 100,
              power = 100, max_power = 100, power_type = 0, units = units or {}, presses = {}, money = 250000 }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function step(units, extra) fought, went = {}, nil return hunt.step(look(units, extra), s, go) end
local function unit(t)
  local u = { guid = "k", entry = 1236, name = "Kobold", level = 6, distance = 20, x = 20, y = 0, z = 0, hostile = true, npc_flags = 0, dynamic_flags = 0, unit_flags = 0 }
  for k, v in pairs(t or {}) do u[k] = v end
  return u
end

expect(step({ unit() }) == false, "no tailoring, no skinning: nothing to hunt for", #fought)
skills = { { id = 197, value = 150, max = 225 } }
step({ unit() })
expect(fought[1] == "k", "a tailor kills a grey kobold", #fought)
for what, t in pairs({ ["one that still gives experience"] = { level = 45 }, ["an elite"] = { entry = 99 }, ["a farmer"] = { hostile = false },
                       ["one somebody else is fighting"] = { dynamic_flags = 4 }, ["a vendor"] = { npc_flags = 128 }, ["a beast"] = { entry = 525 } }) do
  s.hunt = nil
  step({ unit(t) })
  expect(#fought == 0, "not " .. what, fought[1])
end
s.hunt = nil
step({ unit(), { guid = "p", is_player = true, distance = 30, x = 30, y = 0, z = 0 } })
expect(#fought == 0, "nor one with another player beside it", fought[1])
s.hunt = nil
step()
expect(went and went.x == 500, "with none in sight, to where they stand", went and went.x)
s.hunt, highest = nil, 50
expect(step() == false, "but not onto ground that gives experience", went)
highest = 12

-- Killed: looted, counted, and no word of experience.
s.hunt = nil
step({ unit() })
step({ unit({ dead = true, lootable = true, distance = 3 }) })
expect(looted[1] == "k" and s.stat.kills == 1, "the dead one is looted and counted", s.stat.kills)
expect(not string.find(table.concat(said, "\n"), "of a level", 1, true), "no experience came of it", said[#said])

-- A skinner needs its knife, and takes no hide beyond its skill.
skills, s.hunt = { { id = 393, value = 75, max = 150 } }, nil
expect(step({ unit({ entry = 525, hostile = false }) }) == false, "no knife, no hunting", #fought)
bag = { { guid = "kn", entry = 7005, count = 1 } }
step({ unit({ entry = 525, hostile = false, level = 10 }) })
expect(fought[1] == "k", "with one, a wolf", #fought)
s.hunt = nil
step({ unit({ entry = 525, hostile = false, level = 25 }) })
expect(#fought == 0, "not one its skill cannot skin", #fought)
bag = {}

-- The errands: a knife; the lesson, and only what is wanted.
local function town(n, entry) for _ = 1, n do work.town(look({ { guid = "n", entry = entry, distance = 3, x = 3, y = 0, z = 0 } }), s) end end
tick = 19
town(3, 12)
expect(bought[1] == 7005, "a skinning knife is bought", bought[1])
s.job, skills, tick = nil, { { id = 197, value = 150, max = 225 } }, 39
town(30, 11)
expect(#learned == 1 and learned[1] == 3758, "the bag is learned, not the shirt", learned[1])

-- Wool to bolts to bags.
s.job = nil
recipes = { { spell = 2964, name = "Bolt of Woolen Cloth", makes = 2997, reagents = { { item = 2592, count = 3 } } },
            { spell = 3757, name = "Woolen Bag", makes = 4240, reagents = { { item = 2997, count = 3 }, { item = 2321, count = 1 } } } }
bag, casts = { { guid = "w", entry = 2592, count = 20 }, { guid = "t", entry = 2321, count = 7 }, { guid = "b", entry = 2997, count = 2 } }, {}
work.craft(look(), s)
expect(casts[1] == 2964, "short of bolts, a bolt is made first", casts[1])
bag[3].count, s.brew, s.crafted_at = 3, nil, nil
s.failed = {}
bag[1].count = 0
work.craft(look(), s)
expect(casts[2] == 3757, "with the bolts, the bag", casts[2])

-- One whose mail was opened by mistake: the gold is not spent on lessons or a knife, and nothing is sold.
work.MAILED.sewer = { copper = 249950 }
s.job, s.later, recipes, bag, learned, bought = nil, {}, {}, { { guid = "g", entry = 1, quality = 0, sell_price = 5, count = 1 } }, {}, {}
skills = { { id = 197, value = 150, max = 225 }, { id = 393, value = 75, max = 150 } }
for _ = 1, 40 do work.town(look({ { guid = "n", entry = 11, distance = 3, x = 3, y = 0, z = 0 }, { guid = "v", entry = 12, distance = 3, x = 3, y = 0, z = 0 } }, { free_slots = 3 }), s) end
expect(#learned == 0 and #bought == 0 and not s.job, "mailed gold buys no lesson and no knife, and nothing is sold", s.job and s.job.kind)
work.MAILED.sewer = nil

if bad > 0 then error(bad .. " wrong") end
