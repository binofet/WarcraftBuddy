-- Loot handed on: the one who has it asks, puts it in once and accepts; the one
-- who gets it accepts only after the other. In a fight nothing of the kind.
memory = {}
local did, state, last
local logs = {}
wb = setmetatable({ log = function(s) logs[#logs + 1] = s end, trade = function() return state end, trade_last = function() return last end },
  { __index = function(_, k) return function(...) did[#did + 1] = k return true end end })
if not include then function include(name) return assert(loadfile(BRAINS .. "/" .. name .. ".lua"))() end end
local gift = assert(loadfile(BRAINS .. "/raid/gift.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local group = { maldan = "m", vensyn = "v" }
local function step(tick, dist, fight)
  did = {}
  local used = gift.run({ tick = tick, in_combat = fight or false, units = { { guid = "m", distance = dist or 4 } } }, group)
  return table.concat(did, ","), used
end
expect(gift.order("give 19871 Maldan"), "an order")
expect(not gift.order("dance"), "no order")
expect(step(1, 4, true) == "", "in a fight nothing", step(2, 4, true))
expect(step(3, 20) == "approach", "over to them first", step(4, 20))
expect(step(5) == "trade_ask", "asked", step(6))
expect(step(7) == "", "once")
state = { with = "m", stage = "open" }
expect(step(8) == "trade_put", "put in", "")
expect(step(9) == "", "once", "")
expect(step(16) == "trade_accept", "and accepted", "")
state, last = nil, "complete"
step(17)
expect(memory.gift == nil and logs[#logs] == "GIFT of item 19871 to maldan: done", "done, and said", logs[#logs])
gift.order("take Vensyn")
last = nil
state = { with = "v", stage = "asked" }
expect(step(20) == "trade_agree", "agrees", "")
state = { with = "v", stage = "open" }
expect(step(21) == "", "waits for the other", "")
state.they_accepted = true
expect(step(22) == "trade_accept", "then accepts", "")
state = { with = "x", stage = "asked" }
expect(step(23) == "", "nobody else's trade", "")
state = nil
step(400)
expect(memory.gift == nil and string.find(logs[#logs], "given up"), "given up after a while", logs[#logs])
-- Up to six pieces in one trade, one a tick, and accepted once they all lie there.
memory, last = {}, nil
expect(gift.order("give 11 12 12 13 14 15 16 Maldan") and memory.gift.entry == 11 and #memory.gift.more == 5, "six at the most", memory.gift and #(memory.gift.more or {}))
gift.order("give 11 12 12 Maldan")
state = { with = "m", stage = "open" }
expect(step(500) == "trade_put" and step(501) == "trade_put" and step(502) == "trade_put", "one a tick")
expect(step(503) == "" and step(508) == "", "no more, and not accepted at once")
expect(step(509) == "trade_accept", "then accepted")
state, last = nil, "complete"
step(511)
expect(memory.gift == nil and logs[#logs] == "GIFT of item 11 to maldan: done", "done", logs[#logs])
-- A body with no way to it is left after six seconds, not stood over.
memory = {}
function include(n) return assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
local camp = assert(loadfile(BRAINS .. "/dungeon/camp.lua"))()
local function stood(moving)
  memory = {}
  local n = 0
  for tick = 1, 100 do
    did = {}
    local body = { guid = "b", lootable = true, dead = true, distance = 20, x = 0, y = 0, z = 0 }
    if camp.loot({ tick = tick, guid = "me", in_combat = false, free_slots = 9, moving = moving and tick % 5 ~= 0, units = { body }, x = 0, y = 0, z = 0 }) then n = n + 1 end
  end
  return n
end
expect(stood(false) > 20 and stood(false) < 32, "a body out of reach: six seconds", stood(false))
expect(stood(true) == 100, "one we walk to: as long as it takes", stood(true))
-- Junk: grey things and wolf meat go; white, green, worn and unknown stay.
memory = {}
expect(gift.order("junk") and memory.junk, "the word for it")
local gone, held = {}, { { entry = 1, guid = "grey" }, { entry = 2, guid = "white" }, { entry = 3, guid = "blue" },
  { entry = 1, guid = "worn", worn = true }, { entry = 9, guid = "unknown" }, { entry = 12203, guid = "meat" } }
wb.item = function(e) return ({ [1] = { quality = 0 }, [2] = { quality = 1 }, [3] = { quality = 3 }, [12203] = { quality = 1 } })[e] end
wb.destroy = function(g) gone[#gone + 1] = g for i, v in ipairs(held) do if v.guid == g then table.remove(held, i) break end end return true end
for _ = 1, 9 do if memory.junk then gift.junk(held) end end
expect(table.concat(gone, " ") == "grey meat" and not memory.junk, "grey and meat, and nothing else", table.concat(gone, " "))
-- Grey, and what a rogue's Vanish takes: it stays.
memory, gone = {}, {}
held = { { entry = 5140, guid = "flash" }, { entry = 1, guid = "grey" } }
wb.item = function(e) return (e == 5140 or e == 1) and { quality = 0 } or nil end
gift.order("junk")
for _ = 1, 5 do if memory.junk then gift.junk(held) end end
expect(table.concat(gone, " ") == "grey" and not memory.junk, "a grey reagent stays", table.concat(gone, " "))
wb.item = function(e) return ({ [1] = { quality = 0 }, [3] = { quality = 3 }, [12203] = { quality = 1 } })[e] end
-- Nearly full: grey only, and not again at once. A copy goes only while another stays.
memory = {}
gift.full({ tick = 100, free_slots = 5 })
expect(not memory.junk, "five free: nothing")
gift.full({ tick = 100, free_slots = 4 })
expect(memory.junk == "grey", "four: the grey", memory.junk)
held = { { entry = 12203, guid = "meat" }, { entry = 3, guid = "a1" }, { entry = 3, guid = "b2" }, { entry = 3, guid = "c3", worn = true } }
gone = {}
gift.junk(held)
expect(#gone == 0 and not memory.junk, "by itself no meat", #gone)
gift.full({ tick = 200, free_slots = 1 })
expect(not memory.junk, "not again at once")
gift.order("drop 3 c3") gift.order("drop 3 a1") gift.order("drop 3 b2") gift.order("drop 1 b2")
for _ = 1, 4 do gift.drop(held) end
expect(table.concat(gone, " ") == "a1" and not memory.drops, "one copy goes, the last and the worn stay", table.concat(gone, " "))
-- Fewer than six places free: need stays possible, greed does not; with six nothing changes.
memory = { rolls = { { item = 16826, mask = 7 }, { item = 16861, mask = 15 }, { item = 5, mask = 3 } } }
local function masks() local t = {} for i, r in ipairs(memory.rolls) do t[i] = r.mask end return table.concat(t, " ") end
gift.spare({ free_slots = 6 })
expect(masks() == "7 15 3", "six free: as offered", masks())
gift.spare({})
expect(masks() == "7 15 3", "places not known: as offered", masks())
gift.spare({ free_slots = 5 }) gift.spare({ free_slots = 5 })
expect(masks() == "3 11 3", "five free: greed is off, need stays, once", masks())
-- Six yards off, but not among the nearest twenty-four (a healthstone for one in the crowd, 1 Jan 2027, 07:41).
state, did = nil, {}
wb.roster = function() return { members = { { guid = "v", name = "Vensyn", distance = 6, in_view = true } } } end
gift.order("give 9421 Vensyn")
gift.run({ tick = 9000, in_combat = false, units = {} }, group)
expect(table.concat(did, ",") == "trade_ask", "one in the crowd is found in the roster", table.concat(did, ","))
if bad > 0 then error("failed: " .. bad) end
