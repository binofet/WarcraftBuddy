-- The dungeon party's leader, outside, on the way to the meeting place at the
-- door with a goal set: it walks. (bb19264: a goal once made clear() return at
-- once every tick, and the party stood still for 25 minutes.) Then: standing
-- still for a minute with nothing to wait for is said and acted on.
-- dungeon/party.lua against a stand-in for the harness.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local moves, said = {}, {}
local none = function() end
wb = setmetatable({
  name = "Ragdan",
  move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
  log = function(text) said[#said + 1] = text end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
}, { __index = function() return none end })
memory = { shop = false }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()

-- 100 yards short of the Wailing Caverns meeting place, alone, nothing about.
local function at(tick, x, y)
  return { tick = tick, time = tick / 4, guid = "0000000000000156", map = 1, x = x, y = y, z = 16.1, facing = 0,
           health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 20, class = 1,
           money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
           in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end
for tick = 1, 40 do decide(at(tick, -740.1, -2314.2)) end
local last = moves[#moves]
expect(last ~= nil and math.abs(last.x + 740.1) < 6 and math.abs(last.y + 2214.2) < 6,
       "the leader with a goal walks to it", last and string.format("%.0f %.0f", last.x, last.y) or "no move")

-- It does not get there (the stand-in never moves it): after a minute it says
-- it has stalled and sets off again.
local function stalls() local n = 0 for _, t in ipairs(said) do if string.find(t, "stalled:") then n = n + 1 end end return n end
for tick = 41, 300 do decide(at(tick, -740.1, -2314.2)) end
expect(stalls() == 1, "standing a minute on the way is said once", stalls())
local before = #moves
for tick = 301, 340 do decide(at(tick, -740.1, -2314.2)) end
expect(#moves > before, "and it sets off again", #moves - before)

-- At the door, waiting for one who is not in the party yet: a named reason,
-- not a stall.
said, moves = {}, {}
memory = { shop = false }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 400 do
  memory.heard.ragmir = { time = tick / 4, map = 1, role = "healer", close = true }
  decide(at(tick, -740.1, -2214.2))
end
local waiting = false
for _, t in ipairs(said) do if string.find(t, "at the door, waiting: ragmir") then waiting = true end end
expect(waiting, "it waits at the door for ragmir", table.concat(said, " | "))
expect(stalls() == 0, "waiting at the door for a member is not a stall", stalls())

-- A member, Ragmir, in a group: led by Joel's character it stays; led by
-- Ragtok (one of ours, left over from a restart) it leaves for Ragdan's.
local function grouped(head)
  local left = 0
  said, moves = {}, {}
  memory = { shop = false }
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Ragmir"
  wb.leave_party = function() left = left + 1 end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  for tick = 1, 80 do
    local o = at(tick, -740.1, -2214.2)
    o.guid, o.class = "0000000000000157", 5
    o.party = { { name = head, guid = "0000000000000999", is_leader = true, in_view = true, distance = 5,
                  x = -742, y = -2214, z = 16.1, health = 900, max_health = 900, dead = false } }
    decide(o)
  end
  return left
end
expect(grouped("Moistmuffin") == 0, "a group led by Joel's character is not left", grouped("Moistmuffin"))
expect(grouped("Ragtok") > 0, "a group led by another of ours is left", grouped("Ragtok"))

-- The leader hears from a member that a boss died out of its sight (Greenskin,
-- Deadmines run 4): counted once, and the stop is done.
said = {}
memory = { shop = false }
for k in pairs(inc) do inc[k] = nil end
wb.name = "Ragdan"
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
decide(at(1, -740.1, -2214.2))
memory.run = memory.run or {}
on_message("Ragbol", "down 3674")
on_message("Ragsyn", "down 3674")
local heard = 0
for _, t in ipairs(said) do if string.find(t, "boss down Skum (seen by ragbol)", 1, true) then heard = heard + 1 end end
expect(heard == 1 and memory.run.bosses == 1 and memory.run.down[3674], "a boss down seen by a member counts once", table.concat(said, " | "))

-- And a member who sees that boss dead tells the leader, once.
local told = {}
memory = { shop = false }
for k in pairs(inc) do inc[k] = nil end
wb.name = "Ragbol"
wb.tell = function(to, text) if string.find(text, "^down") then told[#told + 1] = to .. " " .. text end end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 40 do
  local o = at(tick, -740.1, -2214.2)
  o.units = { { guid = "00000000000a0001", entry = 3674, name = "Skum", dead = true, hostile = true, x = -730, y = -2214, z = 16.1, distance = 10 } }
  decide(o)
end
expect(#told == 1 and told[1] == "ragdan down 3674", "a member who sees a boss dead tells the leader once", table.concat(told, " | "))

-- Joel's warrior leading his four on dungeon/escort.lua in Blackrock Depths:
-- they say nothing over the bus, so their party frames decide. A pack 25
-- yards off is pulled only with the healer's mana up and nobody dead.
local function joel(power, dead, ticks)
  said, moves = {}, {}
  memory = { shop = false }
  for k in pairs(inc) do inc[k] = nil end
  wb.name = "Joel"
  wb.approach = function() return true end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local phases = {}
  for tick = 1, ticks or 60 do
    local o = at(tick, 592, 25)
    o.map, o.z, o.level, o.health, o.max_health, o.objects = 230, -72, 56, 5000, 5000, {}
    o.units = { { guid = "0000000000000a10", name = "Arlen", class = 5, is_player = true, in_party = true, hostile = false,
                  x = 588, y = 25, z = -72, distance = 4, health = 3000, max_health = 3000, unit_flags = 0, auras = {} },
                { guid = "f130000000000c01", entry = 8891, hostile = true, x = 617, y = 25, z = -72, distance = 25,
                  health = 4000, max_health = 4000, level = 52, unit_flags = 0, auras = {} } }
    o.party = { { name = "Arlen", guid = "0000000000000a10", online = true, in_view = true, distance = 4, x = 588, y = 25, z = -72,
                  health = dead and 0 or 3000, max_health = 3000, power = power, max_power = 4000, power_type = 0, dead = dead, unit = 1 } }
    decide(o)
    phases[memory.phase or "none"] = true
  end
  return phases
end
expect(not joel(1200).pull, "the healer at 30% mana: no pull", "pulled")
expect(joel(4000).pull, "the healer full: the pack is pulled", "no pull")
expect(not joel(4000, true).pull, "the healer dead: no pull", "pulled")

if bad > 0 then error("failed: " .. bad) end
