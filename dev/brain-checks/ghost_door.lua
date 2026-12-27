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
  if opt.at ~= nil then memory.died.at = opt.at end
  if opt.release then memory.died = nil end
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
    -- opt.release: a body until that tick, where opt.lay says; at the graveyard (pos) from then on, a ghost by its aura one tick later.
    local lay = opt.release and tick < opt.release
    local risen = not (opt.release and tick <= opt.release)
    local stand = lay and opt.lay or pos
    if opt.odd and tick == opt.release + 1 then memory.died.was = "x" end
    if lay then goal = nil end
    local mark = opt.mark or MARK
    local dx, dy = mark.x - stand.x, mark.y - stand.y
    decide({ tick = tick, time = tick / 4, guid = "000000000000025B", map = 530, x = stand.x, y = stand.y, z = -14.6, facing = 0, health = 1, max_health = 4722,
             power = 0, max_power = 100, power_type = 1, level = 61, class = 1, money = 1000, free_slots = 20, items = {}, units = {}, objects = {},
             errands = {}, presses = {}, auras = {}, in_combat = false, moving = moving, move_remaining = 0, dead = true, ghost = risen,
             corpse = { x = mark.x, y = mark.y, z = mark.z, distance = math.sqrt(dx * dx + dy * dy), same_map = true, wait = 0 },
             party = opt.party or { { name = "Ourmir", guid = "000000000000025C", online = true, in_view = false, health = 3857, max_health = 3857, power = 900, max_power = 900,
                         power_type = 0, dead = false, distance = 999, level = 61 } } })
  end
end
local function field_gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function to_mark() local n = 0 for _, m in ipairs(moves) do if (m.x - MARK.x) ^ 2 + (m.y - MARK.y) ^ 2 < 30 * 30 and (m.x - DOOR.x) ^ 2 + (m.y - DOOR.y) ^ 2 > 30 * 30 then n = n + 1 end end return n end
local function steps()
  local seen, n = {}, 0
  for _, m in ipairs(moves) do
    local d = math.floor(math.sqrt((m.x - DOOR.x) ^ 2 + (m.y - DOOR.y) ^ 2) + 0.5)
    if d >= 7 and d <= 24 and not seen[d] then seen[d] = true n = n + 1 end
  end
  return n, seen
end
-- Fell outside 760 yards from the door, the body shown at the door's marker
-- (an older death's place; the Horde 61s' hunter, 2026-12-25 09:40 to
-- 09:48): the ghost goes by where it fell, not to the door.
do
  local FELL = { x = -879.4, y = 2501.3, z = 12.3 }
  local ok, err = pcall(scene, { died_map = 530, at = FELL, ticks = 120 })
  local toward, at_door = 0, 0
  for _, m in ipairs(moves) do
    if (m.x - FELL.x) ^ 2 + (m.y - FELL.y) ^ 2 < 40 * 40 then toward = toward + 1 end
    if (m.x - DOOR.x) ^ 2 + (m.y - DOOR.y) ^ 2 < 30 * 30 then at_door = at_door + 1 end
  end
  local line
  for _, l in ipairs(said) do if string.find(l, "going by where we fell", 1, true) then line = l end end
  expect(ok and toward > 0 and at_door == 0 and line and not memory.died.inside, "the body shown at the door, we fell 760 yards off outside: by where we fell, said once",
         tostring(err) .. " toward " .. toward .. " door " .. at_door .. " | " .. table.concat(said, " | "))
  ok, err = pcall(scene, { died_map = 530, at = "x", ticks = 120 })
  expect(ok, "a fall mark of another shape: no error", tostring(err))
  -- Moved as a body and released far off (the Alliance 33s' tank, placed at
  -- Stormwind dead, 2026-12-25 10:45:55): not by where it fell.
  local FAR = { x = MARK.x + 9000, y = MARK.y + 5000, z = 160 }
  ok, err = pcall(scene, { died_map = 530, at = FAR, ticks = 120 })
  local far_moves, far_said = 0, nil
  for _, m in ipairs(moves) do if (m.x - FAR.x) ^ 2 + (m.y - FAR.y) ^ 2 < 40 * 40 then far_moves = far_moves + 1 end end
  for _, l in ipairs(said) do if string.find(l, "going by where we fell", 1, true) then far_said = true end end
  expect(ok and far_moves == 0 and not far_said and memory.died.at == nil, "risen over 3,000 yards from where we fell: not by where we fell",
         tostring(err) .. " moves " .. far_moves .. " | " .. table.concat(said, " | "))
  ok, err = pcall(scene, { died_map = 530, at = { x = MARK.x + 5, y = MARK.y, z = MARK.z }, ticks = 60 })
  local said_it
  for _, l in ipairs(said) do if string.find(l, "going by where we fell", 1, true) then said_it = true end end
  expect(ok and not said_it, "the body shown where we fell: as before, nothing said", tostring(err))
