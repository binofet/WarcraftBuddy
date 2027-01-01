-- A full bank gets one more bag (bank_bag.lua): each thing bought once, and it always comes to an end.
local rule = assert(loadfile(BRAINS .. "/bank_bag.lua"))
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local SACK = 4499

-- A town with a vendor and a banker 70 yards apart. o: what is different this time.
local function town(o)
  local w = { free = o.free or 0, places = o.places or 0, sacks = o.sacks or 0, packs = o.packs or 0, bought = 0, slots = 0, hung = 0, asked = 0, log = {}, x = 0, errands = {} }
  local vendor = { entry = 5132, guid = "v", npc_flags = 0x80, x = 70, y = 0, z = 0 }
  local banker = { entry = 5099, guid = "b", npc_flags = 0x20000, x = 5, y = 0, z = 0 }
  local id, target, shown, late = 0, nil, nil, {}
  local function errand(what, effect)
    if o.refused == what then return nil, "refused" end
    id = id + 1
    local e = { id = id, stage = "sent" }
    w.errands[#w.errands + 1] = e
    late[#late + 1] = { at = w.tick + 2, run = function()
      if o.fails == what then e.stage, e.code = "failed", 1 return end
      e.stage = "done"
      if o.mute ~= what then late[#late + 1] = { at = w.tick + 2, run = effect } end      -- the counts follow the receipt
    end }
    return true, id
  end
  memory = {}
  wb = { log = function(t) w.log[#w.log + 1] = t end, stop = function() target = nil end,
    items = function() local all = {} for i = 1, w.sacks do all[i] = { guid = "s" .. i, entry = SACK, bag = 19, slot = i } end
      for i = 1, w.packs do all[#all + 1] = { guid = "p" .. i, entry = 4500, bag = 20, slot = i } end
      for i = 1, o.on_us or 0 do all[#all + 1] = { guid = "h" .. i, entry = o.hangs or 41599, bag = 255, slot = 18 + i, worn = true } end
      return all end,
    item = function(e) local slots = ({ [SACK] = 12, [4500] = 16, [41599] = 20, [1623] = 12 })[e]
      return slots and { class = 1, subclass = 0, slots = slots, buy_price = 95000 } or e == 2101 and { class = 11, subclass = 2, slots = 6 } or nil end,
    services = function() return not o.no_bank and { banker } or {} end, sellers = function() return not o.no_shop and { vendor } or {} end,
    bank_items = function() return {}, w.free, w.places, w.places < 7 and (w.places == 0 and 1000 or 10000) or nil end,
    vendor = function(g) w.asked = w.asked + 1 if not o.silent then shown = g end end,
    vendor_items = function() return shown and { npc = shown, items = o.not_sold and {} or { { entry = SACK, price = o.price or 95000, available = o.available or -1 } } } end,
    buy = function(e, n) w.bought = w.bought + n return errand("bought", function() w.sacks = w.sacks + n end) end,
    bank = function() return errand("opened", function() end) end,
    buy_bank_slot = function() w.slots = w.slots + 1 return errand("place", function() w.places = w.places + 1 end) end,
    bank_bag = function(g) w.hung, w.which = w.hung + 1, g
      return errand("hung", function() if g:sub(1, 1) == "p" then w.packs, w.free = w.packs - 1, w.free + 16 else w.sacks, w.free = w.sacks - 1, w.free + 12 end end) end }
  local M = rule()
  local function go(_, place) if o.no_way then return "stuck" end target = place return "going" end
  function w.run(ticks, money, spend)
    local busy = 0
    for _ = 1, ticks do
      w.tick = (w.tick or 0) + 1
      for i = #late, 1, -1 do if late[i].at <= w.tick then local f = late[i].run table.remove(late, i) f() end end
      if target then local d = target.x - w.x if math.abs(d) <= 2 then w.x, target = target.x, nil else w.x = w.x + (d > 0 and 2 or -2) end end
      local units = {}
      for _, u in ipairs({ vendor, banker }) do local c = {} for k, v in pairs(u) do c[k] = v end c.distance = math.abs(u.x - w.x) units[#units + 1] = c end
      if M.step({ tick = w.tick, map = o.map or 0, x = w.x, y = 0, z = 0, units = units, errands = w.errands, moving = target ~= nil, money = money or 1000000,
                  free_slots = o.full and 0 or 5, in_combat = o.fight }, { spend = spend or 1000000, near = o.near or 200 }, go) then busy = busy + 1 end
    end
    return busy
  end
  function w.last() return w.log[#w.log] or "" end
  return w
end
local function count(w) return w.bought .. "/" .. w.slots .. "/" .. w.hung end

local w = town({}) w.run(400)
expect(count(w) == "1/1/1" and w.free == 12 and w.places == 1, "a full bank: one sack, one place, hung", count(w) .. " " .. w.last())
expect(string.find(w.last(), "done: 12 places free", 1, true), "and it says so", w.last())
w.free = 0 w.run(400)
expect(count(w) == "2/2/2", "full again: one more, at the next place's price", count(w))
w = town({ free = 1 }) expect(w.run(100) == 0 and count(w) == "0/0/0", "a bank with room: nothing", count(w))
w = town({ sacks = 1 }) w.run(400) expect(count(w) == "0/1/1", "a sack held already is hung, none bought", count(w))
w = town({ packs = 1, on_us = 4, full = true }) w.run(400, 10000)
expect(count(w) == "0/1/1" and w.free == 16, "a backpack held is hung, with no room in our bags and money for the place alone", count(w) .. " " .. w.last())
w = town({ packs = 1, sacks = 1, on_us = 4 }) w.run(400) expect(w.which == "s1", "the sack before the backpack", w.which)
w = town({ packs = 1, on_us = 3 }) w.run(400) expect(w.bought == 1 and w.which == "s1", "a place on us still empty: the backpack is not the bank's", w.which)
w = town({ packs = 1, on_us = 4, hangs = 1623 }) w.run(400) expect(w.bought == 1 and w.which == "s1", "larger than one on us: not the bank's", w.which)
w = town({ packs = 1, on_us = 4, hangs = 2101 }) w.run(400) expect(w.bought == 0 and w.which == "p1", "a quiver on us is no smaller bag", w.which)
w = town({ places = 7 }) expect(w.run(100) == 0, "all seven places bought: nothing")
w = town({}) expect(w.run(100, 95999) == 0, "too little money: not begun")
w = town({}) expect(w.run(100, 1000000, 95999) == 0, "more than may be spent: not begun")
w = town({ price = 200000 }) w.run(400, 1000000, 100000) expect(count(w) == "0/0/0", "dearer at the counter than thought: not bought", count(w))
w = town({ near = 50 }) expect(w.run(100) == 0, "the vendor too far off: not begun")
w = town({ no_bank = true }) expect(w.run(100) == 0, "no banker: not begun")
w = town({ no_shop = true }) expect(w.run(100) == 0, "nobody sells one: not begun")
w = town({ full = true }) expect(w.run(100) == 0, "no room for the sack in our bags: not begun")
w = town({ fight = true }) expect(w.run(100) == 0, "in a fight: nothing")
for _, case in ipairs({ { fails = "bought" }, { fails = "place" }, { fails = "hung" }, { fails = "opened" }, { mute = "bought" }, { mute = "place" }, { mute = "hung" },
                        { refused = "place" }, { silent = true }, { not_sold = true }, { available = 0 }, { no_way = true } }) do
  local k, v = next(case)
  w = town(case) w.run(400)
  expect(w.bought <= 1 and w.slots <= 1 and w.hung <= 1 and w.run(200) == 0 and string.find(w.last(), "BANK BAG over", 1, true),
         k .. " " .. tostring(v) .. ": ends, says why, and buys nothing twice", count(w) .. " " .. w.last())
end
w = town({}) wb.buy_bank_slot = nil expect(w.run(50) == 0, "a client that cannot buy a place: nothing")
if bad > 0 then error(bad .. " wrong") end
