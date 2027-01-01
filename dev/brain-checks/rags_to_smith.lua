-- In rags with the money: to the nearest one who mends, before anything else (the owner, 29 Dec, on Lalhil, hunter 35: nine
-- pieces broken, 6 gold, its town 1,690 yd off and closed for the hour; it fought on and died five times from 09:07 to 09:47).
-- The numbers are its own. What is not shown here: that the way is walked in play.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, home, asked, used, ready
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
local function start()
  inc, memory, said, home, asked, used, ready = {}, {}, {}, nil, {}, nil, false
  wb = setmetatable({ name = "Lalhil", log = function(t) said[#said + 1] = t end,
    home = function() if home then return home[1], home[2], home[3], 0 end end,
    cooldown = function() return ready and 0 or 900 end,
    xp = function() return 1, 100 end,
    use_item = function(g) used = g return true end,
    -- as the client answers: any one of the flags asked for, the nearest first, at most n
    services = function(flags, _, n)
      asked[#asked + 1] = flags
      if flags ~= 0x1000 then return {} end
      return { { entry = 77, map = 1, x = 254, y = 1256, z = 192, npc_flags = 0x1080, faction = 80 } }
    end,
    creature_name = function(e) return ({ [1] = "Maxton Strang", [2] = "Kiknikle", [3] = "a baker" })[e] end },
    { __index = function() return function() end end })
  local errands = include("errands")
  local travel = include("travel")
  local went
  travel.to = function(_, p) went = p return "going" end
  errands.see({ tick = 1, map = 1, x = 0, y = 0, level = 35, class = 3, units = {}, objects = {}, items = {}, auras = {}, presses = {}, health = 1, max_health = 1 })
  return errands, memory.errands, function() local w = went went = nil return w end
end
local STRANG = { entry = 1, map = 1, x = 254, y = 1256, z = 192, mends = true, sells = true, met = true, stock = {} }
local KIKNIKLE = { entry = 2, map = 1, x = -950, y = -3700, z = 6, mends = true, sells = true, met = true, stock = {} }
local BAKER = { entry = 3, map = 1, x = -1400, y = 1000, z = 90, sells = true, met = true, stock = {} }
local function copy(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
local function o(tick, broken, money)
  local items = { { guid = "stone", entry = 6948, slot = 24, worn = false, bag = 0, count = 1 } }
  for s = 1, 9 do items[#items + 1] = { guid = "p" .. s, entry = 100 + s, slot = s, worn = true, count = 1, durability = s <= broken and 0 or 50, max_durability = 50 } end
  return { tick = tick, map = 1, x = -1409, y = 954, z = 90, level = 35, class = 3, money = money or 62489, health = 100, max_health = 100, power = 100, max_power = 100,
           power_type = 0, units = {}, objects = {}, auras = {}, quests = {}, items = items, free_slots = 9, party = {}, presses = {}, errands = {},
           in_combat = false, moving = false, dead = false, ghost = false }
end

-- The nearest mender 1,690 yd off: gone to, though REACH is 1,500.
local e, m, went = start()
m.npcs = { [1] = copy(STRANG), [2] = copy(KIKNIKLE) }
expect(e.step(o(1001, 9), {}, 100) == true and m.job and m.job.entry == 1, "nine pieces broken, 6 gold: to the nearest mender, 1,690 yd off", m.job and m.job.entry)
expect(has("in rags: to Maxton Strang"), "and said", said[#said])
e.step(o(1002, 9), {}, 100)
expect((went() or {}).entry == 1, "and walked to")
e.step(o(1001 + 1700, 9), {}, 100)
expect(m.job and m.job.entry == 1, "seven minutes on: still on its way", said[#said])

-- His ground closed to us for players: him all the same, not the one 4,700 yd off; and no longer than this lasts.
e, m = start()
m.npcs = { [1] = copy(STRANG), [2] = copy(KIKNIKLE) }
e.closed = function(_, npc) return npc.x > 0 end
e.step(o(1000, 9), {}, 100)
expect(m.job and m.job.entry == 1, "his town closed for the hour: him all the same", m.job and m.job.entry)
expect(e.mending and e.mending(o(1001, 9)) == true, "nothing else is begun meanwhile")
e, m = start()
m.npcs = { [1] = copy(STRANG) }
e.closed = function() return true end
e.step(o(1000, 0), {}, 900)
expect(not (m.job and m.job.entry == 1), "whole gear: closed ground stays closed")

-- Killed on the way to him at this level: the other first; with no other, him.
e, m = start()
m.npcs = { [1] = copy(STRANG), [2] = copy(KIKNIKLE) }
m.npcs[1].killed_on_way = 35
e.step(o(1000, 9), {}, 100)
expect(m.job and m.job.entry == 2, "killed on the way to the nearest: the next", m.job and m.job.entry)
e, m = start()
m.npcs = { [1] = copy(STRANG) }
m.npcs[1].killed_on_way = 35
e.step(o(1000, 9), {}, 100)
expect(m.job and m.job.entry == 1, "and with no other: him again", m.job and m.job.entry)

-- No way to him: the next is tried at once, not after three minutes of fighting.
e, m = start()
m.npcs = { [1] = copy(STRANG), [2] = copy(KIKNIKLE) }
include("travel").to = function() return "stuck" end
e.step(o(1000, 9), {}, 100)
include("travel").to = function() return "going" end
e.step(o(1004, 9), {}, 100)
expect(m.job and m.job.entry == 2, "no way to the nearest: the next one, at once", m.job and m.job.entry)

-- By the stone where our inn has a mender nearer than any is to us; not when it is not ready.
e, m = start()
m.npcs, home, ready = { [1] = copy(STRANG) }, { 1, 250, 1250 }, true
e.step(o(1000, 9), {}, 100)
expect(used == "stone", "a mender by our inn: the hearthstone", used)
e, m = start()
m.npcs, home, ready = { [1] = copy(STRANG) }, { 1, 250, 1250 }, false
e.step(o(1000, 9), {}, 100)
expect(used == nil and m.job and m.job.entry == 1, "the stone not ready: on foot", used)

-- An errand walk died where we stand: every way passes the place, and is taken all the same. Died further on: the other smith.
local function after_death(dx)
  e, m, went = start()
  m.npcs = { [1] = copy(STRANG), [2] = copy(KIKNIKLE) }
  wb.path = function(x, y, z) return { points = { { -1409, 954, 90 }, { x, y, z } }, length = 1700 } end
  m.way_deaths = { { map = 1, x = -1409 + dx, y = 954 + dx * 302 / 1663, tick = 900 } }
  for t = 1000, 1003 do e.step(o(t, 9), {}, 100) end
  local w = went()
  return w and w.entry, m.job and m.job.entry
end
local to_him, his = after_death(20)
expect(to_him == 1 and his == 1, "an errand walk died 20 yd from here: to the nearest smith all the same", tostring(to_him) .. " " .. said[#said])
expect(has("an errand walk died here"), "and said", said[#said])
to_him, his = after_death(600)
expect(to_him == 2 and his == 2, "died 600 yd on along his way: to the other smith, as before", tostring(to_him) .. " " .. said[#said])

-- Eight bakers nearer than the smith: menders are asked for by themselves.
e, m = start()
m.npcs = { [3] = copy(BAKER) }
e.see(o(2000, 9))
expect(m.npcs[77] and m.npcs[77].mends, "menders are asked for by themselves", table.concat(asked, " "))
e.step(o(2004, 9), {}, 100)
expect(m.job and m.job.entry == 77, "and gone to", m.job and m.job.entry)

-- Who cannot pay, or has two pieces broken, is not sent across the map.
e, m = start()
m.npcs = { [1] = copy(STRANG) }
m.unpaid, m.unpaid_at = 40, 999
e.step(o(1000, 9, 40), {}, 100)
expect(not m.job and not (e.mending and e.mending(o(1001, 9, 40))), "refused for money: earns first", m.job and m.job.entry)
e, m = start()
m.npcs = { [1] = copy(STRANG) }
e.step(o(1000, 2), {}, 100)
expect(not m.job, "two pieces broken: 1,690 yd are too far, as before", m.job and m.job.entry)

-- In life.lua's turn: driven off, with a town to leave for and a friend to join, one in rags goes to the smith first.
local side = { hubs = { { name = "Nijel's Point", map = 1, x = 254, y = 1256, z = 192, from = 30, to = 40 },
                        { name = "Astranaar", map = 1, x = 2720, y = -380, z = 107, from = 18, to = 40 } } }
local function turn(broken)
  local errands, mine = start()
  local life, quest = include("life"), include("quest")
  mine.npcs = { [1] = copy(STRANG) }
  local ob = o(1000, broken)
  ob.time = 1000000
  quest.contest(ob, 254, 1256, 1500, 14400)
  memory.life = { leave = { till = 1000 + 14400, map = 1, from = "Nijel's Point", level = 40, driven = true, x = 254, y = 1256 } }
  memory.stats = setmetatable({}, { __index = function() return 0 end })
  life.decide(ob, side)
  return mine.job and mine.job.entry, memory.life.leave and memory.life.leave.to
end
local job, to = turn(9)
expect(job == 1 and to == nil, "life.lua, in rags and driven off: to the smith", tostring(job) .. " " .. tostring(to and to.name))
job, to = turn(0)
expect(job == nil and to and to.name == "Astranaar", "and with whole gear: to the other town, as before", tostring(job) .. " " .. tostring(to and to.name))
if bad > 0 then error("failed: " .. bad) end