end
-- Released, at the graveyard one tick before the ghost's aura (Oulbel, 2026-12-27 07:31:09): where we fell stays where the body lies.
do
  local OFF = { x = MARK.x + 900, y = MARK.y, z = MARK.z }
  local ok, err = pcall(scene, { release = 40, lay = OFF, mark = OFF, ticks = 90 })
  local a = memory.died and memory.died.at
  expect(ok and a and field_gap(a, OFF) < 1, "released: we fell where the body lies, not at the graveyard", tostring(err) .. " " .. (a and a.x .. " " .. a.y or "nil"))
  -- Placed as a body, the body shown where we were not before: the new place, as before.
  ok, err = pcall(scene, { release = 40, lay = OFF, ticks = 90 })
  a = memory.died and memory.died.at
  expect(ok and a and field_gap(a, OFF) > 60, "moved as a body: not where we lay before", tostring(err) .. " " .. (a and a.x or "nil"))
  ok, err = pcall(scene, { release = 40, lay = OFF, mark = OFF, odd = true, ticks = 90 })
  expect(ok, "a kept place of another shape: no error", tostring(err))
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
-- A ghost outside whose body lies far off while the party stands by it: the spirit healer, said once; with the
-- body near, or the party not here, the walk to the body as ever.
do
  local asked, went, lines
  local function far(corpse_gap, party_gap, shape, rose, later, mark)
    asked, went, lines = 0, {}, {}
    for k in pairs(inc) do inc[k] = nil end
    wb = setmetatable({ name = "Degmir", log = function(s) lines[#lines + 1] = s end,
      move_to = function(x, y, z) went[#went + 1] = { x = x, y = y } return true end, spirit_healer = function() asked = asked + 1 end,
      spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
      spawns = function(entry, n)
        if entry ~= 6491 then return {} end
        if (n or 1) < 2 then return { { x = 2800, y = -700, z = 100 } } end
        return { { x = 2800, y = -700, z = 100 }, { x = 3600, y = -700, z = 100 } }   -- the nearest first, then our own side's
      end }, { __index = function() return none end })
    memory = { shop = false }
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    on_input("instance smarm")
    memory.woke = "used"
    memory.died = { tick = 1, map = 0, healer = shape }
    if rose ~= nil then memory.died.rose = rose end
    for tick = 2, 40 do
      memory.now = tick / 4
      decide({ tick = tick, time = tick / 4, guid = "000000000000015C", map = 0, x = 2793, y = -690, z = 100, facing = 0, health = 1, max_health = 910,
               power = 0, max_power = 900, power_type = 0, level = 33, class = 5, money = 1000, free_slots = 20, items = {}, units = {}, objects = {},
               errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = true, ghost = true,
               corpse = { x = 2793 - corpse_gap, y = -690, z = 100, distance = corpse_gap, same_map = true, wait = 0 },
               party = { { name = "Degdan", guid = "000000000000015B", online = true, in_view = party_gap < 100, health = 900, max_health = 1449, power = 0,
                           max_power = 100, power_type = 1, dead = false, distance = party_gap, level = 32 },
                         { name = "Degzan", guid = "000000000000015D", online = true, in_view = party_gap < 100, health = 900, max_health = 1057, power = 900,
                           max_power = 900, power_type = 0, dead = false, distance = party_gap, level = 33 } } })
    end
    -- `later`: fifteen seconds with no tick (a hold, a reload), then on with
    -- our party 1,300 yards off; only the moves after it count.
    if later then
      went = {}
      if mark ~= nil then memory.died.far = mark end
      for tick = 100, 140 do
        memory.now = tick / 4
        decide({ tick = tick, time = tick / 4, guid = "000000000000015C", map = 0, x = 2793, y = -690, z = 100, facing = 0, health = 1, max_health = 910,
                 power = 0, max_power = 900, power_type = 0, level = 33, class = 5, money = 1000, free_slots = 20, items = {}, units = {}, objects = {},
                 errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = true, ghost = true,
                 corpse = { x = 2793 - corpse_gap, y = -690, z = 100, distance = corpse_gap, same_map = true, wait = 0 },
                 party = { { name = "Degdan", guid = "000000000000015B", online = true, in_view = false, health = 900, max_health = 1449, power = 0,
                             max_power = 100, power_type = 1, dead = false, distance = 1300, level = 32 } } })
      end
    end
    local n = 0
    for _, l in ipairs(lines) do if string.find(l, "up at the spirit healer, no walk back alone", 1, true) then n = n + 1 end end
    local to_healer = 0
    local own = 0
    for _, m in ipairs(went) do if m.x == 2800 then to_healer = to_healer + 1 elseif m.x == 3600 then own = own + 1 end end
    return n, to_healer, own
  end
  local n, h = far(1800, 70)
  expect(n == 1 and h > 0, "the body 1,800 yards off, the party by us: to the spirit healer, said once", n .. " " .. h)
  n, h = far(300, 70)
  expect(n == 0 and h == 0, "the body 300 yards off: the walk to it as ever", n .. " " .. h)
  n, h = far(1800, 1700)
  expect(n == 0 and h == 0, "the body far and the party far too (by the body): the walk to it as ever", n .. " " .. h)
  -- Risen 11,000 yards away and placed here since: the healer nearest us, not our own side's by where we rose.
  do
    local own
    n, h, own = far(11000, 70, nil, { x = 2793 + 11000, y = -690, z = 100, map = 0 })
    expect(h > 0 and own == 0, "placed 11,000 yards from where we rose: the spirit healer nearest us", h .. " " .. own)
    n, h, own = far(1800, 70, nil, { x = 3500, y = -690, z = 100, map = 0 })
    expect(own > 0 and h == 0, "risen 700 yards off: our own side's healer by where we rose, as before", h .. " " .. own)
  end
  -- Chosen, then a gap with our party far: still the spirit healer (the Alliance 33s' mage, 12:51:55).
  do
    local own
    n, h, own = far(11000, 70, nil, nil, true)
    expect(n == 1 and h + own > 0 and h + own == #went, "the healer chosen for a far body holds after a gap: no walk to the body", n .. " " .. h .. " " .. own .. " of " .. #went)
    local fine, e = pcall(far, 11000, 70, nil, nil, true, "x")
    expect(fine, "a far-body mark of another shape: no error", tostring(e))
  end
  local ok, err = pcall(far, 1800, 70, "x")
  expect(ok, "a healer mark of another shape: no error", tostring(err))
  -- The server put our ghost by the farther healer (our own side's): that
  -- one, not the nearest (the Horde 61s' hunter rose at Honor Hold's and
  -- died there again, 2026-12-25 10:01:55).
  local own
  n, h, own = far(1800, 70, nil, { x = 3590, y = -690, z = 100, map = 0 })
  expect(n == 1 and h == 0 and own > 0, "our ghost was put by the farther spirit healer: to that one", n .. " " .. h .. " " .. tostring(own))
  n, h, own = far(1800, 70, nil, { x = 3590, y = -690, z = 100, map = 1 })
  expect(h > 0 and own == 0, "put there on another map: the nearest as before", h .. " " .. tostring(own))
  ok, err = pcall(far, 1800, 70, nil, "x")
  expect(ok, "a ghost's place of another shape: no error", tostring(err))
end
-- One alive, standing 5.8 yards from an exit that does not take it (the walk ends short of the door's numbers):
-- it counts as at the door, and steps back to cross again.
do
  for k in pairs(inc) do inc[k] = nil end
  local went = {}
  wb = setmetatable({ name = "Oulmir", log = function() end, move_to = function(x, y, z) went[#went + 1] = { x = x, y = y } return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ramps")
  memory.woke, memory.inside = "used", true
  memory.in_door = "x"
  local ok, err = true, nil
  for tick = 2, 60 do
    memory.now = tick / 4
    on_message("Ouldan", "st leave 530 -360.7 3071.9 -15.1 none -360.7 3071.9 -15.1 none 0 0 0")
    local o = { tick = tick, time = tick / 4, guid = "000000000000035C", map = 543, x = -1354.4, y = 1631.7, z = 68.5, facing = 0, health = 3867, max_health = 3867,
                power = 900, max_power = 900, power_type = 0, level = 61, class = 5, money = 1000, free_slots = 20, items = {}, units = {}, objects = {},
                errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false,
                party = { { name = "Ouldan", guid = "000000000000035B", online = true, in_view = false, health = 5022, max_health = 5022, power = 0, max_power = 100,
                            power_type = 1, dead = false, distance = 9999, level = 61 } } }
    local k, e = pcall(decide, o)
    if not k then ok, err = false, e end
  end
  expect(ok, "an in-door count of another shape: no error", tostring(err))
  expect(type(memory.step_back) == "number", "standing 5.8 yards from an exit that does not take us: a step back is made", tostring(memory.step_back) .. " in_door " .. tostring(memory.in_door))
end
-- The body far from here: with the living of ours about us it is up at the
-- spirit healer; with ghosts about us, all down together, the walk back in.
-- (dg4a, Gnomeregan, 2026-12-26 04:11:32.)
do
  local mark_x = MARK.x
  MARK.x = MEET.x + 1540
  local function ours(health)
    local list = {}
    for i, name in ipairs({ "Ourmir", "Ourtok" }) do
      list[i] = { name = name, guid = string.format("%016x", 0x400 + i), online = true, in_view = true, health = health, max_health = 3857, power = 0, max_power = 900,
                  power_type = 0, dead = false, distance = 1, level = 61 }
    end
    return list
  end
  local function healer() for _, l in ipairs(said) do if string.find(l, "of ours stand here: up at the spirit healer", 1, true) then return true end end end
  scene({ died_map = 543, ticks = 20, party = ours(1) })
  expect(not healer() and not memory.died.healer, "two ghosts beside us are not the living of ours: back in with them", table.concat(said, " | "))
  scene({ died_map = 543, ticks = 20, party = ours(3000) })
  expect(healer() and memory.died.healer, "two of ours alive beside us: up at the spirit healer, as before", table.concat(said, " | "))
  MARK.x = mark_x
end
if bad > 0 then error("failed: " .. bad) end
