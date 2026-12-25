-- A ghost at an instance's door that does not take it. One who died on the
-- instance's own map knows the body is inside and keeps to the door; each
-- step back from it is a different distance. One who only guessed the body
-- inside (its marker by the door) takes it to be outside after half a
-- minute of knocks, as before. (The Horde 61s' tank at the Ramparts,
-- 2026-12-25 08:21:46 to 08:25:35: not taken five times, then to the
-- body's marker under the wall, twice.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moves
local none = function() end
local DOOR, MEET, MARK = { x = -365.6, y = 3087.6, z = -14.6 }, { x = -360.7, y = 3071.9, z = -15.1 }, { x = -340, y = 3060, z = -14 }
local function scene(opt)
  said, moves = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local pos = { x = MEET.x, y = MEET.y, z = MEET.z }
  local goal
  wb = setmetatable({ name = "Ourdan", log = function(s) said[#said + 1] = s end,
    move_to = function(x, y, z) goal = { x = x, y = y, z = z } moves[#moves + 1] = goal return true end,
    stop = function() goal = nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ramps")
  memory.woke = "used"
  memory.died = { tick = 1, map = opt.died_map, inside = opt.guessed or nil }
  if opt.shape then memory.knock_n, memory.step_back, memory.in_door = "x", "x", nil end
  for tick = 2, opt.ticks do
    -- The ghost walks three yards a tick toward what it last asked for.
    local moving = false
    if goal then
      local dx, dy = goal.x - pos.x, goal.y - pos.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d <= 3 then pos.x, pos.y, goal = goal.x, goal.y, nil else pos.x, pos.y, moving = pos.x + dx / d * 3, pos.y + dy / d * 3, true end
    end
    memory.now = tick / 4
    local dx, dy = MARK.x - pos.x, MARK.y - pos.y
    decide({ tick = tick, time = tick / 4, guid = "000000000000025B", map = 530, x = pos.x, y = pos.y, z = -14.6, facing = 0, health = 1, max_health = 4722,
             power = 0, max_power = 100, power_type = 1, level = 61, class = 1, money = 1000, free_slots = 20, items = {}, units = {}, objects = {},
             errands = {}, presses = {}, auras = {}, in_combat = false, moving = moving, move_remaining = 0, dead = true, ghost = true,
             corpse = { x = MARK.x, y = MARK.y, z = MARK.z, distance = math.sqrt(dx * dx + dy * dy), same_map = true, wait = 0 },
             party = { { name = "Ourmir", guid = "000000000000025C", online = true, in_view = false, health = 3857, max_health = 3857, power = 900, max_power = 900,
                         power_type = 0, dead = false, distance = 999, level = 61 } } })
  end
end
local function to_mark() local n = 0 for _, m in ipairs(moves) do if (m.x - MARK.x) ^ 2 + (m.y - MARK.y) ^ 2 < 30 * 30 and (m.x - DOOR.x) ^ 2 + (m.y - DOOR.y) ^ 2 > 30 * 30 then n = n + 1 end end return n end
local function steps()
  local seen, n = {}, 0
  for _, m in ipairs(moves) do
    local d = math.floor(math.sqrt((m.x - DOOR.x) ^ 2 + (m.y - DOOR.y) ^ 2) + 0.5)
    if d >= 7 and d <= 24 and not seen[d] then seen[d] = true n = n + 1 end
  end
  return n, seen
end
-- Died inside (map 543): four minutes of ticks at a door that takes nobody.
scene({ died_map = 543, ticks = 600 })
local n = steps()
expect(to_mark() == 0, "died on the instance's map: never to the marker, half a minute of knocks or not", to_mark())
expect(n >= 3, "each step back from the door a different distance", n)
-- Died outside, the marker by the door (a guess): after half a minute of knocks, to the marker as before.
scene({ died_map = 530, guessed = true, ticks = 600 })
expect(to_mark() > 0, "the body only guessed inside: taken to be outside after half a minute of knocks, as before", to_mark())
-- Three minutes no nearer: the ask says the door has not taken us.
scene({ died_map = 543, ticks = 1000 })
local ask
for _, l in ipairs(said) do if string.find(l, "PLACE US", 1, true) then ask = l end end
expect(ask and string.find(ask, "the door has not taken us, the body is inside, place us inside", 1, true), "three minutes of it: asks to be placed inside", tostring(ask))
do
  local ok, err = pcall(scene, { died_map = 543, ticks = 200, shape = true })
  expect(ok, "knock marks of another shape: no error", tostring(err))
end
if bad > 0 then error("failed: " .. bad) end
