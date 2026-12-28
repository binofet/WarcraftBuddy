-- Nobody turns about on the spot over a quest's work (world/quest.lua: partnered, reaches_taker). Work two levels over us is
-- open with a partner beside us only: at that line, 60 yards from the partner, it was taken up and dropped by turns. And work
-- under the floor we walk on: the sapphires in the cave below Blackfathom's ruins (27 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, spots, level, route, water, asks = {}, {}, 22, nil, nil, 0
-- The client's planner: with `slow` ticks to a plan, one at a time; the walk's questions (walked) put ours out.
local slow, begun, tick = nil, nil, 0
wb = setmetatable({ log = function(t) said[#said + 1] = t end, quest = function() return { level = level } end,
  object_spawns = function() return spots end, water = function() if water then return 4, water, -30 end end,
  path = function()
    if slow then
      begun = begun or tick
      if tick - begun < slow then return nil, "planning" end
      begun = nil
    end
    asks = asks + 1
    return route
  end }, { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local function heard(what) local n = 0 for _, l in ipairs(said) do if string.find(l, what, 1, true) then n = n + 1 end end return n end
-- The body goes 1.75 yards a tick: to the quest's work, or, with none, to other work at `other`. The most about-turns in
-- ten seconds, all of them, and the ticks spent on the quest.
local function play(ticks, body, other, mates)
  memory, said, asks, begun = {}, {}, 0, nil
  local turns, most, dir, worked = {}, 0, nil, 0
  for t = 1000, 1000 + ticks do
    tick = t
    local party = {}
    for i, m in ipairs(mates or {}) do
      local d = math.abs(body.x - m.x)
      if t < (m.till or math.huge) then party[i] = { name = "Mate", in_view = d < 100, dead = m.dead or false, distance = d < 100 and d or nil } end
    end
    local to
    local o = { tick = t, map = 1, x = body.x, y = 0, z = body.z, level = 20, class = 1, race = 2, moving = body.moving or false, move_remaining = 20, health = 100, max_health = 100, units = {}, objects = {}, party = party,
                items = {}, errands = {}, presses = {}, auras = {}, quests = { { id = 6563, complete = false, objectives = { { kind = "gameobject", id = 178184, have = 0, need = 20, done = false } } } } }
    if quest.round(o, function(_, goal, within) begun = nil if math.abs(goal.x - body.x) <= within and math.abs(goal.z - body.z) < 12 then return "there" end to = goal.x return "going" end) then worked = worked + 1
    else to = other end
    body.moving = to ~= nil and math.abs(to - body.x) > 1.75
    if body.moving then
      local d = to > body.x and 1 or -1
      if dir and d ~= dir then turns[#turns + 1] = t end
      dir, body.x = d, body.x + d * 1.75
    end
    local n = 0
    for _, at in ipairs(turns) do if t - at < 40 then n = n + 1 end end
    most = math.max(most, n)
  end
  return most, #turns, worked
end
spots = { { map = 1, x = 400, y = 0, z = 0 } }
local most, all, worked = play(4000, { x = 40, z = 0 }, -400, { { x = 0 } })
expect(most <= 2, "work past the partner's sixty yards: no turning about", most)
expect(all <= 8 and heard("waits: no partner beside us") == 1, "left behind four times: the quest waits", all .. ", " .. heard("waits"))
most, all, worked = play(150, { x = 40, z = 0 }, -400, { { x = 60 }, { x = 200 }, { x = 330 } })
expect(all == 0 and worked > 140, "a partner in view all the way: straight there", all .. ", " .. worked)
most, all, worked = play(100, { x = 70, z = 0 }, 70, { { x = 0 } })
expect(worked == 0, "a partner seventy yards off: not taken up yet, as before", worked)
most, all, worked = play(20, { x = 70, z = 0 }, -400)
expect(worked == 0, "alone: closed, as before", worked)
most, all, worked = play(100, { x = 40, z = 0 }, -400, { { x = 0, till = 1004 } })
expect(worked < 6, "the party left: closed at once", worked)
level = 21
most, all, worked = play(100, { x = 40, z = 0 }, -400)
expect(all == 0 and worked > 90, "one level over us, alone: open, as before", worked)
-- The cave: three places under the floor, every way ends over them.
level = 20
spots = { { map = 1, x = 0, y = 0, z = -16 }, { map = 1, x = 30, y = 0, z = -12 }, { map = 1, x = 55, y = 0, z = -6 } }
route = { partial = true, points = { { 20, 0, 28 } } }
most, all, worked = play(2000, { x = 20, z = 28 }, 20)
expect(worked <= 24 and heard("is on another level, no way there") == 3, "under the floor: each place asked once, and left", worked .. ", " .. heard("on another level"))
expect(asks == 3, "with one way planned for each", asks)
slow = 2
most, all, worked = play(2000, { x = 20, z = 28 }, 20)
expect(worked <= 36 and heard("is on another level, no way there") == 3, "half a second to a plan: the answer comes all the same", worked .. ", " .. heard("on another level"))
slow = math.huge
most, all, worked = play(400, { x = 20, z = 28 }, 20)
expect(worked < 300 and heard("on another level") == 0, "no answer ever: walked to its end between the questions", worked)
slow = nil
local function kept(what)
  most, all, worked = play(100, { x = 20, z = 28 }, 20)
  expect(heard("is on another level") == 0, what, said[1])
end
water = 26 kept("under water, the way ends at the surface: hunted from there, as before")
water = -5
most, all, worked = play(2000, { x = 20, z = 28 }, 20)
expect(worked <= 24 and heard("is on another level, no way there") == 3, "under water in the cave, the way ends high over the surface: left too", worked .. ", " .. heard("on another level"))
water = nil
route = { partial = false, points = { { 0, 0, -16 } } } kept("a whole way down: gone, as before")
route = { partial = true, points = { { 300, 0, 28 } } } kept("cut short far off: gone, as before")
route = { partial = true, points = { { 20, 0, 28 } } }
local tv = include("travel")
local had = tv.lift_leads
tv.lift_leads = function() return true end kept("a lift leads there: gone, as before") tv.lift_leads = had
if bad > 0 then error(bad .. " wrong") end
