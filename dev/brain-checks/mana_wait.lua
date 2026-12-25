-- Where the waiting on mana goes: the leader keeps, by who and to what bar,
-- the ticks it waits on someone's mana, and says them at the run's end.
-- (dgh, Wailing Caverns run 2: mana_wait=450 s with nobody dry; which of
-- them, and at which bar, the log could not say.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, told, used, moves, kept, skill = {}, {}, {}, {}, nil, 0
local none = function() end
local function fresh(name)
  said, told, used, moves = {}, {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = name,
    log = function(t) said[#said + 1] = t end,
    tell = function(to, text) told[#told + 1] = to .. " " .. text end,
    use_object = function(guid) used[#used + 1] = guid return true end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
    approach = function(guid) moves[#moves + 1] = { guid = guid } return true end,
    skills = function() return { { id = 633, name = "Lockpicking", value = skill, max = 300 } } end,
    keep = function(t) kept = t return true end,
    kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  }, { __index = function() return none end })
end
local function said_has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end

local LOCK = { guid = "F110000000003C67", entry = 161460, name = "The Shadowforge Lock", type = 10, ready = true, x = 615.6, y = -49.8, z = -60.1 }
local function body(tick, x, y, map)
  return { tick = tick, time = tick / 4, guid = "0000000000000300", map = map or 230, x = x, y = y, z = -60.1, facing = 0,
           health = 900, max_health = 900, power = 100, max_power = 100, power_type = 3, level = 56, class = 4,
           money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end


fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local DOOR = { guid = "F110000000003CD8", entry = 157923, name = "Giant Doors", type = 0, ready = true, x = 723.1, y = -105.9, z = -71.5 }
local function at_door(tick)
  local o = body(tick, 720.7, -104.4)
  o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
  o.moving, o.facing = false, math.atan2(DOOR.y - o.y, DOOR.x - o.x)
  local door = {} for k, v in pairs(DOOR) do door[k] = v end
  door.distance = math.sqrt((DOOR.x - o.x) ^ 2 + (DOOR.y - o.y) ^ 2)
  o.objects = { door }
  local names = { "Arlen", "Mira", "Rook", "Nixwick" }
  local classes = { 5, 8, 4, 9 }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x300 + i), unit = i, in_view = true, online = true, distance = 3,
                   x = o.x - 2, y = o.y, z = o.z, health = 900, max_health = 900, power = 900, max_power = 900,
                   power_type = classes[i] == 4 and 3 or 0, level = 56, dead = false }
    o.units[i] = { guid = o.party[i].guid, name = n, class = classes[i], is_player = true, hostile = false, dead = false,
                   x = o.x - 2, y = o.y, z = o.z, distance = 3, health = 900, max_health = 900 }
  end
  return o
end
memory.woke, memory.inside, memory.phase = "used", true, "ready"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop = 2
memory.since = 1000
for tick = 1, 80 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z = 900, -100, -60
  for i, m in ipairs(o.party) do
    m.x, m.y, m.z = 902, -100, -60 o.units[i].x, o.units[i].y, o.units[i].z = 902, -100, -60
    if m.name == "Arlen" then m.power = 300 end   -- the priest at a third
  end
  o.objects = {}
  decide(o)
end
local by = memory.run.mana_by or {}
local keys = {}
for k, n in pairs(by) do keys[#keys + 1] = k .. "=" .. n end
local healer
for k in pairs(by) do if string.find(k, "arlen:heal70", 1, true) then healer = k end end
expect(healer ~= nil, "a wait on the priest's mana is kept as arlen, healer, to 70%", table.concat(keys, " ") .. " | " .. table.concat(said, " | "))

-- The time budget: those ticks are kept as waiting on mana, and its total is
-- the time that passed.
local b, total = memory.run.budget or {}, 0
for _, sec in pairs(b) do total = total + sec end
local parts = {} for k, v in pairs(b) do parts[#parts + 1] = k .. "=" .. v end
expect((b["wait mana"] or 0) >= 15 and math.abs(total - 79 / 4) < 1, "the time budget keeps those 20 s as waiting on mana",
       string.format("%.1f %s", total, table.concat(parts, " ")))

-- A mage drinking at 80% (asked for 35%) is not waited for; a priest drinking
-- at 50% (asked for 70%) is.
local function drinking_scene(who, power)
  fresh("Joel") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local guid
  wb.spell = function(id) if id == 430 then return { name = "Drink", auras = {} } end return nil end
  wb.auras = function(g) if g == guid then return { { spell = 430 } } end return {} end
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  for tick = 1, 60 do
    local o = at_door(tick + 1000)
    o.x, o.y, o.z = 900, -100, -60
    for i, m in ipairs(o.party) do
      m.x, m.y, m.z = 902, -100, -60 o.units[i].x, o.units[i].y, o.units[i].z = 902, -100, -60
      if m.name == who then m.power, guid = power, m.guid end
    end
    o.objects = {}
    decide(o)
  end
  return (memory.run.budget or {})["wait busy"] or 0
end
local mage = drinking_scene("Mira", 720)
expect(mage == 0, "a mage drinking at 80%: not waited for", mage)
local priest = drinking_scene("Arlen", 450)
local b = memory.run.budget or {}
expect((b["wait mana"] or 0) + (b["wait busy"] or 0) > 10, "a priest drinking at 50%: waited for", (b["wait mana"] or 0) .. " " .. priest)

-- Resting to full beside a crowd (five within 45 yards) is kept as "crowd",
-- not "boss": in the Deadmines most of degmir:boss90 was rooms, not bosses.
fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside, memory.phase = "used", true, "ready"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
for tick = 1, 40 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z = 900, -100, -60
  for i, m in ipairs(o.party) do
    m.x, m.y, m.z = 902, -100, -60 o.units[i].x, o.units[i].y, o.units[i].z = 902, -100, -60
    if m.name == "Arlen" then m.power = 700 end   -- 78%: short of 90
  end
  for k = 1, 5 do
    o.units[4 + k] = { guid = string.format("F1300000000B%04X", k), entry = 1727, name = "Defias Worker", hostile = true, dead = false, is_player = false,
                       x = 935 + k, y = -100, z = -60, distance = 35 + k, health = 900, max_health = 900, level = 18,
                       unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false, moving = false, speed = 0, facing = 0 }
  end
  o.objects = {}
  decide(o)
end
local crowd = (memory.run.mana_by or {})["arlen:crowd90"]
local keys = {} for k in pairs(memory.run.mana_by or {}) do keys[#keys + 1] = k end
expect(crowd and crowd > 0, "resting to full beside a crowd is kept as crowd90", table.concat(keys, " "))

-- Beside a crowd only the healer rests to 90: a mage at 50% (above the
-- everyday 35%) is not waited for, and the cut rest is noted for the pull.
fresh("Joel") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside, memory.phase = "used", true, "ready"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
local cut
for tick = 1, 40 do
  local o = at_door(tick + 1000)
  o.x, o.y, o.z = 900, -100, -60
  for i, m in ipairs(o.party) do
    m.x, m.y, m.z = 902, -100, -60 o.units[i].x, o.units[i].y, o.units[i].z = 902, -100, -60
    if m.name == "Mira" then m.power = 450 end   -- 50%: above 35, short of 90
  end
  for k = 1, 5 do
    o.units[4 + k] = { guid = string.format("F1300000000B%04X", k), entry = 1727, name = "Defias Worker", hostile = true, dead = false, is_player = false,
                       x = 935 + k, y = -100, z = -60, distance = 35 + k, health = 900, max_health = 900, level = 18,
                       unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false, moving = false, speed = 0, facing = 0 }
  end
  o.objects = {}
  decide(o)
  cut = cut or memory.rest_cut
end
local mira = {} for k in pairs(memory.run.mana_by or {}) do if string.find(k, "mira", 1, true) then mira[#mira + 1] = k end end
expect(#mira == 0 and cut, "beside a crowd a mage at 50% is not waited for; the cut rest is noted",
       table.concat(mira, " ") .. " cut " .. tostring(cut))

-- The route done (past the last stop), a member far off is on the way out
-- too: the leader leaves, it does not wait (dgh after Skum, dga after
-- VanCleef: "ready" and "leave" in turn sent the members to the exit and
-- back for ten minutes).
fresh("Degdan") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local dm = include("instances").instances.dm
memory.woke, memory.inside, memory.phase = "used", true, "ready"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 40, down = {} }
for _, st in ipairs(dm.stops) do if st.boss then memory.run.down[st.boss] = true end end   -- the route done: none to go back for
memory.stop, memory.since = #dm.stops + 1, 1000
local waited
for tick = 1, 40 do
  local o = body(tick + 1000, -60, -810, 36)
  o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
  local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
  local classes = { 5, 8, 9, 4 }
  for i, n in ipairs(names) do
    local far = n == "Degbel" and 60 or 3
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = i, in_view = true, online = true, distance = far,
                   x = o.x - far, y = o.y, z = o.z, health = 900, max_health = 900, power = 900, max_power = 900,
                   power_type = classes[i] == 4 and 3 or 0, level = 25, dead = false }
    o.units[i] = { guid = o.party[i].guid, name = n, class = classes[i], is_player = true, hostile = false, dead = false,
                   x = o.x - far, y = o.y, z = o.z, distance = far, health = 900, max_health = 900 }
    memory.now = o.time
    on_message(n, string.format("hi 36 %s 0 0 0 1 0 0 - 0", classes[i] == 5 and "healer" or "dps"))
  end
  decide(o)
  if memory.tick_kind and string.find(memory.tick_kind, "far", 1, true) then waited = waited or (tick .. ":" .. memory.tick_kind) end
end
expect(memory.phase == "leave" and not waited, "the route done, a member 60 yards off: the leader leaves, not waits",
       tostring(memory.phase) .. " waited " .. tostring(waited) .. " | " .. table.concat(said, " | "))

-- A member far off and out of sight has no height in the frames: after two
-- minutes the leader goes to them at his own height, and no walk is asked
-- with none (dg4h Wailing Caverns 2026-12-24 23:41:01: 76 errors).
fresh("Degdan") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside, memory.phase = "used", true, "ready"
memory.run = { n = 1, at = 0, last_fight = 0, pulls = 40, down = {} }
memory.stop, memory.since = 1, 1000
local no_height, went_ok = 0, true
local raw = wb.raw_move_to
wb.raw_move_to = function(x, y, z) if type(z) ~= "number" then no_height = no_height + 1 error("bad argument #3 to 'raw_move_to' (number expected, got nil)") end return true end
for tick = 1, 560 do
  local o = body(tick + 5000, -60, -810, 36)
  o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
  local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
  local classes = { 5, 8, 9, 4 }
  for i, n in ipairs(names) do
    local far = n == "Degbel" and 139 or 3
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = i, in_view = far < 100, online = true, distance = far,
                   x = o.x - far, y = o.y, z = far < 100 and o.z or nil, health = 900, max_health = 900, power = 900, max_power = 900,
                   power_type = classes[i] == 4 and 3 or 0, level = 25, dead = false }
    memory.now = o.time
    on_message(n, string.format("hi 36 %s 0 0 0 1 0 0 - 0", classes[i] == 5 and "healer" or "dps"))
  end
  if not pcall(decide, o) then went_ok = false end
end
local went
for _, l in ipairs(said) do if string.find(l, "going to them", 1, true) then went = l end end
expect(went and went_ok and no_height == 0, "one far and out of sight: gone to at our own height, no walk asked without one",
       tostring(went) .. " errors " .. no_height .. " | " .. table.concat(said, " | "))
wb.raw_move_to = raw
-- Outside the instance: gone to after twenty seconds, and where our own
-- height is no ground there, at the height of the door near them (dg4h
-- before the Wailing Caverns 00:21-00:34: three deaths of the priest 47 to
-- 60 yards off; "cannot go to -740 -2214 53", they at the door, 16).
fresh("Degdan") kept = {}
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
do
  local d = include("instances").instances.dm.outside
  memory.woke, memory.phase = "used", "travel"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 0, down = {}, done = true }
  memory.stop, memory.since = 1, 1000
  local asked = {}
  wb.raw_move_to = function(x, y, z) asked[#asked + 1] = z if math.abs(z - d.door.z) > 1 then return false, "no path: the destination is not on walkable ground" end return true end
  local first
  for tick = 1, 200 do
    local o = body(tick + 9000, d.door.x + 50, d.door.y, d.door.z + 37)
    o.map = d.map
    o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
    local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
    local classes = { 5, 8, 9, 4 }
    for i, n in ipairs(names) do
      local far = n == "Degbel" and 50 or 3
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = i, in_view = far < 40, online = true, distance = far,
                     x = o.x - far, y = o.y, z = far < 40 and o.z or nil, health = 900, max_health = 900, power = 900, max_power = 900,
                     power_type = classes[i] == 4 and 3 or 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi %d %s 0 0 0 1 0 0 - 0", d.map, classes[i] == 5 and "healer" or "dps"))
    end
    decide(o)
    if not first then for _, l in ipairs(said) do if string.find(l, "for twenty seconds: going to them", 1, true) then first = tick end end end
  end
  local at_door = false
  for _, z in ipairs(asked) do if math.abs(z - d.door.z) < 1 then at_door = true end end
  expect(first and first < 140 and at_door, "outside: gone to after twenty seconds, at the door's height when ours is no ground",
         tostring(first) .. " asked " .. #asked .. " | " .. table.concat(said, " | "))
end
-- At the door the same: the leader waiting there for one far off goes to
-- them after twenty seconds (dg4h 00:44: "at the door, waiting: baxbel far",
-- she 180 yards up the cave passage, a fifth death alone).
fresh("Degdan") kept = {}
memory = { instance = "dm", shop = false }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
do
  local d = include("instances").instances.dm.outside
  memory.woke, memory.phase = "used", "travel"
  memory.run = { n = 1, last_fight = 0, pulls = 0, down = {}, done = true }
  memory.stop, memory.since = 1, 1000
  local asked = {}
  wb.raw_move_to = function(x, y, z) asked[#asked + 1] = { x = x, y = y } return true end
  local first
  for tick = 1, 200 do
    local o = body(tick + 12000, d.meet.x, d.meet.y, d.map)
    o.z = d.meet.z
    o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
    local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
    local classes = { 5, 8, 9, 4 }
    for i, n in ipairs(names) do
      local far = n == "Degmir" and 120 or 3
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = i, in_view = far < 40, online = true, distance = far,
                     x = o.x - far, y = o.y, z = far < 40 and o.z or nil, health = 900, max_health = 900, power = 900, max_power = 900,
                     power_type = classes[i] == 4 and 3 or 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi %d %s 0 0 0 %d 0 0 - 0", d.map, classes[i] == 5 and "healer" or "dps", far < 40 and 1 or 0))
    end
    decide(o)
    if not first then for _, l in ipairs(said) do if string.find(l, "for twenty seconds: going to them", 1, true) then first = tick end end end
  end
  local toward = false
  for _, a in ipairs(asked) do if math.abs(a.x - (d.meet.x - 120)) < 1 then toward = true end end
  expect(first and first < 140 and toward, "at the door, one 120 yards off: gone to after twenty seconds",
         tostring(first) .. " asked " .. #asked .. " | " .. table.concat(said, " | "))
end
-- One dead out of sight outside is gone to as one far: nobody raises what
-- it cannot see (the Horde 17s' hunter dead 150 yards up the cave passage,
-- 2026-12-25 09:59:16: "waiting: bertok dead", nobody came).
for _, case in ipairs({ { 150, true }, { 92, true, true }, { 20, false } }) do
  fresh("Degdan") kept = {}
  memory = { instance = "dm", shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local d = include("instances").instances.dm.outside
  memory.woke, memory.phase = "used", "travel"
  memory.run = { n = 1, last_fight = 0, pulls = 0, down = {}, done = true }
  memory.stop, memory.since = 1, 1000
  local asked = {}
  wb.raw_move_to = function(x, y, z) asked[#asked + 1] = { x = x, y = y } return true end
  local first
  for tick = 1, 200 do
    local o = body(tick + 12000, d.meet.x, d.meet.y, d.map)
    o.z = d.meet.z
    o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
    local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
    local classes = { 5, 8, 9, 4 }
    for i, n in ipairs(names) do
      local far = n == "Degbel" and case[1] or 3
      local dead = n == "Degbel"
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = i, in_view = far < 40 or case[3] == true, online = true, distance = far,
                     x = o.x - far, y = o.y, z = (far < 40 or case[3]) and o.z or nil, health = dead and 0 or 900, max_health = 900, power = 900, max_power = 900,
                     power_type = classes[i] == 4 and 3 or 0, level = 25, dead = dead }
      memory.now = o.time
      on_message(n, string.format("hi %d %s 0 0 0 %d 0 0 - 0", d.map, classes[i] == 5 and "healer" or "dps", far < 40 and 1 or 0))
    end
    decide(o)
    if not first then for _, l in ipairs(said) do if string.find(l, "going to them", 1, true) then first = tick end end end
  end
  if case[2] then
    local toward = false
    for _, a in ipairs(asked) do if math.abs(a.x - (d.meet.x - case[1])) < 1 then toward = true end end
    expect(first and first < 140 and toward, string.format("outside, one dead %d yards off%s: gone to after twenty seconds", case[1], case[3] and ", shown in the frames" or " out of sight"),
           tostring(first) .. " asked " .. #asked .. " | " .. table.concat(said, " | "))
  else
    expect(not first, "outside, one dead 20 yards off in sight: waited for where we stand, as before", tostring(first))
  end
end
-- One far and out of sight says their own height in "hi": the walk is asked
-- there, not at ours (dg4h 00:52: the priest 198 yards up the passage and 35
-- above the door; "going to them" and no step, the walk refused).
fresh("Degdan") kept = {}
memory = { instance = "dm", shop = false }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
do
  local d = include("instances").instances.dm.outside
  memory.woke, memory.phase = "used", "travel"
  memory.run = { n = 1, last_fight = 0, pulls = 0, down = {}, done = true }
  memory.stop, memory.since = 1, 1000
  local asked = {}
  wb.raw_move_to = function(x, y, z) asked[#asked + 1] = { x = x, y = y, z = z } if math.abs(z - (d.meet.z + 35)) > 1 then return false, "no path: the destination is not on walkable ground" end return true end
  local first
  for tick = 1, 200 do
    local o = body(tick + 12000, d.meet.x, d.meet.y, d.map)
    o.z = d.meet.z
    o.class, o.power_type, o.max_power, o.power = 1, 1, 100, 0
    local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
    local classes = { 5, 8, 9, 4 }
    for i, n in ipairs(names) do
      local far = n == "Degmir" and 120 or 3
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = i, in_view = far < 40, online = true, distance = far,
                     x = o.x - far, y = o.y, z = far < 40 and o.z or nil, health = 900, max_health = 900, power = 900, max_power = 900,
                     power_type = classes[i] == 4 and 3 or 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi %d %s 0 0 0 %d 0 0 - 0 100 - 0 - %.1f", d.map, classes[i] == 5 and "healer" or "dps", far < 40 and 1 or 0, far < 40 and o.z or o.z + 35))
    end
    decide(o)
    if not first then for _, l in ipairs(said) do if string.find(l, "for twenty seconds: going to them", 1, true) then first = tick end end end
  end
  local toward = false
  for _, a in ipairs(asked) do if math.abs(a.x - (d.meet.x - 120)) < 1 and math.abs(a.z - (d.meet.z + 35)) < 1 then toward = true end end
  expect(first and first < 140 and toward, "one far and out of sight who said their height: the walk asked at it",
         tostring(first) .. " asked " .. #asked .. " | " .. table.concat(said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
