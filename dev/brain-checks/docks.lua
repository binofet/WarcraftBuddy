-- Fishing from the docks of Booty Bay (world/docks.lua with the real fishing.lua, offduty.lua and dock_places.lua): one
-- without a copper sells one loaf for the lesson and the pole; a player of the other side and its pet near by do not end it; ten
-- minutes of the hour, in turns; no two at one spot; a fight or something better to do ends it. Then life.lua's rule
-- of when a resident begins.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local POLE, LOAF, TEA, COSTUME = 6256, 35950, 33445, 33079
local TEACHER, SELLER = { entry = 2834, x = -14449, y = 468, z = 15 }, { entry = 2626, x = -14451, y = 471, z = 4 }
local inc, w
local boards = {}
local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function find(guid) for _, i in ipairs(w.items) do if i.guid == guid then return i end end end
local function near(n) return { entry = n.entry, x = n.x, y = n.y, z = n.z, distance = flat(w, n) } end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local function world(more)
  inc = {}
  w = { name = "a", guid = "0000000000000000", tick = 1000, time = 0, x = -14458, y = 495, money = 0, facing = 0, said = {}, casts = 0, pulls = 0, hung = 0, left = 0,
        items = { { guid = "staff", entry = 1, count = 1, worn = true, slot = 15, quality = 2 }, { guid = "tea", entry = TEA, count = 5, sell_price = 850 },
                  { guid = "loaf", entry = LOAF, count = 18, sell_price = 800 }, { guid = "costume", entry = COSTUME, count = 1, sell_price = 200 } } }
  for k, v in pairs(more or {}) do w[k] = v end
  memory = {}
  inc.emotes = { tick = function() end }
  inc["world/hangout"] = { step = function() w.hung = w.hung + 1 end, leave = function() w.left = w.left + 1 end }
  inc["world/travel"] = { distance = flat, to = function(ob, p, within) if flat(ob, p) <= within then w.goal = nil return "there" end w.goal = p return "going" end }
  wb = setmetatable({ name = w.name, log = function(t) w.said[#w.said + 1] = t end,
    post = function(b, note) boards[b] = boards[b] or {} boards[b][w.name] = note end,
    posters = function(b) local l = {} for n in pairs(boards[b] or {}) do l[#l + 1] = n end return l end,
    posted = function(b, n) return boards[b] and boards[b][n] end,
    kept = function() return w.file or {} end, keep = function(k) w.file = k return true end,
    items = function() return w.items end, item_name = function(e) return "thing " .. e end,
    item = function(e) return e == POLE and { class = 2, subclass = 20 } or (e == LOAF or e == TEA) and { class = 0, subclass = 5 } or e == COSTUME and { class = 15, subclass = 0 } or { class = 2, subclass = 10 } end,
    skills = function() return w.skill and { { id = 356, value = w.skill, max = 75 } } or {} end,
    spellbook = function() return w.skill and { { id = 7620, name = "Fishing" } } or {} end,
    creature = function(e) return { subname = e == 2834 and "Fishing Trainer" or "Fishing Supplies" } end,
    services = function() return { near(TEACHER) } end, sellers = function() return { near(SELLER) } end,
    trainer = function() w.shown = { npc = "t", spells = { { spell = 7733, state = "available", cost = 100 } } } end, trainer_spells = function() return w.shown end,
    learn = function() w.skill, w.money = 1, w.money - 100 end,
    vendor = function() w.wares = { npc = "s", items = { { entry = POLE, price = 23 } } } end, vendor_items = function() return w.wares end,
    sell = function(guid, n) local i = find(guid) w.sold = (w.sold or "") .. guid .. n i.count, w.money = i.count - n, w.money + n * i.sell_price end,
    buy = function() w.money = w.money - 23 w.items[#w.items + 1] = { guid = "pole", entry = POLE, count = 1, quality = 1 } end,
    walkable = function(x, y, z) return x, y, z end, water = function(_, _, z) if z < 1 then return 50, 0, -50 end end,
    face = function(a) w.facing = a end, stop = function() w.goal = nil end, approach = function() end, stand = function() w.stood = true end,
    equip = function(guid, slot) for _, i in ipairs(w.items) do if i.worn and i.slot == slot then i.worn, i.slot = nil, nil end end local i = find(guid) i.worn, i.slot = true, slot end,
    cast = function() w.casts = w.casts + 1 w.cast_x = w.x if find("pole") and find("pole").worn then w.line = { guid = "f" .. w.casts, at = w.tick } end end,
    bobber = function() if w.line then return { guid = w.line.guid, x = w.x + 15, y = w.y, z = 0, bite = w.tick - w.line.at >= 40, bite_ago = 0.1 } end end,
    use_object = function() w.pulls, w.line = w.pulls + 1, nil end,
  }, { __index = function() return function() end end })
end
local function observe()
  local units = { { guid = "foe", is_player = true, hostile = true, level = 80, x = w.x + 5, y = w.y, z = 9, distance = 5 },
                  { guid = "hound", entry = 417, is_player = false, hostile = true, level = 80, x = w.x + 7, y = w.y, z = 9, distance = 7 } }   -- and its pet
  for guid, n in pairs({ t = TEACHER, s = SELLER }) do
    if flat(w, n) < 60 then units[#units + 1] = { guid = guid, entry = n.entry, x = n.x, y = n.y, z = n.z, distance = flat(w, n) } end
  end
  return { tick = w.tick, time = w.time, guid = w.guid, map = w.map or 0, x = w.x, y = w.y, z = 9, facing = w.facing, money = w.money, free_slots = w.free or 20,
           moving = w.goal ~= nil, class = 5, race = 1, level = 80, units = units, items = w.items, presses = {}, party = {}, auras = {}, errands = {},
           in_combat = w.fight or false, dead = false, ghost = false }
end
local function pass()
  w.tick, w.time = w.tick + 1, w.time + 0.25
  if w.goal then
    local d = flat(w, w.goal)
    if w.line then w.broken = true w.line = nil end
    if d < 2 then w.x, w.y = w.goal.x, w.goal.y else w.x, w.y = w.x + (w.goal.x - w.x) / d * 2, w.y + (w.goal.y - w.y) / d * 2 end
  end
end
local function said(what) for _, t in ipairs(w.said) do if string.find(t, what, 1, true) then return t end end end
local function log() return table.concat(w.said, "; ") end
local function policy() assert(loadfile(BRAINS .. "/world/offduty.lua"))() end

-- ---------------------------------------------------------- off duty, with an empty purse
world()
policy()
local fished = 0
for _ = 1, 2400 do pass() decide(observe()) if w.line then fished = fished + 1 end end
expect(w.sold == "loaf1", "one loaf is sold, the cheapest food that pays for it, and nothing else", w.sold)
expect(w.skill and find("pole") and w.money == 800 - 123, "lesson and pole from its own purse", w.money)
expect(w.casts >= 5 and w.pulls >= 5 and not w.broken, "it fishes, though a player of the other side stands by with its pet", w.casts .. " casts, " .. w.pulls .. " pulls; " .. log())
local on_rail = false
for _, p in ipairs(include("world/dock_places")[1].spots) do if flat(w, { x = p[1], y = p[2] }) <= 1.5 then on_rail = true end end
expect(on_rail, "at one of the listed spots", w.x .. " " .. w.y)
expect(w.left == 1, "the hanging out is dropped once", w.left)
local at = w.tick
for _ = 1, 1200 do pass() decide(observe()) end
expect(said("docks: left Booty Bay") and find("staff").worn and memory.docks == nil and boards.docks.a == nil, "ten minutes, then the weapon and the spot are given back", log())
local casts, hung = w.casts, w.hung
for _ = 1, 9000 do pass() decide(observe()) end
expect(w.casts == casts and w.hung - hung > 8900, "and none in the rest of the hour", w.casts - casts)
for _ = 1, 4000 do pass() decide(observe()) end
expect(w.casts > casts, "again in the next hour", w.casts - casts)

-- A fight on the way.
w.fight = true
for _ = 1, 12 do pass() decide(observe()) end
expect(memory.docks == nil and find("staff").worn, "a fight: the line is left, the weapon in hand", log())

-- Elsewhere.
world({ map = 1 })
policy()
for _ = 1, 400 do pass() decide(observe()) end
expect(memory.docks == nil and memory.fishing == nil and w.hung == 400, "elsewhere fishing is not even loaded", w.hung)

-- Nothing to sell.
world({ items = { { guid = "staff", entry = 1, count = 1, worn = true, slot = 15, quality = 2 }, { guid = "costume", entry = COSTUME, count = 1, sell_price = 200 } } })
policy()
for _ = 1, 2400 do pass() decide(observe()) end
expect(memory.docks == nil and not w.sold and w.casts == 0, "no food: nothing is sold and nothing begun", w.sold)

-- ---------------------------------------------------------- a crowd
boards = {}
local taken, count, twice = {}, 0, 0
for i = 1, 110 do                                          -- all at one moment, neighbours in the roster
  world({ name = "p" .. i, guid = string.format("%016x", 2100 + i), time = 5000, skill = 1 })
  w.items[#w.items + 1] = { guid = "pole", entry = POLE, count = 1, quality = 1 }
  local docks = include("world/docks")
  for _ = 1, 41 do
    w.tick = w.tick + 1
    if docks.step(observe(), { turns = true }) then break end
  end
  if memory.docks then
    count = count + 1
    if taken[memory.docks.spot.key] then twice = twice + 1 end
    taken[memory.docks.spot.key] = true
  end
end
expect(count >= 15 and count <= 22, "of 110 about a sixth fish at one time", count)
expect(twice == 0, "no two at one spot", twice)

-- ---------------------------------------------------------- a resident between two things to do (life.lua)
local asked, on, left = 0, false, 0
local company_on = false
inc = {}
memory = { life = {}, quest = {}, errands = {} }
inc["world/docks"] = { on = function() return on end, step = function() asked = asked + 1 return true end, leave = function() left = left + 1 on = false end }
local life = include("life")
include("company").on = function() return company_on end
include("errands").repair_estimate = function() return 7 end
local obs = { tick = 5000, map = 0, x = -14458, y = 495, z = 15, moving = false, units = {}, auras = {}, items = {}, party = {} }
local s = memory.life
expect(life.by_docks(obs, s, true) and asked == 1, "nothing on hand: it begins", asked)
expect(not life.by_docks(obs, s) and asked == 1, "only when all else is done", asked)
for what, set in pairs({ walking = function() obs.moving = true end, ["a leave"] = function() s.leave = {} end, ["a ride"] = function() s.ride = {} end,
                         ["an errand"] = function() memory.errands.job = {} end, ["a trip"] = function() memory.quest.trip = {} end, ["a company"] = function() company_on = true end }) do
  obs.moving, s.leave, s.ride, memory.errands.job, memory.quest.trip, company_on = false, nil, nil, nil, nil, false
  set()
  expect(not life.by_docks(obs, s, true) and asked == 1, "not begun with " .. what .. " on hand", asked)
end
obs.moving, s.leave, s.ride, memory.errands.job, memory.quest.trip, company_on = false, nil, nil, nil, nil, false
on = true
expect(life.by_docks(obs, s) and asked == 2, "once begun it goes on", asked)
company_on = true
expect(not life.by_docks(obs, s) and left == 1, "a company calls: the line is left", left)
if bad > 0 then error(bad .. " wrong") end
