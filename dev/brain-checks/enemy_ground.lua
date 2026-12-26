-- The way over ground where we cannot win (dungeon/enemy_ground.lua): gear
-- off, killed, up at the far end of the reach, on; there dressed again.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local W, ground
local function copy(v) if type(v) ~= "table" then return v end local o = {} for k, x in pairs(v) do o[k] = copy(x) end return o end
-- A straight way of 400 yd along x; from `from` to `to` something kills us in five seconds.
local function start(w)
  W = { x = 0, y = 0, t = 1000, hp = 100, from = 120, to = 250, said = {}, kept = {}, deaths = 0, worn_deaths = 0, units = {}, grave = -60, wait = 0, fights = 0 }
  for k, v in pairs(w or {}) do W[k] = v end
  W.gear = {}
  for _, s in ipairs({ 0, 4, 6, 15, 10 }) do W.gear[#W.gear + 1] = { guid = "I" .. s, slot = s, worn = true, name = "piece " .. s, max_durability = s ~= 10 and 100 or 0, durability = s ~= 10 and (W.dur or 100) or 0 } end
  local none = function() end
  wb = setmetatable({ name = "Ann", log = function(l) W.said[#W.said + 1] = l end, items = function() return W.gear end,
    kept = function() return copy(W.kept) end, keep = function(k) W.kept = copy(k) return true end,
    path = function(x, y, z) if W.nopath then return nil, "no way" end return { length = math.abs(x - W.x), points = { { W.x, 0, 0 }, { x, y, z } } } end,
    move_to = function(x, y) if W.nopath or W.stuck and W.ghost then return nil, "no way" end W.go = { x = x, y = y } return true end, stop = function() W.go = nil end,
    release = function() if W.dead then W.ghost, W.dead, W.x, W.go = true, false, W.grave, nil end end,
    reclaim = function() if W.ghost and W.wait <= 0 and math.abs(W.x - W.body) <= 39 then W.ghost, W.hp, W.body, W.go = false, 50, nil, nil end end,
    equip = function(g, s) for _, i in ipairs(W.gear) do if i.guid == g and (not W.combat or s >= 15) then i.worn, i.slot = true, s end end return true end,
    unequip = not W.old and function(s) for _, i in ipairs(W.gear) do if i.worn and i.slot == s and (not W.combat or s >= 15) then i.worn, i.slot = false, 20 + s end end return true end or nil,
  }, { __index = function(_, k) if k == "unequip" then return nil end return none end })
  inc, memory = {}, {}
  ground = include("enemy_ground")
end
local function tick()
  W.t = W.t + 1
  local speed = W.ghost and 2.2 or 1.75
  if W.go and not W.dead then
    local d = W.go.x - W.x
    if math.abs(d) <= speed then W.x, W.go = W.go.x, nil else W.x = W.x + (d > 0 and speed or -speed) end
  end
  if W.wait > 0 then W.wait = W.wait - 0.25 end
  W.combat = not W.dead and not W.ghost and W.x >= W.from and W.x <= W.to
  if W.combat then
    W.hp = W.hp - 5
    if W.hp <= 0 then
      W.dead, W.body, W.go, W.wait, W.deaths, W.combat = true, W.x, nil, 30, W.deaths + 1, false
      for _, i in ipairs(W.gear) do if i.worn and i.max_durability > 0 then i.durability = i.durability - 10 W.worn_deaths = W.worn_deaths + 1 end end
      if W.back then W.x, W.body = W.back, W.back end
    end
  end
  local o = { tick = W.t, time = W.t / 4, guid = "ME", map = 0, x = W.x, y = 0, z = 0, health = math.max(W.hp, 0), max_health = 100, dead = W.dead or false, ghost = W.ghost or false,
              in_combat = W.combat or false, moving = W.go ~= nil, free_slots = W.room or 9, units = W.units, party = {}, items = W.gear }
  if W.body then o.corpse = { x = W.body, y = 0, z = 0, distance = math.abs(W.x - W.body), wait = W.wait, same_map = true } end
  local ours = ground.on() and ground.step(o)
  if not ours and W.combat then W.fights = W.fights + 1 end
  return ours, o
end
local function run(n) for _ = 1, n do tick() if not ground.on() then return true end end return false end
local function off() local n = 0 for _, i in ipairs(W.gear) do if not i.worn then n = n + 1 end end return n end
local function said(t) for _, l in ipairs(W.said) do if string.find(l, t, 1, true) then return l end end end
local WAY = { map = 0, x = 400, y = 0, z = 0, bare = { x = 90, y = 0, z = 0 } }

start()
expect(ground.start(WAY) and ground.on(), "begun")
expect(run(12000) and ground.last().done, "there", table.concat(W.said, " | "))
expect(W.deaths >= 1 and W.deaths <= 4 and ground.last().deaths == W.deaths, "in few deaths, and told how many", W.deaths)
expect(W.worn_deaths == 0, "nothing that wears out was on at any of them", W.worn_deaths)
expect(off() == 0 and W.gear[1].slot == 0 and W.gear[4].slot == 15, "dressed again, each piece in its place", off())
expect(W.x > 390 and W.fights == 0, "at the end of the way, and no fight on it", W.x .. " " .. W.fights)
expect(memory.enemy_ground == nil and W.kept.enemy_ground == nil, "nothing left behind")
expect(not ground.step({ tick = 1 }), "and the tick is the caller's again")

start({ from = 30, to = 50 })
ground.start(WAY)
for _ = 1, 30 do tick() end
expect(W.fights > 0 and off() == 0, "before the place to undress: a fight is the caller's, dressed", W.fights .. " " .. off())

start()
ground.start(WAY)
for _ = 1, 400 do tick() if W.deaths == 1 and W.ghost then break end end
expect(W.ghost and off() == 4 and #W.kept.enemy_ground.off == 4, "four pieces in the bags, and written down", off())
expect(type(memory.enemy_ground) == "table", "dead on it: memory.enemy_ground is there for others to see")
inc, memory = {}, {}
ground = include("enemy_ground")
expect(ground.on() and ground.last() == nil, "after a restart: still on it")
expect(run(12000) and ground.last().done and off() == 0 and W.worn_deaths == 0, "and brought to its end, dressed", table.concat(W.said, " | "))

start({ to = 399, back = 150 })
ground.start(WAY)
expect(run(20000) and not ground.last().done and string.find(ground.last().why, "no nearer", 1, true), "no nearer three deaths in a row: given up", table.concat(W.said, " | "))
expect(ground.last().dead == (W.dead or W.ghost or false), "killers on all of the reach: told whether it is handed back dead", tostring(ground.last().dead))

start({ dur = 30 })
ground.start(WAY)
expect(run(3000) and string.find(ground.last().why, "nearly broken", 1, true) and W.deaths == 0 and off() == 0, "a piece at 30%: given up before a death, dressed", ground.last() and ground.last().why)

start({ old = true, from = 500 })
ground.start(WAY)
expect(run(3000) and ground.last().done and said("cannot take gear off"), "a client that cannot take gear off: walked as we are, said", table.concat(W.said, " | "))

start({ from = 500, room = 0 })
ground.start(WAY)
expect(run(3000) and off() == 0 and said("the bags are full"), "no room in the bags: kept on, said", off())

start({ from = 500 })
ground.start(WAY)
for _ = 1, 100 do tick() end
expect(off() == 4, "undressed on the way", off())
W.units = { { guid = "P", is_player = true, hostile = true, health = 100, target = "ME", targeting_me = true, distance = 10, x = W.x + 10, y = 0, z = 0 } }
W.from, W.to = 0, 400 W.hp = 100000
local ours = true
for _ = 1, 12 do ours = tick() end
expect(ours == false and W.gear[4].worn and off() == 3, "a player on us: the weapon in hand, and the fight is the caller's", tostring(ours) .. " " .. off())

start({ stuck = true })
ground.start(WAY)
expect(run(6000) and ground.last().dead and string.find(ground.last().why, "no way back", 1, true), "a ghost with no way to its body: handed back after five minutes, and said so", table.concat(W.said, " | "))

start({ nopath = true })
ground.start(WAY)
expect(run(3000) and string.find(ground.last().why, "no way on", 1, true), "no way at all: given up", ground.last() and ground.last().why)

start({ kept = { enemy_ground = { to = 5, stage = "bare" }, other = 1 } })
expect(not ground.on(), "a kept record of another shape: none", "on")
ground.start(WAY)
expect(W.kept.other == 1, "what others keep is left alone")
expect(not ground.start(WAY), "one way at a time")
ground.stop("called back")
expect(run(50) and ground.last().why == "called back" and not ground.last().done, "stopped by the caller")
if bad > 0 then error("failed: " .. bad) end
