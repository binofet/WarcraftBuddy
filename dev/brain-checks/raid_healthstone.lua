-- raid/healthstone.lua: who has none asks a warlock; he gives his while a shard is left for his own.
local held, near, trade, did = {}, {}, nil, {}
function include(n)
  if n == "camp" then return { holdings = function() return held end } end
  if n == "raid/allies" then return { find = function(_, g) return near[g] end } end
  error("unexpected include " .. n)
end
wb = setmetatable({ log = function() end, trade = function() return trade end }, { __index = function(_, k) return function() did[#did + 1] = k end end })
memory = {}
local M = assert(loadfile(BRAINS .. "/raid/healthstone.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local function s(role) return { role = role, warlocks = { "a", "b" }, first = 1, group = { a = "ga", b = "gb", h = "gh", t = "gt" }, tell = function(n, w) said[#said + 1] = n .. " " .. w end } end
local function o(tick, class) return { tick = tick, class = class or 5, free_slots = 3, health = 100, max_health = 1000 } end
local stone = { guid = "st", entry = 9421, name = "Major Healthstone", count = 1 }
near = { ga = { distance = 10 }, gb = { distance = 10 } }
expect(not M.run(o(1), s("healer")) and said[1] == "a rj healer", "a healer without one asks", said[1])
M.run(o(20), s("healer")) expect(#said == 1, "not again at once", said[2])
M.heard("a", { "rj", "no" }, 30) M.run(o(90), s("healer")) expect(said[2] == "b rj healer", "after a no the next warlock", said[2])
trade = { with = "gb", stage = "asked" } did = {}
expect(M.run(o(95), s("healer")) and did[1] == "trade_agree", "his trade is agreed to", did[1])
trade = { with = "gb", stage = "open" } did = {} M.run(o(96), s("healer")) expect(#did == 0, "nothing accepted before he has", did[1])
trade.they_accepted = true M.run(o(97), s("healer")) expect(did[1] == "trade_accept", "then it is", did[1])
trade, held, said, memory = nil, { stone }, {}, {}
M.run(o(200), s("tank")) expect(#said == 0, "who has one asks nobody", said[1])
held = {} M.run(o(300), s("damage")) expect(#said == 0, "nor one who neither heals nor holds", said[1])
-- eaten
held, did = { stone }, {}
expect(not M.eat(o(400)), "not out of a fight")
local f = o(401) f.in_combat = true
expect(M.eat(f) and did[1] == "use_item", "eaten when badly hurt", did[1])
f.tick = 500 expect(not M.eat(f), "not again within two minutes")
f.tick = 881 f.health = 500 expect(not M.eat(f), "nor at half health")
-- the warlock
memory, said = {}, {}
near = { gh = { distance = 5 }, gt = { distance = 5 } }
M.heard("T", { "rj", "tank" }, 1000) M.heard("H", { "rj", "healer" }, 1001)
expect(not M.run(o(1004, 9), s("damage")) and said[1] == "h rj no", "no shard left for his own: no", said[1])
M.heard("H", { "rj", "healer" }, 1005)
held = { { entry = 6265, count = 1 } } expect(not M.run(o(1008, 9), s("damage")) and not memory.gift, "none made yet: it waits")
held[2] = stone
expect(M.run(o(1012, 9), s("damage")) and memory.gift.name == "h" and memory.gift.entry == 9421, "the healer before the tank", memory.gift and memory.gift.name)
expect(not M.run(o(1016, 9), s("damage")), "one trade at a time")
memory.gift = nil M.run(o(1020, 9), s("damage")) expect(memory.gift and memory.gift.name == "t", "then the tank", memory.gift and memory.gift.name)
if bad > 0 then error(bad .. " wrong") end
