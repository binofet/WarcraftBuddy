-- A resident wakes beside the brawl field, its hearthstone set to its race's
-- first inn. It takes the nearest friendly inn as its town, walks there, binds
-- once the innkeeper is in reach, and does not ask again once home has moved.
-- world/resident.lua against a stand-in for the harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local INN = { entry = 2352, x = -857, y = -570, z = 11 }
local home = { 0, -8867, 673, 97 }                    -- Stormwind's inn.
local binds, moves, flags, uses, lists, takes, mails = {}, {}, 0, {}, 0, {}, {}
local none = function() end
wb = setmetatable({
  name = "Sordan",
  services = function(flags) if flags == 0x10000 then return { { entry = INN.entry, x = INN.x, y = INN.y, z = INN.z, distance = 450 } } end return {} end,
  creature = function() return { name = "Innkeeper Anderson" } end,
  home = function() return home[1], home[2], home[3], home[4], 1 end,
  bind = function(guid) binds[#binds + 1] = guid return true end,
  move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } return true end,
  path = function(x, y, z) return { length = 450, points = { { x, y, z } }, partial = false } end,
  set_pvp = function() flags = flags + 1 end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  sellers = function() return {} end, spawns = function() return {} end, cooldown = function() return 0 end,
  xp = function() return 0, 100 end, quest_givers = function() return {} end,
  use_item = function(guid) uses[#uses + 1] = guid return true, 1 end,
  mail_list = function(box) lists = lists + 1 return true, 70 + lists end,
  mail = function() return mails end,
  mail_take = function(box, id) takes[#takes + 1] = id return true, 90 + #takes end,
}, { __index = function() return none end })
memory = {}
local as_half = assert(loadfile(BRAINS .. "/world/resident.lua"))()

local function at(tick, x, y, units, errands)
  return { tick = tick, time = tick / 4, guid = "0000000000000169", map = 0, x = x, y = y, z = 50, facing = 0, race = 1,
           health = 834, max_health = 834, power = 0, max_power = 100, power_type = 1, level = 30, class = 1,
           money = 0, free_slots = 12, items = {}, units = units or {}, party = {}, errands = errands or {}, presses = {},
           auras = {}, quests = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end

-- Far from the inn: it sets off toward it, and raises the PvP flag.
for tick = 1, 12 do decide(at(tick, -436, -690)) end
local last = moves[#moves]
expect(last ~= nil, "a resident far from its inn walks", "no move")
expect(flags >= 1, "and raises its PvP flag", flags)
expect(#binds == 0, "and binds nothing yet", #binds)
expect(memory.resident.inn and memory.resident.inn.entry == INN.entry, "its town is the nearest friendly inn",
       memory.resident.inn and memory.resident.inn.entry)

-- Not bound yet: the hearthstone is not pressed, whoever asks for it.
local stone = { guid = "40000000000081e9", entry = 6948, bag = 255, slot = 23 }
memory.shown.items = { stone }
wb.use_item(stone.guid)
expect(#uses == 0, "before home is the inn, the hearthstone is not pressed", #uses)
-- Refused for twenty minutes on one spot: stranded, and any home is better (Merbel, 25 Dec).
do
  local real, said = memory.shown, nil
  local log = rawget(wb, "log")
  rawset(wb, "log", function(line) if string.find(line, "no way out of here for twenty minutes", 1, true) then said = line end end)
  local function ask(tick, x, map)
    memory.shown = { tick = tick, map = map or 0, x = x, y = -1540, items = { stone } }
    wb.use_item(stone.guid)
  end
  memory.resident.refused_stone = nil
  for t = 0, 4799, 400 do ask(100000 + t, -6866) end
  expect(#uses == 0, "refused for less than twenty minutes: still not pressed", #uses)
  ask(104800, -6000)
  ask(105200, -6000)
  expect(#uses == 0, "866 yd on: the twenty minutes begin anew", #uses)
  ask(105600, -6000, 1)
  expect(#uses == 0, "another map: begun anew", #uses)
  ask(200000, -6866)
  ask(207300, -6866)
  expect(#uses == 0, "half an hour between two refusals: begun anew", #uses)
  for t = 0, 4800, 400 do ask(300000 + t, t % 800 == 0 and -6866 or -6278) end
  expect(#uses == 1 and said ~= nil, "refused for twenty minutes, dying and walking back 588 yd: pressed, and said", #uses)
  ask(305200, -6866)
  expect(#uses == 1, "and counted from the start again", #uses)
  memory.resident.refused_stone = "old"
  expect(pcall(ask, 305300, -6866) and #uses == 1, "a count of another shape: no error, begun anew", #uses)
  for i = #uses, 1, -1 do uses[i] = nil end
  memory.resident.refused_stone, memory.shown = nil, real
  rawset(wb, "log", log)
end

-- Beside the innkeeper: it binds, once, while the answer is awaited.
local keeper = { guid = "f130000930000aa1", entry = INN.entry, x = INN.x + 2, y = INN.y, z = INN.z, distance = 2.5,
                 dead = false, is_player = false, hostile = false, health = 100, max_health = 100, level = 30, npc_flags = 0x10000,
                 unit_flags = 0, bearing = 0 }
for tick = 13, 30 do decide(at(tick, INN.x, INN.y, { keeper })) end
expect(#binds == 1 and binds[1] == keeper.guid, "beside the innkeeper it binds there once", #binds)

-- Bound: home is the inn; it never asks again.
home = { 0, INN.x + 1, INN.y + 1, INN.z }
for tick = 31, 200 do decide(at(tick, INN.x, INN.y, { keeper }, { { id = 5, kind = "bind", stage = "done", code = 0, age = 1 } })) end
expect(#binds == 1, "once home is the inn it binds no more", #binds)
expect(memory.resident.bound == true, "and knows it is bound", memory.resident.bound)

memory.shown.items = { stone }
wb.use_item(stone.guid)
expect(#uses == 1, "once home is the inn, the hearthstone may be pressed", #uses)

-- The post: a mailbox by the inn and five gold waiting. It lists, takes the
-- mail, lists again (never takes twice on its own word), and is done.
local box = { guid = "f11002327304be40", entry = 144011, type = 19, x = INN.x + 4, y = INN.y - 19, z = INN.z, distance = 2 }
memory.resident.post = nil              -- At the inn with no mailbox in sight it gave up; one comes into view now.
mails = { { id = 11, money = 50000, cod = 0, subject = "Stipend", items = {} } }
local errs = {}
for tick = 201, 260 do
  if lists >= 1 then errs[1] = { id = 70 + lists, kind = "mail_list", stage = "done", code = 0, age = 0 } end
  if #takes >= 1 then errs[2] = { id = 90 + #takes, kind = "mail_take", stage = "done", code = 0, age = 0 } mails = {} end
  local o = at(tick, box.x, box.y, { keeper }, errs)
  o.objects = { box }
  decide(o)
end
expect(#takes == 1 and takes[1] == 11, "the mail with money in it is taken once", #takes)
expect(lists >= 2, "and the inbox is listed again after the take", lists)
local said = false
for tick = 261, 300 do
  local o = at(tick, box.x, box.y, { keeper }, errs)
  o.objects = { box }
  decide(o)
end
expect(#takes == 1 and memory.resident.post.due == false, "an empty inbox ends the visit", memory.resident.post.due)

-- A parcel with a charge (supply.lua): taken only when it answers an order of
-- ours and the purse can pay; supply.taken told once the take is done.
do
  local sup = inc.supply
  local real_ours, real_taken = sup.ours, sup.taken
  local told = {}
  sup.ours = function(m) if m.id == 21 or m.id == 23 then return { entry = 858 }, 5 end end
  sup.taken = function(_, m) told[#told + 1] = m.id end
  local function round(list, money, from)
    takes, mails, errs = {}, list, {}
    memory.resident.post.due, memory.resident.post.listed, memory.resident.post.pending, memory.resident.post.skip = true, false, nil, {}
    for tick = from, from + 40 do
      if lists >= 1 then errs[1] = { id = 70 + lists, kind = "mail_list", stage = "done", code = 0, age = 0 } end
      if #takes >= 1 then errs[2] = { id = 90 + #takes, kind = "mail_take", stage = "done", code = 0, age = 0 } mails = {} end
      local o = at(tick, box.x, box.y, { keeper }, errs)
      o.objects, o.money = { box }, money
      decide(o)
    end
  end
  round({ { id = 21, money = 0, cod = 400, subject = "Healing Potion", items = { { entry = 858, count = 5 } } } }, 1000, 3001)
  expect(#takes == 1 and takes[1] == 21 and told[1] == 21, "a parcel that answers our order, the purse able: taken, and supply told", #takes .. " " .. tostring(told[1]))
  told = {}
  round({ { id = 22, money = 0, cod = 400, subject = "Healing Potion", items = { { entry = 858, count = 5 } } } }, 1000, 3101)
  expect(#takes == 0 and #told == 0, "a charge that answers no order of ours: left", #takes)
  round({ { id = 23, money = 0, cod = 4000, subject = "Healing Potion", items = { { entry = 858, count = 5 } } } }, 1000, 3201)
  expect(#takes == 0 and #told == 0, "our order's parcel, the purse short of the charge: left", #takes)
  told = {}
  round({ { id = 24, money = 0, cod = 0, subject = "Auction won: Lesser Mana Potion", items = { { entry = 3385, count = 5 } } } }, 1000, 3301)
  expect(#takes == 1 and told[1] == 24, "a letter from the auction house (no charge): taken, and supply told too", #takes .. " " .. tostring(told[1]))
  sup.ours, sup.taken = real_ours, real_taken
  memory.resident.post.due = false
end

-- A trade for a potion we ordered goes to supply.hand before anything else
-- (water's hand would answer any trade); any other trade goes on as before.
do
  local sup, real_hand, real_log = inc.supply, inc.supply.hand, wb.log
  local said = {}
  wb.log = function(t) said[#said + 1] = t end
  -- At the mailbox with the post due: the round runs only when the tick is not the trade's.
  local function visit(from)
    local before = lists
    mails, errs = {}, {}
    memory.resident.post.due, memory.resident.post.listed, memory.resident.post.pending = true, false, nil
    for tick = from, from + 3 do
      local q = at(tick, box.x, box.y, { keeper }, errs)
      q.objects = { box }
      decide(q)
    end
    return lists - before
  end
  local calls = 0
  sup.hand = function() calls = calls + 1 return true end
  expect(visit(5001) == 0 and calls == 4, "a potion trade of ours: supply.hand has every tick, nothing after it runs", calls)
  sup.hand = function() return false end
  expect(visit(5011) > 0, "no trade of ours: the tick goes on (the post round runs)", "")
  sup.hand = real_hand
  -- Our parcel, the purse short: left, and said once.
  local real_ours = sup.ours
  sup.ours = function(m) if m.id == 31 then return { entry = 858 }, 5 end end
  takes, mails, errs = {}, { { id = 31, sender = "f00d", money = 0, cod = 4000, subject = "Healing Potion", items = { { entry = 858, count = 5 } } } }, {}
  memory.resident.post.due, memory.resident.post.listed, memory.resident.post.pending, memory.resident.post.skip = true, false, nil, {}
  for tick = 5101, 5160 do
    if lists >= 1 then errs[1] = { id = 70 + lists, kind = "mail_list", stage = "done", code = 0, age = 0 } end
    local q = at(tick, box.x, box.y, { keeper }, errs)
    q.objects, q.money = { box }, 1000
    decide(q)
    if tick == 5130 then memory.resident.post.due, memory.resident.post.listed = true, false end
  end
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "parcel of ours from f00d, 4000 c due, purse 1000 c: left", 1, true) then n = n + 1 end end
  expect(#takes == 0 and n == 1, "our parcel, the purse short: left, and said once over two visits", #takes .. " " .. n)
  sup.ours, wb.log = real_ours, real_log
  memory.resident.post.due = false
end

-- on_input: trades.lua's words first (#478); our own words as before.
do
  local tr = inc.trades or include("trades")
  local real, heard = tr.input, {}
  tr.input = function(t) heard[#heard + 1] = t return t == "trade alchemist" end
  memory.resting = nil
  on_input("trade alchemist")
  on_input("rest")
  expect(#heard == 2 and heard[1] == "trade alchemist" and memory.resting == true, "a trade word goes to trades.input; 'rest' still rests", #heard)
  memory.resting = nil
  tr.input = nil
  on_input("rest")
  expect(memory.resting == true, "without trades.input (before #478): no error, 'rest' rests", "")
  tr.input, memory.resting = real, nil
end

-- The auction house: market.buy every tick while it says a purchase is under
-- way, even away from the inn; near the inn otherwise; its walk mapped to
-- there / going / stuck.
do
  local mk = inc.market
  local real, calls, states = mk.buy, 0, {}
  local real_to = inc.travel.to
  mk.buy = function(obs, wants, go)
    calls = calls + 1
    states[#states + 1] = go(obs, { x = 0, y = 0, z = 0 }, 5)
    GEAR_RULE = wants.gear
    return calls <= 2
  end
  local plan = { "planning", "there", "hot" }
  inc.travel.to = function() return table.remove(plan, 1) or "going" end
  memory.resident.post.due = false
  decide(at(6001, INN.x, INN.y, { keeper }))
  decide(at(6002, INN.x + 900, INN.y, { keeper }))      -- walked away by the purchase: still called
  decide(at(6003, INN.x + 900, INN.y, { keeper }))      -- it said done: no more far from the inn
  decide(at(6004, INN.x + 900, INN.y, { keeper }))
  expect(calls == 3 and states[1] == "going" and states[2] == "there" and states[3] == "stuck",
    "market.buy: called on while under way, then only near the inn; planning is going, hot is stuck", calls .. " " .. table.concat(states, ","))
  expect(type(GEAR_RULE) == "function" and GEAR_RULE(999999) == nil, "market.buy: gear by its own rule", type(GEAR_RULE))
  GEAR_RULE = nil
  mk.buy, inc.travel.to = real, real_to
  memory.resident.buying = nil
end

-- What it has no use for (market.stand): asked every ten seconds, every tick while at it, wherever it is; by the rules of
-- its errands. An artisan sells in its own hours instead, unless switched off.
do
  local mk, real_artisan = inc.market, memory.artisan
  local real, calls, got = mk.stand, 0, nil
  mk.stand = function(_, o) calls, got = calls + 1, o return calls <= 2 end
  memory.resident.post.due = false
  decide(at(6041, INN.x + 900, INN.y, { keeper }))
  expect(calls == 0, "market.stand: not on every tick", calls)
  decide(at(6080, INN.x + 900, INN.y, { keeper }))
  decide(at(6081, INN.x + 900, INN.y, { keeper }))
  decide(at(6082, INN.x + 900, INN.y, { keeper }))
  decide(at(6083, INN.x + 900, INN.y, { keeper }))
  expect(calls == 3 and got and got.junk and got.better and got.food and type(got.keep) == "number", "market.stand: every tick while at it, far from the inn too, by its own rules", calls)
  memory.artisan = { on = true }
  decide(at(6120, INN.x + 900, INN.y, { keeper }))
  local on = memory.artisan and memory.artisan.market
  memory.artisan = { on = true, market = false }
  decide(at(6160, INN.x + 900, INN.y, { keeper }))
  expect(calls == 3 and on == true and memory.artisan.market == false, "an artisan: its own lots switched on, but not against a person's word", calls .. " " .. tostring(on))
  mk.stand, memory.artisan, memory.resident.selling = real, real_artisan, nil
end

-- Gear by order: supply.want gets gear(entry), a number for a piece we would
-- put on (combat.fits and combat.upgrade), nil otherwise.
do
  local sup, cb = inc.supply, inc.combat or include("combat")
  local real_want, real_fits, real_up, real_item = sup.want, cb.fits, cb.upgrade, wb.item
  local gear
  sup.want = function(_, wants) gear = wants.gear end
  wb.item = function(e) return ({ [1] = { quality = 1, inventory_type = 5, item_level = 12 }, [2] = { quality = 1, inventory_type = 5, item_level = 9 }, [3] = { quality = 2, inventory_type = 20, item_level = 15 } })[e] end
  cb.fits = function(_, f) return f.inventory_type ~= 20 end
  cb.upgrade = function(_, item, plain) return item.entry == 1 and plain == true end
  local er, dresses = inc.errands, true
  local real_betters = er.betters
  er.betters = function() if dresses then return 4, 1 end end
  memory.resident.ordered = nil
  local o = at(6040, INN.x, INN.y, { keeper })
  o.time = 90000
  decide(o)
  expect(gear and gear(1) == 12 and gear(2) == nil and gear(3) == nil,
    "gear(entry): the item level when it fits and is better, nil when no better or not worn by us", gear and tostring(gear(1)) .. " " .. tostring(gear(2)) .. " " .. tostring(gear(3)))
  dresses = nil
  expect(gear and gear(1) == nil, "and nil where the rule that dresses us would leave it in the bag", gear and gear(1))
  er.betters = real_betters
  sup.want, cb.fits, cb.upgrade, wb.item = real_want, real_fits, real_up, real_item
  memory.supply, memory.resident.ordered = nil, nil
end

-- An alchemist's spare time: artisan.step once both trades are known, never
-- in a fight; "artisan ..." words go to artisan.input.
do
  local ar = inc.artisan or include("artisan")
  local real_step, real_input, real_skills = ar.step, ar.input, wb.skills
  wb.name = "Gilfay"       -- By the letters of its name its free half hour is the clock's every third: 0, 5400, 10800.
  local steps, words, given = 0, {}, nil
  ar.step = function(_, _, left) steps, given = steps + 1, left return true end
  ar.input = function(t) words[#words + 1] = t return true end
  memory.resident.post.due, memory.resident.home_done = false, true
  local real_days, real_watch = inc.days.step, inc.watch.step
  inc.days.step, inc.watch.step = function() return false end, function() return false end
  wb.skills = function() return { { id = 182, value = 1 } } end
  decide(at(6101, INN.x + 2000, INN.y + 2000))
  local one = steps
  wb.skills = function() return { { id = 182, value = 1 }, { id = 171, value = 1 } } end
  local real_up, real_life, lifes, ups = inc.combat.upkeep, inc.life.decide, 0, false
  inc.combat.upkeep = function() return ups end
  inc.life.decide = function() lifes = lifes + 1 end
  local function tick(n, time, f)
    local o = at(n, INN.x + 2000, INN.y + 2000)
    o.time = time
    if f then f(o) end
    decide(o)
  end
  tick(6102, 3600)                                         -- our half hour, fit: artisan
  tick(6103, 3600, function(o) o.in_combat = true end)     -- a fight: life
  tick(6104, 5400)                                         -- the off half hour: life
  local before_life = lifes
  ups = true
  tick(6105, 3600)                                         -- eating first: upkeep, not artisan
  ups = false
  expect(one == 0 and steps == 1 and before_life == 2, "artisan.step: not with Herbalism alone, yes with both in our half hour; a fight and the off half hour go to life", one .. " " .. steps .. " " .. before_life)
  expect(steps == 1, "upkeep (eating, drinking) before artisan.step", steps)
  -- Two half hours of three, and how long is left of both.
  do
    local worked, lefts, n0 = {}, {}, steps
    for i = 0, 5 do
      local was = steps
      tick(6120 + i, i * 1800 + 600)
      worked[#worked + 1], lefts[#lefts + 1] = steps > was and "x" or "-", steps > was and given or 0
    end
    expect(table.concat(worked) == "-xx-xx", "an alchemist works two half hours of every three", table.concat(worked))
    expect(lefts[2] == 3000 and lefts[3] == 1200, "and is told how long it has until the free one", tostring(lefts[2]) .. " " .. tostring(lefts[3]))
    steps, lifes = n0, before_life
  end
  memory.bags_full = true
  tick(6106, 3600)                                         -- full bags: life (errands), not artisan
  memory.bags_full = nil
  expect(steps == 1 and lifes == before_life + 1, "not fit (full bags): life has the tick, not artisan", steps .. " " .. lifes)
  -- Broken gear and no money for the smith: picking and brewing is what earns it. A ghost does neither.
  do
    local was, bags, had, lived = memory.errands, memory.bags_full, steps, lifes
    memory.bags_full, memory.errands = nil, { broken = true, ragged = true }
    tick(6107, 3600)
    local worked = steps - had
    memory.bags_full = true
    tick(6108, 3600)
    expect(worked == 1 and steps == had + 1, "an alchemist in broken gear works; with full bags as well it does not", worked .. " " .. steps - had)
    memory.errands, memory.bags_full, steps, lifes = was, bags, had, lived
  end
  -- One who fishes: in its hour the line has the tick, before life and with no queue joined; else as ever.
  do
    local fish = include("fishing")
    local time, step, skills, had, lived, days_step = fish.time, fish.step, wb.skills, steps, lifes, inc.days.step
    local lines, queue = 0, nil
    wb.skills = function() return {} end
    fish.step = function() lines = lines + 1 return true end
    inc.days.step = function(_, _, ok) queue = ok return false end
    fish.time = function() return true, 900 end
    tick(6106, 3600)
    local q1, l1, n1 = queue, lifes, lines
    tick(6106, 3600, function(o) o.in_combat = true end)
    local n2 = lines
    fish.time = function() return false end
    tick(6106, 3600)
    expect(n1 == 1 and l1 == lived and q1 == false and n2 == 1 and lines == 1 and queue == true, "one who fishes: its hour goes to the line, no queue; a fight and the other hour as ever",
           n1 .. " " .. l1 - lived .. " " .. tostring(q1) .. " " .. n2 .. " " .. lines .. " " .. tostring(queue))
    -- Broken gear holds the queue: by the gear itself, whatever the errands last said of it.
    local errs, gear = memory.errands, { { worn = true, slot = 4, durability = 9, max_durability = 80 }, { slot = 23, durability = 0, max_durability = 80 }, { worn = true, slot = 1, durability = 0, max_durability = 0 } }
    memory.errands = nil
    tick(6106, 3600, function(o) o.items = gear end)
    local whole = queue
    gear[1].durability = 0
    tick(6106, 3600, function(o) o.items = gear end)
    local broke = queue
    gear[1].durability = 80
    memory.errands = { broken = true, ragged = true }
    tick(6106, 3600, function(o) o.items = gear end)
    expect(whole == true and broke == false and queue == true, "a worn piece broken: no queue; worn thin, broken in the bags or mended since: a queue", tostring(whole) .. " " .. tostring(broke) .. " " .. tostring(queue))
    memory.errands = errs
    fish.time, fish.step, wb.skills, steps, lifes, inc.days.step = time, step, skills, had, lived, days_step
  end
  -- Battlegrounds: held in the half hour and just before it, for one switched on; not otherwise.
  local fits
  inc.days.step = function(_, _, f) fits = f return false end
  memory.artisan = { on = true }
  local real_keeps = ar.keeps
  ar.keeps = nil
  local function bg(n, time) fits = nil tick(n, time) return fits end
  local during, before, off = bg(6107, 3600), bg(6108, 7000), bg(6109, 5400)
  -- Another name has another half hour free, and its five minutes before the work (Malfurion, 24 Dec).
  wb.name = "Sordan"
  local o_during, o_before, o_off = bg(6111, 5400), bg(6112, 3500), bg(6113, 1900)
  local artisan_steps = steps
  tick(6114, 5400)
  local brewed_odd = steps == artisan_steps + 1
  tick(6115, 1900)
  expect(o_during == false and o_before == false and o_off == true and brewed_odd and steps == artisan_steps + 1,
         "another name: another half hour is free, for brewing and for the battleground hold",
         tostring(o_during) .. " " .. tostring(o_before) .. " " .. tostring(o_off) .. " " .. tostring(brewed_odd) .. " " .. steps - artisan_steps)
  -- The watch: stands down in its half hour, so a stand-in takes the post; in the other half hour, and for one
  -- not switched on, as ever.
  do
    local seen
    local function post_at(n, time) seen = nil local o = at(n, INN.x + 20, INN.y) o.time = time decide(o) return seen end
    inc.watch.step = function(_, inn) seen = inn and "town" or "none" return false end
    wb.name = "Gilfay"
    local own, its_off = post_at(6116, 3600), post_at(6117, 5400)
    memory.artisan.on = nil
    local plain = post_at(6118, 3600)
    memory.artisan.on = true
    inc.watch.step = function() return false end
    expect(own == "none" and its_off == "town" and plain == "town", "no watch in an alchemist's half hour; else as ever",
      tostring(own) .. " " .. tostring(its_off) .. " " .. tostring(plain))
  end
  wb.name = "Gilfay"
  memory.artisan.on = nil
  local other = bg(6110, 3600)
  expect(during == false and before == false and off == true and other == true, "no battleground in an alchemist's half hour or five minutes before it; else as ever",
    tostring(during) .. " " .. tostring(before) .. " " .. tostring(off) .. " " .. tostring(other))
  ar.keeps, memory.artisan = real_keeps, nil
  wb.name = "Sordan"
  inc.days.step = function() return false end
  inc.combat.upkeep, inc.life.decide = real_up, real_life
  on_input("artisan on")
  on_input("rest")
  expect(#words == 1 and words[1] == "artisan on" and memory.resting == true, "'artisan ...' to artisan.input; other words as before", #words)
  ar.step, ar.input, wb.skills, memory.resting = real_step, real_input, real_skills, nil
  inc.days.step, inc.watch.step = real_days, real_watch
end

-- One new order an hour, at most, whatever supply.lua would send.
do
  local sup = inc.supply
  local real_want, asks = sup.want, 0
  sup.want = function() asks = asks + 1 memory.supply = memory.supply or { orders = {} } table.insert(memory.supply.orders, { kind = "heal" }) end
  memory.resident.ordered = nil
  for i = 0, 9 do
    local o = at(4000 + 40 * i, INN.x, INN.y, { keeper })
    o.time = 20000 + 10 * i
    decide(o)
  end
  local o = at(4400, INN.x, INN.y, { keeper })
  o.time = 20000 + 3700
  decide(o)
  sup.want = real_want
  memory.supply = nil
  expect(asks == 2, "in town every ten seconds, but one order an hour", asks)
end

-- Resurrection Sickness near the inn (within 400 yd): it walks home, not a stand at the graveyard.
local SICK = { { spell = 15007 } }
local errand_calls = 0
inc.errands.step = function() errand_calls = errand_calls + 1 return errand_calls <= 3 end
moves = {}
memory.resident.post.due = false
for tick = 301, 320 do
  local o = at(tick, INN.x + 300, INN.y + 200)
  o.auras = SICK
  decide(o)
end
expect(#moves > 0 and memory.resident.sick ~= nil, "sick and near the inn: it walks home", #moves)
-- At the inn: its errands, then a wait there.
for tick = 321, 340 do
  local o = at(tick, INN.x, INN.y, { keeper })
  o.z, o.auras = INN.z, SICK
  decide(o)
end
expect(errand_calls >= 4 and memory.resident.sick.arrived ~= nil, "at the inn it sees to its errands", errand_calls)
expect(memory.resident.sick.told == true, "and then waits at the inn", memory.resident.sick.told)
-- Seated while it waits, once; again after a move stood it up.
do
  local sits = 0
  rawset(wb, "sit", function() sits = sits + 1 return true end)
  for tick = 341, 344 do
    local o = at(tick, INN.x, INN.y, { keeper })
    o.z, o.auras = INN.z, SICK
    decide(o)
  end
  local once = sits
  local o = at(345, INN.x, INN.y, { keeper })
  o.z, o.auras, o.moving = INN.z, SICK, true
  decide(o)
  o = at(346, INN.x, INN.y, { keeper })
  o.z, o.auras = INN.z, SICK
  decide(o)
  rawset(wb, "sit", nil)
  expect(once == 1 and sits == 2, "waiting at the inn: sits once, and again after a move", tostring(once) .. " " .. sits)
end
-- A homebody passes the wait with a line in the water. fishing.lua's answers are played here (it has a check of its
-- own): this proves who asks it and when, not that a fish is caught.
do
  local fish, days = include("fishing"), include("days")
  local may, hobby, stop, on, step, log = fish.may, fish.hobby, fish.stop, fish.on, inc.errands.step, rawget(wb, "log")
  local kind, asked, lines, stops, sold, water, switched, said = {}, 0, 0, 0, 0, true, false, nil
  for n = 1, 400 do
    local g = string.format("%016x", n)
    local t = days.temperament(g).name
    kind[t] = kind[t] or g
  end
  local given
  fish.may = function(_, o) asked, given = asked + 1, o return water end
  fish.hobby = function() lines = lines + 1 return true end
  fish.stop = function() stops = stops + 1 end
  fish.on = function() return switched end
  inc.errands.step = function() sold = sold + 1 return sold <= 2 end
  rawset(wb, "log", function(t) if string.find(t, "well again", 1, true) then said = t end end)
  local tick = 346
  local function wait(guid, n, f)
    asked, lines, stops, sold, said = 0, 0, 0, 0, nil
    memory.resident.sick = nil
    for i = 1, n do
      tick = tick + 1
      local o = at(tick, INN.x, INN.y, { keeper })
      o.guid, o.z, o.auras = guid, INN.z, { { spell = 15007, remaining = 300 } }
      if f then f(o, i) end
      decide(o)
    end
    local l, e = lines, sold       -- before it is well again: then life.lua has its errands
    tick = tick + 1
    local o = at(tick, INN.x, INN.y, { keeper })
    o.guid, o.z = guid, INN.z
    decide(o)
    sold = e
    return l
  end
  local l = wait(kind.homebody, 12)
  expect(l == 10 and sold == 3, "a homebody, sick in town: its errands first, then the line, and no errand while it is out", l .. " " .. sold)
  expect(given and given.left == 300 and type(given.keep) == "number" and type(given.safe) == "function", "for as long as the sickness lasts, with its savings kept back", given and given.left)
  expect(stops == 1 and lines == l and said ~= nil and string.find(said, "2 s with nothing to do, 2 of them fishing", 1, true) ~= nil, "well again: the line is left, and the log says how long", stops .. " " .. tostring(said))
  water = false
  l = wait(kind.homebody, 12)
  expect(l == 0 and stops == 0 and sold == 12 and said ~= nil and string.find(said, " 0 of them fishing", 1, true) ~= nil, "no water near: it waits as before, and the log says that too", l .. " " .. sold .. " " .. tostring(said))
  water = true
  l = wait(kind.homebody, 12, function(o, i) o.in_combat = i > 6 end)
  expect(l == 4, "attacked: no line that tick", l)
  l = wait(kind.quester, 12) + wait(kind.soldier, 12) + wait(kind.duelist, 12)
  expect(l == 0 and asked == 0, "the others wait as before", l .. " " .. asked)
  switched = true
  l = wait(kind.homebody, 12)
  expect(l == 0 and asked == 0, "nor one who fishes by the clock", l .. " " .. asked)
  -- Water by the inn and no lesson yet: fetched, then back to the inn, then the line; no errand of the day meanwhile.
  switched, water = false, false
  local lesson, to, real_to, kept_fishing = fish.lesson, nil, inc.travel.to, memory.fishing
  local taught, walked = 0, 0
  memory.fishing = { hobby = { spot = {}, able = false } }
  fish.lesson = function(_, o) taught = taught + 1 to = o.near if taught < 5 then return true end water = true return false end
  inc.travel.to = function(_, p, near) if p.x == INN.x and taught >= 5 and walked < 3 then walked = walked + 1 return "going" end return "there" end
  l = wait(kind.homebody, 20)
  expect(taught == 5 and walked == 3 and to == 900, "never learnt: the lesson and the pole are fetched, then the way back", taught .. " " .. walked .. " " .. tostring(to))
  expect(l > 0 and sold <= 4, "then the line; the day's errands do not walk off between", l .. " " .. sold)
  -- None to be had, and a dry inn: it waits, and the log says why and where.
  fish.lesson = function() return false end
  water, memory.fishing = false, { hobby = { spot = {}, able = false } }
  wait(kind.homebody, 12)
  local first = said
  memory.fishing = { hobby = { none = true } }
  wait(kind.homebody, 12)
  expect(first and string.find(first, "no lesson or no pole, Innkeeper", 1, true) and said and string.find(said, "no water by it, Innkeeper", 1, true),
         "not fished: the log says why and at which inn", tostring(first) .. " / " .. tostring(said))
  memory.fishing = { hobby = { spot = {}, able = true } }
  wait(kind.homebody, 12)
  expect(said and string.find(said, "water by it, but not now, Innkeeper", 1, true), "able, and still not fished (an enemy near, full bags): said as that", said)
  -- Well again half way to the teacher: the errand is left.
  memory.fishing, taught = { hobby = { spot = {}, able = false } }, 0
  fish.lesson = function() return true end
  wait(kind.homebody, 8)
  expect(stops == 1, "well again on the way to the teacher: left", stops)
  fish.lesson, inc.travel.to, memory.fishing = lesson, real_to, kept_fishing
  fish.may, fish.hobby, fish.stop, fish.on, inc.errands.step = may, hobby, stop, on, step
  rawset(wb, "log", log)
end
-- Attacked on the way: not ours; life.lua fights.
memory.resident.sick = nil
local foe = { guid = "f130000000000bad", hostile = true, targeting_me = true, dead = false, is_player = false, x = INN.x + 295,
              y = INN.y + 200, z = 50, distance = 5, health = 100, max_health = 100, level = 30, npc_flags = 0, unit_flags = 0 }
local o = at(341, INN.x + 300, INN.y + 200, { foe })
o.auras = SICK
decide(o)
expect(memory.resident.sick == nil, "attacked on the way home: the fight is life.lua's", memory.resident.sick)
-- No way home on foot: the hearthstone once, bound as it is; then the inn.
memory.resident.sick = nil
local real_to = inc.travel.to
inc.travel.to = function() return "stuck" end
uses = {}
for tick = 400, 405 do
  local o = at(tick, INN.x + 900, INN.y + 300)
  o.auras, o.items = SICK, { stone }
  decide(o)
end
inc.travel.to = real_to
local hearthed = 0
for _, g in ipairs(uses) do if g == stone.guid then hearthed = hearthed + 1 end end
expect(hearthed == 1, "no way on foot: the hearthstone, once", hearthed)
memory.resident.sick = nil
-- The stone past obs.items' 64 (24 Dec): found in wb.items(), all we hold.
do
  inc.travel.to = function() return "stuck" end
  rawset(wb, "items", function() return { stone } end)
  uses = {}
  for tick = 406, 411 do
    local o = at(tick, INN.x + 900, INN.y + 300)
    o.auras, o.items = SICK, {}
    decide(o)
  end
  rawset(wb, "items", nil)
  inc.travel.to = real_to
  local n = 0
  for _, g in ipairs(uses) do if g == stone.guid then n = n + 1 end end
  expect(n == 1, "a hearthstone held past obs.items' 64: still found", n)
  memory.resident.sick = nil
  -- One wb.items() a tick between the files (Muradin, #647): a list another file left on
  -- obs.held is taken, wb.items not asked; ours is left there for the others.
  local asked = 0
  rawset(wb, "items", function() asked = asked + 1 return {} end)
  inc.travel.to = function() return "stuck" end
  uses = {}
  local o = at(420, INN.x + 900, INN.y + 300)
  o.auras, o.items, o.held = SICK, {}, { stone }
  decide(o)
  local from_held = #uses == 1 and uses[1] == stone.guid and asked == 0
  uses, memory.resident.sick = {}, nil
  o = at(425, INN.x + 900, INN.y + 300)
  o.auras, o.items = SICK, {}
  decide(o)
  expect(from_held and asked >= 1 and type(o.held) == "table", "obs.held: taken when another file left it, left for the others when we asked", tostring(from_held) .. " " .. asked)
  rawset(wb, "items", nil)
  inc.travel.to = real_to
  memory.resident.sick = nil
end

-- Sick 1,500 yd from the inn, no hearthstone: no walk through the wilds; life.lua sits it out.
memory.resident.bound, memory.resident.home_done = true, true   -- Bound and home long since: only the sickness is in question.
local walks, real_walk = 0, inc.travel.to
inc.travel.to = function(...) walks = walks + 1 return real_walk(...) end
for tick = 410, 415 do
  local o = at(tick, INN.x + 1200, INN.y + 900)
  o.auras = SICK
  decide(o)
end
inc.travel.to = real_walk
expect(walks == 0 and memory.resident.sick and memory.resident.sick.no_way == true, "sick and far, no hearthstone: no walk home", walks)
memory.resident.sick = nil

-- Sick far from home with an inn of ours 300 yd off: there to wait, not alone by the healer.
do
  local real_services = wb.services
  wb.services = function(flags) if flags == 0x10000 then return { { entry = INN.entry, x = INN.x + 1400, y = INN.y + 900, z = INN.z, distance = 300 } } end return {} end
  local dest
  inc.travel.to = function(_, to) dest = to return "going" end
  local o = at(420, INN.x + 1200, INN.y + 900)
  o.auras = SICK
  decide(o)
  inc.travel.to = real_walk
  wb.services = real_services
  expect(dest and dest.distance == 300 and memory.resident.sick.near ~= nil and not memory.resident.sick.no_way,
         "sick and far, an inn of ours within 400 yd: it waits there", dest and dest.distance)
  memory.resident.sick = nil
end

-- A leave from our own town is on: no post, watch, sickbed, homecoming or hearthstone there.
do
  local lf, wt = inc.life, inc.watch
  local real_decide, real_step, real_services = lf.decide, wt.step, wb.services
  local real_life, real_post, real_items = memory.life, memory.resident.post, memory.shown.items
  local reached, watched, dest = 0, {}, nil
  lf.decide = function() reached = reached + 1 end
  wt.step = function(_, inn) watched[#watched + 1] = inn and inn.name or "none" return false end
  inc.travel.to = function(_, to) dest = to return "going" end
  local THERE = { name = "Innkeeper Helbrek", map = 0, x = INN.x - 3000, y = INN.y - 260, z = 10 }
  local function start(to, there)
    memory.life = { leave = { till = 20000, map = 0, from = memory.resident.inn.name, level = 40, to = to, there = there } }
    memory.resident.post = { due = true, takes = 0, skip = {}, box = { guid = "f11002327304be40", map = 0, x = INN.x + 60, y = INN.y, z = INN.z } }
    memory.resident.sick, memory.resident.home_done = nil, true
    reached, watched, dest, uses = 0, {}, nil, {}
  end
  start(THERE)
  decide(at(9001, INN.x + 20, INN.y))
  expect(inc.rally.shun and inc.rally.shun.name == memory.resident.inn.name, "a leave on: rally is told which town to stay away from")
  expect(dest == nil and reached == 1 and watched[1] == "none", "a leave on: no walk to the post, the watch stands down, the tick is life's", tostring(dest and dest.x) .. " " .. reached .. " " .. tostring(watched[1]))
  start(THERE)
  memory.resident.home_done = nil
  decide(at(9002, INN.x + 200, INN.y))
  expect(dest == nil and reached == 1, "a leave on: no homecoming", tostring(dest))
  memory.resident.home_done = true
  -- Sick, no other inn near: home 150 yd off on foot, 2,000 yd off by the stone (48 of 100 who waited in the open were
  -- killed, 15 of those who went home: 27 Dec). Far off without a stone it waits where it is.
  local function sick_at(tick, d, stones)
    wb.services = function(flags) if flags == 0x10000 then return { { entry = INN.entry, x = INN.x, y = INN.y, z = INN.z, distance = d } } end return {} end
    local o = at(tick, INN.x + d, INN.y)
    o.auras, o.items = SICK, stones
    decide(o)
    return memory.resident.sick
  end
  start(THERE)
  local c = sick_at(9010, 150, { stone })
  expect(dest and dest.x == INN.x and #uses == 0 and not c.no_way, "a leave on, sick 150 yd from home: on foot, the stone is kept", #uses)
  start(THERE)
  local going = inc.travel.to
  inc.travel.to = function(_, to) dest = to return "stuck" end
  c = sick_at(9012, 150, { stone })
  expect(#uses == 1 and not c.no_way, "no way there on foot: the stone", #uses)
  start(THERE)
  c = sick_at(9014, 150, {})
  expect(#uses == 0 and reached == 1 and c.no_way == true, "no way and no stone: it waits where it is", #uses)
  inc.travel.to = going
  start(THERE)
  c = sick_at(9016, 2000, { stone })
  expect(dest == nil and #uses == 1 and uses[1] == stone.guid and not c.no_way, "a leave on, sick 2000 yd from home: by the stone, not on foot", #uses)
  c = sick_at(9116, 5, { stone })
  expect(dest == nil and #uses == 1 and c.arrived ~= nil and not c.no_way, "and there it stays till well", #uses)
  start(THERE)
  c = sick_at(9018, 2000, {})
  expect(dest == nil and #uses == 0 and reached == 1 and c.no_way == true, "far off and no stone: no walk, it waits where it is", #uses)
  start(THERE)
  wb.services = function(flags) if flags == 0x10000 then return { { entry = INN.entry, x = THERE.x, y = THERE.y, z = 10, distance = 120 } } end return {} end
  local o = at(9020, THERE.x + 120, THERE.y)
  o.auras, o.items = SICK, { stone }
  decide(o)
  expect(dest and dest.x == THERE.x and #uses == 0, "a leave on, sick by the inn it was sent to: there to wait", dest and dest.x)
  wb.services = real_services
  -- Half done at the mailbox: finished; nowhere to go: the town's life as before.
  start(THERE)
  memory.resident.post.pending = { id = 7, at = 9030, what = "list" }
  decide(at(9031, INN.x + 60, INN.y))
  expect(reached == 0, "a leave on with a mail receipt awaited: the post finishes it", reached)
  start(false)
  decide(at(9040, INN.x + 20, INN.y))
  expect(inc.rally.shun == nil, "a leave with nowhere to go: calls answered as before")
  expect(dest ~= nil and reached == 0, "a leave with nowhere to go: the post as before", reached)
  start(THERE)
  memory.life.leave.till = 9050
  decide(at(9051, INN.x + 20, INN.y))
  expect(dest == nil and reached == 1, "the hour up, the leave not yet cleared or renewed: life.lua's tick, no walk home", reached)
  memory.life.leave = nil                              -- life.lua: not held any more
  decide(at(9052, INN.x + 20, INN.y))
  expect(dest ~= nil and reached == 1, "the leave cleared: the post again", reached)
  start(THERE, true)
  memory.life.leave.tries = 3
  decide(at(9055, INN.x + 20, INN.y))
  expect(dest ~= nil and reached == 0 and memory.life.leave.there == true, "three towns tried and never reached: home life as before, not sent off again", reached)
  start(THERE, true)
  memory.life.leave.tries = 3
  decide(at(9056, THERE.x + 50, THERE.y))
  decide(at(9057, INN.x + 20, INN.y))
  expect(dest == nil and reached == 2 and memory.life.leave.there == nil, "the last of three was reached: still on leave, and sent off again", reached)
  start(THERE)
  memory.life.leave.from = "Innkeeper Elsewhere"
  decide(at(9060, INN.x + 20, INN.y))
  expect(dest ~= nil, "a leave from another town: the post at home as before")
  -- Arrived, then back by home (a stone pressed as the last way out): sent off again, once in ten minutes.
  start(THERE, true)
  decide(at(9100, INN.x + 20, INN.y))
  expect(memory.life.leave.there == nil, "arrived but back by home: off again", memory.life.leave.there)
  memory.life.leave.there = true
  decide(at(9200, INN.x + 20, INN.y))
  expect(memory.life.leave.there == true, "not again within ten minutes", memory.life.leave.there)
  decide(at(11600, INN.x + 20, INN.y))
  expect(memory.life.leave.there == nil, "ten minutes on: again", memory.life.leave.there)
  start(THERE, true)
  decide(at(9300, THERE.x + 100, THERE.y))
  expect(memory.life.leave.there == true, "where it was sent: left alone", memory.life.leave.there)
  lf.decide, wt.step, wb.services, inc.travel.to = real_decide, real_step, real_services, real_walk
  memory.life, memory.resident.post, memory.shown.items, memory.resident.sick, uses = real_life, real_post, real_items, nil, {}
end

-- Well again: nothing of it left.
o = at(342, INN.x, INN.y, { keeper })
decide(o)
expect(memory.resident.sick == nil, "well again: back to its day", memory.resident.sick)

-- The enemy's inn is never home: an Alliance resident nearer Tarren Mill's inn takes
-- Southshore's; and a home taken before this check, if the enemy's, is given up once.
do
  local real_services, real_creature = wb.services, wb.creature
  local SHAY = { entry = 2388, x = -6, y = -942, z = 57, distance = 100 }
  local ANDERSON = { entry = 2352, x = -857, y = -570, z = 11, distance = 900 }
  wb.services = function() return { SHAY, ANDERSON } end
  wb.creature = function(e) return { name = e == 2388 and "Innkeeper Shay" or "Innkeeper Anderson" } end
  memory.resident = {}
  decide(at(9000, -6, -900))
  expect(memory.resident.inn and memory.resident.inn.name == "Innkeeper Anderson", "an Alliance resident's home is its own side's inn, not the nearer enemy's",
         memory.resident.inn and memory.resident.inn.name)
  memory.resident = { inn = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "Innkeeper Shay" }, home_done = true, bound = true }
  decide(at(9010, -6, -900))
  expect(memory.resident.inn and memory.resident.inn.name == "Innkeeper Anderson" and not memory.resident.home_done,
         "a stored home at the enemy's inn is given up, and a new one taken on our side", memory.resident.inn and memory.resident.inn.name)
  -- A Horde resident waking in Silverpine, 2400 yd from Tarren Mill and 340 from
  -- the Sepulcher's inn, takes Tarren Mill: the residents' town, not the nearest.
  local SEPULCHER = { entry = 6739, x = 511, y = 1636, z = 126, distance = 340 }
  local SHAY_FAR = { entry = 2388, x = -6, y = -942, z = 57, distance = 2400 }
  wb.services = function() return { SEPULCHER, SHAY_FAR } end
  wb.creature = function(e) return { name = e == 2388 and "Innkeeper Shay" or e == 2352 and "Innkeeper Anderson" or "Innkeeper Bates" } end
  local kept = {}
  local real_keep, real_kept = wb.keep, wb.kept
  wb.keep = function(k) kept = k return true end
  wb.kept = function() return kept end
  local orc = at(9020, 257, 1414) orc.race = 2
  memory.resident = {}
  decide(orc)
  expect(memory.resident.inn and memory.resident.inn.name == "Innkeeper Shay", "a resident waking in another zone takes the residents' town of its side",
         memory.resident.inn and memory.resident.inn.name)
  expect(kept.resident and kept.resident.inn and kept.resident.inn.name == "Innkeeper Shay", "and keeps it across restarts", "")
  -- A restart: memory gone, the kept home comes back, wherever it wakes.
  memory.resident = {}
  wb.services = function() return { SEPULCHER } end
  decide(orc)
  expect(memory.resident.inn and memory.resident.inn.name == "Innkeeper Shay", "after a restart the kept home is the home, not the inn nearest the wake",
         memory.resident.inn and memory.resident.inn.name)
  -- A home taken by the older rule at the Sepulcher is given up for Tarren Mill.
  wb.services = function() return { SEPULCHER, SHAY_FAR } end
  kept = {}
  memory.resident = { inn = { entry = 6739, map = 0, x = 511, y = 1636, z = 126, name = "Innkeeper Bates" }, inn_checked = true, home_done = true }
  decide(orc)
  expect(memory.resident.inn and memory.resident.inn.name == "Innkeeper Shay" and not memory.resident.home_done,
         "a home outside the residents' town is given up for it", memory.resident.inn and memory.resident.inn.name)
  -- A home kept under its entry number (names not yet known) is named once they are.
  memory.resident = { inn = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "2388" }, inn_checked = 2, home_done = true }
  decide(orc)
  expect(memory.resident.inn.name == "Innkeeper Shay" and kept.resident and kept.resident.inn and kept.resident.inn.name == "Innkeeper Shay",
         "a home named by its entry is named again, and kept so", memory.resident.inn.name)
  -- Homecoming done is kept with the home: a restart does not send us home again;
  -- a new town does.
  kept = { resident = { inn = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "Innkeeper Shay" }, home = 2388 } }
  memory.resident = {}
  decide(orc)
  expect(memory.resident.home_done == true, "after a restart: home already done in the kept town, no homecoming", tostring(memory.resident.home_done))
  kept = { resident = { inn = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "Innkeeper Shay" } } }
  memory.resident = {}
  decide(orc)
  expect(not memory.resident.home_done, "a kept town never reached (no home kept): homecoming as before", tostring(memory.resident.home_done))
  kept = { resident = { inn = { entry = 6739, map = 0, x = 511, y = 1636, z = 126, name = "Innkeeper Bates" }, home = 6739 } }
  memory.resident = {}
  decide(orc)
  expect(memory.resident.inn.name == "Innkeeper Shay" and not memory.resident.home_done and kept.resident.home == nil,
    "a kept home outside the residents' town: given up, and its homecoming with it", tostring(kept.resident.home))
  -- Home done in memory from before the keeping (#538): written to the kept file once.
  wb.services = function() return { SHAY_FAR } end
  kept = { resident = { inn = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "Innkeeper Shay" } } }
  memory.resident = { inn = { entry = 2388, map = 0, x = -6, y = -942, z = 57, name = "Innkeeper Shay" }, inn_checked = 2, home_done = true, kept_read = true }
  decide(orc)
  expect(kept.resident.home == 2388, "home done in memory before it was kept: written to the kept file", tostring(kept.resident.home))
  wb.keep, wb.kept = real_keep, real_kept
  wb.services, wb.creature = real_services, real_creature
end

-- Our own call says run while answering another's (Tarbel, 16:24): the answer is
-- dropped, the tick is not the answer's, and which step took it is logged (Thrall, 23 Dec).
do
  local said, real_log, real_tell, real_kept, real_keep = {}, wb.log, wb.tell, wb.kept, wb.keep
  local box = {}
  wb.log = function(t) said[#said + 1] = t end
  wb.tell = function() return true end
  wb.kept = function() return box end
  wb.keep = function(t) box = t return true end
  local o = at(9100, -857, -560)
  memory.rally = { n = 1, offers = {}, said = {}, stat = { calls = 1, answered = 1, arrived = 0, lived = 0, offered = 0 },
                   call = { id = "Sordan:1", sent = 9090, need = 2, offers = {}, chosen = {}, picking = false, arrived = 0, foes = 1, total = 30, plan = "run" }, run = { map = 0, x = INN.x, y = INN.y, z = INN.z, name = "Innkeeper Anderson" },
                   answer = { id = "muggor:3", peer = "muggor", map = 0, x = -700, y = -500, at = 9080 } }
  decide(o)
  local line
  for _, t in ipairs(said) do if t:find("our run call Sordan:1: the tick went to", 1, true) then line = t end end
  expect(memory.rally.answer == nil and not memory.rally.defending, "own run call while answering another's: the answer is dropped", tostring(memory.rally.answer))
  expect(line ~= nil and not line:find("answering", 1, true), "and the step that took the tick is logged, not the answer", line)
  local n = #said
  decide(o)
  local again = 0
  for k = n + 1, #said do if said[k]:find("our run call", 1, true) then again = again + 1 end end
  expect(again == 0, "the same step again says nothing", again)
  memory.rally = nil
  wb.log, wb.tell, wb.kept, wb.keep = real_log, real_tell, real_kept, real_keep
end

-- A run's refuge (rally.refuge): home within 800 yd; farther off, the nearest inn of
-- our side if nearer (62 runs began over 1,000 yd from home, 20:25-21:25 23 Dec).
do
  local real_services, real_creature, real_kept, real_keep = wb.services, wb.creature, wb.kept, wb.keep
  local box = {}
  wb.kept = function() return box end
  wb.keep = function(t) box = t return true end
  local ANDERSON = { entry = 2352, x = -857, y = -570, z = 11, distance = 1900 }
  local POINTE = { entry = 2700, x = -1250, y = -2530, z = 22, distance = 180 }
  wb.services = function() return { POINTE, ANDERSON } end
  wb.creature = function(e) return { name = e == 2352 and "Innkeeper Anderson" or "Innkeeper Adams" } end
  memory.resident = { inn = { entry = 2352, map = 0, x = -857, y = -570, z = 11, name = "Innkeeper Anderson" }, inn_checked = 2, home_done = true, bound = true }
  local rally = include("rally")
  decide(at(9200, -1200, -2400))
  local r = rally.refuge and rally.refuge(at(9200, -1200, -2400))
  expect(r and r.name == "Innkeeper Adams", "far from home: the nearest inn of our side is the refuge", r and r.name)
  ANDERSON.distance = 300
  r = rally.refuge(at(9201, -857, -870))
  expect(r and r.name == "Innkeeper Anderson", "within 800 yd of home: home is the refuge", r and r.name)
  wb.services, wb.creature, wb.kept, wb.keep = real_services, real_creature, real_kept, real_keep
end

-- Emotes: asked once every tick, before anything else; never the tick's taker; a fault in it costs no tick.
do
  local em = inc.emotes or include("emotes")
  local real_tick, asked = em.tick, 0
  local real_kept, real_keep, box = wb.kept, wb.keep, {}
  wb.kept = function() return box end
  wb.keep = function(t) box = t return true end
  em.tick = function(o) asked = asked + 1 return false end
  decide(at(9300, INN.x, INN.y))
  decide(at(9301, INN.x, INN.y))
  expect(asked == 2, "emotes.tick is asked once a tick", asked)
  em.tick = function() error("no such emote") end
  local real_log = wb.log
  local faults = 0
  rawset(wb, "log", function(t) if string.find(t, "resident: emotes: ", 1, true) then faults = faults + 1 end end)
  local ok1 = pcall(decide, at(9302, INN.x, INN.y))
  local ok2 = pcall(decide, at(9303, INN.x, INN.y))
  rawset(wb, "log", real_log)
  expect(ok1 and ok2 and faults == 1, "a fault in emotes: no error, said once", tostring(ok1) .. " " .. faults)
  em.tick, memory.emotes_fault = real_tick, nil
  wb.kept, wb.keep = real_kept, real_keep
end

-- On a flight path (travel.flying): nothing else that tick; a fault in it costs no tick.
do
  local tr = inc.travel or include("travel")
  local lf = inc.life or include("life")
  local real_flying, real_decide = tr.flying, lf.decide
  local real_kept, real_keep, box = wb.kept, wb.keep, {}
  wb.kept = function() return box end
  wb.keep = function(t) box = t return true end
  local reached = 0
  local function fight(tick) local o = at(tick, INN.x, INN.y) o.in_combat = true return o end
  lf.decide = function() reached = reached + 1 end
  tr.flying = function() return true end
  decide(at(9310, INN.x, INN.y))
  decide(fight(9311))
  expect(reached == 0, "in the air: nothing else is begun, in a fight or out", reached)
  expect((inc.rally or include("rally")).aloft == true, "in the air: rally is told, so no call is answered")
  tr.flying = function() return false end
  decide(fight(9312))
  local on_ground = reached
  expect((inc.rally or include("rally")).aloft == false, "on the ground: rally is told so again")
  tr.flying = function() error("no air") end
  local real_log, faults = wb.log, 0
  rawset(wb, "log", function(t) if string.find(t, "resident: travel.flying: ", 1, true) then faults = faults + 1 end end)
  local ok1 = pcall(decide, fight(9313))
  local ok2 = pcall(decide, fight(9314))
  rawset(wb, "log", real_log)
  expect(ok1 and ok2 and faults == 1 and reached == on_ground + 2, "a fault in travel.flying: no error, said once, the tick goes on", tostring(ok1) .. " " .. faults .. " " .. reached .. " " .. on_ground)
  tr.flying = nil
  expect(pcall(decide, fight(9315)) and reached == on_ground + 3, "a travel.lua without flying: the tick goes on", reached)
  tr.flying, lf.decide, memory.flying_fault = real_flying, real_decide, nil
  wb.kept, wb.keep = real_kept, real_keep
end

-- The Deeprun tunnel: open to the Alliance's residents and not to the Horde's; on its map the tick is
-- travel.tunnel's, before the town's, the watch and life, and a battleground's invitation is still seen.
do
  local tr, lf, wt, dy = inc.travel, inc.life, inc.watch, inc.days
  local real_tunnel, real_decide, real_step, real_days, real_tunnels = tr.tunnel, lf.decide, wt.step, dy.step, tr.tunnels
  local real_post, real_home, real_life = memory.resident.post, memory.resident.home_done, memory.life
  local walked, lived, watched, asked, inside = 0, 0, 0, 0, true
  memory.resident.post, memory.resident.home_done, memory.life = { due = false, takes = 0, skip = {} }, true, {}
  tr.tunnel = function(o) if o.map ~= 369 or not inside then return false end walked = walked + 1 return true end
  lf.decide = function() lived = lived + 1 end
  wt.step = function() watched = watched + 1 return false end
  dy.step = function() asked = asked + 1 return false end
  local function tick(n, map, race) local o = at(n, 0, 1200) o.map, o.race = map, race decide(o) end
  tick(9400, 369, 1)
  expect(tr.tunnels == true and walked == 1 and lived == 0 and watched == 0, "in the tunnel: the tick is travel.tunnel's", walked .. " " .. lived .. " " .. watched)
  expect(asked == 1, "and a battleground is still asked after", asked)
  inside = false                                           -- a fight or a death there: travel.tunnel leaves the tick
  tick(9401, 369, 1)
  expect(lived == 1, "a fight in there is life's", lived)
  tick(9402, 0, 2)
  expect(tr.tunnels == false and lived == 2, "the Horde has no tunnel", tostring(tr.tunnels))
  tick(9403, 0, 3)
  expect(tr.tunnels == true and lived == 3, "a dwarf on the surface: open, and the tick goes on", tostring(tr.tunnels))
  tr.tunnel, lf.decide, wt.step, dy.step, tr.tunnels = real_tunnel, real_decide, real_step, real_days, real_tunnels
  memory.resident.post, memory.resident.home_done, memory.life = real_post, real_home, real_life
end

-- A long walk of our own: not begun on watch or in a queue, and once begun to the riding
-- trainer no watch, queue or brewing half hour takes it over.
do
  local gate, rl = inc.errands.trip_gate, inc.rally
  local watching = rl.watching
  local function field(status) local o = at(9300, INN.x, INN.y) o.battlefields = { { type = 2, status = status } } return o end
  rl.watching = false
  expect(gate(at(9300, INN.x, INN.y)) == true and gate(field("none")) == true, "no watch, no queue: a trip may begin")
  expect(gate(field("queued")) == false and gate(field("invited")) == false, "in a queue or invited: no trip begins")
  rl.watching = true
  expect(gate(at(9300, INN.x, INN.y)) == false, "on watch: no trip begins")
  rl.watching = watching
  local lf, wt, dy, real_mount, real_life = inc.life, inc.watch, inc.days, memory.mount, memory.life
  local real_decide, real_step, real_days = lf.decide, wt.step, dy.step
  local seen, may = nil, nil
  lf.decide = function() end
  wt.step = function(_, inn) seen = inn and inn.name or "none" return false end
  dy.step = function(_, _, f) may = f return false end
  local real_post, real_items = memory.resident.post, memory.shown.items
  memory.life, memory.resident.home_done, memory.resident.post, memory.resident.sick = {}, true, { due = false, takes = 0, skip = {} }, nil
  memory.mount = { trip = { at = 9300 } }
  decide(at(9301, INN.x + 20, INN.y))
  expect(seen == "none" and may == false, "on the riding trip: the watch stands down, no queue is joined", tostring(seen) .. " " .. tostring(may))
  memory.mount = {}
  local mk, er, keep = inc.market, inc.errands, nil
  local real_buy, real_by = mk.buy, er.put_by
  mk.buy = function(_, want) keep = want.keep return false end
  er.put_by = nil
  decide(at(9302, INN.x + 20, INN.y))
  local before = keep
  er.put_by = function() return 2500 end
  decide(at(9303, INN.x + 20, INN.y))
  expect(before and keep == before + 2500, "what is set aside for riding is kept from the auction house", tostring(before) .. " " .. tostring(keep))
  mk.buy, er.put_by = real_buy, real_by
  expect(seen == memory.resident.inn.name and may ~= false, "the trip over: both as before", tostring(seen) .. " " .. tostring(may))
  lf.decide, wt.step, dy.step, memory.mount, memory.life = real_decide, real_step, real_days, real_mount, real_life
  memory.resident.post, memory.shown.items = real_post, real_items
end

-- The towns to leave for (life.lua leave_zone, side.towns): our own side's inns on this map,
-- on wb.friendly's word, with the levels of the ground round them; none without that word.
do
  local real_life, real_services, real_creature = inc.life.decide, wb.services, wb.creature
  local real_kept, real_keep, box = wb.kept, wb.keep, {}
  wb.kept = function() return box end
  wb.keep = function(t) box = t return true end
  local got
  inc.life.decide = function(_, side) got = side end
  -- As the client answers: who is hostile to us (Innkeeper Shay) is not in the list.
  wb.services = function() return {
    { entry = 2352, faction = 12, x = -857, y = -570, z = 11, distance = 10 },
    { entry = 2700, faction = 12, x = -1250, y = -2530, z = 22, distance = 2000 },
    { entry = 14731, faction = 12, x = -622, y = -4583, z = 12, distance = 2100 },   -- (cut off: never offered)
    { entry = 6740, faction = 12, x = -8867, y = 673, z = 97, distance = 9000 } } end
  local asked = 0
  wb.creature = function(e) return { name = ({ [2352] = "Innkeeper Anderson", [2700] = "Innkeeper Adams", [2388] = "Innkeeper Shay", [6740] = "Innkeeper Allison" })[e] } end
  local function run(tick)
    got = nil
    for t = tick, tick + 40 do                         -- (a fight: the tick is life's)
      local o = at(t, INN.x, INN.y)
      o.in_combat = true
      decide(o)
      if got then break end
    end
    return got
  end
  local side = run(9400)
  expect(side and side.towns == nil and #side.hubs == 1, "no wb.friendly: no towns, the one hub as before", side and tostring(side.towns))
  rawset(wb, "friendly", function(f) return f == 12 end)
  rawset(wb, "ground_levels", function(map, x, y) asked = asked + 1 if y < -2000 then return 33, 38 end end)
  side = run(12000)
  expect(side and side.towns == nil and asked == 0, "no leave on: no list built, the ground not asked", asked)
  local foes = {}
  for _, t in ipairs(side and side.theirs or {}) do foes[#foes + 1] = string.format("%s %d %d", t.name, t.x, t.y) end
  expect(table.concat(foes, ", ") == "Innkeeper Shay -6 -942", "the other side's inn beside ours is given though the client lists no hostile innkeeper (side.theirs)", table.concat(foes, ", "))
  memory.life = type(memory.life) == "table" and memory.life or {}
  local real_leave = memory.life.leave
  -- On leave: the ground by the enemy's town beside ours is closed too, once an hour of it,
  -- and never the town we were sent to.
  do
    local Q, closed = inc.quest, {}
    local real_contest = Q.contest
    Q.contest = function(_, x, y, r, ticks) closed[#closed + 1] = string.format("%d %d %d %d", x, y, r, ticks) end
    local function away(to, more)
      closed = {}
      memory.life.leave = { till = 26000, map = 0, from = "Innkeeper Anderson", level = 41, to = to, there = true }
      for k, v in pairs(more or {}) do memory.life.leave[k] = v end
      for t = 12050, 12060 do
        local o = at(t, -1250, -2500)
        o.in_combat = true
        decide(o)
      end
      return table.concat(closed, ", ")
    end
    local far = { name = "Innkeeper Adams", map = 0, x = -1250, y = -2530, z = 22 }
    local got1 = away(far)
    expect(got1 == "-6 -942 1000 13950", "on leave: 1,000 yd round the other side's inn closed till the hour's end, once", got1)
    memory.life.leave.till, closed = 40400, {}
    decide(at(26001, -1250, -2500))
    expect(#closed == 1, "the hour renewed: closed again", #closed)
    got1 = away({ name = "Near", map = 0, x = 300, y = -1700, z = 0 })
    expect(got1 == "-6 -942 658 13950", "sent to a town 758 yd from it: closed short of that town", got1)
    -- However far off we stand when the hour begins.
    closed = {}
    memory.life.leave = { till = 60000, map = 0, from = "Innkeeper Anderson", level = 41, to = far, there = true }
    decide(at(50000, -1250, -6500))
    expect(#closed == 1, "5,000 yd off when the hour begins: closed all the same", #closed)
    got1 = away(far, { no_way = true }) .. away(false)
    expect(got1 == "", "a town we cannot reach, or nowhere to go: nothing closed", got1)
    Q.contest = real_contest
    memory.life.leave = real_leave
  end
  memory.life.leave = { till = 99999, map = 0, from = "Innkeeper Anderson", level = 41 }
  side = run(12100)
  local names = {}
  for _, t in ipairs(side and side.towns or {}) do names[#names + 1] = t.name .. " " .. t.from .. "-" .. t.to end
  expect(side and #side.hubs == 1 and table.concat(names, ", ") == "Innkeeper Anderson 81-80, Innkeeper Adams 31-41",
         "a leave on: our side's inns within 3,500 yd with the ground's levels (unknown fits nobody), not the enemy's; the hub still the one inn", table.concat(names, ", "))
  memory.life.leave = real_leave
  rawset(wb, "friendly", nil)
  rawset(wb, "ground_levels", nil)
  inc.life.decide, wb.services, wb.creature, wb.kept, wb.keep = real_life, real_services, real_creature, real_kept, real_keep
end

-- Moving house (Thrall, 24 Dec): the town closed to us more than half of the last three hours,
-- and we stand at the inn a leave sent us to: that inn is home. Once in six hours at most.
do
  local real_life, real_services, real_creature = inc.life.decide, wb.services, wb.creature
  local real_kept, real_keep, box = wb.kept, wb.keep, {}
  wb.kept = function() return box end
  wb.keep = function(t) box = t return true end
  inc.life.decide = function() end
  local ANDERSON = { entry = 2352, map = 0, x = -857, y = -570, z = 11, name = "Innkeeper Anderson", faction = 12 }
  local ADAMS = { entry = 2700, map = 0, x = -1250, y = -2530, z = 22, name = "Innkeeper Adams", faction = 12 }
  wb.services = function() return { { entry = 2352, faction = 12, x = -857, y = -570, z = 11, distance = 2000 },
                                    { entry = 2700, faction = 12, x = -1250, y = -2530, z = 22, distance = 5 } } end
  wb.creature = function(e) return { name = e == 2352 and "Innkeeper Anderson" or "Innkeeper Adams" } end
  local function home(inn, shut)
    memory.resident = { inn = { entry = inn.entry, map = 0, x = inn.x, y = inn.y, z = inn.z, name = inn.name, faction = 12, moved = inn.moved },
                        inn_checked = 2, home_done = true, bound = true, kept_read = true, shut = shut }
  end
  local function leave(from, to)
    memory.life = { leave = { till = 10 ^ 9, map = 0, from = from.name, level = 41, there = true, to = to } }
  end
  local base = 2016000                      -- a multiple of 240: a whole minute
  local function minutes(from_minute, n)
    for m = from_minute, from_minute + n - 1 do
      local o = at(base + m * 240, ADAMS.x + 10, ADAMS.y)
      o.in_combat = true
      decide(o)
    end
  end
  home(ANDERSON)
  leave(ANDERSON, ADAMS)
  minutes(0, 90)
  expect(memory.resident.inn.entry == 2352, "closed 90 of 180 minutes: not more than half, home stays", memory.resident.inn.entry)
  minutes(90, 1)
  local r = memory.resident
  expect(r.inn.entry == 2700 and type(r.inn.moved) == "number" and not r.bound and r.home_done == true and memory.life.leave == nil,
         "closed 91 of 180 minutes, at the inn the leave sent us to: that inn is home, to be bound at; the leave is over", r.inn.entry)
  expect(box.resident and box.resident.inn and box.resident.inn.entry == 2700 and box.resident.inn.moved == r.inn.moved,
         "the new home and the time of the move are kept", box.resident and box.resident.inn and box.resident.inn.entry)
  -- After a restart the moved home is read back and not given up for the residents' town.
  memory.resident = nil
  local o = at(base + 92 * 240, ADAMS.x + 10, ADAMS.y)
  o.in_combat = true
  decide(o)
  expect(memory.resident.inn and memory.resident.inn.entry == 2700 and type(memory.resident.inn.moved) == "number",
         "read back after a restart: still home, not given up for the residents' town", memory.resident.inn and memory.resident.inn.entry)
  -- Within six hours no second move, however long the new town is closed; after six, yes.
  local moved = memory.resident.inn.moved
  ADAMS.moved = moved
  home(ADAMS)
  leave(ADAMS, ANDERSON)
  for m = 100, 300 do
    local o2 = at(base + m * 240, ANDERSON.x + 10, ANDERSON.y)
    o2.in_combat = true
    decide(o2)
  end
  expect(memory.resident.inn.entry == 2700, "closed again within six hours of the move: no second move", memory.resident.inn.entry)
  for m = 301, 460 do
    local o2 = at(base + m * 240, ANDERSON.x + 10, ANDERSON.y)
    o2.in_combat = true
    decide(o2)
  end
  expect(memory.resident.inn.entry == 2352, "six hours after the move, still closed: it may move again", memory.resident.inn.entry)
  -- Not at the inn, or the leave not from our inn: counted or not, no move.
  ADAMS.moved = nil
  home(ANDERSON)
  leave(ANDERSON, ADAMS)
  for m = 500, 640 do
    local o2 = at(base + m * 240, ADAMS.x + 900, ADAMS.y)
    o2.in_combat = true
    decide(o2)
  end
  expect(memory.resident.inn.entry == 2352, "closed long enough but 900 yd from the inn we were sent to: no move", memory.resident.inn.entry)
  -- A count of another shape (memory from before this): no error, begun again.
  home(ANDERSON, "old")
  leave(ANDERSON, ADAMS)
  local ok = pcall(minutes, 700, 2)
  expect(ok and type(memory.resident.shut) == "table", "a count of another shape: no error, begun again", tostring(ok))
  -- A town we cannot reach: every way refused for an hour, four times: to another town of ours,
  -- and that one is home once we stand there (Merbel, 25 Dec).
  local real_to, real_home, how = inc.travel.to, wb.home, "stuck"
  wb.home = function() return 0, -8950, -132, 83, 1 end        -- Northshire: where it began.
  inc.travel.to = function() return how end
  local FAR = { x = -8800, y = -67 }
  local function lost(moved)
    ADAMS.moved, ANDERSON.moved = nil, moved
    home(ANDERSON)
    memory.resident.bound, memory.life = nil, {}
  end
  local function tries(from_minute, n, x, each)          -- a try every fifteen minutes
    for i = 0, n - 1 do
      local o2 = at(base + (from_minute + i * (each or 15)) * 240, x or FAR.x, FAR.y)
      memory.resident.wait = nil
      decide(o2)
    end
  end
  lost()
  tries(1000, 4)
  expect(memory.life.leave == nil and memory.resident.no_way.n == 4, "no way to its inn for 45 minutes: it goes on trying", memory.resident.no_way and memory.resident.no_way.n)
  tries(1060, 1)
  local L = memory.life.leave
  expect(type(L) == "table" and L.no_way == true and L.from == ANDERSON.name and L.map == 0 and L.till == base + 1060 * 240 + 14400 and L.to == nil,
         "an hour of it: a leave from there, life.lua to pick the town", L and L.from)
  lost()
  tries(1100, 2, nil, 60)
  expect(memory.life.leave == nil, "an hour, but refused twice only: not yet")
  lost()
  tries(1300, 4) tries(1420, 1)
  expect(memory.life.leave == nil and memory.resident.no_way.n == 1, "over an hour without a try: begun anew", memory.resident.no_way.n)
  lost()
  tries(1500, 4) tries(1560, 1, FAR.x + 600)
  expect(memory.life.leave == nil and memory.resident.no_way.n == 1, "600 yd nearer: begun anew", memory.resident.no_way.n)
  lost()
  how = "there"
  tries(1600, 5)
  expect(memory.life.leave == nil and memory.resident.no_way == nil, "by the inn, its keeper out of sight: not counted")
  how = "stuck"
  lost()
  memory.resident.bound = true
  tries(1700, 5)
  expect(memory.life.leave == nil, "bound there: not counted, the hearthstone takes it home")
  lost(at(base + 1750 * 240, 0, 0).time)
  tries(1800, 5)
  expect(memory.life.leave == nil, "moved within six hours: no other town yet")
  lost()
  memory.life.leave = { till = base + 1900 * 240 + 14000, map = 0, from = ANDERSON.name, to = false }
  tries(1900, 1) tries(1915, 3) tries(1959, 1)
  expect(not memory.life.leave.no_way, "a leave already on: left as it is")
  lost()
  memory.resident.no_way = "old"
  expect(pcall(tries, 2000, 1) and memory.resident.no_way.n == 1, "a count of another shape: no error, begun anew")
  -- The town reached: home at once, no ninety minutes; not before we stand there.
  lost()
  memory.life.leave = { till = 10 ^ 9, map = 0, from = ANDERSON.name, no_way = true, to = ADAMS }
  local o3 = at(base + 2100 * 240, ADAMS.x + 10, ADAMS.y)
  o3.in_combat = true
  decide(o3)
  expect(memory.resident.inn.entry == 2352, "on the way there: home not moved yet", memory.resident.inn.entry)
  memory.life.leave.there = true
  o3.tick, o3.time = o3.tick + 240, o3.time + 60
  decide(o3)
  expect(memory.resident.inn.entry == 2700 and memory.life.leave == nil and next(memory.resident.shut or {}) == nil,
         "at the inn of the town we could reach: that is home", memory.resident.inn.entry)
  inc.travel.to, wb.home = real_to, real_home
  memory.life, memory.resident = nil, nil
  inc.life.decide, wb.services, wb.creature, wb.kept, wb.keep = real_life, real_services, real_creature, real_kept, real_keep
end

-- Converted (the owner, 26 Dec): what was brought along is written once, and not for those who always were residents.
do
  local kept, keep, honor, log, shown = rawget(wb, "kept"), rawget(wb, "keep"), rawget(wb, "honor"), rawget(wb, "log"), memory.shown
  local file, writes, said, h = { mount = { x = 1 }, resident = { other = 5 } }, 0, {}, nil
  rawset(wb, "kept", function() return file end)
  rawset(wb, "keep", function(k) file = k writes = writes + 1 return true end)
  rawset(wb, "log", function(t) if string.find(t, "converted", 1, true) then said[#said + 1] = t end end)
  local n = 900000
  memory.resident = memory.resident or {}
  local function live(times) for _ = 1, times do n = n + 1 local o = at(n, INN.x, INN.y, { keeper }) o.level, o.money, o.z = 50, 0, INN.z decide(o) end end
  local function mine() return type(file.resident) == "table" and file.resident.converted or nil end
  memory.resident.converted_done = nil
  live(3)
  expect(mine() == nil and #said == 0, "one who always was a resident: nothing written", #said)
  expect(not pcall(on_input, "converted") and mine() == nil, "without a date: refused", "taken")
  on_input("converted 1798304625")
  local c = mine()
  expect(c and c.level == 50 and c.money == 0 and c.at == 1798304625 and c.clock == math.floor(n / 4) and c.kills == nil and file.mount.x == 1 and file.resident.other == 5, "converted on a client without wb.honor: the moment is written, the rest of the file stands", c and tostring(c.kills))
  expect(type(file.lineage) == "table" and file.lineage.life and file.lineage.life.converted == c.at or memory.lineage.rec.life.converted == c.at, "and its life's record says so: no parent yet", "no")
  local at_first = c.at
  live(3)
  -- A new client: not in the world yet (nil), then it can say.
  rawset(wb, "honor", function() return h end)
  memory.resident.converted_done = nil
  live(2)
  expect(mine().kills == nil, "asked before it can say: nothing yet", tostring(mine().kills))
  h = { honor = 75000, kills = 1200, arena = 0, earned = 0 }
  live(2)
  expect(mine().kills == 1200 and mine().honor == 75000 and mine().at == at_first and mine().counted > at_first, "and then its kills and honor, with their own moment", tostring(mine().kills))
  h = { honor = 75000, kills = 1300, arena = 0, earned = 0 }

  on_input("converted 1798399999")
  memory.resident.converted_done = nil
  live(3)
  expect(mine().kills == 1200 and mine().at == at_first, "said twice, or after a restart: the first word stands", mine().kills)
  -- One of a dungeon five: the same record, a parent like any other, and its party's last orders gone.
  file = { assigned = "sfk", ordered = "sfk", shooters = { a = 1 } }
  memory.resident.converted_done = nil
  memory.lineage.rec.life.converted = nil
  on_input("joined 1798310000")
  live(3)
  expect(mine() and mine().joined and mine().at == 1798310000 and memory.lineage.rec.life.converted == nil and not file.assigned and not file.ordered and file.shooters.a == 1,
         "one of a dungeon five: its orders gone, what it learned stays, and it may be a parent", tostring(memory.lineage.rec.life.converted))
  local leave, left, name = rawget(wb, "leave_party"), 0, rawget(wb, "name")
  rawset(wb, "leave_party", function() left = left + 1 end)
  rawset(wb, "name", "Bertok")
  memory.shown.party = {}
  on_input("joined 1798310000")
  memory.shown.party = { { name = "Husdan" } }
  on_input("joined 1798310000")
  expect(left == 1, "it leaves its old party, if it is in one", left)
  memory.lineage.rec.record.friends = { Husdan = 2000, Other = 3 }
  on_input("companions 1738 Husdan Berbel Bertok")
  local f = memory.lineage.rec.record.friends
  expect(f.Husdan == 2000 and f.Berbel == 1738 and f.Bertok == nil and f.Other == 3, "companions of before are friends in its record, itself not", tostring(f.Berbel))
  rawset(wb, "leave_party", leave) rawset(wb, "name", name)
  rawset(wb, "kept", kept) rawset(wb, "keep", keep) rawset(wb, "honor", honor) rawset(wb, "log", log)
  memory.shown = shown
end

-- A new resident in Stormwind, before the server has told any innkeeper's name: Southshore all the same (Valdan, 26 Dec).
do
  local mem, old = memory, {}
  local function put(k, f) old[k] = old[k] == nil and (rawget(wb, k) or false) or old[k] rawset(wb, k, f) end
  local function first(anderson)
    memory = {}
    put("kept", function() return {} end)
    put("creature", function() return nil end)
    put("creature_name", function() return nil end)
    put("services", function(flags) return flags == 0x10000 and { { entry = 6740, x = -8867, y = 673, z = 97, distance = 60 }, { entry = anderson, x = INN.x, y = INN.y, z = INN.z, distance = 8100 } } or {} end)
    decide(at(950000, -8890, 616, {}))
    return memory.resident and memory.resident.inn and memory.resident.inn.entry
  end
  local got, other = first(2352), first(999999)
  expect(got == 2352 and other == 6740, "no name known yet: the residents' town by its number; without one, the inn near by", tostring(got) .. " " .. tostring(other))
  memory = mem
  for k, f in pairs(old) do rawset(wb, k, f or nil) end
end

-- No way on foot to a town never lived in: the hearthstone to the old home, and from there on (Varbel, 26 Dec).
do
  local mem, tr, lf = memory, inc.travel, inc.life
  local to, decide_life, old = tr.to, lf.decide, {}
  local function put(k, f) if old[k] == nil then old[k] = rawget(wb, k) or false end rawset(wb, k, f) end
  local hx, cool, used, walks = 1676, 0, {}, 0
  put("home", function() return 0, hx, 1678, 121, 85 end)
  put("cooldown", function() return cool end)
  put("resident_use_item", function(g) used[#used + 1] = g return true, 1 end)
  put("items", function() return { { guid = "4000000000004a4f", entry = 6948, bag = 255, slot = 23 } } end)
  put("kept", function() return {} end)
  put("mail_check", nil)
  tr.to = function() walks = walks + 1 return "stuck" end
  lf.decide = function() end
  local tick = 970000
  local function live(n, change, moved)
    used, walks = {}, 0
    memory = { resident = { inn = { entry = 2352, map = 0, x = INN.x, y = INN.y, z = INN.z, name = "Innkeeper Anderson", moved = moved }, inn_checked = 3, set_out = true } }
    for _ = 1, n do tick = tick + 1 local o = at(tick, 1849, -2147) if change then change(o) end decide(o) end
  end
  live(30)
  expect(#used == 1 and walks == 1, "no way to the new town: the stone, once, and still while it is cast", #used .. " " .. walks)
  for _ = 1, 40 do tick = tick + 1 decide(at(tick, 1676, 1678)) end
  expect(#used == 1 and walks > 1, "set down at the old home: the way is asked again, no second stone there", #used .. " " .. walks)
  live(5, function(o) o.in_combat = true end)
  expect(#used == 0, "not in a fight", #used)
  live(5, function() memory.resident.home_done = true end)
  expect(#used == 1, "one who gave the first walk up (home_done), and was never bound there: the stone too", #used)
  cool = 900 live(5) cool = 0
  expect(#used == 0, "not while the stone is cold", #used)
  live(5, nil, 5)
  expect(#used == 0, "one who moved house does not go back to where it left", #used)
  hx = 1849 + 100
  put("home", function() return 0, hx, -2147, 60, 85 end)
  live(5)
  expect(#used == 0, "the old home is here: nothing gained by the stone", #used)
  tr.to, lf.decide, memory = to, decide_life, mem
  for k, f in pairs(old) do rawset(wb, k, f or nil) end
end

-- Before the first long walk: the mail that waits, then lessons and what else errands wants, then home (Valdan, 26 Dec).
-- The client's answers and errands' are played; what errands does by itself is errands.lua's own check.
do
  local mem, er, tr = memory, inc.errands, inc.travel
  local was = { step = er.step, to = tr.to, decide = inc.life.decide, watch = inc.watch.step }
  local old = {}
  local function put(k, f) old[k] = rawget(wb, k) rawset(wb, k, f) end
  local STORM = { entry = 6740, x = -8867, y = 673, z = 97, distance = 60 }
  local waits, busy, calls, went, lived = true, 0, 0, {}, 0
  put("services", function(f) return f == 0x10000 and { STORM, { entry = 2352, x = INN.x, y = INN.y, z = INN.z, distance = 8100 } } or {} end)
  put("creature", function(e) return { name = e == 2352 and "Innkeeper Anderson" or "Innkeeper Allison" } end)
  put("friendly", function() return true end)
  put("kept", function() return {} end)
  put("mail_check", function() return true end)
  put("home", function() return 0, STORM.x + 900, STORM.y, STORM.z, 1 end)      -- not bound at home yet: no walk to bind there first
  put("mail_waiting", function() return waits end)
  mails = {}
  tr.to = function(o, to) went[#went + 1] = to return (o.x - to.x) ^ 2 + (o.y - to.y) ^ 2 < 900 and "there" or "going" end
  er.step = function() calls = calls + 1 busy = busy - 1 return busy >= 0 end
  inc.life.decide = function() lived = lived + 1 end
  inc.watch.step = function() return false end
  local tick = 960000
  local function live(n, x, y, change)
    went = {}
    for _ = 1, n do tick = tick + 1 local o = at(tick, x, y) if change then change(o) end decide(o) end
  end
  local function toward(p) local t = went[#went] return t and t.x == p.x and t.y == p.y end
  memory = {}
  live(4, -8950, 132)
  expect(#went == 0 and calls == 0, "far from its new town: asked first whether mail waits", #went .. " " .. calls)
  live(8, -8950, 132)
  expect(toward(STORM) and calls == 0, "mail waits: to the nearest inn of ours, not home", went[#went] and went[#went].x)
  memory.resident.post = { due = false, takes = 0, skip = {}, checked = tick }       -- fetched
  busy = 6
  live(5, STORM.x, STORM.y)
  expect(calls == 5 and not toward(INN), "the mail fetched: errands has its turn, home waits", calls .. " " .. tostring(toward(INN)))
  memory.errands = { job = { trip = {} } } busy = 0
  local before = lived
  live(4, STORM.x, STORM.y)
  expect(lived == before + 4 and not toward(INN), "hurt on the way to a trainer: life rests it, no walk home begins", lived - before)
  memory.errands = nil
  live(5, STORM.x, STORM.y)
  expect(memory.resident.set_out and toward(INN), "nothing left to do here: home", went[#went] and went[#went].x)
  calls = 0
  live(8, STORM.x + 300, STORM.y)
  expect(toward(INN) and calls == 0, "and not again on the way", calls)
  -- The town's own inn is the nearest: its mail waits for the homecoming (Varbel, 26 Dec: "to Innkeeper Shay first").
  local both = wb.services
  rawset(wb, "services", function(f) return f == 0x10000 and { { entry = 2352, x = INN.x, y = INN.y, z = INN.z, distance = 1999 } } or {} end)
  memory, waits, calls, busy = {}, true, 0, 0
  live(16, INN.x + 2000, INN.y)
  expect(not memory.resident.mail_at and memory.resident.set_out, "the nearest inn is the town's own: straight home", tostring(memory.resident.mail_at))
  rawset(wb, "services", both)
  memory, waits, calls, busy = {}, false, 0, 0
  live(16, -8950, 132)
  expect(memory.resident.set_out and toward(INN) and not toward(STORM), "no mail: no way to a mailbox")
  memory, calls = {}, 0
  live(3, INN.x + 1000, INN.y)
  expect(calls == 0 and toward(INN), "a town near by is walked to at once", calls)

  -- On a map without a residents' town: the nearest inn of ours with creatures of our level round it.
  local CAVE = { entry = 18542, x = -8159, y = -4859, z = -25, distance = 7500 }      -- an inn, no flight master
  local RAZOR = { entry = 6928, x = 340, y = -4686, z = 16, distance = 600 }
  local TANARIS, EVERLOOK = { entry = 7733, x = -7158, y = -3841, z = 9, distance = 6600 }, { entry = 11118, x = 6695, y = -4673, z = 721, distance = 7300 }
  put("services", function(f) return f == 0x10000 and { RAZOR, TANARIS, EVERLOOK, CAVE } or
    f == 0x2000 and { { x = 340, y = -4600, z = 16, distance = 500 }, { x = -7044, y = -3779, z = 9, distance = 6600 }, { x = 6815, y = -4610, z = 721, distance = 7300 } } or {} end)
  put("creature", function() return { name = "Innkeeper" } end)
  local ground = { [340] = { 5, 10 }, [-7158] = { 40, 45 }, [6695] = { 53, 57 }, [-8159] = { 43, 49 } }
  put("ground_levels", function(_, x) for at_x, g in pairs(ground) do if math.abs(x - at_x) < 301 then return g[1], g[2] end end end)
  local function town_of(level, race)
    memory = {}
    live(1, -618, -4251, function(o) o.map, o.level, o.race = 1, level, race end)
    return memory.resident.inn and memory.resident.inn.entry
  end
  local got = { town_of(55, 2), town_of(42, 2), town_of(8, 2), town_of(50, 2) }
  expect(got[1] == 11118 and got[2] == 7733 and got[3] == 6928, "the town follows from level and ground: 55, 42 and 8", table.concat(got, " "))
  expect(got[4] == 7733, "50: the ground nearest below, not the stronger and not an inn without a town", got[4])
  local function kept_cave(done)
    memory = { resident = { inn = { entry = 18542, map = 1, x = CAVE.x, y = CAVE.y, z = CAVE.z, name = "Innkeeper" }, home_done = done, bound = true } }
    live(1, -618, -4251, function(o) o.map, o.level, o.race = 1, 50, 2 end)
    return memory.resident.inn and memory.resident.inn.entry
  end
  got = { kept_cave(nil), kept_cave(true) }
  expect(got[1] == 7733 and got[2] == 18542, "a town chosen by the older rule and never reached: chosen afresh; one lived in stays", table.concat(got, " "))
  -- The draenei's isles, to one of 49: all of it grey, so no town there; the boat, and a town where it lands. The boat
  -- itself is played (ride.lua has checks of its own): this proves when it is asked for and what comes after.
  do
    local ride = include("ride")
    local step, state, rides, resting = ride.step, "going", 0, ride.resting
    ride.step = function(_, route) rides = rides + 1 return state end
    for _, k in ipairs({ "transports", "board", "alight" }) do put(k, function() return {} end) end
    put("riding", function() return state == "riding" and "1f" or nil end)
    local isle = { entry = 17553, x = -2059, y = -11897, z = 46, distance = 2600 }
    -- The isles share their map with Outland: a town there, far above us, as the client answers (Valgor, 26 Dec).
    local hold = { entry = 16826, x = -708, y = 2740, z = 94, distance = 17000 }
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { isle, hold } or {} end)
    ground = { [-2059] = { 9, 20 }, [-708] = { 58, 62 } }
    local function on(n, level, map, f)
      rides = 0
      live(n, -3961, -13931, function(o) o.map, o.level, o.race = map, level, 11 if f then f(o) end end)
      return memory.resident.inn and memory.resident.inn.entry
    end
    memory = {}
    local a = on(3, 18, 530)
    expect(a == 17553 and rides == 0, "18 on the draenei's isles: a town there, no boat", tostring(a) .. " " .. rides)
    memory = {}
    a = on(5, 49, 530)
    expect(a == nil and rides == 4 and memory.resident.off and memory.resident.off.to.map == 1, "49: all grey: no town there, to the boat", tostring(a) .. " " .. rides)
    a = on(3, 49, 530, function(o) o.in_combat = true end)
    expect(rides == 0 and a == nil, "in a fight: life.lua's", rides)
    state = "riding"
    a = on(3, 49, 1, function(o) o.in_combat = true end)
    expect(rides == 3 and a == nil, "aboard, the far map already: still the boat's, no town asked for", tostring(a) .. " " .. rides)
    -- A lift on the way to the pier, as wb.transports() shows one: ours to step off, not the boat to wait on.
    local off, up = 0, false
    put("transports", function() return { { guid = "1f", entry = 11898, lift = true, waiting = up, map = 1, x = -4665, y = -1828, z = up and 86 or -44, stops = {} } } end)
    put("alight", function() off = off + 1 return true end)
    on(3, 49, 1)
    expect(rides == 0 and off == 0, "on a lift that moves: the boat is not asked, and we stand", rides .. " " .. off)
    up = true
    on(1, 49, 1)
    expect(rides == 0 and off == 1, "it stands at a landing: off it", rides .. " " .. off)
    for _, k in ipairs({ "transports", "alight" }) do put(k, function() return {} end) end
    state = "there"
    ground = { [-7158] = { 40, 45 } }
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { TANARIS } or {} end)
    a = on(2, 49, 1)
    expect(a == 7733 and rides == 1, "landed: the town by level there", tostring(a) .. " " .. rides)
    -- No way to the pier: no town for beginners after all, and the boat again after its rest.
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { isle, hold } or {} end)
    ground, state, memory = { [-2059] = { 9, 20 }, [-708] = { 58, 62 } }, "going", {}
    memory = { resident = { inn = { entry = 17553, map = 530, x = isle.x, y = isle.y, z = isle.z, name = "Innkeeper" }, home_done = true, bound = true, inn_checked = 3 } }
    put("kept", function() return { resident = { converted = { at = 1 } } } end)
    a = on(3, 49, 530)
    expect(a == nil and rides >= 1, "settled there by the older rule: it goes too", tostring(a) .. " " .. rides)
    memory = { resident = { inn = { entry = 17553, map = 530, x = isle.x, y = isle.y, z = isle.z, name = "Innkeeper" }, home_done = true, bound = true, inn_checked = 3 } }
    a = on(3, 18, 530)
    expect(a == 17553 and rides == 0, "one of 18 stays", tostring(a) .. " " .. rides)
    put("kept", function() return {} end)
    state, memory = "failed", {}
    local tired = false
    ride.resting = function() return tired end
    on(1, 49, 530) tired = true
    a = on(5, 49, 530)
    local during = rides
    tired, state = false, "going"
    local b = on(3, 49, 530)
    expect(a == nil and b == nil and during <= 1 and rides >= 2, "refused: waits its rest out, then the boat again", during .. " " .. rides)
    -- Both sides of the sea "no ground" by our own side's inns (Valmir, 54, 27 Dec: some 200 crossings): the side whose
    -- best town has more quests by the published data, and no way back from there.
    local MENETHIL = { entry = 1464, x = -3828, y = -832, z = 10, distance = 100 }
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { TANARIS } or {} end)
    ground, state, tired, memory = { [-7158] = { 40, 43 }, [-3828] = { 20, 30 } }, "going", false, {}
    a = on(3, 54, 1)
    expect(a == 7733 and rides == 0, "54, nothing but Gadgetzan's fourteen quests: it stays, no boat", tostring(a) .. " " .. rides)
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { MENETHIL } or {} end)
    memory = {}
    a = on(3, 54, 0)
    expect(a == nil and rides >= 1 and memory.resident.off.to.map == 1, "from the other side: across once", tostring(a) .. " " .. rides)
    ride.step, ride.resting = step, resting
    -- A town by level that nobody walks to: the ship off the tree, then the next best town.
    local FEATHER = { entry = 7736, x = -4382, y = 3289, z = 14, distance = 14000 }
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { TANARIS, FEATHER } or {} end)
    ground = { [-7158] = { 40, 43 }, [-4382] = { 42, 49 } }
    put("riding", function() return nil end)
    local sail, ships, afloat = tr.sail, 0, true
    tr.sail = function() if afloat then ships = ships + 1 end return afloat end
    local function tree(n) live(n, 9800, 977, function(o) o.map, o.level, o.race = 1, 49, 4 end) return memory.resident.inn and memory.resident.inn.entry end
    memory = { resident = { set_out = true } }
    a = tree(4)
    expect(a == 7733 and ships >= 3, "on Teldrassil, the town on the mainland: the ship", tostring(a) .. " " .. ships)
    afloat = false
    local how = tr.to
    tr.to = function() return "stuck" end
    tree(1) a = tree(2)
    expect(a == 7736 and memory.resident.wait, "no way to it: the next best town; no way there either: ten minutes, not a round each tick", tostring(a))
    tr.to, tr.sail = how, sail
    -- By quests, from the published data itself (town_quests.lua): Southshore has none at 49, Aerie Peak eleven.
    local SOUTH, PEAK = { entry = 2352, x = -857, y = -570, z = 11, distance = 300 }, { entry = 7744, x = 399, y = -2119, z = 131, distance = 2000 }
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { SOUTH, PEAK } or {} end)
    ground = {}
    local function lives(level, came, new)
      put("kept", function() return { resident = { converted = came and { at = 1 } or nil } } end)
      memory = { resident = { set_out = true, inn_checked = 6, home_done = true, bound = true, arrived = 5,
                              inn = not new and { entry = 2352, map = 0, x = SOUTH.x, y = SOUTH.y, z = SOUTH.z, name = "Innkeeper Anderson" } or nil } }
      live(3, -1081, -398, function(o) o.map, o.level, o.race = 0, level, 1 end)
      return memory.resident.inn and memory.resident.inn.entry
    end
    lives(49, true)
    expect(memory.resident.arrived == nil and not memory.resident.home_done, "and the new town is looked round on arrival", tostring(memory.resident.arrived))
    got = { lives(49, true), lives(49, false), lives(35, true), lives(49, true, true), lives(35, true, true) }
    expect(got[1] == 7744, "came later, 49, in Southshore: not a quest there, so Aerie Peak", tostring(got[1]))
    expect(got[2] == 2352, "one of the first residents stays, whatever its level", tostring(got[2]))
    expect(got[3] == 2352, "came later, 35: Southshore has quests: it stays", tostring(got[3]))
    -- A house moved to when the town was closed (Valbel, 52, Aerie Peak to Southshore): kept for the six hours' rest between two
    -- moves, then looked at like any other, without a new level or a load.
    do
      put("kept", function() return { resident = { converted = { at = 1 } } } end)
      local function moved(level, came)
        if not came then put("kept", function() return {} end) end
        memory = { resident = { set_out = true, inn_checked = 6, inn_level = level, home_done = true, bound = true, arrived = 5,
                                inn = { entry = 2352, map = 0, x = SOUTH.x, y = SOUTH.y, z = SOUTH.z, name = "Innkeeper Anderson", moved = 100000 } } }
      end
      local function when(time, level)
        live(2, -1081, -398, function(o) o.map, o.level, o.race, o.time = 0, level, 1, time end)
        return memory.resident.inn and memory.resident.inn.entry
      end
      moved(49, true)
      local soon, late = when(100000 + 21000, 49), when(100000 + 21700, 49)
      expect(soon == 2352 and late == 7744, "moved house, no quest there: it stays six hours, then the town with quests", tostring(soon) .. " " .. tostring(late))
      moved(35, true)
      expect(when(100000 + 21700, 35) == 2352 and memory.resident.inn.moved == 100000, "moved to a town with quests for its level: it stays", "")
      moved(49, true)
      expect(when(5000, 49) == 7744, "the machine started anew since, its clock behind: rested", "")
      moved(49, false)
      expect(when(100000 + 21700, 49) == 2352, "one of the first residents stays where it moved", "")
    end
    -- Forty-five: Southshore four by the data, Aerie Peak twelve. It goes only after a whole stretch of questing with none done.
    local function stretches(kind, done_after, held)
      local log = {}
      for n = 1, held or 4 do log[n] = { id = 900000 + n, objectives = {} } end
      lives(45, true)
      local first, rec, seen = memory.resident.inn.entry, { quests = 3 }, {}
      memory.lineage = { rec = { record = rec } }
      for n = 1, 3 do
        if n == 3 then rec.quests = done_after end
        memory.resident.days = { n = n, kind = kind, since = 0, till = 1e9, want = 1, matches = 0, asked = 0 }
        live(1, -1081, -398, function(o) o.map, o.level, o.race, o.quests = 0, 45, 1, log end)      -- one tick: with no battleground days.lua goes over to questing at once
        seen[n] = memory.resident.inn and memory.resident.inn.entry
      end
      return first, seen[2], seen[3]
    end
    local a, b, c = stretches("quest", 3)
    expect(a == 2352 and b == 2352 and c == 7744, "a whole stretch and no quest done, more elsewhere: there", tostring(b) .. " " .. tostring(c))
    a, b, c = stretches("quest", 4)
    expect(c == 2352, "one done: it stays", tostring(c))
    a, b, c = stretches("bg", 3)
    expect(c == 2352, "a stretch of battlegrounds says nothing of the town", tostring(c))
    a, b, c = stretches("quest", 3, 3)
    expect(c == 2352, "none done, but four to be had here and three in the log: not the town's fault, it stays", tostring(c))
    expect(got[4] == 7744 and got[5] == 2352, "a first town: the one with the most quests for the level", tostring(got[4]) .. " " .. tostring(got[5]))
    -- Gadgetzan is nobody's side: the client does not call its innkeeper a friend, and the enemy's neither (26 Dec).
    put("friendly", function(f) return f == 80 end)
    put("kept", function() return { resident = { converted = { at = 1 } } } end)
    local GOBLIN, ISLE = { entry = 7733, x = -7158, y = -3841, z = 9, distance = 9000, faction = 474 }, { entry = 7736, x = -4382, y = 3289, z = 14, distance = 6000, faction = 80 }
    local ENEMY = { entry = 7737, x = -4460, y = 243, z = 39, distance = 5000, faction = 85 }
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { ENEMY, ISLE, GOBLIN } or {} end)
    memory = { resident = { set_out = true } }
    local function south(n) live(n, 929, 804, function(o) o.map, o.level, o.race = 1, 49, 11 end) return memory.resident.inn and memory.resident.inn.entry end
    a = south(2)
    memory.resident.inn_checked, memory.resident.home_done = nil, true
    local b = south(2)
    expect(a == 7733 and b == 7733, "a neutral town takes us in, and is kept; the enemy's with more quests is not asked", tostring(a) .. " " .. tostring(b))
    -- A blood elf of 50 in Quel'Thalas: one quest, grey ground: by the orb. life.lua's step is played (dev/brain-checks/orb.lua has it).
    put("friendly", function() return true end)
    local JOVIA = { entry = 17630, x = 9566, y = -7223, z = 16, distance = 500, faction = 1604 }
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { JOVIA, hold } or {} end)
    ground = { [9566] = { 5, 7 }, [-708] = { 58, 62 } }
    local orb, steps, works = inc.life.leave_by_orb, 0, true
    inc.life.leave_by_orb = function() steps = steps + 1 return works end
    local function silver(n, map, y) live(n, 9411, y or -6822, function(o) o.map, o.level, o.race = map, 50, 10 end) return memory.resident.inn and memory.resident.inn.entry end
    memory = { resident = { set_out = true, inn = { entry = 17630, map = 530, x = 9566, y = -7223, z = 16, name = "Innkeeper Jovia", faction = 1604 }, home_done = true, bound = true, inn_checked = 5 } }
    a = silver(4, 530)
    expect(a == nil and steps >= 2 and memory.resident.off and memory.resident.off.orb, "50 in Quel'Thalas: by the orb, one quest or none", tostring(a) .. " " .. steps)
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { { entry = 2388, x = -5, y = -942, z = 57, distance = 3000, faction = 68 } } or {} end)
    a = silver(2, 0, 346)
    expect(a == 2388 and not memory.resident.off, "in the Undercity's ruins: a town there", tostring(a))
    put("services", function(f) return (f == 0x10000 or f == 0x2000) and { JOVIA } or {} end)
    works, memory = false, { resident = { set_out = true } }
    a = silver(60, 530)
    expect(a == nil and memory.resident.off_failed and ride.resting({ tick = memory.ride.failed_till - 10 }), "the orb out of reach: half an hour's rest, then again", tostring(a))
    inc.life.leave_by_orb = orb
    put("friendly", nil)
    put("kept", function() return {} end)
  end
  memory = mem
  er.step, tr.to, inc.life.decide, inc.watch.step = was.step, was.to, was.decide, was.watch
  for _, k in ipairs({ "services", "creature", "friendly", "kept", "mail_check", "mail_waiting", "ground_levels", "home" }) do rawset(wb, k, nil) end
  for k, f in pairs(old) do rawset(wb, k, f) end
end

-- Held as a half by another policy: include("resident") hands back the same four.
expect(type(as_half) == "table" and as_half.decide == decide and as_half.on_input == on_input
       and as_half.on_invite == on_invite and as_half.on_message == on_message,
       "included as a half: the same decide, on_input, on_invite and on_message", type(as_half))

-- No far quest place for a resident, with no leave on (then side.towns is nil); one set out for before is dropped.
do
  local life, was = include("life"), memory.life
  memory.life = { quest_place = { name = "Far", map = 0, x = 9000, y = 0, z = 0, entry = 1 } }
  local ob = { tick = 5000, map = 0, x = 0, y = 0, z = 0, level = 39, quests = {}, units = {}, items = {} }
  expect(life.seek_quests(ob, { hubs = {} }) == false and memory.life.quest_place ~= nil, "a resident looks for no far quest place")
  expect(life.quest_place(ob, { hubs = {} }) == nil and memory.life.quest_place == nil, "and one begun is dropped")
  memory.life = was
end

-- Lessons over the sea (far_lessons.lua): the town keeps out of it, and off our own map life is given none to ride home to.
do
  local life, was, mem = include("life"), include("life").decide, memory
  local got, looked
  life.decide = function(_, side) got = side end
  memory = { errands = { far = { from = 0 } }, resident = { kept_read = true, home_done = true, home_kept = true, set_out = true, inn_checked = 6, inn_level = 40,
             inn = { entry = 2388, map = 0, x = 0, y = 0, z = 0, name = "Innkeeper Shay" }, post = { due = true, takes = 0, skip = {}, box = { guid = "b", map = 0, x = 20, y = 0, z = 0 } } } }
  local function there(tick, map) local ob = at(tick, 5, 5) ob.map, ob.level, ob.race = map, 40, 2 return ob end
  local had = #moves
  local before = lists
  decide(there(9000, 1))
  expect(got and #got.hubs == 0 and lists == before and #moves == had, "on the far side: only life has the tick, and no town", got and #got.hubs)
  got = nil decide(there(9001, 0))
  expect(got and #got.hubs == 1, "still on our own map: life knows its town", got and #got.hubs)
  memory.errands.far, got = nil, nil
  local tr = include("travel")
  local to, asked = tr.to, 0
  tr.to = function(_, p) if p.x == 20 and p.y == 0 then asked = asked + 1 return "going" end return "stuck" end
  for t = 9002, 9010 do decide(there(t, 1)) end
  expect(asked == 0, "elsewhere without a trip: no walk to a mailbox over the sea", asked)
  for t = 9011, 9020 do decide(there(t, 0)) end
  expect(asked > 0, "at home: to the mailbox as before", asked)
  tr.to = to
  life.decide, memory = was, mem
end

-- A dungeon with four more, called from the board (company.lua): the whole tick is the party's (chance.lua).
do
  local ch, mem, life = include("dungeon/chance"), memory, include("life")
  local was = { ch.tick, ch.message, ch.invite, life.decide }
  local ticks, lifes, heard, kept = 0, 0, 0, nil
  rawset(wb, "kept", function() return kept end) rawset(wb, "keep", function(k) kept = k end)
  local FIVE = { "sordan", "b", "c", "d", "e" }
  life.decide = function() lifes = lifes + 1 end
  local function start(company)
    ticks, lifes = 0, 0
    memory = { resident = { kept_read = true, home_done = true, inn_checked = 6, inn_level = 30 }, company = company }
    kept = { chance = { names = FIVE, key = "mara" }, other = 1 }
    memory.dungeon_memory = { chance = { names = FIVE, key = "mara" } }
  end
  ch.tick = function() ticks = ticks + 1 wb.use_item(stone.guid) end
  start({ run = { quest = 1, at = 1 } })
  memory.shown = { items = { stone } }
  local had = #uses
  for t = 20000, 20009 do local o = at(t, 0, 0) o.items = { stone } decide(o) end
  expect(ticks == 10 and lifes == 0, "a run on: every tick is the party's, none life's", ticks .. " " .. lifes)
  expect(#uses == had + 10, "and the party's hearthstone is not held back", #uses - had)
  ch.message = function() heard = heard + 1 return true end ch.invite = function() heard = heard + 1 return true end
  on_message("b", "hi") on_invite("b")
  expect(heard == 2, "its words and invitations too", heard)
  ch.message, ch.invite = was[2], was[3]
  local o = at(20010, 0, 0) memory.resting = true decide(o)
  expect(ticks == 10, "held by order: held", ticks)
  memory.resting = nil
  local left = {}
  rawset(wb, "bg_leave", function(kind) left[#left + 1] = kind end)
  local function queued(tick, status, map) local q = at(tick, 0, 0) q.map = map or 0 q.battlefields = { { type = 2, status = status } } decide(q) end
  queued(20016, "queued") queued(20017, "queued") queued(20024, "invited")
  expect(#left == 2, "in a run: out of the queue, and no to an invitation", #left)
  queued(20032, "in_progress")
  expect(#left == 2, "a match under way is not left", #left)
  local own = memory
  start({}) memory.dungeon_memory, kept = nil, {}
  queued(20040, "queued")
  expect(#left == 2, "no run and no call: the queue is its own", #left)
  local co = include("company") local on = co.on co.on = function() return true end
  queued(20048, "queued")
  expect(#left == 3, "called, on the way to the meeting: out of it", #left)
  co.on, memory = on, own
  rawset(wb, "bg_leave", nil)
  -- Left over from before: put away once, and the next one is driven.
  start({})
  decide(at(20020, 0, 0))
  expect(ticks == 0 and not ch.on() and kept.chance == nil and kept.other == 1, "a run nobody drove: put away, the rest of the file kept", ticks .. " " .. tostring(ch.on()))
  memory.dungeon_memory = { chance = { names = FIVE, key = "mara" } } memory.company.run = { quest = 1, at = 1 }
  decide(at(20021, 0, 0))
  expect(ticks == 1, "the next run: driven", ticks)
  start(nil) memory.dungeon_memory = nil
  decide(at(20030, 0, 0))
  expect(ticks == 1, "after a restart, from the file: driven", ticks)
  ch.tick, ch.message, ch.invite, life.decide = was[1], was[2], was[3], was[4]
  rawset(wb, "kept", nil) rawset(wb, "keep", nil)
  memory = mem
end

if bad > 0 then error(bad .. " wrong") end

