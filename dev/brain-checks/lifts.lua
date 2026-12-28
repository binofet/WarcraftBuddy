-- Riding a lift (world/lifts.lua through travel.to): a world with a mesa only
-- lifts reach, two cars half a round apart, the client's own rules for boarding
-- (waiting, level within 4 yd, within 20 yd across) and stepping off.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc, said, W, travel, lifts
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function has(t) for _, l in ipairs(said) do if l:find(t, 1, true) then return true end end return false end
-- The car's height at a tick: 5 s below, 10 up, 5 above, 10 down.
local function car(i, t)
  local p = (t / 4 + (i == 1 and 0 or 15)) % 30
  if p < 5 then return 69, true, 1, 5 - p elseif p < 15 then return 69 + 71.5 * (p - 5) / 10, false
  elseif p < 20 then return 140.5, true, 2, 20 - p else return 140.5 - 71.5 * (p - 20) / 10, false end
end
local CARS = { { guid = "L1", entry = 47296, x = -1028, y = -28.4 }, { guid = "L2", entry = 47297, x = -1037.3, y = -49.2 } }
local function up(z) return z > 100 end
local function setup(x, y, z, over)
  inc, said, memory = {}, {}, {}
  W = { t = 1000, x = x, y = y, z = z, boards = 0, moves = 0 }
  for k, v in pairs(over or {}) do W[k] = v end
  local function way(fx, fy, fz, gx, gy, gz)
    if W.slow and (W.asked or -9) < W.t - 1 then W.asked = W.t return nil, "planning: route" end
    local d = math.sqrt((fx - gx) ^ 2 + (fy - gy) ^ 2)
    if up(fz) == up(gz) then return { points = { { fx, fy, fz }, { gx, gy, gz } }, length = d, partial = false } end
    if W.path then return { points = { { fx, fy, fz }, { gx, gy, gz } }, length = d + W.path, partial = false } end
    return { points = { { fx, fy, fz }, { gx, gy, fz } }, length = d, partial = true }
  end
  wb = setmetatable({ name = "Dunhil", quest = function() if not W.unknown then return { level = 26, players = not W.before and 0 or nil } end end, log = function(t) said[#said + 1] = t end, ground_levels = function() return 5, 5 end,
    path = function(gx, gy, gz) return way(W.x, W.y, W.z, gx, gy, gz) end, path_from = way,
    move_to = function(gx, gy, gz) W.moves = W.moves + 1 W.goal = { gx, gy, gz } return true end, stop = function() W.goal = nil end,
    riding = function() return W.on and CARS[W.on].guid end,
    transports = function()
      local out = {}
      if W.old then return out end
      for i, c in ipairs(CARS) do
        local z, waits, at, left = car(i, W.t)
        if math.sqrt((W.x - c.x) ^ 2 + (W.y - c.y) ^ 2) < 100 then
          out[#out + 1] = { guid = c.guid, entry = c.entry, map = 1, x = c.x, y = c.y, z = z, waiting = waits, lift = true, stops = {
            { map = 1, x = c.x, y = c.y, z = 69, arrives_in = at == 1 and 25 or 9, leaves_in = at == 1 and left or 14 },
            { map = 1, x = c.x, y = c.y, z = 140.5, arrives_in = at == 2 and 25 or 9, leaves_in = at == 2 and left or 14 } } }
        end
      end
      return out
    end,
    board = function(g)
      for i, c in ipairs(CARS) do if c.guid == g then
        local z, waits, _, left = car(i, W.t)
        if W.refuse then return false, "the server holds our body" end
        if not waits then W.wrong = "moving" return false, "the lift is moving" end
        if math.abs(W.z - z) > 4 or math.sqrt((W.x - c.x) ^ 2 + (W.y - c.y) ^ 2) > 20 then W.wrong = "level" return false, "another level" end
        if left < 2 then W.wrong = "late" end
        W.on, W.boards = i, W.boards + 1 return true
      end end
    end,
    alight = function(gx, gy, gz)
      local z, waits = car(W.on, W.t)
      if not gx then gx, gy, gz = CARS[W.on].x + 8, CARS[W.on].y, z + 0.6 end
      if not waits or math.abs(gz - z) > 4 then W.wrong = "stepped into the air" end
      W.x, W.y, W.z, W.on = gx, gy, gz, nil return true
    end }, { __index = function() return function() end end })
  travel, lifts = include("travel"), include("lifts")
