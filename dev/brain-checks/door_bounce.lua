-- Through a door and straight back (dgh SFK, 2026-12-23 21:48:12-21:48:40):
-- all five came through together, read the leader's word from before as the
-- leader still being on the other side, and walked back through, every four
-- seconds. (The leader's seeking by the exit: nearing.lua 3d.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local moves, said = {}, {}
local none = function() end
local function stub(name)
  moves, said = {}, {}
  wb = setmetatable({ name = name, move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } return true end,
    log = function(s) said[#said + 1] = s end, say = function(s) said[#said + 1] = s end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
end
local sfk = nil
local function near_exit()
  for _, m in ipairs(moves) do if (m.x - sfk.exit.x) ^ 2 + (m.y - sfk.exit.y) ^ 2 < 64 then return true end end
  return false
end
local leader = { { name = "Ragdan", guid = "0000000000000500", is_leader = true, online = true, in_view = false, health = 900, max_health = 900,
                   power = 0, max_power = 100, power_type = 1, dead = false, level = 26 } }
local function step(tick, map, p, party, class)
  memory.now = tick / 4
  decide({ tick = tick, time = tick / 4, guid = "0000000000000501", map = map, x = p.x, y = p.y, z = p.z, facing = 0, health = 900, max_health = 900,
    power = 1500, max_power = 1500, power_type = 0, level = 26, class = class or 5, money = 0, free_slots = 9, items = {}, units = {}, objects = {},
    party = party, errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
end

-- 1. A member just come in: the leader's last word (from before, map 0) does
--    not send it back out; word sent since (map 0 again) does.
stub("Ragmir")
memory = { shop = false, instance = "sfk" }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
sfk = include("instances").instances.sfk
local landing = { x = -229.1, y = 2109.2, z = 76.9 }
for tick = 1, 8 do step(tick, 0, sfk.outside.meet, leader) end
memory.now = 2.25
on_message("ragdan", "st ready 0 -232 1568 77 none -232 1568 77 none 0 0")
for tick = 10, 40 do step(tick, 33, landing, leader) end
expect(not near_exit(), "just in, the leader's word from before: not back out", #moves .. " moves")
memory.now = 10.5
on_message("ragdan", "st ready 0 -232 1568 77 none -232 1568 77 none 0 0")
for tick = 42, 60 do memory.now = tick / 4 step(tick, 33, landing, leader) end
expect(near_exit(), "word sent since that the leader is outside: out to it", #moves .. " moves")

-- 2. Just in, the leader's spot past the exit (dgh SFK 22:34:55: a
--    first step off the landing took a member back out): the first steps go
--    twelve yards in, away from the exit, not toward it.
stub("Ragmir")
memory = { shop = false, instance = "sfk" }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 8 do step(tick, 0, sfk.outside.meet, leader) end
moves = {}
for tick = 10, 40 do
  memory.now = tick / 4
  on_message("ragdan", "st ready 33 -236 2098 77 none -236 2098 77 none 0 0")
  step(tick, 33, landing, leader)
end
local first = moves[1]
local away = first and ((first.x - sfk.exit.x) ^ 2 + (first.y - sfk.exit.y) ^ 2) > 100 and first.y > sfk.exit.y
expect(away, "just in: the first step is twelve yards clear of the exit", first and string.format("%.1f %.1f", first.x, first.y) or "no move")

-- 3. At the exit, which does not take us: the step back is eight yards
--    toward the first stop, not the whole way to it (dgh Gnomeregan
--    2026-12-24 17:41-17:43: Ragsyn stepped back 170 yards' worth, into
--    the Irradiated ones).
stub("Ragmir")
memory = { shop = false, instance = "sfk" }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 8 do step(tick, 0, sfk.outside.meet, leader) end
memory.inside_at = nil
moves = {}
for tick = 400, 480 do
  memory.now = tick / 4
  on_message("ragdan", "st ready 0 -232 1568 77 none -232 1568 77 none 0 0")
  step(tick, 33, sfk.exit, leader)
end
local farthest, stepped = 0, false
for _, m in ipairs(moves) do
  local d = math.sqrt((m.x - sfk.exit.x) ^ 2 + (m.y - sfk.exit.y) ^ 2)
  if d > farthest then farthest = d end
  if d > 6 then stepped = true end
end
expect(stepped and farthest <= 9, "the exit does not take us: a step back of eight yards, no farther", string.format("%.1f yards, %d moves", farthest, #moves))
if bad > 0 then error("failed: " .. bad) end
