-- enchants.lua: an enchanter and a customer, each with its own client, over a stand-in for the bus and for the
-- server's trade window: the order, the way there, the piece shown, the enchant cast on it, the price, both accept.
-- Then what must not happen: a second enchant over the first, a wrong price, an order to one not at work.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local clock, board, wires, people, window, last = 1000, {}, {}, {}, nil, nil
local ITEMS = {
  [2495] = { name = "Walking Stick", class = 2, subclass = 10, inventory_type = 17 },
  [2488] = { name = "Gladius", class = 2, subclass = 7, inventory_type = 13 },
  [2850] = { name = "Copper Bracers", class = 4, subclass = 3, inventory_type = 9 },
  [6218] = { name = "Rod", class = 7, subclass = 12 }, [6348] = { name = "Formula", class = 9, subclass = 8, quality = 2 },
}
local R = { [7788] = { spell = 7788, reagents = { { item = 10940, count = 2 }, { item = 10939, count = 1 }, { item = 10978, count = 1 } } },
            [7457] = { spell = 7457, reagents = { { item = 10940, count = 3 } } } }
local function person(name, guid, x)
  local p = { name = name, guid = guid, x = x, money = 100000, class = 1, bag = {}, inc = {}, memory = {}, said = {}, presses = {}, recipes = {}, walked = 0 }
  local function mine() return window and window.sides[p.guid] end
  local function other() for g, side in pairs(window.sides) do if g ~= p.guid then return side, g end end end
  p.wb = setmetatable({
    name = name, log = function(t) p.said[#p.said + 1] = t end,
    tell = function(to, t) wires[#wires + 1] = { from = name, to = string.lower(to), text = t } return true end,
    post = function(b, t) board[string.lower(name)] = t return true end,
    posters = function() local l = {} for n in pairs(board) do l[#l + 1] = n end return l end,
    posted = function(_, n) return board[n] end,
    item = function(e) return ITEMS[e] end, item_name = function(e) return ITEMS[e] and ITEMS[e].name or "item " .. e end,
    items = function() return p.bag end, recipes = function() return p.recipes end,
    spell = function(id) return { name = "Enchant " .. id } end, mounted = function() return false end,
    trade_last = function() return last end,
    approach = function(g) p.x = p.x + (people[g].x > p.x and 4 or -4) return true end,
    trade_ask = function(g) if not window then window = { stage = "asked", by = p.guid, sides = { [p.guid] = { gold = 0, spell = 0 }, [g] = { gold = 0, spell = 0 } } } end return true end,
    trade_agree = function() window.stage = "open" return true end,
    trade_cancel = function() window, last = nil, "cancelled" return true end,
    trade_show = function(g) local m, o = mine(), other() for _, i in ipairs(p.bag) do if i.guid == g then m.show = i end end m.ok, o.ok = false, false return m.show ~= nil end,
    cast_trade = function(id)                             -- as the server answers: noted is "failed" with reason 27, a second press reason 42
      local reason = p.dud and 12 or (mine().spell or 0) ~= 0 and 42 or 27
      if reason == 27 then mine().spell = id end
      p.presses = { { spell = id, stage = "failed", reason = reason, age = 0 } } p.casts = (p.casts or 0) + 1 return true end,
    trade_gold = function(n) mine().gold = n mine().ok, other().ok = false, false return true end,
    trade_accept = function()
      local m, o, og = mine(), other()
      m.ok = true
      if o.ok then
        for g, side in pairs(window.sides) do
          local q = people[g]
          local them = side == m and o or m
          q.money = q.money - side.gold + them.gold
          if side.show and them.spell ~= 0 then side.show.enchant = people[g].enchants_of[them.spell] end
        end
        window, last = nil, "complete"
      end
      return true
    end,
    trade = function()
      local m = mine()
      if not m then return nil end
      local o, og = other()
      local t = { with = og, stage = window.stage == "open" and "open" or window.by == p.guid and "asking" or "asked", we_accepted = m.ok or false, they_accepted = o.ok or false }
      if window.stage == "open" then
        t.their_gold, t.our_gold, t.their_spell, t.our_spell, t.our_items = o.gold, 0, o.spell, m.spell, {}
        t.their_items = o.show and { { entry = o.show.entry, count = 1, slot = 6, enchant = o.show.enchant } } or {}
      end
      return t
    end,
  }, { __index = function() return none end })
  p.enchants_of = { [7788] = 250, [7457] = 66 }
  people[guid] = p
  return p
end
local function as(p, f)
  wb, memory = p.wb, p.memory
  function include(n)
    if p.inc[n] == nil then p.inc[n] = n == "supply" and { deadly = function() return p.deadly end } or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
    return p.inc[n]
  end
  local out = f(include("enchants"))
  p.memory = memory
  return out
end
local tick = 0
local function obs(p)
  local units = {}
  for g, q in pairs(people) do if q ~= p and math.abs(q.x - p.x) < 80 then units[#units + 1] = { guid = g, is_player = true, distance = math.abs(q.x - p.x) } end end
  return { tick = tick, time = clock, guid = p.guid, race = 1, class = p.class, level = 20, map = 0, x = p.x, y = 0, z = 0, money = p.money, units = units,
           items = p.bag, presses = p.presses, moving = false, in_combat = p.fighting or false }
end
local MIRA, BUYER = "00000000000000a1", "00000000000000b2"
local work, a
local function fresh()
  board, wires, people, window, last = {}, {}, {}, nil, nil
  local m, b = person("Mira", MIRA, 0), person("Calhil", BUYER, 200)
  m.bag = { { guid = "rod", entry = 6218, count = 1 }, { guid = "d", entry = 10940, count = 20 }, { guid = "e", entry = 10939, count = 4 }, { guid = "s", entry = 10978, count = 4 } }
  m.recipes, m.class = { R[7788], R[7457] }, 8
  b.bag = { { guid = "sword", entry = 2488, worn = true, slot = 15, enchant = 0, count = 1 }, { guid = "arms", entry = 2850, worn = true, slot = 8, enchant = 0, count = 1 } }
  work, a = true, { stat = {} }
  return m, b
end
local function second(m, b)
  clock, tick = clock + 0.5, tick + 2
  as(m, function(e)
    local o = obs(m)
    if e.hand(o, a) or not work then return end
    e.shop(o, a)
    e.meet(o, a, function(_, place) if math.abs(place.x - m.x) <= 4 then return "there" end m.x = m.x + (place.x > m.x and 4 or -4) return "going" end)
  end)
  as(b, function(e) local o = obs(b) if not e.hand(o) and not b.silent then e.want(o, { keep = 0, share = 0.2, meet = { map = 0, x = b.x, y = 0, z = 0 } }) end end)
  local now_wires = wires
  wires = {}
  for _, w in ipairs(now_wires) do
    for _, p in pairs(people) do if string.lower(p.name) == w.to then as(p, function(e) e.heard(string.lower(w.from), w.text) end) end end
  end
end
local function run(n, m, b) for _ = 1, n * 2 do second(m, b) end end
local function has(p, what) for _, t in ipairs(p.said) do if string.find(t, what) then return true end end return false end

-- 1. The whole of it.
local m, b = fresh()
run(120, m, b)
expect(b.bag[1].enchant == 250, "the sword carries the enchant", b.bag[1].enchant .. " " .. table.concat(b.said, "; ") .. " | " .. table.concat(m.said, "; "))
expect(b.money == 100000 - 920 and m.money == 100920, "and the price went over, once", b.money .. " " .. m.money)
expect(has(b, "now carries"), "the customer sees it on its own sword", b.said[#b.said])
expect(a.stat.enchanted == 1 and a.stat.earned == 920, "counted by the enchanter", a.stat.enchanted)
expect(b.bag[2].enchant == 0 and m.casts == 1, "one an hour, not all it wears at once", m.casts)
expect(m.memory.enchants.ask > 1, "a sale: the next a little dearer", m.memory.enchants.ask)
clock = clock + 3600
run(120, m, b)
expect(b.bag[2].enchant == 66 and b.bag[1].enchant == 250, "an hour later the bracers, and the sword is left as it is", b.bag[2].enchant)

-- 2. Nothing over an enchant that is there; a client that does not tell: nothing at all.
m, b = fresh()
b.bag = { { guid = "sword", entry = 2488, worn = true, slot = 15, enchant = 803, count = 1 } }
run(60, m, b)
expect(#b.said == 0, "an enchanted sword: no order", b.said[1])
b.bag[1].enchant = nil
run(60, m, b)
expect(#b.said == 0, "a client that tells no enchants: no order", b.said[1])
-- Changed for another on the way: the enchanter looks at what lies there.
m, b = fresh()
for _ = 1, 200 do second(m, b) if window then b.bag[1].enchant = 803 end end
expect(b.bag[1].enchant == 803 and has(m, "carries an enchant") and b.money == 100000, "an enchanted piece shown: refused, no money gone", b.bag[1].enchant)

-- 3. A caster does not pay for blows; a poor one does not pay at all.
m, b = fresh()
b.class, b.bag[1].entry = 8, 2495
run(4, m, b)
expect(b.memory.enchants.order and b.memory.enchants.order.spell == 7457, "a mage: its bracers, not its staff", b.said[1])
m, b = fresh()
b.money = 1000
run(20, m, b)
expect(#b.said == 0, "a fifth of the purse is the most", b.said[1])

-- 4. No longer at work: off the board, and an order is refused.
m, b = fresh()
b.silent = true
run(4, m, b)
expect(board.mira ~= nil and #board.mira.goods == 2, "at work: on the board with both", board.mira)
work = false
as(m, function(e) e.heard("calhil", "enchant:order 7788 99999 " .. BUYER .. " 0 2000 0 0") end)
expect(m.memory.enchants.job == nil, "too far off: refused", "taken")
run(125, m, b)
expect(board.mira == nil, "two minutes without work: off the board", "still up")
as(m, function(e) e.heard("calhil", "enchant:order 7788 99999 " .. BUYER .. " 0 100 0 0") end)
expect(m.memory.enchants.job == nil and has(m, "not at work"), "and an order is refused", m.said[#m.said])

-- 5. The enchant fails: two tries, then the trade is called off and nobody pays.
m, b = fresh()
m.dud = true
run(150, m, b)
expect(b.money == 100000 and b.bag[1].enchant == 0 and has(m, "the enchant failed"), "a failing enchant: called off, nothing paid", m.said[#m.said])

-- 6. In a fight, no. And a potion's trade is not ours to answer.
m, b = fresh()
for _ = 1, 200 do second(m, b) if window and window.stage == "open" then b.fighting = true end end
expect(b.money == 100000 and has(b, "in a fight"), "a fight: called off", b.said[#b.said])
m, b = fresh()
window = { stage = "asked", by = MIRA, sides = { [MIRA] = { gold = 0, spell = 0 }, [BUYER] = { gold = 0, spell = 0 } } }
expect(as(b, function(e) return e.hand(obs(b)) end) == false, "a trade with no order of ours behind it is left to the others", "answered")

-- 7. No rod, or an old client: nothing offered. An old store: filled in.
m, b = fresh()
table.remove(m.bag, 1)
run(4, m, b)
expect(board.mira == nil, "without the rod: nothing on the board", "up")
m, b = fresh()
m.wb.cast_trade = false
rawset(m.wb, "cast_trade", nil)
setmetatable(m.wb, { __index = function(_, k) if k ~= "cast_trade" then return none end end })
run(4, m, b)
expect(board.mira == nil, "a client without the call: nothing on the board", "up")
m, b = fresh()
m.memory.enchants, b.memory.enchants = {}, {}
run(120, m, b)
expect(b.bag[1].enchant == 250, "a store with nothing in it: works", b.bag[1].enchant)
-- The formula the owner wants: never sold, and said.
m, b = fresh()
b.bag[3] = { guid = "f", entry = 6348, count = 1, quality = 2 }
run(2, m, b)
expect(has(b, "formula"), "the wanted formula is told of", b.said[1])
wb = b.wb
expect(assert(loadfile(BRAINS .. "/keep.lua"))().keep({ class = 1 }, b.bag[3]) == true, "and kept", "sold")

-- 8. A press that never left counts as a failure. A mounted enchanter goes farther than one on foot.
m, b = fresh()
local cast = m.wb.cast_trade
m.wb.cast_trade = function(id) cast(id) window.sides[MIRA].spell = 0 m.presses[1].stage, m.presses[1].reason = "not_sent", nil return true end
run(150, m, b)
expect(b.money == 100000 and has(m, "the enchant failed"), "a press not sent: called off, nothing paid", m.said[#m.said])
m, b = fresh()
b.x = 1800
run(4, m, b)
expect(b.memory.enchants.order == nil, "1,800 yd: too far for one on foot", "ordered")
local seen_as = obs
obs = function(p) local o = seen_as(p) o.level = 60 return o end
m, b = fresh()
b.x = 1800
run(4, m, b)
expect(b.memory.enchants.order and m.memory.enchants.job, "but not for a rider", m.said[#m.said])

-- 9. A companion in its own free time (artisan.lua) orders too, and stands still until the enchanter is there.
m, b = fresh()
b.silent = true
run(2, m, b)
b.wb.on_ground = function() return true end
local held, stopped = 0, false
b.wb.stop = function() stopped = true end
as(b, function() b.inc.supply = assert(loadfile(BRAINS .. "/supply.lua"))() b.artisan = include("artisan") b.artisan.input("artisan on") end)
for _ = 1, 40 do
  second(m, b)
  as(b, function()
    local o = obs(b)
    o.time, o.tick, o.free_slots, o.loot = clock, tick, 10, {}
    if include("enchants").waiting(o) then o.moving = true if b.artisan.step(o, {}) then held = held + 1 end
    else b.artisan.step(o, {}) end
  end)
end
expect(has(b, "ordered Enchant 7788"), "a companion orders one", b.said[#b.said])
expect(held > 5 and stopped, "and waits where it is", held)
if bad > 0 then error(bad .. " wrong") end
