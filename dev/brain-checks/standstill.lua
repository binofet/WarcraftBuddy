-- Companions never stop: the leader on one spot out of a fight, nothing waited
-- for (Thrall, 2026-12-24 14:30; dgh Blackfathom 13:19-14:16, an hour still).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, told, left, kept = {}, {}, 0, nil
local none = function() end
wb = setmetatable({
  name = "Degdan",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  tell = function(peer, text) told[#told + 1] = tostring(peer) .. ":" .. tostring(text) end,
  leave_party = function() left = left + 1 end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  approach = function() return true end, move_to = function() return true end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
on_input("instance stocks")
-- The Stockade's door is 4,282 yards from here: its placement ask (ten
-- minutes, then the walk) is taken as already over, so that the standstill
-- on the walk is what this scene sees. Renewed by `walked()` before each part.
local function walked(t)
  local d = include("instances").instances.stocks.outside
  for _, p in ipairs({ d.door, d.meet }) do
    if string.format("%d:%d", math.floor(p.x), math.floor(p.y)) == (memory.far_ask and memory.far_ask.key) then return end
  end
  memory.far_ask = { key = string.format("%d:%d", math.floor(d.meet.x), math.floor(d.meet.y)), since = t - 2400, said = true, way = "whole" }
end
memory.woke = "used"
local WHERE = {}   -- another place than the road, for one scene
local function tick(t)
  if type(memory.far_ask) ~= "table" or t - memory.far_ask.since > 7000 then memory.far_ask = nil walked(t) end
  decide({ tick = t, time = t / 4, guid = "0000000000000401", map = WHERE.map or 0, x = WHERE.x or -4900, y = WHERE.y or -950, z = WHERE.z or 501, facing = 0,
           health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 29, class = 1, money = 10000, free_slots = 20,
           items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {},
           party = { { name = "Degmir", guid = "0000000000000402", unit = 0, in_view = false, online = true, distance = 6, x = -4905, y = -950, z = 501,
                       health = 900, max_health = 900, power = 100, max_power = 100, power_type = 0, level = 29, dead = false } },
           in_combat = COMBAT == true, moving = false, move_remaining = 0, dead = false, ghost = false })
end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end end
-- In combat by the server's word with no fight of ours: after half a minute
-- the alarm counts all the same (the Horde 23s, Shadowfang Keep, 10:15:55
-- to 10:28:16 on 2026-12-25: twelve minutes, nothing said).
do
  said = {}
  memory.still, memory.still_wait, memory.fighting, memory.hollow_combat = nil, nil, nil, "x"
  COMBAT = true
  local ok, err = pcall(function() for t = 101, 101 + 4 * 140 do tick(t) end end)
  expect(ok and has("standing still 90 s"), "in combat with no fight of ours for two minutes: the 90 s line all the same", tostring(err) .. " | " .. table.concat(said, " | "))
  said = {}
  memory.still, memory.hollow_combat = nil, nil
  for t = 701, 701 + 4 * 25 do tick(t) end
  expect(not has("standing still"), "in combat for 25 s: no alarm", table.concat(said, " | "))
  COMBAT = nil
  said = {}
  memory.still, memory.still_wait, memory.hollow_combat, memory.stall = nil, nil, nil, nil
end
-- Inside, the same combat for six minutes: the stop is not given up for it
-- (Guxdan, Blackfathom, 2026-12-26 10:03:53 to 10:19:53: nine of them).
do
  local keep = {}
  for k, v in pairs(memory) do keep[k] = v end
  WHERE.map, COMBAT = include("instances").instances.stocks.map, true
  local s2 = include("instances").instances.stocks.stops[2]
  WHERE.x, WHERE.y, WHERE.z = s2.x + 40, s2.y, s2.z
  memory.on_map, memory.arrived, memory.phase, memory.stop, memory.inside = WHERE.map, 0, "fight", 2, true
  memory.run = { n = 1, at = 1, last_fight = 0, pulls = 3, down = {} }
  local ok, err = pcall(function() for t = 901, 901 + 4 * 360 do tick(t) end end)
  expect(ok and has("the stop is kept") and not has("giving up"), "inside, in combat with nothing to fight: stalled is said, the stop is kept",
         tostring(err) .. " stop " .. tostring(memory.stop) .. " | " .. table.concat(said, " | "))
  WHERE, COMBAT = {}, nil
  for k in pairs(memory) do memory[k] = nil end
  for k, v in pairs(keep) do memory[k] = v end
end
said = {}
for t = 1001, 1001 + 4 * 100 do tick(t) end
expect(has("standing still 90 s at -4900 -950 501 map 0: phase=") and not has("standing still 3 minutes"), "90 s on one spot: one line with phase, step and order",
       table.concat(said, " | "))
for t = 1402, 1001 + 4 * 190 do tick(t) end
expect(has("standing still 3 minutes: what was kept for the way") , "3 minutes: what was kept dropped, said", table.concat(said, " | "))
for t = 1762, 1001 + 4 * 370 do tick(t) end
expect(has("standing still 6 minutes at -4900 -950 501 map 0") and has("PLACE US"), "6 minutes: PLACE US", table.concat(said, " | "))
-- The order to the leader alone: the others hear the dungeon at its next
-- tick, and every ten seconds after (Maldan's five, 2026-12-26 02:37:20).
do
  local function heard(key) local n = 0 for _, w in ipairs(told) do if w == "degmir:in " .. key then n = n + 1 end end return n end
  memory.in_told, told = "x", {}   -- of another shape: no error
  tick(2501)
  expect(heard("stocks") == 1, "the dungeon said to the others", table.concat(told, " | "))
  told = {}
  for t = 2502, 2540 do tick(t) end
  expect(heard("stocks") == 0, "not again within ten seconds", table.concat(told, " | "))
  tick(2541) tick(2542)
  expect(heard("stocks") == 1, "ten seconds later: again", table.concat(told, " | "))
  told = {}
  on_input("instance gnomer") tick(2543)
  expect(heard("gnomer") == 1, "another ordered: said at the next tick", table.concat(told, " | "))
  on_input("instance stocks")
end
-- Told to rest: no alarm.
said = {}
memory.still = nil
on_input("rest")
for t = 3001, 3001 + 4 * 100 do tick(t) end
expect(not has("standing still"), "told to rest: no alarm", table.concat(said, " | "))
-- A dead member nobody raises: one line at 4 minutes, PLACE US at 10.
said = {}
memory.still, memory.still_wait, memory.resting_order = nil, nil, nil
on_input("go")
local function dead_tick(t)
  decide({ tick = t, time = t / 4, guid = "0000000000000401", map = 0, x = -4900, y = -950, z = 501, facing = 0,
           health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 29, class = 1, money = 10000, free_slots = 20,
           items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {},
           party = { { name = "Degmir", guid = "0000000000000402", unit = 0, in_view = false, online = true, distance = 6, x = -4905, y = -950, z = 501,
                       health = 0, max_health = 900, power = 0, max_power = 100, power_type = 0, level = 29, dead = true } },
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
end
for t = 5001, 5001 + 4 * 245 do dead_tick(t) end
expect(has("waiting 4 minutes at -4900 -950 501 map 0: dead: Degmir") and not has("standing still"), "a dead member 4 minutes: one line, who",
       table.concat(said, " | "))
for t = 5982, 5001 + 4 * 605 do dead_tick(t) end
expect(has("waiting 10 minutes") and has("PLACE US"), "10 minutes: PLACE US", table.concat(said, " | "))
-- Settling after a fight until we are ready (here the tank hurt): a wait,
-- not a standstill (dga Gnomeregan 14:45-14:48: 220 s settling on a
-- member, taken for one).
said = {}
memory.still, memory.still_wait = nil, nil
local function low_tick(t)
  decide({ tick = t, time = t / 4, guid = "0000000000000401", map = 90, x = -546, y = 159, z = -196, facing = 0,
           health = 400, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 29, class = 1, money = 10000, free_slots = 20,
           items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {},
           party = { { name = "Degzan", guid = "0000000000000403", unit = 0, in_view = true, online = true, distance = 3, x = -545, y = 157, z = -196,
                       health = 900, max_health = 900, power = 200, max_power = 1000, power_type = 0, level = 29, dead = false } },
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
end
on_input("instance gnomer")
memory.woke, memory.on_map, memory.arrived = "used", 90, 0
low_tick(7000)
memory.settle = { at = { x = -546, y = 159, z = -196 }, since = 7000 }
for t = 7001, 7001 + 4 * 100 do low_tick(t) end
expect(not has("standing still") and memory.wait_why, "settling until ready: a wait, not a standstill",
       tostring(memory.wait_why) .. " " .. table.concat(said, " | "))
-- At a shop stop: a wait, not a standstill; a line at 4 minutes.
said = {}
memory.still, memory.still_wait, memory.settle = nil, nil, nil
memory.run = { n = 1 }
for t = 9001, 9001 + 4 * 245 do memory.shop = { x = -4900, y = -950, z = 501, map = 0 } memory.reset = nil tick(t) end
expect(not has("standing still") and has("waiting 4 minutes") and has("shopping"), "at a shop stop: a wait, a line at 4 minutes",
       table.concat(said, " | "))
-- Asked to be placed two minutes ago: a wait, not a standstill.
said = {}
memory.still, memory.still_wait, memory.settle, memory.shop, memory.phase = nil, nil, nil, false, "travel"
for t = 12001, 12001 + 4 * 100 do memory.now = t / 4 memory.place_asked = 12001 / 4 - 20 memory.shop = false tick(t) end
expect(not has("standing still"), "a placement asked for: a wait, not a standstill", table.concat(said, " | "))
memory.place_asked = "x"
expect(pcall(tick, 12500), "place_asked of another shape: no error")
-- Placed since the ask (we stand 200 yards or more from where we stood on
-- the first look after it): that wait is over (dg4h 2026-12-25 02:52:23,
-- placed at the Caverns: "waiting 4 minutes … placing: asked to be placed").
memory.place_asked, memory.place_at = 12600 / 4, { asked = 12600 / 4, map = 0, x = 9000, y = 9000 }
memory.now = 12601 / 4
tick(12601)
expect(memory.place_asked == nil and memory.place_at == nil, "placed since the ask: the wait for a placement is over", tostring(memory.place_asked))
memory.place_asked, memory.place_at = 12700 / 4, "x"
memory.now = 12701 / 4
expect(pcall(tick, 12701) and memory.place_asked == 12700 / 4 and type(memory.place_at) == "table", "place_at of another shape: taken afresh, the ask kept")
memory.place_asked, memory.place_at = nil, nil
-- A dead member on another map, at an instance whose door cannot be walked
-- to: asked to be placed at two minutes (dga Gnomeregan 2026-12-24
-- 18:26-18:30: Degzan's ghost on the hill, the four waiting inside).
local function ghost_scene(ghost_map)
  said = {}
  include("instances").instances.gnomer.outside.cut_off = "the door is under the hill, its lift not on the walking map"   -- the mark its row had until by_lift.lua
  on_input("instance gnomer")
  memory.still, memory.still_wait, memory.place_asked, memory.phase = nil, nil, nil, "ready"
  for t = 20001, 20001 + 4 * 130 do
    memory.heard = memory.heard or {}
    memory.heard.degmir = { time = t / 4, map = ghost_map, role = "healer", dead = true }
    decide({ tick = t, time = t / 4, guid = "0000000000000401", map = 90, x = -329, y = -3, z = -153, facing = 0,
             health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 29, class = 1, money = 10000, free_slots = 20,
             items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {},
             party = { { name = "Degmir", guid = "0000000000000402", unit = 0, in_view = false, online = true, distance = 0, x = 0, y = 0, z = 0,
                         health = 0, max_health = 900, power = 0, max_power = 100, power_type = 0, level = 29, dead = true } },
             in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
end
ghost_scene(0)
expect(has("ghost with no way to the door") and has("Degmir"), "a ghost on another map, the door not walkable: placement asked at two minutes",
       table.concat(said, " | "))
ghost_scene(90)
expect(not has("ghost with no way to the door"), "dead on our map: not asked at two minutes", table.concat(said, " | "))
-- No pull while the tank bears Resurrection Sickness (whole.lua): a wait with
-- its own end, not a standstill (dg5h, the Ramparts, 2026-12-25 13:33:39).
do
  local function held(sick)
    said, told = {}, {}
    memory = {}
    for k in pairs(inc) do inc[k] = nil end
    assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
    on_input("instance stocks")
    local aura = include("camp").aura
    include("camp").aura = function(guid, name) if name == "Resurrection Sickness" then return sick and guid == "0000000000000401" and { spell = 15007 } or nil end return aura(guid, name) end
    memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 34, 0
    memory.run = { n = 1, at = 1, last_fight = 0, pulls = 3, kills = 0, down = {} }
    memory.stop, memory.phase, memory.since = 1, "ready", 20001
    for t = 20001, 20001 + 4 * 200 do
      memory.heard = { degmir = { time = t / 4, map = 34, role = "healer", close = true } }
      decide({ tick = t, time = t / 4, guid = "0000000000000401", map = 34, x = 100, y = 0, z = -26, facing = 0,
               health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 29, class = 1, money = 10000, free_slots = 20,
               items = {}, objects = {}, errands = {}, presses = {}, auras = {},
               units = { { guid = "F130000600000001", entry = 1706, name = "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 900, max_health = 900,
                           x = 130, y = 0, z = -26, distance = 30, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0, level = 24 } },
               party = { { name = "Degmir", guid = "0000000000000402", unit = 0, in_view = true, online = true, distance = 3, x = 97, y = 0, z = -26,
                           health = 900, max_health = 900, power = 1000, max_power = 1000, power_type = 0, level = 29, dead = false } },
               in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
    end
    return has("no pull yet: tank sick"), has("standing still"), table.concat(said, " | ")
  end
  local no_pull, still, text = held(true)
  expect(no_pull and not still, "the tank sick for 200 s: no pull, and no standstill", text)
end
if bad > 0 then error("failed: " .. bad) end
