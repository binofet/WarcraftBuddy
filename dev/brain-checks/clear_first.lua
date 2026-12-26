-- A caller that brings many is cleared around first (Thrall, 2026-12-24
-- 11:45; dga Gnomeregan 11:39-11:41: fight 11 opened on the Mobile Alert
-- System, four Leprous came in 30 s, a wipe). Not pulled while others stand
-- within 55 yards of it; pulled when none do.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, told, used, moves, kept, skill = {}, {}, {}, {}, nil, 0
local none = function() end
path_stub = nil   -- set by a scene: the way to a place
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
    path = function(x, y, z) if path_stub then return path_stub(x, y, z) end end,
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

local ALERT, LEPER, LEPER2 = "F130000000001EA9", "F130000000001EAA", "F130000000001EAB"
local ROW
local function scene(units, ticks)
  fresh("Degdan") kept = {}
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. (ROW and ROW.key or "gnomer"))
  memory.woke, memory.inside, memory.phase = "used", true, "walk"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 10, down = { [7079] = true, [6235] = true, [6229] = true } }
  memory.stop, memory.on_map, memory.arrived = ROW and ROW.stop or 4, ROW and 189 or 90, 0
  for tick = 1, ticks do
    local o = at_door(tick + 1000)
    o.map, o.x, o.y, o.z = ROW and 189 or 90, -600, 650, -325
    for i, m in ipairs(o.party) do m.x, m.y, m.z = -602, 650, -325 o.units[i].x, o.units[i].y, o.units[i].z = -602, 650, -325 end
    o.objects = {}
    for _, u in ipairs(units) do
      local c = {} for k, v in pairs(u) do c[k] = v end
      c.distance = math.sqrt((c.x - o.x) ^ 2 + (c.y - o.y) ^ 2)
      o.units[#o.units + 1] = c
    end
    decide(o)
  end
end
local function unit(guid, entry, name, x, y)
  return { guid = guid, entry = entry, name = name, hostile = true, dead = false, is_player = false, x = x, y = y, z = -325,
           health = 2000, max_health = 2000, level = 30, unit_flags = 0, npc_flags = 0, target = "0000000000000000", in_combat = false,
           moving = false, speed = 0, facing = 0, power = 0, max_power = 0, power_type = 1 }
end

-- 1. The Alert System 10 yards off, a Leprous Defender 25 yards off and 27
--    from it: the Leprous one is pulled, not the Alert System.
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650), unit(LEPER, 6223, "Leprous Defender", -600, 675) }, 40)
expect(memory.pulling == LEPER and said_has("not pulling Mobile Alert System yet: 1 others within 55 yards of it, cleared first"),
       "the Alert System with a Leprous one within 55 yards: the Leprous one pulled first", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))

-- 2. The Alert System alone: pulled.
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650) }, 40)
expect(memory.pulling == ALERT and not said_has("cleared first"), "the Alert System with none about it: pulled",
       tostring(memory.pulling) .. " | " .. table.concat(said, " | "))

-- 3. Another caller, not in the list, with others about it: pulled as before.
scene({ unit(ALERT, 6212, "Dark Iron Agent", -590, 650), unit(LEPER, 6223, "Leprous Defender", -600, 690) }, 40)
expect(memory.pulling == ALERT and not said_has("cleared first"), "a caller not in the list: pulled as before",
       tostring(memory.pulling) .. " | " .. table.concat(said, " | "))

-- 4. A Leprous one 45 yards from the Alert System with a long way round to
--    us (140 yards, more than twice the line): it comes all the same, so it
--    is cleared first (dgh Gnomeregan 2026-12-24 17:21: eight came from
--    53-60 yards in 23 s).
path_stub = function(x, y) if y > 680 then return { length = 140, partial = false } end return { length = 12, partial = false } end
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650), unit(LEPER, 6223, "Leprous Defender", -600, 694) }, 40)
expect(said_has("not pulling Mobile Alert System yet: 1 others within 55 yards of it, cleared first"),
       "a Leprous one with a 140-yard way round: counted, the Alert System not pulled", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
-- 5. The way 400 yards: not counted, the Alert System pulled, and said.
path_stub = function(x, y) if y > 680 then return { length = 400, partial = false } end return { length = 12, partial = false } end
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650), unit(LEPER, 6223, "Leprous Defender", -600, 694) }, 40)
expect(memory.pulling == ALERT and said_has("Mobile Alert System: 1 others within 55 yards of it not counted: the shortest way to one is 400 yards"),
       "a way of 400 yards: not counted, pulled, said", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
-- 6. No full way: not counted, pulled, said.
path_stub = function(x, y) if y > 680 then return { length = 60, partial = true } end return { length = 12, partial = false } end
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650), unit(LEPER, 6223, "Leprous Defender", -600, 694) }, 40)
expect(memory.pulling == ALERT and said_has("not counted: no full way to any"), "no full way: not counted, pulled, said",
       tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
path_stub = nil
-- 7. The Alert System with a Sentry of its own pack 5 yards from it and a
--    Leprous one 30 yards from it: the Sentry is not pulled either (it would
--    bring the Alert System), the Leprous one is (dgh Gnomeregan
--    2026-12-24 18:28: the Sentry pulled, the Alert System first in the fight).
local SENTRY = "F130000000001EAC"
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650), unit(SENTRY, 6233, "Mechanized Sentry", -588, 654),
        unit(LEPER, 6223, "Leprous Defender", -600, 678) }, 40)
