-- Killed outside a dungeon, the five rise together (dungeon/rise.lua; Husdan's
-- five at the Deadmines' mine, 2026-12-26 09:40).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, told, up, moved = {}, {}, 0, nil
local none = function() end
wb = setmetatable({ name = "Berzin", log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
  spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
  spawns = function() return {} end, items = function() return {} end, cooldown = function() return 0 end, mounted = function() return false end,
  path = function() return { length = 10, points = {} } end, move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end,
  tell = function(n, t) told[#told + 1] = n .. " " .. t end, reclaim = function() up = up + 1 end }, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
on_input("instance dm")
local tick, at = 9000, { x = -11150, y = 1540, z = 30 }
local function has(l, t) for _, s in ipairs(l) do if string.find(s, t, 1, true) then return s end end end
local function look(t)
  tick = tick + 1
  local o = { tick = tick, time = tick / 4, guid = "me", map = 0, x = at.x, y = at.y, z = at.z, facing = 0, health = 1, max_health = 600, power = 0, max_power = 100, power_type = 0,
    base_mana = 0, level = 25, class = 8, race = 8, money = 10000, free_slots = 9, items = {}, units = {}, errands = {}, presses = {}, auras = {}, objects = {}, bar = {}, cooldowns = {},
    loot = {}, quests = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = true,
    corpse = { map = 0, x = -11195, y = 1573, z = 28, same_map = true, distance = math.sqrt((at.x + 11195) ^ 2 + (at.y - 1573) ^ 2), wait = 0 }, party = {} }
  for i, n in ipairs({ "Husdan", "Berbel", "Desfay", "Bertok" }) do o.party[i] = { guid = "g" .. i, name = n, health = 1, max_health = 700, dead = false, map = 0, x = -11000, y = 1470, z = 40 } end
  for k, v in pairs(t or {}) do o[k] = v end
  memory.now = o.time
  decide(o)
end
memory.on_map, memory.arrived, memory.now = 0, 0, tick / 4
on_message("Husdan", "rise coming")
for _ = 1, 14 do look() end
expect(moved and has(told, "rise coming"), "on the way to the body: said", table.concat(told, " | "))
at = { x = -11195, y = 1573, z = 28 }
for _ = 1, 100 do if tick % 20 == 0 then on_message("Husdan", "rise coming") end if moved then at = { x = moved.x, y = moved.y, z = moved.z } end look() end
expect(up == 0 and has(said, "waiting for Husdan") or up == 0 and has(said, "waiting for husdan"), "at the body, another still coming: not yet, and said for whom", up .. " " .. table.concat(said, " | "))
expect(has(told, "rise ready"), "and we say that we are ready", table.concat(told, " | "))
for _ = 1, 900 do if tick % 20 == 0 then on_message("Husdan", "rise coming") end look() end
expect(up == 0 and not has(said, "no nearer"), "four minutes of it: no asking to be placed, no spirit healer", table.concat(said, " | "))
on_message("Husdan", "rise ready") look()
expect(up > 0, "the last one ready: up", up)
up = 0 on_message("Husdan", "rise coming")
for _ = 1, 80 do look() end
expect(up > 0, "one who says no more of it: not waited for", up)
-- The server's wait for a body, a minute at the door: stood out, not "no nearer".
said, up = {}, 0
for _ = 1, 240 do look({ corpse = { map = 0, x = -11195, y = 1573, z = 28, same_map = true, distance = 20, wait = 30 } }) end
expect(up == 0 and not has(said, "no nearer"), "the server's wait: a minute stood out at the body", table.concat(said, " | "))
-- Stuck at the graveyard, held by "rest", let go: the way afresh, not stuck again at once.
said, memory.rising, memory.died = {}, nil, nil
at = { x = -10547, y = 1197, z = 31 }
for _ = 1, 200 do look() end
expect(has(said, "no nearer"), "standing at the graveyard: asks to be placed", table.concat(said, " | "))
said, tick, moved = {}, tick + 20, nil
for _ = 1, 8 do look() end
expect(moved and not has(said, "no nearer"), "after a rest: walks again", table.concat(said, " | "))
at = { x = -11195, y = 1573, z = 28 }
-- Stuck: waited for when it is the healer.
local function stuck(role)
  memory.rising, memory.died, up = nil, nil, 0
  for i = 1, 160 do
    if i % 12 == 1 then on_message("Berbel", "hi 0 " .. role .. " 1 0 0 0 1 0 d 1 10000 - 0 d 30.0 - 0") on_message("Berbel", "rise stuck") end
    look()
  end
  return up
end
expect(stuck("healer") == 0, "the healer stuck: waited for", up)
expect(stuck("damage") > 0, "another stuck: not waited for, the healer raises it", up)
-- 35 yards from the body and no way nearer: near enough for the server.
memory.rising, memory.died, up, said, told = nil, nil, 0, {}, {}
at = { x = -11195 - 35, y = 1573, z = 28 }
for _ = 1, 200 do look() end
expect(up > 0 and not has(said, "PLACE US"), "35 yards off and no nearer: up from there", up .. " " .. table.concat(said, " | "))
memory.rising, memory.died, up = nil, nil, 0
at = { x = -11195 - 45, y = 1573, z = 28 }
for _ = 1, 200 do look() end
expect(up == 0 and has(said, "PLACE US") and has(told, "rise stuck"), "45 yards off: asks to be placed, and tells the others", up)
at = { x = -11195, y = 1573, z = 28 }
-- Killed by players: up only when none has been in sight for a minute.
do
  local FOE = { guid = "p1", is_player = true, hostile = true, dead = false, x = -11150, y = 1560, z = 28, distance = 45, health = 900, max_health = 900, level = 21, unit_flags = 8, auras = {} }
  local function wait(n, with, by)
    memory.rising, memory.died, up, said = nil, nil, 0, {}
    at = { x = -11195, y = 1573, z = 28 }
    look({ dead = true, ghost = false, corpse = false, units = { { guid = by and "p2" or "c2", is_player = by, hostile = true, dead = false, distance = 3, x = at.x, y = at.y, z = at.z, health = 9, max_health = 9, level = 20, entry = by and 0 or 5, unit_flags = 0 } } })
    local first
    for i = 1, n do look({ units = i <= with and { FOE } or {} }) if up > 0 and not first then first = i end end
    return first
  end
  local i = wait(500, 100, true)
  expect(i and i >= 338 and i < 420, "players by the body: up a minute after the last", i)
  expect(has(said, "not up until a minute") and has(said, "a minute with none of theirs"), "and said", table.concat(said, " | "))
  i = wait(300, 300, false)
  expect(i and i < 100, "killed by creatures, a player passing: up at once", i)
  i = wait(300, 0, true)
  expect(i and i < 100, "killed by players, none in sight now: up at once", i)
  local rise = include("rise")
  memory.chance = { key = "dm" }
  local died, o = { by_players = true, at_body = 1000 }, { tick = 1000 + 372 * 4 + 1, units = { FOE } }
  expect(rise.players(o, died, none) and memory.chance.crowded == "players of the other side by our bodies", "a five that met by itself: given up then, not up", tostring(memory.chance.crowded))
  memory.chance = nil
  i = wait(1700, 1700, true)
  expect(i and i > 1488 and i < 1600, "never a quiet minute: up all the same after the longest wait that ended well", i)
end
memory.rising, up = "x", 0
expect(pcall(look), "memory.rising of another shape: no error", "")
if bad > 0 then error("failed: " .. bad) end
