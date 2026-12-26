-- The tavern visit (world/tavern.lua over world/hangout.lua): a drink from the innkeeper with one's own coppers, a chair
-- in the inn and nowhere else, a joke only in company, the camera only while two sit together, everything left when it ends.
-- The stand-in answers as hangout.lua's own check does: a chair puts us on it, a vendor's list comes a tick later. Whether
-- the server takes a drink on a chair, or a chair from one just off a horse, it does not prove.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local INN = { x = 0, y = 0, z = 0 }
local OBJECTS = {}
for i = 1, 4 do OBJECTS[i] = { guid = "chair" .. i, type = 7, name = "Chair", x = 4 + i * 1.5, y = 3, z = 0 } end
OBJECTS[5] = { guid = "far", type = 7, name = "Chair", x = 60, y = 0, z = 0 }
local WARES = { { entry = 1, name = "Bread", price = 5, available = -1, stack = 5 }, { entry = 2, name = "Milk", price = 25, available = -1, stack = 5 },
                { entry = 3, name = "Ale", price = 40, available = -1, stack = 1 }, { entry = 4, name = "Old wine", price = 900, available = -1, stack = 1 } }
local FACTS = { { class = 0, use_spell = 11 }, { class = 0, use_spell = 12, required_level = 5 }, { class = 0, use_spell = 13 }, { class = 0, use_spell = 13 } }
local SPELLS = { [11] = { auras = { 84 }, effects = { 6 } }, [12] = { auras = { 85 }, effects = { 6 } }, [13] = { auras = {}, effects = { 100 } } }
local me, crowd, board, wares = nil, {}, {}, WARES
wb = setmetatable({
  objects = function() return OBJECTS end,
  services = function(f) return f == 0x10000 and { { entry = 77, x = 1, y = 0, z = 0 } } or {} end,
  walkable = function(x, y, z) return x, y, z end, sight = function() return true end, outdoors = function() return false end, water = function() end,
  path = function(x, y) return { points = {}, length = dist(me, { x = x, y = y }), partial = false } end,
  move_to = function(x, y) me.goal = { x = x, y = y } end, approach = function() me.goal = { x = 2, y = 0 } end, stop = function() me.goal = nil end,
  face = function() end, step = function() end, sit = function() me.sat = true end, stand = function() me.sat = nil end, stop_attack = function() end,
  use_object = function(g) for _, o in ipairs(OBJECTS) do if o.guid == g then me.x, me.y, me.sat, me.chair = o.x, o.y, true, g end end end,
  emote = function(what, at) me.emotes[#me.emotes + 1] = { what = what, at = at, company = me.near } return true end,
  vendor = function() me.list = { npc = "keeper", items = wares } end, vendor_items = function() return me.list end,
  buy = function(e) for _, w in ipairs(wares) do if w.entry == e then me.money = me.money - w.price me.items[#me.items + 1] = { guid = "i" .. e, entry = e, count = 1 } end end end,
  use_item = function(g) me.drank = g end,
  item = function(e) return FACTS[e] end, spell = function(id) return SPELLS[id] end,
  show = function(what, s) me.shows[#me.shows + 1] = { what = what, s = s } end,
  post = function(_, note) board[me.name] = note end, posted = function(_, n) return board[n] end,
  posters = function() local l = {} for n in pairs(board) do l[#l + 1] = n end return l end,
  log = function(t) me.log[#me.log + 1] = t end,
}, { __index = function() return nil end })
local inc = { ["world/travel"] = {}, class = {}, combat = {} }
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local tavern = include("world/tavern")

local function guests(n, money)
  crowd, board = {}, {}
  for i = 1, n do
    crowd[i] = { name = "G" .. i, guid = string.format("%016x", 40 + i * 9), x = 0, y = -i, money = money, items = {}, emotes = {}, shows = {}, log = {}, memory = {} }
  end
end
local function observe(c, tick)
  local units = { { guid = "keeper", entry = 77, vendor = true, hostile = false, x = 1, y = 0, z = 0, distance = dist(c, { x = 1, y = 0 }) } }
  c.near = false
  for _, o in ipairs(crowd) do
    if o ~= c then
      units[#units + 1] = { guid = o.guid, is_player = true, hostile = false, x = o.x, y = o.y, z = 0, distance = dist(o, c) }
      c.near = c.near or dist(o, c) <= 7
    end
  end
  return { guid = c.guid, tick = tick, time = tick / 4, map = 0, x = c.x, y = c.y, z = 0, level = 30, units = units, money = c.money, items = c.items, free_slots = 5, moving = c.goal ~= nil }
end
local function run(from, ticks, keep)
  for tick = from, from + ticks - 1 do
    for _, c in ipairs(crowd) do
      me, memory = c, c.memory
      if c.goal then
        local d = dist(c, c.goal)
        if d <= 1.75 then c.x, c.y, c.goal = c.goal.x, c.goal.y, nil
        else c.x, c.y = c.x + (c.goal.x - c.x) / d * 1.75, c.y + (c.goal.y - c.y) / d * 1.75 end
      end
      tavern.step(observe(c, tick), INN, keep or 0)
      c.far = math.max(c.far or 0, dist(c, INN))
    end
  end
  return from + ticks
end

local MINUTES = 2400                                        -- ten of them, about a sick wait
guests(3, 500)
local at = run(1000, MINUTES)
local paid, far, drank, joked, lonely, shows = 0, 0, 0, 0, 0, 0
for _, c in ipairs(crowd) do
  paid, far = math.max(paid, 500 - c.money), math.max(far, c.far)
  drank = drank + (c.drank == "i3" and 1 or 0)
  for _, e in ipairs(c.emotes) do if e.what == "joke" then joked = joked + 1 if not e.company then lonely = lonely + 1 end end end
  shows = shows + #c.shows
end
expect(paid == 40, "one ale each, the cheapest strong drink, and only once", paid)
expect(drank == 3, "and drunk at the table or the bar", drank)
expect(far < 25, "nobody leaves the inn: not the chair sixty yards off", far)
expect(joked > 0 and lonely == 0, "jokes, with somebody near", joked .. " " .. lonely)
expect(shows > 0 and crowd[1].shows[1] == nil or crowd[1].shows[1].what == "tavern" and crowd[1].shows[1].s > 0, "the camera is told while they sit together", shows)

me, memory = crowd[1], crowd[1].memory
tavern.leave(observe(crowd[1], at))
expect(me.sat == nil and board.G1 == nil and memory.tavern == nil, "at the end it gets up and gives its place back", tostring(me.sat))
expect(string.find(me.log[#me.log], "tavern: left after 599 s", 1, true) ~= nil and string.find(me.log[#me.log], "40 c for drink", 1, true) ~= nil, "and the visit is counted", me.log[#me.log])
expect(string.find(me.log[#me.log], " 0 with others of ours", 1, true) == nil, "with how long others of ours were there", me.log[#me.log])
local n = #me.log
tavern.leave(observe(crowd[1], at + 1))
expect(#me.log == n, "left once", #me.log - n)

guests(1, 500)
run(1000, MINUTES)
expect(#crowd[1].shows == 0, "one alone: no camera", #crowd[1].shows)
local jokes = 0
for _, e in ipairs(crowd[1].emotes) do if e.what == "joke" then jokes = jokes + 1 end end
expect(jokes == 0 and #crowd[1].emotes > 0, "and no joke to an empty room, though it does this and that", jokes)

-- An errand in between: the same visit, one drink.
guests(1, 500)
at = run(1000, 400)
me, memory = crowd[1], crowd[1].memory
tavern.pause(observe(me, at))
expect(me.sat == nil and board.G1 == nil, "up for an errand: the place is given back", tostring(me.sat))
run(at + 40, 400)
expect(crowd[1].money == 460, "back from it: no second drink", crowd[1].money)

-- The second goes to where the first is, whatever kind of place that is.
local together = 0
for i = 1, 10 do
  guests(2, 500)
  crowd[1].guid, crowd[2].guid = string.format("%016x", 100 + i * 13), string.format("%016x", 900 + i * 17)
  local both = crowd
  crowd = { both[1] } local t = run(1000 + i * 5000, 400)
  crowd = both run(t, 400)
  if dist(both[1], both[2]) <= 10 then together = together + 1 end
end
expect(together == 10, "the second guest joins the first", together)

guests(1, 500)
crowd[1].memory.hangout = { tick = 999, n = 0, phase = 0, road = { map = 0, x = 900, y = 0, z = 0 } }
run(1000, 200)
expect(crowd[1].far < 25 and crowd[1].memory.hangout.road == nil, "a walk out of a starting place begun before is dropped, not gone on with", crowd[1].far)

guests(1, 500)
run(1000, 200, 480)
expect(crowd[1].money == 500 and crowd[1].memory.hangout.job ~= nil, "what the smith and the teacher will want stays in the purse; it goes to its place without", crowd[1].money)
wares = { WARES[1], WARES[2] }
guests(1, 500)
run(1000, 200)
expect(crowd[1].money == 475 and crowd[1].drank == "i2", "no strong drink for sale: another; bread is none", crowd[1].money)

if bad > 0 then error(bad .. " wrong") end
