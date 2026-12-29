-- A healer short of gold for her potions is funded by the one of us with the
-- most (Thrall, dga 2026-12-24 03:38: Degmir 42 s, under the 50 s potion
-- line, while three of the party held 12 to 22 gold).
TRADE, ASKED, GOLD, ACCEPTED = nil, nil, nil, nil
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function base(name, path)
  said = {}
  wb = setmetatable({
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() return true end,
    path = path or function() return { length = 10, points = 2 } end,
    trade = function() return TRADE end, trade_ask = function(g) ASKED = g return true end, trade_gold = function(n) GOLD = n return true end,
    trade_accept = function() ACCEPTED = true return true end, trade_agree = function() return true end, trade_cancel = function() TRADE = nil end, sight = function() return true end, spell = function() return nil end,
  }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, map, x, y, z)
  return { tick = tick, time = tick / 4, guid = guid, map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 100, power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end

local MIR = "0000000000000201"
local function rogue(tick, money)
  local o = obs_of(tick, "0000000000000205", OUT_MAP or 0, -400, 50, -208)
  o.money, o.class = money, 4
  o.party[1] = { name = "Degmir", guid = MIR, unit = 255, in_view = true, online = true, distance = 5, x = -403, y = 50, z = -208,
                 health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 28, dead = false }
  o.party[2] = { name = "Degdan", guid = "0000000000000200", unit = 254, in_view = true, online = true, distance = 5, x = -402, y = 52, z = -208,
                 health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 28, dead = false, is_leader = true }
  o.party_leader = "0000000000000200"
  return o
end
local function setup(mine, others)
  base("Degbel")
  memory.woke, memory.on_map, memory.arrived = "used", 90, 0
  on_input("instance gnomer")
  TRADE, ASKED, GOLD, ACCEPTED = nil, nil, nil, nil
  memory.now = 10000
  on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 - 0 4233")
  on_message("Degdan", "hi 90 tank 0 0 0 1 0 0 - 0 " .. tostring(others or 124551))
  memory.orders = { time = memory.now, phase = SHOP_PHASE or "shop", map = 0, x = -400, y = 50, z = -208 }
  return mine
end
-- 1. The richest of us, the healer under the line: said, asked, gold put once, accepted.
local mine = setup(225823)
local o = rogue(40000, mine) memory.now = o.time decide(o)
expect(has("funding degmir: 4233 c in the purse, under the potion line; 10000 c"), "the richest funds the healer, said", table.concat(said, " | "))
o = rogue(40001, mine) decide(o)
expect(ASKED == MIR, "and asks her to trade", tostring(ASKED))
TRADE = { with = MIR, stage = "open", they_accepted = false, we_accepted = false }
for t = 40002, 40014 do o = rogue(t, mine) decide(o) end
expect(GOLD == 10000 and ACCEPTED, "a gold piece put, then accepted", tostring(GOLD) .. " " .. tostring(ACCEPTED))
-- 2. Not the richest: nothing.
mine = setup(124000, 300000)
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(not has("funding") and not ASKED, "not the richest: nothing", table.concat(said, " | "))
-- 3. Too little to give: nothing.
mine = setup(20000, 1000)
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(not has("funding"), "with under four gold: nothing", table.concat(said, " | "))
-- 3b. The healer short of potions ("p") with 3 g 27: up to two gold... she
--     has more; with 1 g 20 and "p": the rest to two gold, a third at most.
mine = setup(124000, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 bp 0 12000")
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(has("funding degmir: 12000 c in the purse, under the potion line; 8000 c from our 124000 c"), "short of potions under two gold: the rest to two",
       table.concat(said, " | "))
mine = setup(124000, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 bp 0 32664")
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(not has("funding"), "short of potions with 3 g 27: she pays", table.concat(said, " | "))
mine = setup(36000, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 p 0 500")
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(has("12000 c from our 36000 c"), "a third of our purse at most", table.concat(said, " | "))
-- 3c. The hunter short of arrows ("a") with 18 silver: the rest to 45 silver.
local function hunter_in(o)
  o.party[3] = { name = "Ragsyn", guid = "0000000000000207", unit = 253, in_view = true, online = true, distance = 5, x = -401, y = 50, z = -208,
                 health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 27, dead = false }
  return o
end
mine = setup(124000, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 - 0 50000")
on_message("Ragsyn", "hi 90 ranged 0 0 0 1 0 0 a 0 1803")
o = hunter_in(rogue(40000, mine))
memory.now = o.time decide(o)
expect(has("funding ragsyn: 1803 c in the purse, under the ammunition line; 2697 c from our 124000 c"), "a hunter short of arrows: the rest to 45 silver",
       table.concat(said, " | "))
-- 3d. Too poor to say "a" in his wants, but lacking it (the 15th word): funded.
mine = setup(124000, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 - 0 50000")
on_message("Ragsyn", "hi 90 ranged 0 0 0 1 0 0 - 0 200 - 0 da")
o = hunter_in(rogue(40000, mine))
memory.now = o.time decide(o)
expect(has("funding ragsyn: 200 c in the purse, under the water line; 4800 c"), "lacking water and arrows, 2 silver: the larger need, water",
       table.concat(said, " | "))
-- 3h. The price of a run's water known: up to that. Gnomeregan: a run's worth, five for 1,000 c at 27.
mine = setup(990000, 1000)
wb.item = function(e) return e == 1708 and { buy_price = 1000 } or nil end
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 - 0 500000")
on_message("Ragsyn", "hi 90 ranged 0 0 0 1 0 0 d 0 5200 - 0 d")
o = hunter_in(rogue(40000, mine))
memory.now = o.time decide(o)
local worth = math.ceil(include("camp").run_drinks / 5) * 1000
expect(worth > 5200 and has(string.format("funding ragsyn: 5200 c in the purse, under the water line; %d c from our 990000 c", worth - 5200)),
       "water at its price: a run's worth of it, not half a gold", table.concat(said, " | "))
-- 3g. The richest of a poor five: a third for ammunition, for nothing else.
mine = setup(7728, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 p 0 1147 - 0 pd")
on_message("Ragsyn", "hi 90 ranged 0 0 0 1 0 0 - 0 65 - 0 a")
o = hunter_in(rogue(40000, mine))
memory.now = o.time decide(o)
expect(has("funding ragsyn: 65 c in the purse, under the ammunition line; 2576 c from our 7728 c") and not has("funding degmir"), "77 silver: a third for arrows, no potions or water",
       table.concat(said, " | "))
mine = setup(3900, 1000)
on_message("Ragsyn", "hi 90 ranged 0 0 0 1 0 0 - 0 65 - 0 a")
o = hunter_in(rogue(40000, mine))
memory.now = o.time decide(o)
expect(not has("funding"), "39 silver: nothing", table.concat(said, " | "))
-- 3e. Lacking nothing, poor, not the healer: nothing.
mine = setup(124000, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 - 0 50000")
on_message("Ragsyn", "hi 90 ranged 0 0 0 1 0 0 - 0 500 - 0 -")
o = hunter_in(rogue(40000, mine))
memory.now = o.time decide(o)
expect(not has("funding ragsyn"), "lacking nothing: nothing", table.concat(said, " | "))
-- 3f. Not the healer: a "p" is not funded.
mine = setup(124000, 1000)
on_message("Degmir", "hi 90 healer 0 0 0 1 0 0 - 0 50000")
on_message("Ragsyn", "hi 90 ranged 0 0 0 1 0 0 - 0 500 - 0 p")
o = hunter_in(rogue(40000, mine))
memory.now = o.time decide(o)
expect(not has("funding ragsyn"), "a mana potion is the healer's: nothing", table.concat(said, " | "))
-- 5. Inside the dungeon, or out of it but not at a shop stop: no funding
--    (dgh Gnomeregan 15:22:31: Ragdan funding Ragmir in the run's first minute).
OUT_MAP = 90
mine = setup(225823)
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(not has("funding"), "inside the dungeon: no funding", table.concat(said, " | "))
OUT_MAP, SHOP_PHASE = 0, "travel"
mine = setup(225823)
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(not has("funding"), "outside, not at a shop stop: no funding", table.concat(said, " | "))
SHOP_PHASE = nil
-- 6. Another of us said "fd degmir": not funded twice.
mine = setup(225823)
on_message("Degdan", "fd Degmir")
o = rogue(40000, mine) memory.now = o.time decide(o)
expect(not has("funding degmir"), "funded by another already: not twice", table.concat(said, " | "))
-- 4. Old-shape memory: no error.
setup(225823)
memory.purses, memory.funded, memory.funding = "x", 5, { tick = "no" }
o = rogue(40000, 225823) memory.now = o.time
local ok, err = pcall(decide, o)
expect(ok, "values of another shape: no error", tostring(err))
if bad > 0 then error("failed: " .. bad) end
