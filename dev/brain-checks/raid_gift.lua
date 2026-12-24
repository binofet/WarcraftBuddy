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
if bad > 0 then error("failed: " .. bad) end
