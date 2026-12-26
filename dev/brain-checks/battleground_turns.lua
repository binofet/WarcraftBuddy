-- arathi_play.lua and warsong_play.lua walked through on a stand-in map: two
-- rules never take turns with the destination, which on the ground is a
-- character that turns round four times a second.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local none = function() return false end
local goal, flags, swing
wb = setmetatable({ world_state = function(id) return flags and flags[id] or 0 end, match_ended = none, mounted = none,
                    auras = function() return {} end, stop = function() goal = nil return true end,
                    move_to = function(x, y) goal = swing and swing(x, y) or { x = x, y = y } return true end },
  { __index = function() return function() return true end end })
-- Where combat.spot puts each character: as the real one does it.
local combat = setmetatable({ pick = function() end, spot = function(o, place, radius)
  local n = tonumber(string.sub(o.guid, -4), 16)
  local r, a = radius * math.sqrt((n * 7 % 10 + 1) / 10), n * 2.39996
  return { x = place.x + r * math.cos(a), y = place.y + r * math.sin(a), z = place.z }
end }, { __index = function() return none end })
local inc = {}
function include(n)
  if n == "combat" then return combat end
  if n == "class" then return {} end
  if n == "quiver" then return { away = none, over = none, tick = none } end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end

-- Walks at 7 yards a second for `ticks` quarter seconds. How often it turned by
-- more than a right angle, at most, in any eight ticks; and where it ended.
local function walk(play, o, ticks, each)
  goal, memory = nil, {}
  local turns, most, fx, fy = {}, 0, nil, nil
  for tick = 1, ticks do
    o.tick, o.time = tick, 100 + tick / 4
    o.battlefields[1].time = 300 + tick / 4
    if each then each(o) end
    o.moving = goal ~= nil
    play(o)
    if goal then
      local dx, dy = goal.x - o.x, goal.y - o.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d > 0 then
        dx, dy = dx / d, dy / d
        if fx and fx * dx + fy * dy < 0 then turns[#turns + 1] = tick end
        fx, fy = dx, dy
      end
      local step = math.min(d, 1.75)
      o.x, o.y = o.x + (fx or 0) * step, o.y + (fy or 0) * step
      if d <= 1.75 then goal = nil end
    end
    while turns[1] and tick - turns[1] >= 8 do table.remove(turns, 1) end
    most = math.max(most, #turns)
  end
  return most, o
end
local function one(n, kind, map, t)
  local o = { guid = string.format("%016x", n), race = 1, class = 1, map = map, z = 0, health = 100, max_health = 100,
              units = {}, objects = {}, auras = {}, party = {}, battlefields = { { status = "in_progress", type = kind, map = map } } }
  for k, v in pairs(t) do o[k] = v end
  return o
end

-- Arathi: hurt at the blacksmith, and the healing buff lies farther from the
-- flag than a character may stray (26 Dec: 77 turns in 19.5 seconds there).
local arathi = include("arathi_play")
local worst, eaten = 0, 0
for n = 1, 40 do
  local buff = { name = "Food Buff", ready = true, x = 990, y = 1008 }
  local most, o = walk(function(o) arathi.input("2") return arathi.play(o) end,
    one(n, 3, 529, { x = 978, y = 1034, health = 40 }), 240, function(o)
    buff.distance = math.sqrt((o.x - buff.x) ^ 2 + (o.y - buff.y) ^ 2)
    if buff.ready and buff.distance < 2 then buff.ready, o.health, eaten = false, 100, eaten + 1 end
    o.objects = { buff }
  end)
  worst = math.max(worst, most)
end
expect(worst <= 3, "Arathi, hurt: turns in two seconds", worst)
expect(eaten == 40, "and everyone reaches the healing buff", eaten)

-- Warsong: in the enemy's flag room, and the flag is not there.
local warsong = include("warsong_play")
worst = 0
local far = 0
flags = { [2338] = 1, [2339] = 1 }                     -- Both at home, says the server; nobody stands in our way.
for n = 1, 40 do
  local most, o = walk(warsong.play, one(n, 2, 489, { x = 960, y = 1440 }), 240)
  worst = math.max(worst, most)
  far = math.max(far, math.sqrt((o.x - 918.5) ^ 2 + (o.y - 1434) ^ 2))
end
expect(worst <= 3, "Warsong, attack in their room: turns in two seconds", worst)
expect(far < 25, "and everyone stays in the room", far)
worst = 0
flags = { [2338] = 2, [2339] = 1 }                     -- Ours is carried, and its carrier is not in sight.
for n = 1, 40 do worst = math.max(worst, (walk(warsong.play, one(n, 2, 489, { x = 960, y = 1440 }), 240))) end
expect(worst <= 3, "Warsong, hunt in their room: turns in two seconds", worst)

-- Warsong: the way up from the foot of a ramp may first swing back out, as it
-- did for the old foot (26 Dec: 241 turns in 64 seconds). Both sides, both ways.
for _, side in ipairs({ { race = 1, x = 1134, y = 1462, flag = { 918.5, 1434.0 }, out = 1 },
                        { race = 2, x = 1300, y = 1478, flag = { 1539.9, 1481.4 }, out = -1 } }) do
  for _, minute in ipairs({ 0, 90 }) do
    worst, far = 0, 0
    for n = 1, 40 do
      flags = { [2338] = 1, [2339] = 1 }
      local o = one(n, 2, 489, { race = side.race, x = side.x, y = side.y })
      local corner
      swing = function(x, y)
        if math.abs(x - side.flag[1]) > 1 or math.abs(y - side.flag[2]) > 1 then return nil end
        corner = corner or { x = o.x + side.out * 30, y = o.y - 30 }
        if not corner.done and math.abs(o.x - corner.x) + math.abs(o.y - corner.y) > 3 then return corner end
        corner.done = true
      end
      local most = walk(function(p) p.battlefields[1].time = 360 + minute warsong.play(p) end, o, 480)
      worst = math.max(worst, most)
      far = math.max(far, math.sqrt((o.x - side.flag[1]) ^ 2 + (o.y - side.flag[2]) ^ 2))
    end
    expect(worst <= 3 and far < 25, "Warsong, race " .. side.race .. ", way " .. minute .. ": in without turning about",
           worst .. " turns, " .. far .. " yd off")
  end
end
swing = nil

if bad > 0 then error(bad .. " wrong") end
