-- Riding and a mount of our own (world/mount.lua): saved for from level 20,
-- learned at our race's trainer and bought beside them, by a stand-in that
-- answers as the real ones do (their lists come some ticks after the asking,
-- the money goes, the skill and the item show later); then the next step at 40.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, W
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local MOUNTS = { [18989] = 60, [18990] = 60, [64657] = 60, [23247] = 100, [580] = 60 }
local TEACH = { [15277] = 18989, [15290] = 18990, [46100] = 64657, [18793] = 23247 }
local function later(n, f) W.due[#W.due + 1] = { at = W.t + n, f = f } end
local function world(over)
  inc, memory, said = {}, { life = {}, quest = {}, stats = { stuck = 0 } }, {}
  W = { t = 1000, due = {}, money = 60000, level = 30, race = 6, class = 1, map = 1, x = -2276, y = -1400, skill = 0, book = { { id = 78 } }, items = {}, free = 5, cost = 40000, price = 10000, buys = 0, learns = 0 }
  for k, v in pairs(over or {}) do W[k] = v end
  wb = setmetatable({ log = function(t) said[#said + 1] = t end,
    skills = function() return W.skill > 0 and { { id = 762, value = W.skill, max = W.skill } } or {} end,
    spellbook = function() return W.book end, spell_count = function() return #W.book end,
    spell = function(id) return { name = "s" .. id, auras = MOUNTS[id] and { 78, 32 } or {}, points = MOUNTS[id] and { 0, MOUNTS[id] } or {}, cost = 0, cost_percent = 0 } end,
    trainer = function(g) if W.dumb then return end later(3, function() W.tlist = { npc = g, spells = {
      { spell = 33388, cost = W.cost, level = 20, state = W.skill >= 75 and "known" or "available" },
      { spell = 33391, cost = 500000, level = 40, state = W.skill >= 150 and "known" or W.skill >= 75 and W.level >= 40 and "available" or "unavailable" } } } end) end,
    trainer_spells = function() return W.tlist end,
    vendor = function(g) later(3, function() W.vlist = { npc = g, items = { { entry = 15277, price = W.price, name = "Gray Kodo" }, { entry = 15290, price = W.price }, { entry = 46100, price = W.price }, { entry = 18793, price = 100000 } } }
      if W.backwards then local i = W.vlist.items i[1], i[3] = i[3], i[1] end end) end,
    vendor_items = function() return W.vlist end,
    learn = function(id) W.learns = W.learns + 1 W.money = W.money - (id == 33388 and W.cost or 500000)
      later(4, function() W.skill = id == 33388 and 75 or 150
        if id == 33391 then for _, b in ipairs(W.book) do if b.id == 33388 then b.id = id return end end end      -- the new rank in the old one's place
        W.book[#W.book + 1] = { id = id } end) end,
    buy = function(e) W.bought = e W.buys = W.buys + 1 W.money = W.money - (e == 18793 and 100000 or W.price) later(4, function() W.items[#W.items + 1] = { entry = e, guid = "i" .. e } end) end,
    use_item = function(g) W.used = (W.used or 0) + 1 later(5, function() W.items = {} W.book[#W.book + 1] = { id = TEACH[tonumber(g:sub(2))] } end) end,
    item_name = function() return "Gray Kodo" end, mounted = function() return false end }, { __index = function() return function() end end })
  include("travel") include("trades").free = function() return true end
  return include("mount")
end
local function obs()
  local there = math.abs(W.y + 400) < 60
  return { tick = W.t, map = W.map, x = W.x, y = W.y, z = W.z or -9, level = W.level, race = W.race, class = W.class, money = W.money, guid = W.guid or "0x03", free_slots = W.free, health = 100, max_health = 100,
           in_combat = false, moving = false, dead = W.dead, items = W.items, party = W.party or {}, auras = {},
           units = there and not W.gone and { { entry = 3690, guid = "T", distance = 3, x = W.x, y = W.y, z = -9 }, { entry = 3685, guid = "V", distance = 4, x = W.x, y = W.y, z = -9 } } or {} }
end
local function go(o, p) if W.stuck then return "stuck" end W.walked = true if W.y < p.y - 5 then W.y = W.y + 5 return "going" end return "there" end
local function run(M, n)
  local held = 0
  for _ = 1, n do
    W.t = W.t + 1
    for i = #W.due, 1, -1 do if W.due[i].at <= W.t then table.remove(W.due, i).f() end end
    if M.step(obs(), go) then held = held + 1 end
  end
  return held
end

local M = world()
run(M, 900)
expect(W.learns == 1 and W.buys == 1 and W.used == 1, "a tauren with 6 g: one lesson, one mount, learned once", W.learns .. " " .. W.buys .. " " .. tostring(W.used))
expect(W.money == 10000 and W.skill == 75, "5 g paid", W.money)
expect(has("a mount of our own, 60% faster") and has("trip done") and M.put_by(obs()) == 0, "said, and nothing more put by", said[#said])
expect(run(M, 3000) == 0, "and that is all until 40")
W.level, W.money, W.y = 40, 700000, -1400
run(M, 1200)
expect(W.skill == 150 and W.money == 100000 and has("100% faster"), "at 40 with 70 g: the second step", W.skill .. " " .. W.money)

M = world({ money = 37000 })
expect(run(M, 500) == 0 and not W.walked, "3 g 70: no trip")
expect(M.put_by(obs()) == 50000 and has("saving for Apprentice Riding and a mount: 3 g 70 s of 5 g 0 s, 1 g 39 s short"), "5 g put by, and what is short said", said[#said])
local kept
local function forty(money) local m = world({ level = 40, skill = 75, money = money, book = { { id = 33388 }, { id = 580 } } })
  wb.kept = function() return kept end wb.keep = function(k) kept = k end return m end
M = forty(20000)
run(M, 10)
expect(M.put_by(obs()) == 5000, "the second step: a quarter of the purse set aside", M.put_by(obs()))
W.money = 28000 run(M, 300)
expect(M.put_by(obs()) == 7000, "8,000 c earned: 2,000 more", M.put_by(obs()))
W.money = 18000 run(M, 300)
expect(M.put_by(obs()) == 7000, "10,000 c spent on gear: what is set aside stays", M.put_by(obs()))
run(M, 2500)
expect(kept and kept.mount and kept.mount.aside == 7000, "kept for the next run", kept and kept.mount and kept.mount.aside)
M = forty(30000)
run(M, 10)
expect(M.put_by(obs()) == 7000, "after a restart: gone on from there", M.put_by(obs()))
memory.mount.aside = 599000 W.money = 610000 run(M, 200)
expect(W.skill == 75 and not W.walked, "61 g in the purse, 59 g 90 set aside: not yet", W.skill)
W.money = 614000 W.y = -1400 run(M, 1200)
expect(W.skill == 150 and W.money == 14000, "the count full: the lesson and the mount", W.skill .. " " .. W.money)
-- A fight right after the lesson: ten seconds and more pass before we look again.
M = forty(614000)
memory.mount, W.y = { aside = 600000 }, -1400
wb.learn = (function(learn) return function(id) learn(id) W.fight = W.t + 45 end end)(wb.learn)
for _ = 1, 1200 do
  W.t = W.t + 1
  for i = #W.due, 1, -1 do if W.due[i].at <= W.t then table.remove(W.due, i).f() end end
  local o = obs()
  o.in_combat = W.fight ~= nil and W.t < W.fight
  M.step(o, go)
end
expect(W.skill == 150 and W.learns == 1 and W.buys == 1 and not has("given up"), "attacked just after the lesson: the mount all the same", W.learns .. " " .. W.buys .. " " .. tostring(said[#said]))
M = world({ level = 19 })
expect(run(M, 300) == 0 and M.put_by(obs()) == 0, "at 19: nothing")
M = world() run(M, 5)
expect(M.bound(obs()) and M.bound(obs()).at == "Bloodhoof Village", "on the way: where to, for others to ask")
expect(M.nearly(obs()), "a thousand yards from it: before errands")
W.x = 0
expect(not M.nearly(obs()), "2,500 yards: errands first, as ever")
M = world({ level = 19 }) run(M, 5)
expect(not M.nearly(obs()), "on no trip: errands first")
M = world({ price = 9000, cost = 36000 })
run(M, 900)
expect(W.money == 15000, "at a lower price: that is paid", W.money)
M = world({ class = 9 })
expect(run(M, 300) == 0 and M.put_by(obs()) == 10000 and not M.bound(obs()), "a warlock: no trip, 1 g put by for the class trainer's lesson")
M = world({ race = 10, map = 530, y = 2000 })
expect(run(M, 300) == 0 and M.put_by(obs()) == 0 and has("no way to Thuron's Livery"), "a blood elf in Outland: said, nothing put by", said[#said])
M = world({ dumb = true })
run(M, 900)
expect(has("no answer") and W.learns == 0, "no answer from the trainer: given up", said[#said])
M = world({ y = -100, x = -1300 })
W.z = 150
memory.travel = { lifts = { none = true } }             -- a client that shows no lifts
local ways = {}
local walk = go
go = function(o, p)
  if ways[#ways] ~= p.y then ways[#ways + 1] = p.y end
  if p.y == 29 then                                     -- the master: his board after a moment
    if W.t > (W.asked or W.t) + 8 then memory.travel = { lifts = { none = true }, air = { known = {
      { map = 1, x = -1197, y = 26, z = 177, name = "Thunder Bluff" }, { map = 1, x = -437, y = -2596, z = 96, name = "Crossroads" },
      { map = 1, x = -2384, y = -1880, z = 96, name = "Camp Taurajo" }, { map = 0, x = -2270, y = -390, z = 0, name = "another map" } } } } end
    W.asked = W.asked or W.t
    return "there"
  end
  if p.y == -1880 then W.x, W.y, W.z = -2276, -1400, -9 return "going" end
  return walk(o, p)
end
run(M, 900)
expect(ways[1] == 29 and ways[2] == -1880 and W.skill == 75, "up on Thunder Bluff: the flight master, the flight he offers nearest to the village, the village", table.concat(ways, " "))
M = world({ y = -100, x = -1300 })
W.z = 150
memory.travel = { lifts = { none = true } }             -- a client that shows no lifts
go = function() return "there" end
run(M, 900)
expect(has("trip given up: no flight down"), "no flight from him: given up", said[#said])
go = walk
M = world({ party = { {} } })
local left = 0
wb.leave_party = function() left = left + 1 W.party = {} end
expect(run(M, 60) > 0 and left == 1 and has("leaving the group for it"), "in a group of those we met: left, and off within seconds", left .. " " .. tostring(said[#said]))
M = world({ party = { {} } })
left = 0
wb.leave_party = function() left = left + 1 end
include("trades").free = function() return false end
expect(run(M, 300) == 0 and left == 0 and has("first: in a group"), "in a group, and not free for a long way: not left for nothing", left)
include("trades").free = function() return true end
M = world({ party = { {} }, map = 571 })
local allowed = include("ride").allowed
include("ride").allowed = function() return false end
expect(run(M, 300) == 0 and left == 0 and has("first: in a group"), "in a group, and no ride from here: not left for nothing", left)
include("ride").allowed = allowed
M = world({ party = { {} } })
local on = true
local company = include("company")
company.on = function() return on end
expect(run(M, 300) == 0 and left == 0 and has("first: in a company"), "in a company: seen through first", said[#said])
W.party, on = {}, false
expect(run(M, 30) > 0, "over: off within seconds")
M = world({ gone = true })
run(M, 1000)
expect(has("the trainer is not here"), "no trainer there: given up", said[#said])
M = world({ stuck = true, y = -4400 })
local h = run(M, 1500)
expect(has("no way on") and h < 10, "no way there: given up, and other work between", h)
M = world({ stuck = true })
run(M, 1100)
expect(not has("no way on") and M.bound(obs()), "a zone's walk from the trainer: not given up at the third time", said[#said])
run(M, 400)
expect(has("no way on") and memory.mount.rest - W.t <= 2400, "at the sixth, for ten minutes", memory.mount.rest and memory.mount.rest - W.t)
W.stuck = nil
run(M, 3300)
expect(W.skill == 75, "and there when the way is open again", W.skill)
-- Each their own colour.
local seen, same = {}, true
for i = 1, 6 do
  M = world({ guid = string.format("0x%04x", 320 + i) }) run(M, 900)
  seen[W.bought or "none"] = (seen[W.bought or "none"] or 0) + 1
  local first = W.bought
  M = world({ guid = string.format("0x%04x", 320 + i), backwards = true }) run(M, 900)
  same = same and first ~= nil and first == W.bought
end
expect(seen[15277] == 2 and seen[15290] == 2 and seen[46100] == 2, "six in a row: two of each colour")
expect(same, "and the same one however the list is ordered")
M = world({ free = 0 })
run(M, 900)
expect(W.learns == 1 and W.buys == 0 and has("no room"), "bags full: the lesson, and the mount later", said[#said])
W.free = 3 run(M, 1500)
expect(W.buys == 1 and W.used == 1, "with room again: bought")
M = world({ map = 0, race = 6 })
expect(run(M, 300) == 0 and has("no ride to Bloodhoof"), "over the sea and no ride: said, no trip", said[#said])
memory.mount = 5
expect(pcall(M.step, obs(), go) and pcall(M.put_by, obs()), "an odd value in memory: no fault")
-- The class trainer's lesson (errands.lua, lacking): by the name in the book once learned.
world({ class = 9 })
wb.spellbook = function() return W.named end
W.named = {}
local n = 100
wb.spell_count = function() n = n + 1 return n end          -- the book read anew each time
local errands = include("errands")
local function want(class, level) local o = obs() o.class, o.level = class, level return errands.lacking(o, {}) end
local name, need = want(9, 20)
expect(name == "Summon Felsteed" and need == 10400, "a warlock of 20 lacks its Felsteed, 1 g and 4 s", tostring(name) .. " " .. tostring(need))
expect(want(9, 19) == nil, "not at 19")
errands.put_by = function() return 10000 end
local function purse(class, owed, money) local o = obs() o.class, o.level, o.money = class, 20, money return errands.purse(o, { owed = owed, trained = 20 }) end
expect(purse(9, 10000, 11500) == 1500, "named by a trainer: put by once, not twice", purse(9, 10000, 11500))
expect(purse(9, nil, 11500) == 1500, "not named yet: put by", purse(9, nil, 11500))
expect(purse(1, 1000, 11500) == 500, "a warrior: the lesson owed and the riding", purse(1, 1000, 11500))
local function due(level, trained, money) local o = obs() o.class, o.level, o.money = 9, level, money return errands.trip_due(o, { trained = trained, trip_reset = 1 }) end
expect(due(24, 20, 5760) == true, "short of the mount's lesson: the ordinary training trip is due all the same")
expect(due(24, 20, 5000) == false, "with less than that costs: not")
expect(due(24, 23, 10576) == true, "with the money for it: a trip for it")
W.named = { { id = 5784, name = "Felsteed", level = 20 } } W.t = W.t + 4000
expect(want(9, 20) == nil, "with Felsteed in the book: nothing", tostring(want(9, 20)))
W.named = { { id = 13819, name = "Warhorse", level = 20 } } W.t = W.t + 4000
expect(want(2, 20) == nil, "a paladin of the Alliance: Warhorse")
W.named = { { id = 34769, name = "Summon Warhorse", level = 20 } } W.t = W.t + 4000
expect(want(2, 20) == nil, "a blood elf paladin: Summon Warhorse")
if bad > 0 then error(bad .. " wrong") end
