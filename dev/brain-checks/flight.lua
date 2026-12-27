-- Flight paths in travel.to: a flight master we pass is asked once, and a
-- long walk with a place we know at each end is flown. The server decides:
-- a refusal grounds us for ten minutes and the walk goes on.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local MASTER, OTHER = "f130000b3a000001", "f130000b3a000002"
local NODES = { [2] = { id = 2, name = "Stormwind", map = 0, x = 100, y = 0, z = 0 },
                [4] = { id = 4, name = "Sentinel Hill", map = 0, x = 3000, y = 100, z = 0 },
                [5] = { id = 5, name = "Lakeshire", map = 0, x = 100, y = 3000, z = 0 } }
local said, asks, flights, moves, errands, next_id, board, world
local me, target, refuse, fares, travel
local function setup(known)
  inc, memory = {}, {}
  said, asks, flights, moves, errands, next_id, board = {}, {}, {}, 0, {}, 1, nil
  me, target, refuse, fares = { x = 0, y = 0 }, nil, nil, { [4] = 110, [5] = 300 }
  world = { known = known, air = nil }
  local function errand(kind, guid, arg)
    table.insert(errands, 1, { id = next_id, kind = kind, stage = "sent", guid = guid, arg = arg or 0, age = 0, code = 0 })
    next_id = next_id + 1
  end
  wb = setmetatable({
    log = function(t) said[#said + 1] = t end, name = "Elndan",
    path = function(x, y, z) return { points = { { x, y, z } } } end,
    ground_levels = function() return 5, 5 end,
    move_to = function(x, y) moves = moves + 1 target = { x = x, y = y } return true end,
    cooldown = function() return 999 end,
    taxi_ask = function(guid) asks[#asks + 1] = guid errand("taxi_ask", guid) end,
    taxi = function(guid, node) flights[#flights + 1] = node errand("taxi_go", guid, node) end,
    taxi_board = function() return board end,
  }, { __index = function() return function() end end })
  travel = include("travel")
end
local function has(t) for _, l in ipairs(said) do if string.find(l, t, 1, true) then return true end end return false end
local function o(t, money)
  local units = {}
  for guid, at in pairs({ [MASTER] = NODES[2], [OTHER] = NODES[4] }) do
    local d = math.sqrt((at.x + 8 - me.x) ^ 2 + (at.y - me.y) ^ 2)
    if d < 100 then units[#units + 1] = { guid = guid, x = at.x + 8, y = at.y, z = 0, distance = d, npc_flags = 0x2000 + 1, hostile = false, dead = false } end
  end
  units[#units + 1] = { guid = "f130000000000009", x = me.x + 5, y = me.y, z = 0, distance = 5, npc_flags = 0x80, hostile = false, dead = false }
  return { map = 0, x = me.x, y = me.y, z = 0, tick = t, level = 20, race = 1, money = money or 5000, units = units, objects = {}, items = {}, errands = errands }
end
-- One tick of the world: we walk 7 yd toward where we were sent, the server
-- answers an errand sent last tick, a flight carries us 30 yd.
local function world_tick()
  local e = errands[1]
  if e and e.stage == "sent" then
    if e.kind == "taxi_ask" then
      local here = e.guid == MASTER and 2 or 4
      world.known[here] = true
      local nodes = {}
      for id in pairs(world.known) do
        local n = NODES[id]
        nodes[#nodes + 1] = { id = id, name = n.name, map = n.map, x = n.x, y = n.y, z = n.z, legs = id == here and 0 or 1, cost = id == here and 0 or fares[id] }
      end
      board, e.stage = { npc = e.guid, here = here, age = 0, nodes = nodes }, "done"
    elseif refuse then e.stage, e.code = "failed", refuse
    else e.stage, world.air, target = "done", NODES[e.arg], nil end
  end
  local to, step = world.air or target, world.air and 30 or 7
  if to then
    local d = math.sqrt((to.x - me.x) ^ 2 + (to.y - me.y) ^ 2)
    if d <= step then me.x, me.y = to.x, to.y world.air = nil else me.x, me.y = me.x + (to.x - me.x) / d * step, me.y + (to.y - me.y) / d * step end
  end
end
local t
local function run(goal, ticks, money)
  for _ = 1, ticks do
    local how = travel.to(o(t, money), goal, 5)
    world_tick()
    t = t + 1
    if how == "there" then return how end
  end
end

-- A short walk past a flight master: asked once, and the walk goes on.
setup({ [4] = true })
t = 1000
me.x, me.y = 80, 0
expect(run({ map = 0, x = 500, y = 0, z = 0 }, 400) == "there" and #asks == 1 and asks[1] == MASTER, "a flight master 28 yd off, not asked: asked once, then on to the goal", #asks)
expect(has("flight: asked at Stormwind, 2 places known") and #flights == 0, "what he showed is kept; 420 yd is walked, not flown", said[1])
me.x, me.y = 80, 0
run({ map = 0, x = 300, y = 0, z = 0 }, 200)
expect(#asks == 1, "past him again: not asked again", #asks)

-- A long walk, a place we know at each end: flown.
me.x, me.y = 60, 0
said, moves = {}, 0
local goal = { map = 0, x = 3100, y = 0, z = 0 }
for _ = 1, 40 do travel.to(o(t), goal, 5) world_tick() t = t + 1 if #flights > 0 then break end end
expect(#flights == 1 and flights[1] == 4 and #asks == 2, "3,000 yd, Stormwind 40 yd from us and Sentinel Hill 140 yd from the goal: he is asked and we fly there", #flights)
travel.to(o(t), goal, 5) world_tick() t = t + 1
expect(has("flight: to Sentinel Hill") and travel.flying(o(t)) == true, "in the air", said[#said])
do
  local l = has("flight: to Sentinel Hill")
  l = type(l) == "string" and l or table.concat(said, " | ")
  expect(l:find("copper; for %-?%d+ %-?%d+, asked by %(.+:%d+"), "and said what for, and who asked", l)
end
moves = 0
for _ = 1, 60 do travel.to(o(t), goal, 5) world_tick() t = t + 1 end
expect(moves == 0 and me.x > 1500, "sixty ticks in the air: no step pressed", moves)
expect(run(goal, 400) == "there" and has("flight: set down") and #flights == 1, "set down at Sentinel Hill, the rest walked, no second flight", me.x)
expect(travel.flying(o(t)) == false, "not flying once down")

-- travel.reaches: a node we know by the place, wherever we stand.
do
  me.x, me.y = -5000, 0
  local ok, from = travel.reaches(o(t), { map = 0, x = 3100, y = 0, z = 0 })
  expect(ok == true and from and math.abs(from - 5100) < 1, "a place 140 yd from Sentinel Hill, asked from 5,000 yd off: reached, and the nearest other node is 5,100 yd from us", from)
  me.x, me.y = 100, 2300
  expect(travel.reaches(o(t), { map = 0, x = 100, y = 2900, z = 0 }) == false, "a place by Lakeshire, which we do not know, 600 yd from us: not reached (the nearest node is 2,900 yd from it)")
  me.x, me.y = 3100, 900
  expect(travel.reaches(o(t), { map = 0, x = 3100, y = 400, z = 0 }) == false, "a place 316 yd from the node and 500 yd from us: not reached")
  me.x, me.y = 3100, 1400
  expect(travel.reaches(o(t), { map = 0, x = 3100, y = 400, z = 0 }) == true, "the same place from 1,000 yd: the node is nearer it than half our way, reached")
  me.x, me.y = -5000, 0
  expect(travel.reaches(o(t), { map = 1, x = 3100, y = 0, z = 0 }) == false, "another map: not reached")
  memory.travel.air.known[2] = nil
  ok, from = travel.reaches(o(t), { map = 0, x = 3100, y = 0, z = 0 })
  expect(ok == true and from == nil, "only that one node known: reached in name, with no node to start from", from)
  memory.travel = nil
  expect(travel.reaches(o(t), { map = 0, x = 3100, y = 0, z = 0 }) == false, "nothing learned: not reached")
end

-- Flown for a goal, and back at the master we came from without having been there (the way on foot led past him): walked.
do
  local function anew() setup({ [2] = true, [4] = true, [5] = true }) t = 1000 me.x, me.y = 60, 0 end
  local function fly(to, n)                       -- till the n-th flight has set us down
    for _ = 1, 400 do travel.to(o(t), to, 5) world_tick() t = t + 1 if #flights == n and world.air == nil and not memory.travel.air.up and not memory.travel.air.go then return true end end
    return false
  end
  local function back(to) me.x, me.y, target = 60, 0, nil moves = 0 local n = #flights for _ = 1, 60 do travel.to(o(t), to, 5) world_tick() t = t + 1 end return #flights - n end
  anew()
  expect(fly(goal, 1) and math.abs(me.x - 3000) < 60, "flown once for the goal", me.x)
  expect(travel.reaches(o(t), goal) == false, "it is not said to be reached by air any more")
  expect(back(goal) == 0 and moves > 0, "back at the first master, the goal not reached: not flown again, walked", #flights)
  local other = { map = 0, x = 100, y = 3200, z = 0 }
  anew() fly(goal, 1)
  me.x, me.y, target = 60, 0, nil
  expect(fly(other, 2) and flights[2] == 5, "another goal from there: flown", flights[2])
  expect(back(goal) == 1, "and then the first again: flown", #flights)
  anew() fly(goal, 1)
  expect(run(goal, 400) == "there" and back(goal) == 1, "the goal reached in between: flown again", #flights)
  anew() fly(goal, 1)
  me.x, me.y = 3040, 0
  expect(travel.to(o(t), goal, 80) == "there" and back(goal) == 1, "come as near as was asked, 60 yd: that is reached too, flown again", #flights)
  anew() fly(goal, 1)
  wb.cooldown = function() return 0 end
  local ob = o(t) ob.items = { { entry = 6948, guid = "H" } }
  expect(travel.home(ob, "test") == true and memory.travel.air.flown == nil, "home by the stone: forgotten")
  anew() memory.travel = { air = { known = { [2] = NODES[2], [4] = NODES[4] }, asked = {}, flown = "x" } }
  expect(pcall(fly, goal, 1) and #flights == 1, "a memory of another shape: no fault, and flown", #flights)
end

-- The fare is over a third of the purse: not flown, said, and walked.
setup({ [2] = true, [4] = true })
t = 1000
me.x, me.y = 80, 0
run({ map = 0, x = 300, y = 0, z = 0 }, 200)          -- learns what we know
me.x, me.y = 60, 0
said, moves = {}, 0
goal = { map = 0, x = 3100, y = 0, z = 0 }
for _ = 1, 80 do travel.to(o(t, 300), goal, 5) world_tick() t = t + 1 end
expect(#flights == 0 and has("flight: not worth it, 110 copper, and we carry 300") and me.x > 150, "110 copper of 300: not flown, and the walk goes on", said[#said])
local asked = #asks
for _ = 1, 200 do travel.to(o(t, 5000), goal, 5) world_tick() t = t + 1 end
expect(#asks == asked and #flights == 0, "no flight tried again inside ten minutes, purse or no", #asks)

-- The server refuses (8: mounted): grounded ten minutes, walked.
setup({ [2] = true, [4] = true })
t = 1000
me.x, me.y = 60, 0
refuse = 8
goal = { map = 0, x = 3100, y = 0, z = 0 }
for _ = 1, 80 do travel.to(o(t), goal, 5) world_tick() t = t + 1 end
expect(#flights == 1 and has("refused (code 8)") and travel.flying(o(t)) == false and me.x > 150, "refused: said with the code, and the walk goes on", said[#said])
refuse = nil
me.x, me.y = 60, 0
t = t + 2400
for _ = 1, 40 do travel.to(o(t), goal, 5) world_tick() t = t + 1 if #flights > 1 then break end end
expect(#flights == 2, "ten minutes on, from the same place: tried again", #flights)

-- Mounted, or in a form: down and out first, then the flight; never asked
-- for from the saddle.
for _, case in ipairs({ "mounted", "form" }) do
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 60, 0
  local riding, form, pressed, from_saddle = case == "mounted", case == "form", 0, false
  rawset(wb, "mounted", function() return riding end)
  rawset(wb, "dismount", function() riding, pressed = false, pressed + 1 end)
  rawset(wb, "cancel_aura", function(spell) if spell == 783 then form, pressed = false, pressed + 1 end end)
  local fly = wb.taxi
  rawset(wb, "taxi", function(guid, node) from_saddle = from_saddle or riding or form fly(guid, node) end)
  goal = { map = 0, x = 3100, y = 0, z = 0 }
  for _ = 1, 60 do
    local ob = o(t)
    ob.auras = form and { { spell = 783 } } or {}
    travel.to(ob, goal, 5) world_tick() t = t + 1
    if #flights > 0 then break end
  end
  expect(#flights == 1 and pressed == 1 and not from_saddle, case .. ": one press to get down, then the flight", pressed)
end
-- A mount that will not let us down: said after five seconds, and walked.
setup({ [2] = true, [4] = true })
t = 1000
me.x, me.y = 60, 0
rawset(wb, "mounted", function() return true end)
rawset(wb, "dismount", function() end)
goal = { map = 0, x = 3100, y = 0, z = 0 }
for _ = 1, 120 do travel.to(o(t), goal, 5) world_tick() t = t + 1 end
expect(#flights == 0 and has("still mounted or in a form") and me.x > 150, "still in the saddle after twenty presses: no flight asked, the walk goes on", said[#said])

-- Something else takes the ticks between his answer and the flight (a rest,
-- an errand): not grounded as "still mounted"; he is asked again and we fly.
do
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 60, 0
  local riding = true
  rawset(wb, "mounted", function() return riding end)
  rawset(wb, "dismount", function() end)
  goal = { map = 0, x = 3100, y = 0, z = 0 }
  for _ = 1, 60 do
    travel.to(o(t), goal, 5) world_tick() t = t + 1
    if memory.travel.air and memory.travel.air.board then break end
  end
  expect(memory.travel.air.board ~= nil and #flights == 0, "his answer is in, the flight not yet asked for", #flights)
  local before = #asks
  riding = false
  for _ = 1, 30 do world_tick() t = t + 1 end          -- seven seconds of something else
  for _ = 1, 40 do travel.to(o(t), goal, 5) world_tick() t = t + 1 if #flights > 0 then break end end
  expect(#flights == 1 and #asks == before + 1 and not has("still mounted"), "seven seconds of something else: asked again, then flown, not grounded", said[#said])
end

-- The flight is granted but we never leave the ground: let go after twenty
-- seconds, and the walk goes on.
do
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 60, 0
  goal = { map = 0, x = 3100, y = 0, z = 0 }
  for _ = 1, 40 do travel.to(o(t), goal, 5) world_tick() world.air = nil t = t + 1 if #flights > 0 then break end end
  local at = t
  for _ = 1, 70 do travel.to(o(t), goal, 5) world_tick() world.air = nil t = t + 1 end
  expect(#flights == 1 and travel.flying(o(t)) == true and me.x < 150, "granted, and we stand where we stood: held for now", me.x)
  for _ = 1, 60 do travel.to(o(t), goal, 5) world_tick() world.air = nil t = t + 1 end
  expect(travel.flying(o(t)) == false and has("never left the ground") and #flights == 1 and me.x > 150, "twenty seconds still: let go and said, no second try, the walk goes on", me.x)
end

-- A client with wb.flying(): believed aloft, and its no after a yes is the
-- landing at once; a flag that never says yes leaves it to the place rule.
for _, case in ipairs({ "true aloft", "never true" }) do
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 60, 0
  rawset(wb, "flying", function() return case == "true aloft" and world.air ~= nil end)
  goal = { map = 0, x = 3100, y = 0, z = 0 }
  for _ = 1, 40 do travel.to(o(t), goal, 5) world_tick() t = t + 1 if #flights > 0 then break end end
  local down, was_up
  for _ = 1, 200 do
    travel.to(o(t), goal, 5) world_tick() t = t + 1
    if world.air then was_up = true elseif was_up and not down then down = t end
    if has("flight: set down") then break end
  end
  if case == "true aloft" then
    expect(has("(wb.flying read true aloft)") and t - down <= 3, "wb.flying true aloft: its no is the landing, within a tick or two", t - down)
  else
    expect(has("(wb.flying never read true)") and t - down >= 18, "wb.flying never true: the place rule sets us down after five seconds, and says so", t - down)
  end
  expect(#flights == 1 and run(goal, 400) == "there", case .. ": the rest walked")
end
do
  setup({ [4] = true })
  t = 1000
  rawset(wb, "flying", function() return true end)
  expect(travel.flying(o(t)) == true and travel.to(o(t), { map = 0, x = 500, y = 0, z = 0 }, 5) == "going" and moves == 0, "aloft by the flag with no flight of ours on record (a reload in the air): nothing pressed", moves)
end

-- Weighed by what it saves. The far node the wrong side of the goal: said
-- once and walked. A goal 600 yd from the far node on a 3,000 yd walk: flown.
do
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 90, 0
  run({ map = 0, x = 130, y = 0, z = 0 }, 60)           -- learns what we know
  me.x, me.y = 60, 0
  said = {}
  goal = { map = 0, x = 1900, y = 60, z = 0 }           -- Sentinel Hill is 1,100 yd past it
  for _ = 1, 300 do travel.to(o(t), goal, 5) world_tick() t = t + 1 end
  local lines = 0
  for _, l in ipairs(said) do if string.find(l, "flight: not worth it", 1, true) then lines = lines + 1 end end
  expect(#flights == 0 and lines == 1 and has("flight: not worth it, 1141 yd of walking left against 1841 (Stormwind to Sentinel Hill)") and me.x > 150,
         "the far node 1,100 yd beyond a goal 1,840 yd off: not flown, said once in 75 s, walked", said[#said])
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 90, 0
  run({ map = 0, x = 130, y = 0, z = 0 }, 60)
  me.x, me.y = -500, 0
  goal = { map = 0, x = 3000, y = 700, z = 0 }           -- 600 yd from Sentinel Hill, 600 yd from us to Stormwind
  for _ = 1, 200 do travel.to(o(t), goal, 5) world_tick() t = t + 1 if #flights > 0 then break end end
  expect(#flights == 1 and flights[1] == 4, "3,570 yd, 600 yd to the first node and 600 yd on from the far one: flown, where 400 and 300 yd kept us on foot", #flights)
end

-- No way between the two nodes over what we know: asked once, said once,
-- not asked for again until another node is learned.
do
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 90, 0
  run({ map = 0, x = 130, y = 0, z = 0 }, 60)
  local real = wb.taxi_board
  rawset(wb, "taxi_board", function() local b = real() for _, n in ipairs(b.nodes) do if n.id == 4 then n.legs, n.cost = nil, nil end end return b end)
  goal = { map = 0, x = 3100, y = 0, z = 0 }
  local before = #asks
  for round = 1, 3 do
    me.x, me.y = 60, 0
    for _ = 1, 60 do travel.to(o(t), goal, 5) world_tick() t = t + 1 end
    t = t + 2400
  end
  local lines = 0
  for _, l in ipairs(said) do if string.find(l, "flight: no way over the 2 places we know from Stormwind to Sentinel Hill", 1, true) then lines = lines + 1 end end
  expect(#flights == 0 and #asks == before + 1 and lines == 1, "no way from Stormwind to Sentinel Hill: asked once in three tries ten minutes apart, said once", #asks - before)
  rawset(wb, "taxi_board", real)
  memory.travel.air.known[5] = { map = 0, x = 100, y = 3000, z = 0, name = "Lakeshire" }
  memory.travel.air.plan = nil
  me.x, me.y = 60, 0
  for _ = 1, 60 do travel.to(o(t), goal, 5) world_tick() t = t + 1 if #flights > 0 then break end end
  expect(#flights == 1, "another node learned: asked again, and flown", #flights)
end

-- Weighed by the fare too: over a copper for two yards saved, not flown,
-- said once; and with the fare remembered we do not walk to the master again.
do
  setup({ [2] = true, [4] = true })
  t = 1000
  fares[4] = 1500                                       -- to walk 2,860 yd less: over 1,430
  me.x, me.y = 60, 0
  goal = { map = 0, x = 3100, y = 0, z = 0 }
  for _ = 1, 120 do travel.to(o(t, 100000), goal, 5) world_tick() t = t + 1 end
  local lines = 0
  for _, l in ipairs(said) do if string.find(l, "flight: not worth it, 1500 copper to walk", 1, true) then lines = lines + 1 end end
  expect(#flights == 0 and #asks == 1 and lines == 1 and me.x > 300, "1,500 copper to walk 2,860 yd less, with a full purse: asked once, not flown, said once, walked", said[#said])
  me.x, me.y = 60, 0
  t = t + 2400
  local asked = #asks
  for _ = 1, 60 do travel.to(o(t, 100000), goal, 5) world_tick() t = t + 1 end
  expect(#asks == asked and #flights == 0, "ten minutes on, from the same place: the fare is remembered, he is not asked", #asks - asked)
  setup({ [2] = true, [4] = true })
  t = 1000
  fares[4] = 1400
  me.x, me.y = 60, 0
  for _ = 1, 60 do travel.to(o(t, 100000), goal, 5) world_tick() t = t + 1 if #flights > 0 then break end end
  expect(#flights == 1, "1,400 copper for the same: flown", #flights)
end

-- A fare we know to be over a third of the purse: not walked to the master
-- for, said once. And a flight that would lengthen the walk is not spoken of.
do
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 60, 0
  goal = { map = 0, x = 3100, y = 0, z = 0 }
  for _ = 1, 60 do travel.to(o(t, 200), goal, 5) world_tick() t = t + 1 end      -- asked once: 110 copper, we carry 200
  local asked = #asks
  me.x, me.y = 60, 0
  t = t + 2400
  said = {}
  for _ = 1, 60 do travel.to(o(t, 200), goal, 5) world_tick() t = t + 1 end
  expect(#asks == asked and #flights == 0, "110 copper known and 200 carried, ten minutes on: the master is not walked to again", #asks - asked)
  me.x, me.y = 60, 0
  t = t + 2400
  for _ = 1, 60 do travel.to(o(t, 5000), goal, 5) world_tick() t = t + 1 if #flights > 0 then break end end
  expect(#flights == 1, "with 5,000 carried: flown", #flights)
  setup({ [2] = true, [4] = true })
  t = 1000
  me.x, me.y = 90, 0
  run({ map = 0, x = 130, y = 0, z = 0 }, 60)
  me.x, me.y = 60, 0
  said = {}
  goal = { map = 0, x = 60, y = 900, z = 0 }           -- by Stormwind's node, Sentinel Hill 3,000 yd off
  for _ = 1, 40 do travel.to(o(t), goal, 5) world_tick() t = t + 1 end
  expect(not has("flight: not worth it"), "a goal 900 yd off by our own node, the other node 3,000 yd away: nothing said", said[1])
end

-- Held by the server a moment after a landing: the height is not used up.
do
  setup({ [2] = true })
  t = 1000
  local tried, held = {}, 2
  wb.move_to = function(x, y, z)
    if held > 0 then return nil, "not moving: the server is moving us" end
    tried[#tried + 1] = z
    if math.abs(z) > 5 then return nil, "no path: the destination is not on walkable ground" end
    target = { x = x, y = y }
    return true
  end
  local how
  for _ = 1, 12 do how = travel.to(o(t), { map = 0, x = 300, y = 0, z = 0 }, 5) held = held - 1 world_tick() t = t + 1 end
  expect(how == "going" and me.x > 0 and tried[1] == 0 and not has("no way to"), "held by the server two ticks: the true height is asked again, and we walk", said[1])
  -- And a goal with no ground at any height is still refused.
  setup({ [2] = true })
  t = 1000
  wb.move_to = function() return nil, "no path: the destination is not on walkable ground" end
  for _ = 1, 30 do how = travel.to(o(t), { map = 0, x = 300, y = 0, z = 0 }, 5) if how == "stuck" then break end t = t + 1 end
  expect(how == "stuck" and has("no way to"), "no ground at any height: stuck, as before", how)
end

-- No place we know near the goal: walked.
setup({ [2] = true, [4] = true })
t = 1000
me.x, me.y = 90, 0
goal = { map = 0, x = 100, y = 2000, z = 0 }
for _ = 1, 80 do travel.to(o(t), goal, 5) world_tick() t = t + 1 end
expect(#flights == 0 and #asks == 1 and me.y > 100, "Lakeshire is 1,000 yd past the goal and not known: walked (the master passed is asked, once)", #asks)

-- The units are looked over once in eight ticks of a walk, not on each.
do
  setup({ [4] = true })
  t = 1000
  me.x, me.y = -3000, 0
  local looks = 0
  for i = 1, 80 do
    local ob = o(t)
    ob.units = nil
    setmetatable(ob, { __index = function(_, k) if k == "units" then looks = looks + 1 return {} end end })
    travel.to(ob, { map = 0, x = -2000, y = 0, z = 0 }, 5) world_tick() t = t + 1
  end
  expect(looks > 0 and looks <= 11, "eighty ticks of a walk with nobody about: the units looked over ten times", looks)
end

-- A long trip whose walk is not halved, but quicker by over a minute in the
-- air: flown (Wynnus, Menethil to Southshore, 2,100 yd less, walked it all).
setup({ [4] = true, [2] = true })
t = 1000
run({ map = 0, x = 6500, y = 0, z = 0 }, 60)
expect(#flights == 1 and flights[1] == 4, "3,600 yd of walking left against 6,500, four minutes quicker: flown", said[#said])
setup({ [4] = true, [2] = true })
fares[4] = 2000
t = 1000
run({ map = 0, x = 6500, y = 0, z = 0 }, 60)
expect(#flights == 0, "the same at 2,000 copper of 5,000: over a third of the purse, not flown", #flights)
-- The far node 1,500 yd past the goal: 1,350 yd saved of 3,000, all lost in the air.
setup({ [4] = true, [2] = true })
NODES[4].x = 4550
t = 1000
run({ map = 0, x = 3000, y = 0, z = 0 }, 60)
expect(#flights == 0 and has("flight: not worth it, 1568 yd of walking left"), "1,350 yd saved, but no minute gained: walked", said[#said])
NODES[4].x = 3000

-- Not worth it against the way on foot, but that way is refused, high ground
-- all across it: flown (Caldan, the Badlands to Eastvale, 25 Dec).
local function high_ground(fare, money)
  setup({ [4] = true, [2] = true })
  fares[4] = fare
  t = 1000
  me.x, me.y = 90, 0
  run({ map = 0, x = 130, y = 0, z = 0 }, 60)           -- learns what we know
  said = {}
  wb.ground_levels = function(_, x, y) if y > 150 and x < 2500 then return 57, 57 end return 5, 5 end
  wb.path = function(x, y, z)
    local p = {}
    for i = 1, 40 do p[i] = { me.x + (x - me.x) * i / 40, me.y + (y - me.y) * i / 40, 0 } end
    return { points = p, length = 1000 }
  end
  me.x, me.y = -1200, 0
  local stuck = 0
  for _ = 1, 1500 do
    local how = travel.to(o(t, money), { map = 0, x = 3000, y = 1900, z = 0 }, 5)
    if how == "stuck" then stuck = stuck + 1 end
    if how == "there" then return "there", stuck end
    world_tick() t = t + 1
  end
  return "no", stuck
end
local how, stuck = high_ground(110)
expect(has("flight: not worth it, 3100 yd of walking left"), "weighed against the way on foot: not worth it", said[1])
expect(has("crosses ground of level 57") and #flights == 1 and flights[1] == 4, "that way refused: flown after all", #flights .. " " .. tostring(said[#said]))
expect(stuck == 0, "the caller is not told stuck between", stuck)
expect(how == "there" and #flights == 1, "and walked on from there, no second flight", how .. " " .. #flights)
how, stuck = high_ground(2000)
expect(#flights == 0 and stuck > 0, "the fare over a third of the purse: not flown, and the caller is told", #flights .. " " .. stuck)
memory.travel.no_foot = { 3, { x = "a" }, { map = 0, x = 3000, y = 1900 } }
expect(pcall(travel.to, o(t), { map = 0, x = 3000, y = 1900, z = 0 }, 5), "memory of another shape: no fault")

-- Asked for a far goal, and the next tick bound for one near by: no flight (Ardhil, 26 Dec 23:12).
local FAR, BY = { map = 0, x = 3100, y = 0, z = 0 }, { map = 0, x = 150, y = 0, z = 0 }
local function turned(at_board, back)
  setup({ [4] = true })
  t = 1000
  me.x, me.y = 90, 0
  run({ map = 0, x = 130, y = 0, z = 0 }, 60)           -- learns what we know
  local before, mounted = #asks, at_board
  wb.mounted, wb.dismount = function() return mounted end, function() mounted = false end
  local function step(goal) travel.to(o(t), goal, 5) world_tick() t = t + 1 end
  for _ = 1, 100 do if #asks > before then break end step(FAR) end
  local asked = #asks > before
  if at_board then step(FAR) end
  for _ = 1, 30 do step(BY) end
  local near = #flights
  if back then for _ = 1, 200 do if #flights > 0 then break end step(FAR) end end
  return asked, near
end
local asked, near = turned(false, true)
expect(asked and near == 0, "asked for a far goal, then bound for one near by: not flown", near)
expect(#flights == 1 and flights[1] == 4, "the far goal again: flown", #flights)
asked, near = turned(true, false)
expect(asked and near == 0, "nor when he had answered and we were still in the saddle", near)

-- In a fight nothing of this: the walk as before.
setup({ [4] = true })
t = 1000
me.x, me.y = 80, 0
for _ = 1, 40 do local ob = o(t) ob.in_combat = true travel.to(ob, { map = 0, x = 3100, y = 0, z = 0 }, 5) world_tick() t = t + 1 end
expect(#asks == 0, "in a fight: nobody asked", #asks)

-- A client without the calls: nothing, and no error.
setup({ [4] = true })
wb.taxi_board, wb.taxi_ask = nil, nil
rawset(wb, "taxi_board", false) rawset(wb, "taxi_ask", false)
t = 1000
me.x, me.y = 80, 0
expect(run({ map = 0, x = 300, y = 0, z = 0 }, 200) == "there" and #asks == 0, "no wb.taxi_board in this client: walked as before", #asks)
if bad > 0 then error(bad .. " wrong") end
