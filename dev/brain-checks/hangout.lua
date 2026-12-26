-- Time off (world/hangout.lua): a crowd put down on one point spreads over
-- chairs, fires and small circles facing their middle; few emotes; nobody is
-- attacked who does not attack; out of a starting place to a town, which is
-- home from then on. Slow walks from sight to sight, two or three abreast. The world here is flat ground with a wall of nothing east of x = 60.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local crowd
local me                                        -- whose turn it is
local OBJECTS, SERVICES = {}, {}
local walked, fought, used, log = 0, {}, {}, {}
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
wb = setmetatable({
  objects = function(range) local l = {} for _, g in ipairs(OBJECTS) do if dist(g, me) <= range then l[#l + 1] = g end end return l end,
  services = function(flags) local l = {} for _, n in ipairs(SERVICES) do if n.flags == flags and n.map == me.map then l[#l + 1] = n end end
    table.sort(l, function(a, b) return dist(a, me) < dist(b, me) end) return l end,
  walkable = function(x, y, z) if me.unmapped then return nil end if x > 60 and me.map == 571 then return nil end return x, y, z end,
  water = function() return nil end,
  sight = function() return true end,
  outdoors = function() return true end,
  path = function(x, y, z) me.unmapped = nil if not me.planned then me.planned = true return nil, "planning" end me.planned = nil return { points = {}, length = dist(me, { x = x, y = y }), partial = false } end,
  move_to = function(x, y, z) me.goal = { x = x, y = y } walked = walked + 1 return true end,
  step = function(x, y, z) return true end,
  face = function(a) me.facing = a end,
  use_object = function(guid)                   -- the server puts us on the chair, unless somebody sits there
    used[#used + 1] = guid
    for _, g in ipairs(OBJECTS) do
      if g.guid == guid then
        for _, o in ipairs(crowd) do if o ~= me and dist(o, g) < 0.5 then return end end
        me.x, me.y, me.slow = g.x, g.y, nil          -- the server moved us: at a run again
      end
    end
  end,
  sit = function() me.sat = true end, stand = function() me.sat = nil end, stop_attack = function() end,
  emote = function(name) me.emotes[#me.emotes + 1] = { name = name, t = me.now } return true end,
  release = function() me.released = true end,
  log = function(t) log[#log + 1] = t end,
}, { __index = function() return nil end })

local travels = 0
local inc = { ["world/travel"] = { lifted = function() return false end, to = function(obs, p) travels = travels + 1
                me.x, me.y = me.x + (p.x - me.x) * 0.2, me.y + (p.y - me.y) * 0.2 return "going" end },
              class = { travel = function() return false end },
              combat = { pick = function(obs, is) for _, u in ipairs(obs.units) do if is(u) then return u end end end,
                         fight = function(_, u) fought[#fought + 1] = u.guid end } }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local hangout = include("world/hangout")

local function observe(c, tick)
  local units = {}
  for _, o in ipairs(crowd) do
    if o ~= c and o.map == c.map and c.blind ~= o.guid and not c.crowded then
      units[#units + 1] = { guid = o.guid, is_player = true, hostile = o.side ~= c.side, dead = false, x = o.x, y = o.y, z = 0, distance = dist(o, c), unit_flags = 0, moving = o.goal ~= nil, facing = o.facing or 0 }
    end
  end
  table.sort(units, function(a, b) return a.distance < b.distance end)
  while #units > 24 do units[#units] = nil end
  for _, u in ipairs(c.extra or {}) do units[#units + 1] = u end
  return { guid = c.guid, tick = tick, time = tick / 4, map = c.map, x = c.x, y = c.y, z = 0, units = units, moving = c.goal ~= nil,
           in_combat = c.in_combat or false, dead = c.dead or false, ghost = false, health = 1000, max_health = 1000, level = 80, class = 1 }
end
local function run(from, ticks)
  for tick = from, from + ticks - 1 do
    for _, c in ipairs(crowd) do
      me, memory = c, c.memory
      c.now = tick / 4
      if c.goal then
        local d = dist(c, c.goal)
        local pace = c.slow and 0.625 or 1.75
        if d > 0 then c.facing = math.atan2(c.goal.y - c.y, c.goal.x - c.x) end
        if d <= pace then c.x, c.y, c.goal = c.goal.x, c.goal.y, nil
        else c.x, c.y = c.x + (c.goal.x - c.x) / d * pace, c.y + (c.goal.y - c.y) / d * pace end
      end
      hangout.step(observe(c, tick))
    end
  end
  return from + ticks
end
local function people(n, map, x, y)
  crowd = {}
  for i = 1, n do crowd[i] = { guid = string.format("%016x", 2000 + i * 7), map = map, x = x, y = y, side = i % 2, memory = {}, emotes = {} } end
end

-- ---------------------------------------------------------- twenty-two on one point
for i = 1, 8 do OBJECTS[i] = { guid = "chair" .. i, type = 7, name = "Chair", x = 12 + i * 2, y = 20, z = 0 } end
OBJECTS[#OBJECTS + 1] = { guid = "fire", type = 8, name = "Bonfire", x = -20, y = 5, z = 0 }
OBJECTS[#OBJECTS + 1] = { guid = "anvil", type = 8, name = "Anvil", x = 5, y = -5, z = 0 }
OBJECTS[#OBJECTS + 1] = { guid = "chest", type = 3, name = "Chest", x = 3, y = 3, z = 0 }
SERVICES[1] = { flags = 0x10000, map = 571, entry = 1, x = 25, y = 30, z = 0 }
people(22, 571, 0, 0)
local at = run(1000, 4 * 60 * 4)
local alone, facing, settled, kinds = 0, 0, 0, {}
for i, c in ipairs(crowd) do
  local close = 99
  for j, o in ipairs(crowd) do if i ~= j then close = math.min(close, dist(c, o)) end end
  if close > 0.7 then alone = alone + 1 end
  local job = c.memory.hangout.job
  if job and job.here then settled, kinds[job.kind] = settled + 1, (kinds[job.kind] or 0) + 1 end
end
local n = 0
for _ in pairs(kinds) do n = n + 1 end
expect(settled >= 19, "four minutes on, nearly all have a place", settled)
expect(alone == 22, "nobody stands in another", alone)
expect(n >= 3, "in different kinds of places", n)
local only = true
for _, g in ipairs(used) do only = only and string.find(g, "chair", 1, true) == 1 end
expect(#used > 0 and only, "chairs are sat on, nothing else is touched", table.concat(used, " "))
-- A circle: its people look at one middle.
local ok, circles = true, 0
for _, c in ipairs(crowd) do
  local job = c.memory.hangout.job
  if job and job.here and (job.kind == "open" or job.kind == "fire") then
    circles = circles + 1
    local r = job.kind == "open" and 2.2 or 3.2
    local mx, my = job.x + r * math.cos(c.facing), job.y + r * math.sin(c.facing)
    if job.kind == "fire" then ok = ok and dist({ x = mx, y = my }, { x = -20, y = 5 }) < 0.1
    else ok = ok and math.abs(mx / 15 - math.floor(mx / 15 + 0.5)) < 0.01 and math.abs(my / 15 - math.floor(my / 15 + 0.5)) < 0.01 end
  end
end
expect(ok and circles > 0, "in a circle everybody faces its middle", circles)

-- ---------------------------------------------------------- half an hour of it
local before = walked
at = run(at, 30 * 60 * 4)
local most, moved, all = 0, walked - before, {}
for _, c in ipairs(crowd) do
  for i = 2, #c.emotes do most = math.max(most, 1 / math.max(c.emotes[i].t - c.emotes[i - 1].t, 0.01)) end
  for _, e in ipairs(c.emotes) do all[#all + 1] = e end
end
expect(most <= 1 / 25 , "never two emotes of one within 25 s", most)
expect(#all > 30 and #all <= 22 * 32 * 60 / 80, "some life, and no spam", #all)
expect(moved >= 30 and moved <= 350, "they change place every so often", moved)
for _, c in ipairs(crowd) do if math.abs(c.x) > 100 or math.abs(c.y) > 100 then ok = false end end
expect(ok, "and stay about where they were put")
expect(#fought == 0, "both sides together half an hour: nobody is attacked", #fought)

-- ---------------------------------------------------------- slow walks
expect(#log > 0 and not string.find(table.concat(log), "a walk through"), "without wb.walk nobody promenades at a run")
local board = {}
wb.walk = function(on) me.slow = on end
wb.walking = function() return me.slow == true end
wb.name = "somebody"
wb.is_ours = function() return true end
wb.player_name = function(guid) return "P" .. guid end
local places_board = {}
local function on(b) return b == "strolls" and board or places_board end
wb.post = function(b, t) on(b)["p" .. me.guid] = t end
wb.posters = function(b) local l = {} for n in pairs(on(b)) do l[#l + 1] = n end table.sort(l) return l end
wb.posted = function(b, n) return on(b)[n] or {} end
local bank, inn = { flags = 0x20000, map = 571, entry = 5, x = 50, y = -60, z = 0 }, SERVICES[1]
SERVICES = { inn, bank, { flags = 0x200000, map = 571, entry = 6, x = -80, y = -70, z = 0 }, { flags = 0x10000, map = 571, entry = 7, x = -90, y = 60, z = 0 } }
OBJECTS[#OBJECTS + 1] = { guid = "bridge", type = 5, name = "Bridge to Spirit Rise", x = 10, y = 110, z = 0 }
people(12, 571, 0, 0)
for _, c in ipairs(crowd) do c.side = 1 end
local pairs_on, abreast, slowly, fast, stops, walks = 0, 0, 0, 0, {}, 0
for _ = 1, 30 * 60 do
  local was = {}
  for i, c in ipairs(crowd) do was[i] = { x = c.x, y = c.y } end
  at = run(at, 4)
  for i, c in ipairs(crowd) do
    local h = c.memory.hangout
    if h.walk and h.job and h.job.here then stops[c.guid .. h.job.x] = true end
    if h.walk and c.goal then
      if dist(c, was[i]) <= 2.6 then slowly = slowly + 1 else fast = fast + 1 end
      for _, o in ipairs(crowd) do
        local b = o.memory.hangout.job
        if b and b.kind == "beside" and b.lead == c.guid then
          pairs_on = pairs_on + 1
          if dist(o, c) < 3.5 then abreast = abreast + 1 end
        end
      end
    end
  end
end
for _, t in ipairs(log) do if string.find(t, "a walk through", 1, true) then walks = walks + 1 end end
local n = 0
for _ in pairs(stops) do n = n + 1 end
expect(walks >= 10, "with it they walk through the town", walks)
expect(slowly > 0 and fast == 0, "at a walking pace", fast .. " of " .. (fast + slowly))
expect(n >= walks, "with stops at the sights", n .. " in " .. walks)
expect(pairs_on > 0 and abreast / pairs_on > 0.75, "those who come along keep beside", abreast .. " of " .. pairs_on)
-- In a crowd the one who leads is not among the units shown: they come after it by its note.
local lead, mate
for _ = 1, 3000 do
  at = run(at, 4)
  for _, c in ipairs(crowd) do
    local b = c.memory.hangout.job
    if b and b.kind == "beside" then for _, o in ipairs(crowd) do if o.guid == b.lead and o.goal and dist(o, o.goal) > 40 then lead, mate = o, c end end end
  end
  if mate then break end
end
if mate then
  mate.blind = lead.guid
  at = run(at, 60)
  expect(dist(mate, lead.memory.hangout.job) < dist(lead, lead.memory.hangout.job) + 5, "out of sight, one goes where the leg goes", dist(mate, lead))
  mate.blind = nil
  at = run(at, 40)
  local job = mate.memory.hangout.job
  expect(job and job.kind == "beside" or not lead.memory.hangout.walk, "and is with it again after", job and job.kind)
else expect(false, "nobody came along in fifty minutes") end
local left = 0
for _, c in ipairs(crowd) do if c.memory.hangout.walk then left = left + 1 end end
local notes = 0
for _ in pairs(board) do notes = notes + 1 end
expect(notes <= left, "a walk that is over leaves no note", notes)

-- ---------------------------------------------------------- trouble
crowd = { crowd[1] }
crowd[1].extra = { { guid = "bystander", is_player = true, hostile = true, dead = false, x = 1, y = 1, z = 0, distance = 2, unit_flags = 0 } }
crowd[1].in_combat = true
at = run(at, 40)
expect(#fought == 0, "in combat, an enemy who is not on us is left alone", #fought)
crowd[1].extra[2] = { guid = "attacker", is_player = true, hostile = true, targeting_me = true, dead = false, x = 1, y = 1, z = 0, distance = 2, unit_flags = 0 }
at = run(at, 4)
expect(fought[1] == "attacker", "who attacks us is answered", fought[1])
crowd[1].in_combat, crowd[1].extra = false, nil
local was = #fought
at = run(at, 400)
expect(#fought == was, "and not beyond the fight", #fought - was)
crowd[1].dead = true
at = run(at, 12)
expect(crowd[1].released, "dead: the spirit is released")

-- ---------------------------------------------------------- the newborn's place
SERVICES = { { flags = 0x10000, map = 0, entry = 10, x = -9460, y = 60, z = 0 }, { flags = 0x10000, map = 0, entry = 11, x = -8860, y = 670, z = 0 },
             { flags = 0x200000, map = 0, entry = 12, x = -8930, y = 620, z = 0 } }
OBJECTS = {}
people(1, 0, -8930, -120)
at = run(at, 400)
local c = crowd[1]
expect(travels > 0 and dist(c, SERVICES[2]) < 100, "in a starting place: off to the town with the auction house, past the nearer village", string.format("%d %d", c.x, c.y))
local gone = travels
at = run(at, 4000)
expect(travels == gone and dist(c, SERVICES[2]) < 180, "and there we stay", travels - gone)
people(1, 0, -9250, -40)
gone = travels
at = run(at, 40)
expect(travels > gone, "restarted on the road from there: on to a town, not the bare hillside", travels - gone)
people(1, 0, -8870, 660)
c = crowd[1]
at = run(at, 400)
gone = travels
local ours = SERVICES
SERVICES = { { flags = 0x10000, map = 1, entry = 20, x = -1050, y = -3664, z = 0 }, { flags = 0x20000, map = 1, entry = 21, x = -1000, y = -3700, z = 0 },
             { flags = 0x10000, map = 1, entry = 22, x = 1633, y = -4439, z = 0 }, { flags = 0x200000, map = 1, entry = 23, x = 1680, y = -4460, z = 0 } }
people(1, 1, -618, -4251)
at = run(at, 400)
expect(crowd[1].x > 1500, "a port with a bank and no auction house is not the town", crowd[1].x)
SERVICES, crowd, gone = ours, { c }, travels
-- A match, and back where we entered it.
local x, y = c.x, c.y
c.map, c.x, c.y, c.goal = 489, 900, 1400, nil
at = at + 4000
c.map, c.x, c.y = 0, x, y
at = run(at, 400)
expect(travels == gone, "after a match too", travels - gone)

-- ---------------------------------------------------------- logged in here, and no route has mapped the ground
local kept = OBJECTS
OBJECTS = {}
people(6, 571, 0, 0)
for _, c in ipairs(crowd) do c.unmapped = true end
run(1000, 3 * 60 * 4)
local settled_there = 0
for _, c in ipairs(crowd) do if c.memory.hangout.job and dist(c, { x = 0, y = 0 }) > 1 then settled_there = settled_there + 1 end end
expect(settled_there >= 4, "on ground no route has been over, and with no chair, they find places too", settled_there)
OBJECTS = kept

-- ---------------------------------------------------------- a crowd so big that ours are not among the units shown
OBJECTS = { { guid = "fire", type = 8, name = "Bonfire", x = -20, y = 5, z = 0 } }
people(12, 571, 0, 0)
places_board = {}
for _, c in ipairs(crowd) do c.crowded = true end
local at, here, same = 1000, 0, 0
local function settled_at(c) local job = c.memory.hangout.job return job and job.here and job.kind ~= "beside" and job.kind ~= "sight" end
for minute = 1, 30 do
  at = run(at, 240)
  for i, c in ipairs(crowd) do
    if settled_at(c) then
      if minute == 5 then here = here + 1 end
      for j = i + 1, #crowd do if settled_at(crowd[j]) and dist(c, crowd[j]) < 0.7 then same = same + 1 end end
    end
  end
end
expect(here >= 6, "unseen by each other, they have places", here)
expect(same == 0, "and never two the same, half an hour long", same)
for _, c in ipairs(crowd) do me, memory = c, c.memory hangout.leave() end
expect(next(places_board) == nil, "whoever leaves takes its note away")
OBJECTS = kept

if bad > 0 then error(bad .. " wrong") end
