-- No stops left, and the way on foot ends at water: round by the water to a
-- shore with a whole way to the door (dungeon/ashore.lua; dg4h, Blackfathom,
-- 2026-12-25 22:04:02, five standing on Lady Sarevess's island).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, at, to = {}, nil, nil
local none = function() end
-- The door of Blackfathom, -149 121. The lake: x -400 to -310, y 250 to 340.
-- East of it the island we stand on; its shores have no way. West of x -385
-- the ground has one. A wall between us and the door for every straight swim.
local FAR = false   -- the island can be walked on
local WHOLE, SLOW, ASHORE = true, false, false   -- ASHORE: once on the far shore, the walk goes all the way
local POOL = false   -- a pool of its own on the island
local function wet(x, y) return POOL and math.abs(x + 282) < 6 and math.abs(y - 299) < 6 or x > -400 and x < -310 and y > 250 and y < 340 end
local function base()
  said, at, to, ASHORE = {}, { x = -303, y = 299, z = -55 }, nil, false
  local asked = {}
  local t = {
    name = "Ragdan", log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, approach = function() return true end, sight = function() return true end,
    path = function(x, y) if FAR and at.x > -310 then
        local e = math.max(x, -309)
        return { length = 60, partial = e ~= x, points = { { at.x, at.y, at.z }, { e, y, -55 } } }   -- the island is walked on
      end
      if at.x < -385 or ASHORE then return { length = 400, partial = false, points = { { x, y, -40 } } } end
      return { length = 0, partial = true, points = { { at.x, at.y, at.z } } } end,
    path_from = function(x, y)
      local k = x .. ":" .. y
      if SLOW and not asked[k] then asked[k] = true return nil, "planning" end
      return { length = 400, partial = not (WHOLE and x < -385), points = {} }
    end,
    water = function(x, y, z) if wet(x, y) and z < -55.5 then return 9, -56, -65 end end,
    swimming = function() return wet(at.x, at.y) end,
    swim_to = function(x, y, z) if not wet(x, y) then return false, "not swimming: a wall is in the way" end to = { x = x, y = y } return true end,
    move_to = function(x, y) if FAR and at.x > -310 and x >= -310 then to = y > 200 and { x = x, y = y } or { x = -262, y = 299 } return true end ASHORE = ASHORE or at.x < -385 if ASHORE then to = { x = x, y = y } end return true end,
  }
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bfd")
  memory.woke, memory.on_map, memory.arrived = "used", 48, 0
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick)
  return { tick = tick, time = tick / 4, guid = "0000000000000156", map = 48, x = at.x, y = at.y, z = at.z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 100, power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = to ~= nil, move_remaining = 0, dead = false, ghost = false }
end
local DOWN = { [4887] = true, [4831] = true, [6243] = true, [12902] = true, [4832] = true, [4829] = true }
local function play(ticks, each)
  for t = 1, ticks do
    if to then
      local dx, dy = to.x - at.x, to.y - at.y
      local d = math.sqrt(dx * dx + dy * dy + (to.z and (to.z - at.z) ^ 2 or 0))
      local k = d > 1.2 and 1.2 / d or 1
      at = { x = at.x + dx * k, y = at.y + dy * k, z = to.z and at.z + (to.z - at.z) * k or wet(at.x, at.y) and -57 or -55 }
      if d <= 1.2 then to = nil end
    end
    if each then each(t) end
    memory.stop = #include("instances").instances.bfd.stops + 1   -- the last is done: out
    memory.run = type(memory.run) == "table" and memory.run or { n = 2, at = 1, pulls = 9 }
    memory.run.down, memory.run.back = DOWN, { true, true, true, true, true }
    local ok, err = pcall(decide, obs_of(40000 + t))
    if not ok then return "error: " .. tostring(err) end
    if (at.x + 148.6) ^ 2 + (at.y - 121.1) ^ 2 < 25 then return t end   -- at the door
  end
  return nil
end

