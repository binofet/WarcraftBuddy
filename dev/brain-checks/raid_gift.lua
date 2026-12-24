-- Loot handed on: the one who has it asks, puts it in once and accepts; the one
-- who gets it accepts only after the other. In a fight nothing of the kind.
memory = {}
local did, state, last
local logs = {}
wb = setmetatable({ log = function(s) logs[#logs + 1] = s end, trade = function() return state end, trade_last = function() return last end },
  { __index = function(_, k) return function(...) did[#did + 1] = k return true end end })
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
if bad > 0 then error("failed: " .. bad) end
