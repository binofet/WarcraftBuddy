-- dungeon/party.lua and our artisans' potions (supply.lua, stubbed here):
-- the healer orders, out of a fight; stands at a meeting place given by hand
-- while the artisan comes; words and trades of an order go to supply first;
-- without the file the party goes on as before.
local inc = {}
local SUPPLY, WANTED, HEARD, HANDED, REACH = nil, {}, {}, 0, {}
function include(n)
  if n == "supply" then if SUPPLY == "broken" then error("broken") end return SUPPLY end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, STOPPED = {}, 0
local none = function() end
local function stub(waiting)
  return {
    want = function(obs, w) WANTED[#WANTED + 1] = w end,
    waiting = function() return waiting end,
    collect = function(_, within) REACH[#REACH + 1] = within or "any" return false end,
    heard = function(peer, text) HEARD[#HEARD + 1] = text return string.sub(text, 1, 7) == "supply:" end,
    hand = function() HANDED = HANDED + 1 return false end,
  }
end
local function base(name, sup)
  said, WANTED, HEARD, HANDED, STOPPED, SUPPLY = {}, {}, {}, 0, 0, sup
  wb = setmetatable({
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() return true end,
    path = function() return { length = 10, points = 2 } end, sight = function() return true end, spell = function() return nil end,
    stop = function() STOPPED = STOPPED + 1 end,
  }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function tick(t, extra)
  local o = { tick = t, time = t / 4, guid = "000000000000015C", map = 0, x = 10, y = 10, z = 0, facing = 0, health = 800, max_health = 800,
              power = 900, max_power = 1000, power_type = 0, base_mana = 300, level = 29, class = 5, race = 1, money = 12354, free_slots = 16,
              items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = true,
              move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  memory.now = o.time
  decide(o)
end

-- 0. Just loaded, no meeting place given yet: no order for two minutes (dga
--    Stormwind 06:23:01: the order went by post eleven seconds before "meet").
base("Degmir", stub(false))
memory.on_map, memory.arrived = 0, 0
for t = 1, 400 do tick(50 + t) end
expect(#WANTED == 0, "just loaded, no meeting place given: no order yet", #WANTED)
for t = 401, 500 do tick(50 + t) end
expect(#WANTED >= 1 and WANTED[1].meet == nil, "two minutes on: the order, by post", #WANTED)
-- 1. The healer out of a fight: an order of 10 healing, 3000 kept, a quarter of the purse.
base("Degmir", stub(false))
memory.on_map, memory.arrived = 0, 0
on_input("meet off")
for t = 1, 8 do tick(100 + t) end
local w = WANTED[1]
local m = WANTED[2]
expect(#WANTED == 2 and w.mana == nil and w.heal == 10 and w.keep == 3000 and w.share == 0.25 and w.meet == nil,
       "the healer out of a fight: 10 healing, 3000 kept, a quarter", #WANTED .. " " .. tostring(w and w.mana))
expect(m and m.mana == 9 and m.heal == nil and m.fit == 2 and m.full and m.keep == 3000 and m.share == 0.25 and m.meet == nil,
       "and nine mana potions of the two best ranks, for the next town", tostring(m and m.mana))
-- 1b. A healer of 65: Greater Mana is the best any of ours brews, the fourth kind.
base("Degmir", stub(false))
memory.on_map, memory.arrived = 0, 0
on_input("meet off")
for t = 1, 8 do tick(100 + t, { level = 65 }) end
expect(WANTED[2] and WANTED[2].mana == 9 and WANTED[2].fit == 4, "at 65: four kinds deep", tostring(WANTED[2] and WANTED[2].fit))
expect(HANDED > 0, "a sale by hand of ours is looked at every tick", HANDED)
-- 2. In a fight: no order.
base("Degmir", stub(false))
memory.on_map, memory.arrived = 0, 0
on_input("meet off")
for t = 1, 8 do tick(200 + t, { in_combat = true }) end
expect(#WANTED == 0, "in a fight: no order", #WANTED)
-- 3. Not the healer: no order.
base("Degbel", stub(false))
memory.on_map, memory.arrived = 0, 0
for t = 1, 8 do tick(300 + t, { class = 4, power_type = 3, guid = "000000000000015E" }) end
expect(#WANTED == 0, "not the healer: no order", #WANTED)
-- 4. A meeting place given by hand, the artisan on the way: the order names it, and we stand there.
base("Degmir", stub(true))
memory.on_map, memory.arrived = 0, 0
on_input("meet 0 -8833.4 628.6 94.4")
for t = 1, 8 do tick(400 + t, { x = -8833, y = 628, z = 94 }) end
w = WANTED[1]
expect(w and w.meet and w.meet.x == -8833.4 and w.meet.map == 0, "the meeting place given: in the order", tostring(w and w.meet))
expect(STOPPED > 0 and has("supply: waiting at -8833 629 94 for the artisan"), "the artisan on the way: we stand there, said once", table.concat(said, " | "))
-- 4b. Away from the place while the artisan comes (to the post): back to it.
local went
wb.move_to = function(x, y, z) went = { x = x, y = y } return true end
memory.going, memory.gone = nil, nil
tick(420, { x = -8724, y = 729, z = 100, moving = false })
expect(went and went.x == -8833.4, "away from the meeting place while the artisan comes: back to it", tostring(went and went.x))
on_input("meet off")
expect(memory.meet == nil, "meet off: no meeting place", tostring(memory.meet))
-- 5. Words about an order go to supply first; others go on as before.
base("Degmir", stub(false))
on_message("Arlen", "supply:yes 3385 20 150")
on_message("Degdan", "release")
expect(HEARD[1] == "supply:yes 3385 20 150" and #HEARD == 2 and has("told to release by degdan") ~= nil, "words of an order to supply first; others on to the party as before", table.concat(HEARD, " | ") .. " || " .. table.concat(said, " | "))
-- 5b. The post. The leader in a town: any box supply chooses. The leader at
--     the instance or in it: only a box within 60 yards, not a walk alone
--     (dg4h 2026-12-25 00:15: the priest left the Caverns' door for the box
--     at the Crossroads, 640 yards, and died four times on the way back).
base("Degmir", stub(false))
memory.on_map, memory.arrived = 0, 0
REACH = {}
on_message("Degdan", "hi 0 tank 0 0 0 0 0 0 - 0 100 -")
for t = 1, 500 do tick(700 + t) end
expect(#REACH > 0 and REACH[#REACH] == "any", "the leader in a town: the post as supply chooses", tostring(REACH[#REACH]))
REACH = {}
on_message("Degdan", "hi 90 tank 0 0 0 1 0 0 - 0 100 -")
for t = 1, 8 do tick(1200 + t) end
expect(#REACH > 0 and REACH[#REACH] == 60, "the leader at the instance: only a box within 60 yards", tostring(REACH[#REACH]))
-- 5c. On the way to the box (collect takes every tick): "hi" is said all the
--     same, or the leader hears nothing of us and goes in without us (dg4h
--     2026-12-25 00:16:38, the priest silent at the Crossroads' mailbox).
do
  local sup = stub(false)
  sup.collect = function() return true end
  base("Degmir", sup)
  memory.on_map, memory.arrived = 0, 0
  local his = 0
  wb.tell = function(_, text) if string.sub(text, 1, 3) == "hi " then his = his + 1 end end
  for t = 1, 500 do tick(800 + t) end
  his = 0
  for t = 501, 560 do tick(800 + t) end
  expect(his >= 4, "on the way to the mailbox: still saying hi", his)
end
-- 6. No supply.lua, or a broken one: the party as before, no error.
local ok, err = pcall(function() base("Degmir", nil) memory.on_map, memory.arrived = 0, 0 for t = 1, 8 do tick(500 + t) end end)
expect(ok, "no supply.lua: no error", tostring(err))
ok, err = pcall(function() base("Degmir", "broken") memory.on_map, memory.arrived = 0, 0 for t = 1, 8 do tick(600 + t) end end)
expect(ok, "a broken supply.lua: no error", tostring(err))
if bad > 0 then error("failed: " .. bad) end