expect(memory.pulling == LEPER, "the Alert System's own pack is not pulled while another stands about it", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
-- 8. Only its own pack left: pulled (its pack is not "others").
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650), unit(SENTRY, 6233, "Mechanized Sentry", -588, 654) }, 40)
expect(memory.pulling == ALERT or memory.pulling == SENTRY, "only its own pack left: pulled", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
-- 9. A Sentry 13 yards from the Alert System is of its pack too (dgh
--    18:28: Sentries at 7, 8 and 12.4 yards from it).
scene({ unit(ALERT, 7849, "Mobile Alert System", -590, 650), unit(SENTRY, 6233, "Mechanized Sentry", -590, 663),
        unit(LEPER, 6223, "Leprous Defender", -600, 678) }, 40)
expect(memory.pulling == LEPER, "one 13 yards from it is of its pack: not pulled while another stands about it", tostring(memory.pulling))
-- O. A pull with a summoner in it opens on the summoner from range (Thrall,
--    2026-12-24 21:20: three losses at the Agents, the Alert System alive to the end).
local AGENT = "F130000000001EB1"
local function count_said(text) local n = 0 for _, t in ipairs(said) do if string.find(t, text, 1, true) then n = n + 1 end end return n end
scene({ unit(ALERT, 7849, "Mobile Alert System", -576, 650), unit(AGENT, 6212, "Dark Iron Agent", -584, 656) }, 40)
expect(said_has("opening on Mobile Alert System from range, 24 yards off") and memory.phase == "shoot" and memory.target == ALERT and
       memory.plan == "hold" and #moves == 0,
       "a summoner in the pull: opened on from range, the leader standing", tostring(memory.phase) .. " " .. tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- O2. Thirty-eight yards off: to 28 yards from it first.
scene({ unit(ALERT, 7849, "Mobile Alert System", -562, 650), unit(AGENT, 6212, "Dark Iron Agent", -572, 656) }, 40)
expect(said_has("opening on Mobile Alert System from range, 38 yards off") and moves[#moves] and moves[#moves].x and math.abs(moves[#moves].x + 590) < 1,
       "a summoner 38 yards off: walked to 28 yards from it", (moves[#moves] and tostring(moves[#moves].x) or "-") .. " | " .. table.concat(said, " | "))
-- O3. No fight in ten seconds of shooting: the pull as before, and not opened on twice.
scene({ unit(ALERT, 7849, "Mobile Alert System", -576, 650), unit(AGENT, 6212, "Dark Iron Agent", -584, 656) }, 140)
expect(said_has("no fight in ten seconds of shooting; the pull as before") and count_said("opening on Mobile Alert System from range") == 1 and
       memory.phase == "pull" and memory.opening == nil,
       "no fight in ten seconds: the pull as before, once", tostring(memory.phase) .. " | " .. table.concat(said, " | "))
-- O4. Another, not of its pack, beside where we would shoot from: not opened on.
scene({ unit(ALERT, 7849, "Mobile Alert System", -557, 650), unit(AGENT, 6212, "Dark Iron Agent", -572, 650), unit(LEPER, 6223, "Leprous Defender", -577, 666) }, 40)
expect(said_has("not opened on from range: Leprous Defender, not of its pack") and not said_has("opening on"),
       "another beside the shooting place: not opened on, said", table.concat(said, " | "))
-- O5. memory.opening of another shape: no error, the pull goes on.
local okO, errO = pcall(function()
  memory.opening = 7
  local o = at_door(5000)
  o.map, o.x, o.y, o.z, o.objects = 90, -600, 650, -325, {}
  decide(o)
  memory.opening = { guid = 3, tick = "x" }
  decide(o)
  memory.run.opened = "x"
  decide(o)
end)
expect(okO and memory.opening == nil, "an opening of another shape: no error, dropped", tostring(errO))
-- M. The Cathedral's Mograine calls six kinds within 80 yards, and nobody
--    else (dga, 2026-12-26 05:12:48: pulled with sixteen in the aisles, a wipe).
do
  local row = include("instances").instances.smcath
  local n for i, s in ipairs(row.stops) do if s.boss == 3976 then n = i end end
  ROW = { key = "smcath", stop = n }
  local MOG, WHITE, CHAMP = "F130000000000F88", "F130000000000F89", "F1300000000010CE"
  scene({ unit(MOG, 3976, "Scarlet Commander Mograine", -575, 650), unit(CHAMP, 4302, "Scarlet Champion", -575, 695) }, 40)
  expect(memory.pulling ~= MOG and said_has("not pulling Scarlet Commander Mograine yet: 1 others within 80 yards of it"),
         "Mograine, a Champion in the aisle 45 yards from him: not pulled", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
  scene({ unit(MOG, 3976, "Scarlet Commander Mograine", -575, 650), unit(WHITE, 3977, "High Inquisitor Whitemane", -527, 650) }, 40)
  expect(not said_has("not pulling Scarlet Commander Mograine yet") and (memory.pulling == MOG or memory.target == MOG),
         "Whitemane behind her door is not one he calls: pulled", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
  local at = {}
  for i, s in ipairs(row.stops) do at[s.name] = i end
  expect(at["the north aisle"] < n and at["the south aisle"] < n and row.stops[n - 1].name == "the nave again", "both aisles before him, and up to him by the nave", n)
  ROW = nil
end
if bad > 0 then error("failed: " .. bad) end
