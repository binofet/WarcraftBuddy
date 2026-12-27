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
  W = { x = 0, y = 0, t = 1000, hp = 100, from = 120, to = 250, said = {}, kept = {}, deaths = 0, worn_deaths = 0, units = {}, grave = -60, wait = 0, fights = 0, errands = {}, id = 0 }
  for k, v in pairs(w or {}) do W[k] = v end
  W.gear = {}
  for _, s in ipairs({ 0, 4, 6, 15, 10 }) do W.gear[#W.gear + 1] = { guid = "I" .. s, slot = s, worn = true, name = "piece " .. s, max_durability = s ~= 10 and 100 or 0, durability = s ~= 10 and (W.dur or 100) or 0 } end
  local none = function() end
  -- The server's answer comes three ticks after the asking.
  local function ask(kind, guid, f) W.id = W.id + 1 table.insert(W.errands, 1, { id = W.id, kind = kind, guid = guid, stage = "sent", code = 0, due = W.t + 3, f = f }) return true end
  local function by_guid(g) for _, i in ipairs(W.gear) do if i.guid == g then return i end end end
  wb = setmetatable({ name = "Ann", log = function(l) W.said[#W.said + 1] = l end, items = function() return W.gear end,
    kept = function() return copy(W.kept) end, keep = function(k) W.kept = copy(k) return true end,
    path = function(x, y, z) if W.nopath then return nil, "no way" end if W.stuck and W.ghost then return nil, "no way" end return { length = math.abs(x - W.x), points = { { W.x, 0, 0 }, { x, y, z } } } end,
    move_to = function(x, y) if W.nopath or W.stuck and W.ghost then return nil, "no way" end
      if W.roof and W.ghost and W.broke() and (x ~= W.body or y ~= 0) then W.sent = (W.sent or 0) + 1 x = W.body + W.roof end   -- as near as the ground lets it
      W.go = { x = x, y = y } if x == W.x then W.go = nil end return true end, stop = function() W.go = nil end,
    release = function() return ask("release", nil, function() W.ghost, W.dead, W.x, W.go = true, false, W.grave, nil return true end) end,
    reclaim = function() return ask("reclaim", nil, function() if W.wait > 0 or math.abs(W.x - W.body) > 39 then return false, 1 end W.ghost, W.hp, W.body, W.go = false, 50, nil, nil
      if W.blink then W.dead, W.hp, W.body, W.wait, W.deaths, W.blinked = true, 0, W.x, 30, W.deaths + 1, true end return true end) end,
    equip = function(g, s) return ask("equip", g, function() if W.combat and s < 15 then return false, 60 end by_guid(g).worn, by_guid(g).slot = true, s return true end) end,
    unequip = not W.old and function(g) return ask("unequip", g, function()
      if W.refuse == g then return false, 22 end
      if W.combat and by_guid(g).slot < 15 then return false, 60 end
      by_guid(g).worn, by_guid(g).slot = false, 20 + by_guid(g).slot if W.tight then W.room = W.room - 1 end return true end) end or nil,
    destroy = function(g) W.thrown = (W.thrown or "") .. g .. " " if W.keeps then return true end W.gone = { g = g, at = W.t + 2 } return true end,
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
  for _, e in ipairs(W.errands) do
    if e.stage == "sent" and W.t >= e.due then local ok, code = e.f() e.stage, e.code = ok and "done" or "failed", code or 0 end
  end
  if W.gone and W.t >= W.gone.at then
    for n, i in ipairs(W.gear) do if i.guid == W.gone.g then table.remove(W.gear, n) W.room = W.room + 1 break end end
    W.gone = nil
  end
  while #W.errands > 8 do table.remove(W.errands) end
  W.combat = not W.dead and not W.ghost and W.x >= W.from and W.x <= W.to
  if W.combat then
    W.hp = W.hp - 5
    if W.hp <= 0 then
      W.dead, W.body, W.go, W.wait, W.deaths, W.combat = true, W.x, nil, 30, W.deaths + 1, false
      for _, i in ipairs(W.gear) do if i.worn and i.max_durability > 0 then i.durability = math.max(0, i.durability - 10) W.worn_deaths = W.worn_deaths + 1 end end
      if W.back then W.x, W.body = W.back, W.back end
    end
  end
  -- A door at the end: it takes the crossing, not the standing in it, and only the last of `door` times.
  if W.door and W.door > 0 and not W.ghost and not W.dead then
    local by = math.abs(W.x - 400) <= 2
    if by and not W.by then W.door = W.door - 1 if W.door == 0 then W.map = 389 end end
    W.by = by
  end
  local o = { tick = W.t, time = W.t / 4, guid = "ME", map = W.map or 0, x = W.x, y = 0, z = W.ghost and W.roof and W.broke() and W.x ~= W.body and 15 or 0, health = math.max(W.hp, 0), max_health = 100, dead = W.dead or false, ghost = W.ghost or false,
              in_combat = W.combat or false, moving = W.go ~= nil, free_slots = W.room or 9, units = W.units, party = {}, items = W.gear, errands = W.errands }
  if W.body and not W.unknown then o.corpse = { x = W.body, y = 0, z = 0, distance = math.abs(W.x - W.body), wait = W.wait, same_map = not W.elsewhere } end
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

-- No limit of its own on deaths or time: as long as it takes, each death measured.
start({ to = 399, back = 150 })
ground.start(WAY)
expect(not run(60000) and W.deaths > 12 and off() == 4, "the same place over and over: it goes on, until the caller says", W.deaths)
expect(said(": 0 yards since the last") and said("s undressed, the most worn piece lost 0%"), "each death told with yards, seconds and wear", W.said[#W.said])
W.from, W.to = 0, -1
ground.stop("the caller's word")
expect(run(3000) and ground.last().why == "the caller's word" and #ground.last().won == ground.last().deaths - 1 and ground.last().seconds > 0 and off() == 0,
       "stopped: dressed, and the measures handed over", tostring(ground.last() and ground.last().seconds))

start({ old = true, dur = 20 })
ground.start(WAY)
expect(run(20000) and ground.last().broken and ground.last().deaths == 2 and ground.last().wear > 0.19, "a piece we wear breaks: that ends it", table.concat(W.said, " | "))
-- Two slots for four pieces: two are left on, break, and we go on (Ragmir in Stormwind, 2026-12-27).
start({ tight = true, room = 2, dur = 20, to = 330 })
ground.start(WAY)
expect(run(20000) and ground.last().done and ground.last().deaths > 2 and not ground.last().broken and said("one left on for want of a slot: on all the same"),
       "one left on for want of a slot breaks: on all the same", table.concat(W.said, " | "))

start({ from = 500, refuse = "I4" })
ground.start(WAY)
expect(run(3000) and ground.last().done and off() == 0 and said("piece 4: unequip refused, code 22"), "a piece the server will not take off: left on, said, the rest off", table.concat(W.said, " | "))

start({ from = 88, to = 140 })
ground.start(WAY)
expect(run(12000) and ground.last().done and off() == 0, "struck while undressing: on, the rest at the next quiet moment", table.concat(W.said, " | "))

start({ old = true, from = 500 })
ground.start(WAY)
expect(run(3000) and ground.last().done and said("cannot take gear off"), "a client that cannot take gear off: walked as we are, said", table.concat(W.said, " | "))

start({ from = 500, room = 0 })
ground.start(WAY)
expect(run(3000) and off() == 0 and said("the bags are full"), "no room in the bags: kept on, said", off())

-- Two slots for four pieces: the dearest come off (Peshil, 2026-12-26 15:26:41: weapon and shield stayed on).
start({ from = 500, room = 2, tight = true })
for _, i in ipairs(W.gear) do i.sell_price = ({ I0 = 400, I4 = 300, I6 = 1100, I15 = 2300, I10 = 5000 })[i.guid] end
ground.start(WAY)
do
  local off_first = {}
  for _ = 1, 3000 do
    tick()
    for _, i in ipairs(W.gear) do if not i.worn then off_first[i.guid] = true end end
    if not ground.on() then break end
  end
  local l = {} for g in pairs(off_first) do l[#l + 1] = g end table.sort(l)
  expect(table.concat(l, " ") == "I15 I6", "two slots free: the weapon and the dearest piece come off", table.concat(l, " "))
end

-- Husdan's healer, 2026-12-26 09:17: two slots free, the rest of the bags the mage's water.
local function water()
  for n, w in ipairs({ { 2136, 15, 20 }, { 2288, 5, 19 }, { 2288, 5, 13 }, { 2136, 15, 4 } }) do
    W.gear[#W.gear + 1] = { guid = "W" .. n, entry = w[1], name = "Conjured Water", required_level = w[2], count = w[3], worn = false, slot = 30 + n }
  end
  W.gear[#W.gear + 1] = { guid = "J", name = "Melon Juice", required_level = 15, count = 20, worn = false, slot = 40 }
end
local function bare() local n = 0 for _, i in ipairs(W.gear) do if i.max_durability == 100 and not i.worn then n = n + 1 end end return n end
start({ from = 500, room = 2, tight = true }) water()
ground.start(WAY)
for _ = 1, 100 do tick() end
expect(bare() == 4 and W.thrown == "W3 W2 ", "two slots, four pieces: the two worst stacks of conjured water go, no more, all four off", bare() .. " " .. tostring(W.thrown))
start({ from = 500, room = 0, tight = true, keeps = true }) water()
ground.start(WAY)
expect(run(3000) and bare() == 0 and W.thrown == "W3 W2 W4 W1 " and said("the bags are full"), "none of it goes: each asked once, then on as we are", tostring(W.thrown))

start({ from = 500 })
ground.start(WAY)
for _ = 1, 100 do tick() end
expect(off() == 4, "undressed on the way", off())
W.units = { { guid = "P", is_player = true, hostile = true, health = 100, target = "ME", targeting_me = true, distance = 10, x = W.x + 10, y = 0, z = 0 } }
W.from, W.to = 0, 400 W.hp = 100000
local ours = true
for _ = 1, 12 do ours = tick() end
expect(ours == false and W.gear[4].worn and off() == 3, "a player on us: the weapon in hand, and the fight is the caller's", tostring(ours) .. " " .. off())
W.units, W.from, W.to = {}, 0, -1
for _ = 1, 60 do tick() end
expect(off() == 4, "the player gone: the weapon in the bags again", off())

-- One of the other side who only looks at us (Bexhil, 2026-12-26 20:18): no attack.
for what, flags in pairs({ ["no fight of ours"] = false, ["ours a guard's, his none"] = true }) do
  start({ from = 500 })
  ground.start(WAY)
  for _ = 1, 100 do tick() end
  W.units = { { guid = "P", is_player = true, hostile = true, health = 100, target = "ME", targeting_me = true, unit_flags = 8, distance = 10, x = W.x + 10, y = 0, z = 0 } }
  if flags then W.from, W.to, W.hp = 0, 400, 100000 end
  local mine = 0
  for _ = 1, 12 do if tick() then mine = mine + 1 end end
  expect(mine == 12 and off() == 4, "a player who only looks, " .. what .. ": on, undressed", mine .. " " .. off())
end

start({ stuck = true })
ground.start(WAY)
expect(run(6000) and ground.last().dead and string.find(ground.last().why, "no way back", 1, true), "a ghost with no way to its body: handed back dead, and said so", table.concat(W.said, " | "))

start({ nopath = true })
ground.start(WAY)
expect(run(3000) and string.find(ground.last().why, "no way to where we undress", 1, true), "no way at all: given up", ground.last() and ground.last().why)

start({ kept = { enemy_ground = { to = 5, stage = "bare" }, other = 1 } })
expect(not ground.on(), "a kept record of another shape: none", "on")
ground.start(WAY)
expect(W.kept.other == 1, "what others keep is left alone")
expect(not ground.start(WAY), "one way at a time")
ground.stop("called back")
expect(run(50) and ground.last().why == "called back" and not ground.last().done, "stopped by the caller")
-- A ghost and no body known: said once, the tick the caller's, on again once it is shown.
start({ unknown = true })
ground.start(WAY)
run(3000)
local n = 0
for _, l in ipairs(W.said) do if string.find(l, "no body known", 1, true) then n = n + 1 end end
expect(W.ghost and ground.on() and n == 1 and ground.step({ tick = 1e6, time = 2.5e5, map = 0, x = W.x, y = 0, z = 0, health = 1, ghost = true, dead = true, items = W.gear }) == false,
       "a ghost and no body known: said once, the tick is the caller's", n .. " " .. table.concat(W.said, " | "))
W.unknown = nil
expect(run(12000) and ground.last().done and off() == 0, "the body shown: on again, to the end", table.concat(W.said, " | "))
start({ elsewhere = true })
ground.start(WAY)
expect(run(3000) and ground.last().why == "our body is on another map" and ground.last().dead, "the body on another map: ended, dead, and said", table.concat(W.said, " | "))

-- The end is a door: through it, and dressed on the map behind. It does not take us the first time: a step back, and at it again.
start({ from = 120, to = 250, door = 2 })
ground.start({ map = WAY.map, x = 400, y = 0, z = 0, into = 389, back = { x = 390, y = 0, z = 0 } })
expect(run(12000) and ground.last().done and off() == 0 and W.map == 389 and W.door == 0, "through the door at the second try, dressed inside",
       tostring(W.map) .. " " .. off() .. " " .. tostring(W.door) .. " " .. table.concat(W.said, " | "))
start({ from = 500 })
ground.start({ map = WAY.map, x = 400, y = 0, z = 0, into = 389, back = { x = 390, y = 0, z = 0 } })
for _ = 1, 60 do tick() end
W.map = 530
expect(run(400) and not ground.last().done and off() == 0, "on some other map: given up, and dressed", ground.last() and ground.last().why)
-- Standing between a door and the place to go back to, "there" at both. (The
-- Stockade, 2026-12-27 08:15: three of Ragdan's five, 2.9 yards from the door.)
start({ x = 397.1, from = 900, to = 901, door = 1 })
ground.start({ map = WAY.map, x = 400, y = 0, z = 0, into = 389, back = { x = 396.2, y = 0, z = 0 } })
expect(run(200) and W.map == 389, "2.9 yards before a door, 0.9 from the way back: the last steps are walked", W.x)
start({ x = 397.1, from = 900, to = 901, door = 3 })
ground.start({ map = WAY.map, x = 400, y = 0, z = 0, into = 389, back = { x = 396.2, y = 0, z = 0 } })
expect(run(400) and W.map == 389 and said("it has not taken us"), "and a door that takes only the third crossing: eight yards back and at it again, said", W.x)
-- Guards all about, who notice us anywhere in reach: up at the far end all the
-- same. (Guxdan, 2026-12-26 20:11:29: up at the body, dead 5 yards on.) `seen`
-- is where each level-75 guard stands from the body.
for what, seen in pairs({ ["noticed everywhere, most room behind"] = { 30 }, ["unnoticed only at the body"] = { 48 }, ["guards on both sides"] = { 20, -20 } }) do
  start()
  ground.start(WAY)
  for _ = 1, 400 do tick() if W.deaths == 1 and W.ghost then break end end
  local body = W.body
  for i, d in ipairs(seen) do W.units[i] = { guid = "G" .. i, hostile = true, level = 75, health = 100, x = body + d, y = 0, z = 0, distance = 10 } end
  for _ = 1, 800 do tick() if not W.ghost then break end end
  expect(not W.ghost and W.x - body > 30, what .. ": up at the far end of the reach", W.x - body)
end
-- Killed on the very spot before we look again (Joxfay, 2026-12-26 20:22 to
-- 20:28): each a death, and the next place is further on.
start({ from = 120, to = 330 })
ground.start(WAY)
for _ = 1, 400 do tick() if W.deaths == 1 and W.ghost then break end end
local first, up = W.body, 0
for _ = 1, 6000 do
  local ghost = W.ghost
  if up < 3 and ghost then W.blink = true end
  tick()
  if W.blinked then up, W.blinked = up + 1, nil end
  if up >= 3 then W.blink = nil break end
end
expect(up == 3 and W.body - first > 90, "dead on the spot three times: each time a reach further on", W.body - first)
expect(memory.enemy_ground.deaths >= 3, "and each counted but the one not yet looked at", memory.enemy_ground.deaths)
-- A piece broken, and the roomiest place about the body lies in the air: near it is
-- near enough, or else the body itself (Guxdan and Delzin, 2026-12-26 22:33, ghosts for good).
for _, short in ipairs({ -20, -45 }) do
  start({ old = true, dur = 20, roof = short, broke = function() return memory.enemy_ground and memory.enemy_ground.stage == "last" end,
          units = { { guid = "G", name = "a guard", entry = 1, x = 170, y = 0, z = 0, level = 75, hostile = true, distance = 5 } } })
  ground.start(WAY)
  local broke, up
  for _ = 1, 4000 do
    tick()
    if W.broke() then broke = true end
    if broke and not W.dead and not W.ghost then up = true break end
  end
  expect(broke and up and (W.sent or 0) > 0, "the place to stand up cannot be reached, " .. -short .. " yards from the body: up all the same", tostring(broke) .. " " .. tostring(W.sent) .. " " .. table.concat(W.said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
