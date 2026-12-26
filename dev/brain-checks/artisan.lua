-- An artisan's free time (artisan.lua): off until switched on, opens only
-- nodes within its skill on safe ground, fights only what attacks it, and
-- leaves alone a kind of node that gave experience past the day's allowance.
local inc = {}
local fought = 0
inc.combat = { fight = function() fought = fought + 1 end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local moves, opened, said, bought, listed = {}, {}, {}, {}, 0
local items = { { entry = 2901, guid = "pick" } }
local xp, skill, highest, confirmed, spawns = 0, nil, 40, {}, {}
local none = function() end
wb = setmetatable({
  log = function(t) said[#said + 1] = t end,
  move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } return true, 1 end,
  use_object = function(g) opened[#opened + 1] = g return true, 2 end,
  xp = function() return xp, 1000 end,
  skills = function() return skill and { { id = 186, name = "Mining", category = 11, value = skill, max = 225 } } or {} end,
  ground_levels = function() return highest - 2, highest end,
  object = function(entry) return confirmed[entry] end,
  object_spawns = function(entry) return spawns[entry] or {} end,
  sellers = function(item) return item == 2901 and { { entry = 3000, x = 50, y = 50, z = 0, distance = 70 } } or {} end,
  vendor = function(g) listed = listed + 1 return true, 3 end,
  vendor_items = function() return listed > 0 and { npc = "vendor", items = { { entry = 2901, price = 81, stack = 1, available = 0 } } } or nil end,
  buy = function(entry, n) bought[#bought + 1] = entry return true, 4 end,
  approach = function() return true, 5 end,
}, { __index = function() return none end })
memory = {}
local artisan = include("artisan")

local tick = 0
local function obs(objects, extra)
  tick = tick + 1
  local o = { tick = tick, time = 1000 + tick / 4, guid = "0000000000000001", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0,
              free_slots = 10, objects = objects or {}, units = {}, party = {}, items = items, money = 50000 }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function vein(name, d, guid) return { guid = guid or "f1100000000000aa", name = name, entry = 1, ready = true, type = 3, x = d, y = 0, z = 0, distance = d } end

-- Off: nothing at all.
expect(artisan.step(obs({ vein("Copper Vein", 20) })) == false and #moves == 0, "off by default: nothing done", #moves)

-- On, without a gathering profession: stands by.
expect(artisan.input("artisan on") and artisan.input("something else") == false, "its own inputs only", "")
expect(artisan.step(obs({ vein("Copper Vein", 20) })) == false, "no gathering profession: nothing to do", "")

-- Mining 100: walks to a copper vein, opens it once, holds while it is worked.
skill = 100
expect(artisan.step(obs({ vein("Copper Vein", 20) })) == true and #moves == 1, "walks to a copper vein in sight", #moves)
artisan.step(obs({ vein("Copper Vein", 3) }))
expect(#opened == 1, "opens it within reach", #opened)
for _ = 1, 10 do artisan.step(obs({ vein("Copper Vein", 3) }, { loot = { stage = "taking", age = 1 } })) end
expect(#opened == 1, "and does not open it again while it is worked", #opened)
said = {}
artisan.step(obs({}, { loot = { stage = "done", age = 1, taken = 2, left = 0 }, errands = { { id = 2, kind = "use_object", stage = "done" } } }))
local told = said[#said] or ""
expect(string.find(told, "node Copper Vein: errand 2 done, loot done taken=2 left=0", 1, true) ~= nil, "each node's outcome is logged: errand and loot", told)

-- Two in sight: the one set out for is kept when the other becomes the nearer on the way, and the way is asked for once.
moves = {}
memory.artisan.tried["f1100000000000aa"] = nil
local A, B = "f1100000000000a1", "f1100000000000b1"
artisan.step(obs({ vein("Copper Vein", 40, A), vein("Copper Vein", 50, B) }))
artisan.step(obs({ vein("Copper Vein", 45, A), vein("Copper Vein", 44, B) }, { moving = true }))
artisan.step(obs({ vein("Copper Vein", 46, A), vein("Copper Vein", 43, B) }, { moving = true }))
expect(#moves == 1 and moves[1].x == 40, "two veins: the first is kept, its way asked for once", #moves)
for _ = 1, 3 do artisan.step(obs({ vein("Copper Vein", 46, A), vein("Copper Vein", 43, B) })) end
expect(#moves == 2 and moves[2].x == 46, "standing still, the way to the same one is asked for again", #moves)
artisan.step(obs({ vein("Copper Vein", 43, B) }, { moving = true }))
expect(#moves == 3 and moves[3].x == 43, "the first gone: the other", #moves)
-- One the way does not lead to is not stood before for good.
moves = {}
for _ = 1, 260 do artisan.step(obs({ vein("Copper Vein", 43, B) })) end
expect(memory.artisan.tried[B] and #moves > 20 and #moves < 130, "no way to it for a minute: left alone, and the way not asked for every tick", #moves)
memory.artisan.tried[B] = nil
-- The way leads round, out of its sight: it is gone on to.
artisan.step(obs({ vein("Copper Vein", 79, B) }))
artisan.step(obs({}, { moving = true }))
expect(memory.artisan.place and memory.artisan.place.x == 79, "out of sight on the way round: gone on to all the same", memory.artisan.place and memory.artisan.place.x)
memory.artisan.node, memory.artisan.way, memory.artisan.place = nil, nil, nil

-- Beyond our skill: left alone.
moves = {}
memory.artisan.tried["f1100000000000aa"] = nil
skill = 50
artisan.step(obs({ vein("Tin Vein", 20, "f1100000000000bb") }))
expect(#moves == 0, "a tin vein (65) is beyond a skill of 50", #moves)
skill = 100
moves = {}
artisan.step(obs({ vein("Mithril Deposit", 20, "f1100000000000cc") }))
expect(#moves == 0, "a mithril deposit is beyond a skill of 100", #moves)

-- Unsafe ground: left alone.
highest = 54
artisan.step(obs({ vein("Copper Vein", 20, "f1100000000000dd") }))
expect(#moves == 0, "a node among creatures of 54 is not for a 56", #moves)
highest = 40

-- Experience: a copper vein that gave some is left alone at an allowance of 0; a tin vein is not.
opened = {}
artisan.step(obs({ vein("Copper Vein", 3, "f1100000000000ee") }))
xp = 50
for _ = 1, 3 do artisan.step(obs({}, { loot = { stage = "done", age = 1 } })) end
expect(#opened == 1, "opened a second copper vein", #opened)
artisan.step(obs({ vein("Copper Vein", 3, "f1100000000000ff") }))
expect(#opened == 1, "a kind that gave experience is left alone past the allowance", #opened)
artisan.step(obs({ vein("Tin Vein", 3, "f110000000000011") }))
expect(#opened == 2, "another kind is still gathered", #opened)
for _ = 1, 3 do artisan.step(obs({}, { loot = { stage = "done", age = 1 } })) end
artisan.input("artisan xp 10")
artisan.step(obs({ vein("Copper Vein", 3, "f110000000000022") }))
expect(#opened == 3, "with an allowance of 10% a day it gathers that kind again", #opened)
for _ = 1, 3 do artisan.step(obs({}, { loot = { stage = "done", age = 1 } })) end
artisan.input("artisan xp 0")

-- Attacked: fights it.
local f0 = fought
artisan.step(obs({}), { { guid = "x", target = "0000000000000001" } })
expect(fought == f0 + 1, "whatever is on it is fought", fought)

-- Routes: only to places of kinds the server confirmed by name; a place reached is not walked to again for a while.
memory.artisan.gain = {}
moves = {}
spawns[1731] = { { x = 200, y = 0, z = 0 }, { x = 300, y = 0, z = 0 } }
artisan.step(obs({}))
expect(#moves == 0, "an entry not confirmed by the server is not walked to", #moves)
confirmed[1731] = { name = "Copper Vein" }
memory.artisan.looked = nil                   -- having found nothing, it looks again only after two seconds
artisan.step(obs({}))
expect(#moves == 1 and moves[1].x == 200, "walks to the nearest place copper grows", moves[1] and moves[1].x)
artisan.step(obs({}, { x = 190 }))
artisan.step(obs({}, { x = 190 }))
expect(moves[#moves].x == 300, "and from there to the next", moves[#moves].x)

-- Never farther than 3000 yd from where free time began.
moves = {}
memory.artisan.visited, memory.artisan.place = {}, nil
memory.artisan.asked = nil                    -- a fresh start of free time, here at 0
spawns[1731] = { { x = 3050, y = 0, z = 0 }, { x = 2900, y = 0, z = 0 } }
memory.artisan.looked = nil
artisan.step(obs({}))
expect(#moves == 1 and moves[1].x == 2900, "a place 3050 yd from where free time began is too far", moves[1] and moves[1].x)

-- Invited while far away: back to where free time began, then done.
moves = {}
expect(artisan.back(obs({}, { x = 400 })) == true and moves[1].x == 0, "back: walks to where free time began", moves[1] and moves[1].x)
expect(artisan.back(obs({}, { x = 10 })) == false, "and stops there", "")
expect(artisan.back(obs({}, { x = 400 })) == false, "the place is forgotten once reached", "")
expect(artisan.back(obs({}, { map = 1 })) == false, "nothing to do on another map", "")

-- Bags nearly full: the stretch ends.
moves = {}
expect(artisan.step(obs({ vein("Copper Vein", 20, "f110000000000033") }, { free_slots = 1 })) == false and #moves == 0,
       "bags full: gathering ends", #moves)

-- Mining with no pick: off to the nearest seller, its wares listed, one pick bought; then mining again.
items = {}
memory.artisan.tried, memory.artisan.place, moves = {}, nil, {}
-- (Errands are thought of every five seconds.)
for _ = 1, 20 do if #moves == 0 then artisan.step(obs({ vein("Copper Vein", 3, "f110000000000055") })) end end
expect(#opened == 3 and #moves == 1 and moves[1].x == 50, "no pick: no ore, but off to the vendor that sells one", #moves)
local seller = { entry = 3000, guid = "vendor", distance = 4 }
artisan.step(obs({}, { units = { seller } }))
expect(listed == 1, "at the vendor: its wares asked for", listed)
artisan.step(obs({}, { units = { seller } }))
expect(#bought == 1 and bought[1] == 2901, "and one mining pick bought", #bought)
for _ = 1, 5 do artisan.step(obs({}, { units = { seller } })) end
expect(#bought == 1, "only one", #bought)
items = { { entry = 2901, guid = "pick" } }
artisan.step(obs({ vein("Copper Vein", 3, "f110000000000066") }))
expect(#opened == 4, "with the pick in the bags, ore again", #opened)

-- No seller anywhere: mining is left alone, herbs would not be.
for _ = 1, 3 do artisan.step(obs({}, { loot = { stage = "done", age = 1 } })) end
items = {}
memory.artisan.pick = nil
local real_sellers = wb.sellers
wb.sellers = function() return {} end
moves = {}
expect(artisan.step(obs({ vein("Copper Vein", 3, "f110000000000077") })) == false and #opened == 4,
       "no pick and no seller: no ore", #opened)
wb.sellers = real_sellers
items = { { entry = 2901, guid = "pick" } }
memory.artisan.pick = nil

-- The report names the professions with their values.
said = {}
artisan.input("artisan report")
expect(string.find(said[#said] or "", "artisan: skills Mining 100/225", 1, true) ~= nil, "the report gives the professions", said[#said])

-- Off again: nothing.
artisan.input("artisan off")
moves = {}
expect(artisan.step(obs({ vein("Copper Vein", 20, "f110000000000044") })) == false and #moves == 0, "off: nothing done", #moves)

if bad > 0 then error(bad .. " wrong") end