end
local function obs() return { guid = "0x00f1", map = 1, x = W.x, y = W.y, z = W.z, tick = W.t, level = 31, race = 6, money = 0, units = {}, objects = {}, quests = {}, party = {}, presses = {}, items = {}, auras = {}, errands = {},
  moving = W.goal ~= nil, move_remaining = 100, health = 100, max_health = 100 } end
local function run(goal, n)
  for i = 1, n do
    W.t = W.t + 1
    if W.on then W.z = car(W.on, W.t) end
    local o = obs()
    local how = lifts.aboard(o) and "going" or travel.to(o, goal, 5)
    if W.goal and not W.on then
      local dx, dy = W.goal[1] - W.x, W.goal[2] - W.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 2 then W.z = W.path and W.goal[3] or up(W.z) and 141.1 or 69.7 W.x, W.y, W.goal = W.goal[1], W.goal[2], nil
      else W.x, W.y = W.x + dx / d * 1.8, W.y + dy / d * 1.8 end
    end
    if how ~= "going" then return how, i end
  end
  return "still going"
end
local TOP, FOOT = { map = 1, x = -1197, y = 29, z = 141 }, { map = 1, x = -1100, y = -300, z = 69.7 }

setup(-1000, -100, 69.7)
local how, n = run(TOP, 1500)
expect(how == "there" and W.boards == 1 and up(W.z) and not W.wrong, "up: to the landing, one ride, off at the top, on to the goal", how .. " " .. tostring(W.wrong) .. " " .. (said[#said] or ""))
expect(has("lift: up by Thunder Bluff, east") and has("no way on foot") and has("up at the top of Thunder Bluff"), "said", table.concat(said, " / "))
how = run(FOOT, 1500)
expect(how == "there" and W.boards == 2 and not up(W.z) and not W.wrong, "and down again", how .. " " .. tostring(W.wrong))
-- Two goals taking turns, one above and one below (Dungor, 25 Dec).
setup(-1000, -100, 69.7)
local TOP2 = { map = 1, x = -1120, y = 60, z = 141 }
run(TOP, 1500) run(FOOT, 1500) run(TOP2, 1500)
expect(W.boards == 3 and up(W.z), "up, down, up for another goal: ridden", W.boards)
expect(run(FOOT, 1500) == "there" and W.boards == 4 and not up(W.z), "down once more: never refused", W.boards)
how, n = run(TOP, 1500)
expect(how == "stuck" and n < 40 and W.boards == 4 and has("not again for now"), "a third time up within half an hour: no, and said at once", how .. " " .. tostring(n))
how = run({ map = 1, x = -1100, y = -150, z = 69.7 }, 900)
expect(how == "there", "what is below is still gone to", how)
W.t = W.t + 7300
expect(run(TOP, 1500) == "there" and W.boards == 5, "half an hour on: up again", W.boards)
memory.travel.lifts.ups = "odd"
expect(pcall(run, FOOT, 1500) and pcall(run, TOP, 1500), "an odd value for it in memory: no fault")
-- Standing for a lift is not being stuck (quest.lua asks). It begins as one is about to leave.
setup(-1000, -100, 69.7)
W.t = 1060
local stood, waited, walked = 0, 0, 0
local quest = include("quest")
memory.quest = nil
quest.contest(obs(), 0, 0, 0, 0)
memory.quest.spots = { [77] = { level = 31, wild = true } }
local graze_said = 0
wb.spawns = function() return { { x = -1197, y = 29, z = 141 }, { x = -1120, y = 60, z = 141 } } end
for _ = 1, 400 do
  W.t = W.t + 1
  if W.on then W.z = car(W.on, W.t) end
  local o = obs()
  if not lifts.aboard(o) then
    if not quest.graze(o, function(ob, p) return travel.to(ob, p, 25) end) then break end
    if lifts.waits(o) then waited = waited + 1 elseif W.goal then walked = walked + 1 end
  end
  if W.goal and not W.on then
    local dx, dy = W.goal[1] - W.x, W.goal[2] - W.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 2 then W.x, W.y, W.goal = W.goal[1], W.goal[2], nil else W.x, W.y = W.x + dx / d * 1.8, W.y + dy / d * 1.8 end
  end
  if up(W.z) then break end
end
for _, l in ipairs(said) do if l:find("creatures of our level", 1, true) then graze_said = graze_said + 1 end end
expect(up(W.z) and waited > 12 and walked > 0, "a hunting ground above: walked to the lift, waited and rode", waited .. " " .. walked .. " " .. tostring(W.z))
expect(graze_said == 1, "and the ground kept while waiting", graze_said)
W.t = W.t + 50
expect(not lifts.waits(obs()), "no longer said once it is over")
setup(-1000, -100, 69.7, { slow = true })
expect(run(TOP, 1800) == "there" and W.boards == 1, "routes that answer a tick later: the same", said[#said])
setup(-1000, -100, 69.7)
expect(run({ map = 1, x = -1100, y = -250, z = 69.7 }, 400) == "there" and W.boards == 0, "a goal on our own level: on foot")
setup(-1000, -100, 69.7, { path = 1900 })
expect(run(TOP, 1500) == "there" and W.boards == 1 and has("on foot)"), "a way round of 1,900 yd: the lift all the same", said[#said])
setup(-1000, -100, 69.7, { path = 40 })
expect(run(TOP, 1500) == "there" and W.boards == 0, "a way on foot as short: no lift", W.boards)
setup(-1000, -100, 69.7, { old = true })
run(TOP, 1100)
expect(W.boards == 0 and has("none shown, not tried again") and not lifts.ride_them(), "a client that shows no lifts: once, then never", said[#said])
setup(-1000, -100, 69.7, { before = true, path = 1900 })
expect(not lifts.ride_them() and run(TOP, 1500) == "there" and W.boards == 0 and not has("lift:"), "a client from before the lifts: known at once, on foot", said[#said])
setup(-1000, -100, 69.7, { unknown = true })
expect(not lifts.ride_them(), "not known yet: no")
W.unknown = nil
expect(lifts.ride_them(), "and asked again")
setup(-1000, -100, 69.7, { refuse = true })
run(TOP, 1100)
expect(has("cannot board") and has("none boarded") and lifts.ride_them(), "refused aboard: rested, not for good", said[#said])
setup(-1028, -28.4, 69)
W.on = 1
for _ = 1, 200 do W.t = W.t + 1 if W.on then W.z = car(1, W.t) lifts.aboard(obs()) end end
expect(not W.on and not W.wrong, "aboard with nothing remembered: off where it stands", W.wrong)
setup(-1028, -28.4, 69)
W.on, memory.travel = 1, { lifts = { ride = { i = 1, from = "foot", to = "top", at = W.t, x = -1197, y = 29, z = 141 } } }
for _ = 1, 200 do W.t = W.t + 1 if W.on then W.z = car(1, W.t) lifts.aboard(obs()) end end
expect(not W.on and up(W.z) and not W.wrong, "aboard while something else has the policy: off at the end it was for", W.z)
setup(3000, 3000, 20)
local asks = 0
local path = wb.path
wb.path = function(...) asks = asks + 1 return path(...) end
for i = 1, 50 do lifts.to(obs(), { map = 1, x = 3500, y = 3000, z = 20 }, 5, function() return "going" end) W.t = W.t + 1 end
expect(asks == 0, "no lift near: no route asked for it", asks)
setup(-1000, -100, 69.7)
memory.travel = { lifts = "odd" }
expect(pcall(travel.to, obs(), TOP, 5), "an odd value in memory: no fault")
for i, l in ipairs(lifts.LIFTS) do
  for _, e in ipairs({ l.foot, l.top }) do
    local d = math.sqrt((e[1] - l.x) ^ 2 + (e[2] - l.y) ^ 2)
    if d > 14 or d < 5 then expect(false, "row " .. i .. ": a landing within a step of the deck", d) end
  end
end
if bad > 0 then error(bad .. " wrong") end