base()
local t = play(900)
expect(type(t) == "number", "off the island, and on foot from the far shore", tostring(t) .. ": " .. at.x .. " " .. at.y .. " | " .. table.concat(said, " | "))
expect(has("out by the water, ") and not has("PLACE US"), "said, and nobody asked to place us", said[#said])
expect(type(t) == "number" and t < 600, "in two and a half minutes, the walk included", tostring(t))

SLOW = true base()
expect(type(play(900)) == "number", "the planner answering a tick late", table.concat(said, " | "))
SLOW = false

WHOLE = false base()
t = play(500)
expect(t == nil and has("no shore with a whole way to the door"), "no shore with a way: said", tostring(t) .. " " .. table.concat(said, " | "))
local n = 0
for _, s in ipairs(said) do if string.find(s, "out by the water: no shore", 1, true) then n = n + 1 end end
expect(n <= 2, "twice at most, then as before", n)
WHOLE = true

base()
t = play(900, function(k) if k == 60 then memory.ashore = { tick = "x", route = 7 } end end)
expect(type(t) == "number", "memory of another shape: no error, begun afresh", tostring(t))

-- The water fifty yards off, and no crumb of our trail by it. A walk to the
-- door goes back to where its way ends, the middle of the island.
FAR = true base() at = { x = -262, y = 299, z = -55 }
wb.path = (function(was) return function(x, y, z) if y < 200 and at.x > -385 and not ASHORE then return { length = 0, partial = true, points = { { at.x, at.y, at.z } } } end return was(x, y, z) end end)(wb.path)
t = play(1400)
expect(type(t) == "number" and has("yards to other water"), "the lake fifty yards off: walked to, then across", tostring(t) .. ": " .. at.x .. " " .. at.y .. " | " .. table.concat(said, " | "))
POOL = true base() at = { x = -262, y = 299, z = -55 }
wb.path = (function(was) return function(x, y, z) if y < 200 and at.x > -385 and not ASHORE then return { length = 0, partial = true, points = { { at.x, at.y, at.z } } } end return was(x, y, z) end end)(wb.path)
t = play(1600)
POOL = false
expect(type(t) == "number", "a pool that leads nowhere first, then the lake", tostring(t) .. ": " .. at.x .. " " .. at.y .. " | " .. table.concat(said, " | "))
base() at = { x = -100, y = 299, z = -55 }
wb.path = function() return { length = 0, partial = true, points = { { at.x, at.y, at.z } } } end
t = play(600)
expect(t == nil and has("no deep water by us"), "none within ninety yards: said", said[#said])
FAR = false

-- A wall of rock across the lake, ten yards thick, an arch under it ten yards
-- down: the next cell of the way lies in the rock.
do
  base() at = { x = -303, y = 299, z = -55 }
  local function rock(x, z) return x > -352 and x < -338 and z > -65 end
  local function blocked(ax, ay, az, bx, by, bz)
    if az < -84 or bz < -84 then return true end
    for k = 0, 20 do local f = k / 20 if rock(ax + (bx - ax) * f, az + (bz - az) * f) then return true end end
    return false
  end
  wb.water = function(x, y, z) if wet(x, y) and z < -55.5 then return 25, -56, -81 end return nil end
  wb.sight = function(a, b, c, d, e, f) if not e then return true end return not blocked(a, b, c, d, e, f) end
  wb.breath = function() return nil end
  wb.swim_to = function(x, y, z)
    if not wet(x, y) then return false, "not swimming: the line leaves the water" end
    if blocked(at.x, at.y, at.z, x, y, z) then return false, "not swimming: a wall is in the way" end
    to = { x = x, y = y, z = z } return true
  end
  t = play(1400)
  expect(type(t) == "number" and has("dive: under it"), "a wall in the lake: under it, and out", tostring(t) .. ": " .. at.x .. " " .. at.y .. " " .. at.z .. " | " .. table.concat(said, " | "))
end

-- Held up on the way across: the shore behind us does not call us back
-- meanwhile (dg4h, 22:23:44 to 22:30:41); once that way is given up, it does.
for _, old in ipairs({ false, true }) do
  base() at = { x = -330, y = 299, z = -57 }
  wb.swimming = function() return true end
  wb.breath = function() return nil end
  wb.water = function(x, y, z) if wet(x, y) and z < -55.5 then return 1.5, -56, -81 end return nil end
  wb.swim_to = function() return false, "not swimming: a wall is in the way" end
  local v
  for k = 1, 40 do   -- the version now kept: asked of the rule itself
    memory.ashore = { v = k, tick = 40000, tries = 1, tried = 40000, goes = 0, been = {}, still = 0, x = at.x, y = at.y, map = 48, at = 1, since = 40000,
                      route = { { x = -345, y = 299, z = -57 }, { x = -385, y = 260, z = -57 } } }
    local busy = include("ashore").busy
    if not busy then break end
    if busy(obs_of(40001)) then v = k break end
  end
  if old then memory.ashore.since = 30000 end
  memory.wet_since, memory.ground = 39900, { x = -305, y = 299, z = -55, map = 48 }
  play(40)
  if old then expect(has("out of the water: "), "that way over: out of the water again", table.concat(said, " | "))
  else expect(v and not has("out of the water: "), "on the way across: not called back to the shore", table.concat(said, " | ")) end
end

base() at = { x = -390, y = 230, z = -55 }
t = play(120)
expect(not has("out by the water"), "a way on foot: no swim", said[#said])
if bad > 0 then error("failed: " .. bad) end
