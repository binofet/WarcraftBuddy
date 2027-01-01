-- The casters' mana potions at the stops of the shopping round (dungeon/stock.lua).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() or true end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said, told, asked, answer, went
local function load_as(name)
  said, told, asked, answer, went = {}, {}, {}, true, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, tell = function(n, t) told[#told + 1] = t end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    move_to = function(x, y) went[#went + 1] = x return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  inc.supply = { want = none, collect = none, hand = none, heard = none, waiting = none,
    stock_up = function(obs, wants, go) asked[#asked + 1] = { wants = wants, go = go, tick = obs.tick } if answer == "fault" then error("broken") end return answer end }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smgy")
  memory.on_map, memory.arrived = 0, 0
end
local function obs_at(t, class, x)
  return { tick = t, time = t / 4, guid = "0000000000000401", map = 0, x = x, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 900, max_power = 900,
    power_type = class == 4 and 3 or 0, base_mana = 300, level = 34, class = class, race = 1, money = 90000, free_slots = 20, items = {}, units = {}, party = {},
    errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function add(o, name, guid, class, x)
  o.units[#o.units + 1] = { guid = guid, name = name, class = class, is_player = true, hostile = false, dead = false, x = x, y = 0, z = 0,
    distance = math.abs(x - o.x), health = 900, max_health = 900, unit_flags = 0 }
  o.party[#o.party + 1] = { name = name, guid = guid, unit = #o.units, in_view = true, online = true, distance = math.abs(x - o.x), x = x, y = 0, z = 0,
    health = 900, max_health = 900, power = 900, max_power = 900, power_type = class == 1 and 1 or 0, level = 34, dead = false }
end
-- Ticks `from` to `to` of a member at 0, the leader at `lead(t)`, phase `phase`.
local function run(class, from, to, phase, lead, healer)
  for t = from, to do
    local o = obs_at(t, class, 0)
    local x = lead(t)
    add(o, "Degdan", "0000000000000300", 1, x)
    memory.now = o.time
    on_message("Degdan", string.format("st %s 0 %.1f 0.0 0.0 none %.1f 0.0 0.0 none 1 0 0", phase, x, x))
    if healer then on_message("Degmir", "hi 0 healer 0 0 0 0 0 0 - 0 500 - 0 - 0.0 - " .. healer) end
    decide(o)
  end
end
local still, walking = function() return 3 end, function(t) return (t - 6000) * 1.5 end

load_as("Degmir") run(5, 6000, 6010, "shop", still)
expect(#asked == 0, "the leader just come: not yet", #asked)
run(5, 6011, 6030, "shop", still)
expect(#asked > 0, "the healer three seconds on: buying", #asked)
local w = asked[1] and asked[1].wants or {}
expect(w.mana == 9 and w.keep == 2312 and w.share == 0.25 and w.near == 150 and w.limit == 720 and w.at and w.at.x == 3, "as agreed: nine, the most one healer drank in a run, within 150 yards of the leader")
expect(string.find(told[#told] or "", " 1 %d+$") ~= nil, "it says so in its word", told[#told])
answer = false run(5, 6031, 6070, "shop", still)
expect(string.find(told[#told] or "", " 0 %d+$") ~= nil, "and that it is done", told[#told])
load_as("Degmir") run(5, 6000, 6060, "shop", walking)
expect(#asked == 0, "the leader on its way to the stop: not begun", #asked)
load_as("Degmir") run(5, 6000, 6060, "ready", still)
expect(#asked == 0, "no shopping: not begun", #asked)
load_as("Degbel") run(4, 6000, 6100, "shop", still)
expect(#asked == 0, "a rogue drinks no mana", #asked)
load_as("Degzan") run(8, 6000, 6100, "shop", still, "1")
expect(#asked == 0, "the mage waits for the healer", #asked)
run(8, 6101, 6110, "shop", still, "0")
expect(#asked > 0, "and buys after it", #asked)
load_as("Degzan") answer = "fault"
local ok, err = pcall(run, 8, 6000, 6100, "shop", still)
local n = 0 for _, t in ipairs(said) do if string.find(t, "stock up: failed", 1, true) then n = n + 1 end end
expect(ok and n == 1, "a fault in it is said once and stops nobody", tostring(err) .. " " .. n)
load_as("Degzan") inc.supply.stock_up = nil
expect(pcall(run, 8, 6000, 6060, "shop", still), "no stock_up at all: no error")
load_as("Degzan") memory.stock_at, memory.stocking, memory.stock_walk = 5, {}, "x"
expect(pcall(run, 8, 6000, 6060, "shop", still) and #asked > 0, "memory of another shape: made anew")

-- The walker.
do
  load_as("Degzan") run(8, 6000, 6050, "shop", still)
  local go = asked[1].go
  local o = obs_at(7000, 8, 0)
  expect(go(o, { x = 2, y = 0, z = 0 }, 5) == "there", "within reach: there")
  expect(go(o, { x = 90, y = 0, z = 0 }, 5) == "going", "far: going")
  local last
  for t = 7001, 7200 do last = go(obs_at(t, 8, 0), { x = 90, y = 0, z = 0 }, 5) end
  expect(last == nil, "forty seconds no nearer: no way", last)
end

-- The leader holds the stop for it, three minutes at most.
local function hold(flag, ticks)
  load_as("Degdan")
  local after = { x = 60, y = 0, z = 0, map = 0 }
  memory.shop = { x = 0, y = 0, z = 0, map = 0, after = after }
  for t = 6000, 6000 + ticks do
    local o = obs_at(t, 1, 0) o.power_type = 1
    add(o, "Degmir", "0000000000000401", 5, 3)
    memory.now = o.time
    on_message("Degmir", "hi 0 healer 0 0 0 0 0 0 - 0 90000 - 0 - 0.0 - " .. flag)
    decide(o)
    if memory.shop == after or type(memory.shop) ~= "table" then return t - 6000 end
  end
end
local gone, held, over = hold("0", 200), hold("1", 200), hold("1", 900)
expect(gone ~= nil, "nobody buying: on to the next stop", gone)
expect(held == nil, "the healer buying: the stop is held", held)
expect(over ~= nil and over <= 730, "three minutes in all at most", over)
-- The purse kept: a repair's worth, less at a low level (a priest of 25 with 2,500c, 2026-12-25 18:15:20).
do
  local M = include("stock")
  expect(M.keep(25) == 1250 and math.min(2500 * 0.25, 2500 - M.keep(25)) >= 570, "at 25 with 2,500c: five potions for 570c can be bought", M.keep(25))
  expect(M.keep(39) == 3000 and M.keep(60) == 3000 and M.keep(nil) == 3000, "from 39 on, or not known: 3,000c")
end
if bad > 0 then error("failed: " .. bad) end
