-- Water for every mana user (water.lua): a mage conjures its own and trades
-- it to a friend who asks; the others buy from a vendor in reach up to what is
-- ahead (more after a battleground), or ask a mage near when dry.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
-- Drinks: entry -> level it is drunk at. 2136 is conjured (level 15).
local DRINK = { [159] = 1, [1179] = 5, [1205] = 15, [1708] = 25, [2136] = 15 }
local function world(how)
  inc, memory = {}, how.memory or {}
  local did = {}
  local trade = how.trade
  local listed = false
  wb = setmetatable({
    items = function() return how.items or {} end,
    item = function(e) if DRINK[e] then return { class = 0, use_spell = 900, required_level = DRINK[e], buy_price = 25 } end return { class = 4 } end,
    spell = function(id) if id == 900 then return { auras = { 85, 0, 0 } } end return { cost = 60, cost_percent = 0, auras = { 0, 0, 0 } } end,
    spell_count = function() return how.mage and 1 or 0 end,
    spellbook = function() return how.mage and { { id = 5506, name = "Conjure Water", level = 20 } } or {} end,
    channeling = function() return nil end,
    trade = function() return trade end, trade_last = function() return how.last end,
    trade_ask = function(g) did[#did + 1] = "ask " .. g return true end,
    trade_agree = function() did[#did + 1] = "agree" trade.stage = "open" return true end,
    trade_put = function(id) did[#did + 1] = "put " .. id return true end,
    trade_accept = function() did[#did + 1] = "accept" trade.we_accepted = true return true end,
    trade_cancel = function() did[#did + 1] = "cancel" trade = nil return true end,
    approach = function(g) did[#did + 1] = "approach " .. g return true end,
    stop = function() return true end,
    vendor = function(g) did[#did + 1] = "vendor " .. g listed = true return true end,
    vendor_items = function()
      if not listed then return nil end
      return { npc = "shop", items = { { entry = 159, price = 5, stack = 5, available = -1 }, { entry = 1179, price = 25, stack = 5, available = -1 },
                                        { entry = 1205, price = 100, stack = 5, available = -1 }, { entry = 1708, price = 200, stack = 5, available = -1 } } }
    end,
    buy = function(e, n) did[#did + 1] = "buy " .. e return true end,
    cast = function(id) did[#did + 1] = "cast " .. id return true end,
    is_ours = function(name) return not (how.people and how.people[name]) end,
    player_name = how.names and function(guid) return how.names[guid] end or function() return nil end,
    mounted = function() return how.mounted or false end,
    vendor_stock = function(entry) return how.stock and how.stock[entry] or { 159, 1179, 1205, 1708 } end,
    path = function(x, y, z) if how.walls and how.walls[x] then return { points = {}, length = 60, partial = true } end return { points = {}, length = x, partial = false } end,
    tell = how.tell or false, trade_gold = how.gold or false,
    log = function(t) if how.logs then how.logs[#how.logs + 1] = t end end },
    { __index = function() return function() return nil end end })
  local water = include("water")
  if how.keep then water.keep_back = function() return how.keep end end
  for t = 1, how.ticks or 1 do
    local o = { guid = "me", class = how.class or 5, level = 20, tick = (how.t0 or 100) + t, map = how.map or 0, power_type = how.power_type or 0, power = how.power or 500, max_power = 600,
                base_mana = 500, money = how.money or 10000, free_slots = how.free or 10, in_combat = false, moving = false, units = how.units or {},
                party = how.party or {}, presses = how.presses or {}, items = {}, casting_spell = how.casting }
    if how.at and how.at[t] then how.at[t](o) end
    if how.call == "hand" then water.hand(o) elseif how.call == "both" then if not water.hand(o) then water.keep(o) end else water.keep(o) end
  end
  return table.concat(did, ", "), water
end
local function drinks(n, entry) return { { entry = entry or 1179, count = n, guid = "w" } } end
local function unit(guid, d, t) t = t or {} t.guid, t.distance, t.x, t.y, t.z, t.dead = guid, d, d, 0, 0, false return t end
local MAGE_NEAR = function(d) return { unit("mage", d, { is_player = true, hostile = false, class = 8, name = "Mage" }) } end
local SHOP = function(d) return { unit("shop", d, { vendor = true, hostile = false, is_player = false, name = "Grocer" }) } end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local p = world({ units = MAGE_NEAR(20) })
expect(p == "approach mage", "a dry priest, a friendly mage at 20 yd: walks up to it", p)
p = world({ units = MAGE_NEAR(5) })
expect(p == "ask mage", "a dry priest beside the mage: asks for a trade", p)
p = world({ items = drinks(30) })
expect(p == "", "a priest with 30 drinks in the world: nothing", p)
p = world({ items = drinks(10), units = SHOP(3), ticks = 3 })
expect(p == "vendor shop, buy 1205, buy 1205", "a priest with 10 drinks by a vendor: the best drink for its level (15, not 25)", p)
p = world({ items = drinks(10), units = SHOP(20) })
expect(p == "approach shop", "the vendor at 20 yd: walks up to it", p)
p = world({ items = drinks(10), units = SHOP(20), ticks = 70 })
expect(select(2, p:gsub("approach", "")) <= 62 and not p:find("buy", 1, true), "a vendor it cannot reach: given up after fifteen seconds", p:sub(1, 60))
p = world({ units = MAGE_NEAR(20), ticks = 70 })
expect(select(2, p:gsub("approach", "")) <= 62, "a mage it cannot reach: given up after fifteen seconds", p:sub(1, 60))
p = world({ items = drinks(10), units = SHOP(3), money = 30, ticks = 3 })
expect(p:find("buy 159", 1, true) and not p:find("1205", 1, true), "a thin purse: the cheap drink", p)
-- Money kept back for a repair (water.keep_back).
p = world({ items = drinks(10), units = SHOP(3), money = 400, ticks = 3 })
expect(p:find("buy 1205", 1, true), "400 copper, nothing kept back: the best drink", p)
p = world({ items = drinks(10), units = SHOP(3), money = 400, keep = 300, ticks = 3 })
expect(p == "vendor shop, buy 1179, buy 1179", "300 of the 400 kept back: the drink a purse of 100 affords", p)
p = world({ items = drinks(10), units = SHOP(3), money = 400, keep = 500, ticks = 3 })
expect(not p:find("buy", 1, true), "more kept back than we have, 10 drinks held: none bought", p)
p = world({ units = SHOP(3), money = 400, keep = 500, ticks = 2 })
expect(p == "vendor shop, buy 159", "the same with nothing to drink: the cheapest", p)
p = world({ items = drinks(25), map = 489 })
expect(p == "", "a priest with 25 drinks in Warsong: no vendor, nothing", p)
local mem = {}
world({ items = drinks(25), map = 489, memory = mem })
p = world({ items = drinks(25), units = SHOP(3), ticks = 2, memory = mem })
expect(p == "vendor shop, buy 1205", "after a battleground, 25 drinks is short: it buys for the next", p)
p = world({ class = 1, units = SHOP(3) })
expect(p == "", "a warrior: no water", p)
p = world({ class = 3, units = SHOP(3), ticks = 2 })
expect(p:find("buy", 1, true) ~= nil, "a hunter with no water: buys (hunters use mana)", p)
p = world({ class = 11, power_type = 1, units = SHOP(3), ticks = 2 })
expect(p:find("buy", 1, true) ~= nil, "a druid in bear form with no water: buys (it drinks to rest)", p)
p = world({ class = 8, mage = true })
expect(p == "cast 5506", "a mage with no water: conjures", p)
p = world({ class = 8, mage = true, items = drinks(40, 2136) })
expect(p == "", "a mage with 40 conjured: nothing", p)
local PAL = function() return { unit("pal", 4, { is_player = true, hostile = false, class = 5, level = 20, name = "Pal" }) } end
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(60, 2136), trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, put 2136, accept", "a mage asked by a friend, 40 spare beyond its own 20: agrees, two stacks, accepts", p)
-- Giving to whoever asks (Joel, 23 Dec): from the spare only, once in ten
-- minutes each; our party as before.
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(45, 2136), trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, accept", "a friend, 20-39 spare: one stack", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(25, 2136), trade = { with = "pal", stage = "asked" } })
expect(p == "agree, cancel", "a friend, under a stack spare: none, the mage keeps its own", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(60, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, put 2136, accept", "our party: two stacks as before, spare or not", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(20, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, cancel", "our party, one stack held: kept, and the next one made", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(40, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, accept", "our party, two held: one of them", p)
p = world({ class = 8, mage = true, call = "hand", map = 489, ticks = 8, units = PAL(), items = drinks(20, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, put 2136, accept", "in a match the last too: no second one is made there", p)
-- The asker said by word how many free slots it has (dg4h, 25 Dec: two stacks
-- to a priest with one slot, the server closed all seven trades): no more
-- stacks than that. An old word, or a memory of another shape, changes nothing.
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(60, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, memory = { water_room = { pal = { n = 1, at = 90 } } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, accept", "our party, one free slot said: one stack", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, t0 = 1000, units = PAL(), items = drinks(60, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, memory = { water_room = { pal = { n = 1, at = 90 } } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, put 2136, accept", "said four minutes ago: two stacks as before", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(60, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, memory = { water_room = { pal = 1 } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, put 2136, accept", "a memory of another shape: two stacks, no error", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(60, 2136), party = { { guid = "pal", name = "Pal", level = 20 } }, memory = { water_room = 3 }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, put 2136, put 2136, accept", "nor with a number where the table should be", p)
p = world({ class = 8, mage = true, call = "hand", ticks = 8, units = PAL(), items = drinks(60, 2136), memory = { water_given = { Pal = 50 } }, trade = { with = "pal", stage = "asked" } })
expect(p == "agree, cancel", "a friend given to within ten minutes: none", p)
do
  local logs, mem = {}, { hand = { with = "pal", put = 2, held = 60, id = 2136, money = 10000, name = "Pal", key = "Pal", since = 60, asked = true } }
  world({ class = 8, mage = true, call = "hand", units = PAL(), items = drinks(20, 2136), money = 10200, last = "complete", memory = mem, logs = logs })
  expect(logs[1] == "water: gave 40 water to Pal, tipped 200, 10 s" and mem.water_given and mem.water_given.Pal, "done: what went, the tip and the time, logged; Pal not again for ten minutes", logs[1])
end
-- The spare: conjured in a town at full mana, five stacks beyond its own.
p = world({ class = 8, mage = true, items = drinks(40, 2136), units = SHOP(10), power = 600 })
expect(p == "cast 5506", "a mage in a town at full mana with 40: conjures to give away", p)
p = world({ class = 8, mage = true, items = drinks(120, 2136), units = SHOP(10), power = 600 })
expect(p == "", "a mage in a town with its own and five stacks: nothing", p)
p = world({ class = 8, mage = true, items = drinks(40, 2136), power = 600 })
expect(p == "", "a mage at full mana out of town (a quest, a road): its own only", p)
p = world({ class = 8, mage = true, items = drinks(40, 2136), units = SHOP(10), power = 500 })
expect(p == "", "a mage in a town under 95% mana: not begun", p)
p = world({ class = 8, mage = true, items = drinks(40, 2136), units = SHOP(10), power = 400, memory = { water_giving = 99 } })
expect(p == "cast 5506", "begun: goes on down to half mana", p)
-- Asked by word: yes with how many, or no and why.
do
  local told = {}
  local tell = function(n, t) told[#told + 1] = n .. ": " .. t return true end
  local _, w = world({ class = 8, mage = true, items = drinks(60, 2136), tell = tell })
  w.heard("Asker", "water ask 20 10")
  expect(told[1] == "Asker: water yes 10", "asked for 10 with 40 spare: yes 10", told[1])
  told = {}
  _, w = world({ class = 8, mage = true, items = drinks(60, 2136), tell = tell })
  w.heard("Asker", "water ask 20 40")
  expect(told[1] == "Asker: water yes 40", "asked for 40 with 40 spare: yes 40", told[1])
  told = {}
  local mem = {}
  _, w = world({ class = 8, mage = true, items = drinks(60, 2136), tell = tell, memory = mem })
  w.heard("Asker", "water ask 20 40 1")
  expect(told[1] == "Asker: water yes 20" and mem.water_room and mem.water_room.asker and mem.water_room.asker.n == 1,
         "asked for 40 with one free slot: yes 20, and the room kept for the trade", told[1])
  w.heard("Asker", "water ask 20 40")
  expect(told[2] == "Asker: water yes 40" and mem.water_room.asker == nil, "asked again with no room said: the old one is forgotten", told[2])
  -- A mage without Conjure Water says so, not silence (24 Dec: 13 of 16
  -- resident mages had never trained).
  told = {}
  _, w = world({ class = 8, items = drinks(60, 2136), tell = tell })
  w.heard("asker", "water ask 20 10")
  expect(told[1] == "asker: water no cannot", "a mage that cannot conjure: no, cannot", tostring(told[1]))
  told = {}
  local mem = {}
  _, w = world({ class = 8, mage = true, items = drinks(20, 2136), tell = tell, memory = mem })
  w.heard("Asker", "water ask 20 10")
  expect(told[1] == "Asker: water no dry" and mem.water_wanted, "nothing spare: no dry, and it makes some", told[1])
  told = {}
  mem = {}
  _, w = world({ class = 8, mage = true, items = drinks(26, 2136), tell = tell, memory = mem })
  w.heard("Asker", "water ask 20 10")
  expect(told[1] == "Asker: water no dry" and mem.water_wanted, "six spare is no stack to give: no dry, and it makes some", told[1])
  mem = { water_wanted = mem.water_wanted }
  p = world({ class = 8, mage = true, items = drinks(20, 2136), memory = mem })
  expect(p == "cast 5506", "after a no dry: conjures a stack more than its own", p)
  told = {}
  _, w = world({ class = 8, mage = true, items = drinks(60, 2136), tell = tell, memory = { water_given = { Asker = 90 } } })
  w.heard("Asker", "water ask 20 10")
  expect(told[1] == "Asker: water no again", "given within ten minutes: no again", told[1])
  told = {}
  _, w = world({ class = 5, items = drinks(60, 1179), tell = tell })
  expect(w.heard("Asker", "water ask 20 10") == true and #told == 0, "a priest asked: the line is taken, no answer", told[1])
end
p = world({ class = 8, mage = true, call = "hand", units = { unit("foe", 4, { is_player = true, hostile = true, class = 5 }) }, trade = { with = "foe", stage = "asked" } })
expect(p == "cancel", "a trade from a hostile player: cancelled", p)
-- People at a keyboard (Joel streams his own mage among these characters).
local JOEL = { Joel = true }
local function joel(d) return { unit("joel", d, { is_player = true, hostile = false, class = 8, name = "Joel" }) } end
p = world({ units = joel(5), people = JOEL })
expect(p == "", "a person's mage beside us, not of the party: not asked", p)
p = world({ units = joel(20), people = JOEL })
expect(p == "", "a person's mage at 20 yd, not of the party: no walk to it", p)
local in_party = { { guid = "joel", name = "Joel", unit = 1, in_view = true, online = true, dead = false } }
p = world({ units = joel(5), people = JOEL, party = in_party, ticks = 300 })
expect(p == "ask joel", "a person's mage in our party: asked once in ten minutes", p)
local mem = {}
local open = { with = "joel", stage = "asking" }
p = world({ units = joel(5), people = JOEL, party = in_party, memory = mem, call = "both", ticks = 4,
            at = { [3] = function() end } })
world({ units = joel(5), people = JOEL, party = in_party, memory = mem, call = "hand", trade = open })
world({ units = joel(5), people = JOEL, party = in_party, memory = mem, call = "hand" })   -- the window closed without water
mem.water_tries = nil
p = world({ units = joel(5), people = JOEL, party = in_party, memory = mem, ticks = 3000 })
expect(p == "", "a person who said no: never asked again", p:sub(1, 60))
-- The mage put water and accepted, and the trade still ended (status 12):
-- no room for it. No more asks until more slots are free.
local full = {}
world({ class = 3, units = MAGE_NEAR(5), memory = full, call = "hand", trade = { with = "mage", stage = "open", they_accepted = true } })
world({ class = 3, units = MAGE_NEAR(5), memory = full, call = "hand", last = 12 })
full.water_tries = nil
p = world({ class = 3, units = MAGE_NEAR(5), memory = full, ticks = 300 })
expect(p == "", "water offered and no room for it: not asked again with the same free slots", p:sub(1, 60))
p = world({ class = 3, units = MAGE_NEAR(5), memory = full, free = 11 })
expect(p == "ask mage", "a slot freed since: asked again", p)
-- The party's asks (dungeon/camp.lua, below forty) are counted in the same place.
local counted = { water_tries = { n = 2, at = 0 } }
world({ units = MAGE_NEAR(5), items = drinks(20, 1179), memory = counted, ticks = 40 })
expect(counted.water_tries ~= nil and counted.water_tries.n == 2, "20 drinks: the count of the party's asks is left alone", tostring(counted.water_tries))
world({ units = MAGE_NEAR(5), items = drinks(20, 1179), memory = counted, ticks = 1300 })
expect(counted.water_tries == nil, "20 drinks, five minutes on: the old count goes", tostring(counted.water_tries))
p = world({ units = MAGE_NEAR(20), map = 489 })
expect(p == "", "in Warsong, our mage at 20 yd: no walk off for water", p)
p = world({ units = MAGE_NEAR(5), map = 489 })
expect(p == "ask mage", "in Warsong, our mage beside us: asked", p)
-- A number in memory.water_ahead: hold at least that many (errands, far from a seller).
local _, w = world({ memory = { water_ahead = 30 } })
local o = { class = 5, power_type = 0, map = 0, party = {}, level = 20 }
expect(w.need(o) == 30, "memory.water_ahead = 30 in the world: need 30", w.need(o))
memory.water_ahead = 10
expect(w.need(o) == 20, "memory.water_ahead = 10 in the world: need stays 20", w.need(o))
memory.water_ahead, memory.water_mode = 30, "battleground"
expect(w.need(o) == 40, "30 after a battleground: need 40", w.need(o))
memory.water_ahead = nil
expect(w.need(o) == 40, "the number taken away: the battleground need stays", w.need(o))
memory.water_ahead, memory.water_mode = 50, nil
o.map = 489
expect(w.need(o) == 50 and memory.water_ahead == 50, "in Warsong with 50 set: need 50, the number kept", w.need(o))
p = world({ class = 8, mage = true, memory = { pressed = 99 } })
expect(p == "", "a mage two ticks after a press: no Conjure Water inside the global cooldown", p)
p = world({ class = 8, mage = true, mounted = true })
expect(p == "", "a mage in the saddle: no Conjure Water", p)
local _, w2 = world({ class = 8, mage = true, casting = 5506 })
local o2 = { guid = "me", class = 8, level = 20, tick = 200, map = 0, power_type = 0, power = 500, max_power = 600, base_mana = 500, money = 0,
             free_slots = 10, in_combat = false, moving = false, units = {}, party = {}, presses = {}, items = {}, casting_spell = 5506 }
expect(w2.keep(o2) == true, "a mage conjuring: holds still until the water is made", "false")
p = world({ class = 8, mage = true, items = drinks(12, 2136), map = 489 })
expect(p == "", "a mage in Warsong with 12 conjured: no conjuring in the match", p)
p = world({ class = 8, mage = true, items = drinks(5, 2136), map = 489 })
expect(p == "cast 5506", "a mage in Warsong with 5 conjured: conjures", p)
-- Sentinel Hill: a profiteer with no drink nearer than the innkeeper, a cook behind a wall.
local HILL = { unit("profiteer", 5, { vendor = true, hostile = false, entry = 1, name = "Profiteer" }),
               unit("cook", 10, { vendor = true, hostile = false, entry = 2, name = "Cook" }),
               unit("inn", 15, { vendor = true, hostile = false, entry = 3, name = "Innkeeper" }) }
p = world({ items = drinks(10), units = HILL, stock = { [1] = { 4000 }, [2] = { 1179 }, [3] = { 1179, 1205 } }, walls = { [10] = true } })
expect(p == "approach inn", "a vendor with no drink and one behind a wall passed over: the innkeeper", p)
-- Asking a mage of ours by word first (Joel, 23 Dec): ask, a yes, walk up,
-- trade with a tip; a silence or a no: the vendor, and no ask for ten minutes.
do
  local told = {}
  local tell = function(n, t) told[#told + 1] = n .. ": " .. t return true end
  local mem, logs = {}, {}
  p = world({ items = drinks(10), units = { unit("mage", 40, { is_player = true, hostile = false, class = 8, name = "Mage" }) }, tell = tell, memory = mem, logs = logs })
  expect(told[1] == "Mage: water ask 20 10 10" and mem.water_ask and mem.water_ask.state == "asked", "short of water, our mage in sight at 60 yd or less: asked by word", told[1])
  -- A player unit carries no name (the client gives creatures one): the
  -- name book's, by guid (none asked in the first hours of 24 Dec).
  told, mem = {}, {}
  p = world({ items = drinks(10), units = { unit("mage", 40, { is_player = true, hostile = false, class = 8 }) }, names = { mage = "Mage" }, tell = tell, memory = mem })
  expect(told[1] == "Mage: water ask 20 10 10", "our mage with no name on its unit: its name from the name book, and asked", tostring(told[1]))
  told = {}
  local near = { unit("mage", 50, { is_player = true, hostile = false, class = 8, name = "Mage" }), unit("shop", 3, { vendor = true, hostile = false, is_player = false, name = "Grocer" }) }
  mem, logs = {}, {}
  p = world({ items = drinks(10), units = near, tell = tell, memory = mem, logs = logs, ticks = 5 })
  expect(not p:find("buy", 1, true) and not p:find("vendor", 1, true), "asked, with some water left: the vendor waits for the answer", p)
  p = world({ items = drinks(10), units = near, tell = tell, memory = mem, logs = logs, ticks = 85 })
  expect(p:find("vendor shop", 1, true) and logs[#logs - 0] ~= nil, "no answer in 20 s: the vendor", p:sub(1, 60))
  local said = false
  for _, l in ipairs(logs) do if l == "water: no mage answered: vendor" then said = true end end
  expect(said and mem.water_ask == nil and mem.water_ask_off ~= nil, "and it says so, and no ask for ten minutes", tostring(said))
  told = {}
  world({ items = drinks(10), units = near, tell = tell, memory = mem, ticks = 3, t0 = 300 })
  expect(#told == 0, "ten minutes off after a failed ask", #told)
  -- A yes: walk up, open the trade, put the tip, accept after the mage.
  mem, logs, told = {}, {}, {}
  local water = select(2, world({ items = drinks(10), units = MAGE_NEAR(30), tell = tell, memory = mem }))
  water.heard("mage", "water yes 20")   -- the bus gives names in lower case
  p = world({ items = drinks(10), units = MAGE_NEAR(30), tell = tell, memory = mem })
  expect(p == "approach mage" and mem.water_ask.state == "yes", "a yes: walks up to the mage", p)
  p = world({ items = drinks(10), units = MAGE_NEAR(5), tell = tell, memory = mem })
  expect(p == "ask mage" and mem.water_ask.state == "trading", "beside it: opens the trade", p)
  local gold = {}
  p = world({ items = drinks(10), units = MAGE_NEAR(5), tell = tell, memory = mem, call = "hand", ticks = 2, gold = function(c) gold[#gold + 1] = c return true end,
              trade = { with = "mage", stage = "open", they_accepted = true } })
  expect(#gold == 1 and gold[1] > 0 and p == "accept", "in the window: a tip once, then accepts after the mage", tostring(gold[1]) .. " " .. p)
  logs = {}
  world({ items = drinks(30), units = MAGE_NEAR(5), tell = tell, memory = mem, call = "hand", last = "complete", logs = logs })
  expect(logs[1] and logs[1]:find("got water from Mage", 1, true) and mem.water_ask == nil, "done: logged with the tip", logs[1])
  -- A no: the vendor at once.
  mem, logs, told = {}, {}, {}
  water = select(2, world({ items = drinks(10), units = near, tell = tell, memory = mem }))
  water.heard("Mage", "water no none spare")
  p = world({ items = drinks(10), units = near, tell = tell, memory = mem, logs = logs })
  expect(p:find("vendor shop", 1, true) and logs[1] == "water: Mage said no (none spare): vendor", "a no: the vendor at once", logs[1])
  -- "dry": the mage conjures; asked again after 30 s, not ten minutes.
  mem, told = {}, {}
  water = select(2, world({ items = drinks(10), units = near, tell = tell, memory = mem }))
  water.heard("Mage", "water no dry")
  world({ items = drinks(10), units = near, tell = tell, memory = mem })
  told = {}
  world({ items = drinks(10), units = near, tell = tell, memory = mem, t0 = 240, ticks = 1 })
  expect(#told == 1, "a mage dry: asked again after 30 s", #told)
  -- Dry: never waits; the vendor while the ask is out.
  mem, told = {}, {}
  p = world({ units = near, tell = tell, memory = mem, ticks = 2 })
  expect(#told == 1 and p:find("vendor shop", 1, true), "dry: asks, and buys meanwhile", p)
  -- water.asking (errands holds its drink buy on it): 20 s for an answer, never when dry.
  mem = { water_ask = { guid = "mage", name = "Mage", at = 100, state = "asked", want = 10 } }
  water = select(2, world({ memory = mem, ticks = 0 }))
  memory = mem
  local function o_at(t, n) return { tick = t, level = 20, class = 5, items = {}, units = {}, party = {} } end
  wb.items = function() return drinks(10) end
  expect(water.asking(o_at(150)) == true, "asking: true 12 s into the wait, with water held", "false")
  expect(water.asking(o_at(190)) == false, "asking: false after 20 s with no answer", "true")
  wb.items = function() return {} end
  expect(water.asking(o_at(150)) == false, "asking: false when dry, so errands buys", "true")
  -- The tip: half the vendor's price for that many, a tenth of the purse at most, nothing under a silver.
  expect(water.tip({ level = 20, money = 50 }, 20) == 0, "a purse under a silver: no tip", water.tip({ level = 20, money = 50 }, 20))
end
if bad > 0 then error("failed: " .. bad) end
