-- A roll is answered after a time of its own, none in a fight before the
-- server's minute runs out, and the leader waits for the last one (ponder.lua).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local votes, said
local none = function() end
local NAMES = { "Ragdan", "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }
local function base(i, facts)
  votes, said = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local now = 0
  wb = setmetatable({ name = NAMES[i], log = function(s) said[#said + 1] = s end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, sight = function() return true end, skills = function() return {} end,
    item = function() return facts ~= false and { name = "Pagan Vest", class = 4, subclass = 1, inventory_type = 5, quality = 2, required_level = 90, stats = {}, classes = 2047 } or nil end,
    item_name = function() return "Pagan Vest" end, path = function() return { partial = false, length = 4, points = {} } end,
    roll = function(_, slot, vote) votes[#votes + 1] = { slot = slot, vote = vote, tick = wb.at } end, move_to = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance rfk")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 47, 0
end
local function tick(i, t, fight, free)
  local g = string.format("%016x", 0x8af + i)
  local party = {}
  for k, n in ipairs(NAMES) do
    if k ~= i then party[#party + 1] = { name = n, guid = string.format("%016x", 0x8af + k), unit = 1 + #party, online = true, in_view = true, x = k, y = 0, z = 0, distance = 1, health = 900, max_health = 900,
      power = 0, max_power = 100, power_type = 1, level = 34, dead = false } end
  end
  wb.at = t
  local o = { tick = 1000 + t, time = 250 + t / 4, guid = g, map = 47, x = i, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 1, base_mana = 0,
    level = 34, class = i == 1 and 1 or 4, race = 2, money = 0, free_slots = free or 9, errands = {}, auras = {}, objects = {}, presses = {}, items = {}, bar = {}, units = {},
    in_combat = fight or false, moving = false, move_remaining = 0, dead = false, ghost = false, party = party }
  memory.now = o.time
  decide(o)
end
local function offer(slot, item) on_roll("f1", slot, item or 9492, 7) end

local when = {}
for i = 1, 5 do
  base(i) tick(i, 1) offer(0)
  for t = 2, 70 do tick(i, t) end
  when[i] = votes[1] and #votes == 1 and (votes[1].tick - 2) / 4 or -1
end
local sorted = { unpack(when) } table.sort(sorted)
local apart = sorted[1] >= 3 and sorted[5] <= 12
for i = 2, 5 do if sorted[i] - sorted[i - 1] < 1 then apart = false end end
expect(apart, "five of us, one item: each once, three seconds or more after it is offered, no two within a second", table.concat(when, " "))
base(2) tick(2, 1) offer(0, 9492) offer(1, 4411) offer(2, 4412)
for t = 2, 100 do tick(2, t) end
local ts = {} for _, v in ipairs(votes) do ts[#ts + 1] = v.tick end
expect(#votes == 3 and ts[1] >= 14 and ts[1] ~= ts[2] and ts[2] ~= ts[3] and ts[3] <= 80, "three items: each once, not all in one look", table.concat(ts, " "))
base(2) tick(2, 1) offer(0)
for t = 2, 120 do tick(2, t, true) end
expect(#votes == 0, "in a fight: none", #votes)
for t = 121, 124 do tick(2, t) end
expect(#votes == 1, "the fight over: at once", #votes)
base(2) tick(2, 1) offer(0)
for t = 2, 241 do tick(2, t, true) end
expect(#votes == 1 and votes[1].tick >= 200 and votes[1].tick < 240, "a fight that does not end: before the minute is over", votes[1] and votes[1].tick)
base(2, false) tick(2, 1) offer(0)
for t = 2, 241 do tick(2, t) end
expect(#votes == 1, "an item never described: answered within the minute too", #votes)
base(2) tick(2, 1, false, 0) offer(0)
for t = 2, 70 do tick(2, t, false, 0) end
expect(#votes == 1 and votes[1].vote == "pass" and votes[1].tick >= 14, "bags full: passed on, after a time too", votes[1] and votes[1].vote .. " " .. votes[1].tick)
base(2) memory.rolls_later = "x" memory.rolls_until = {} tick(2, 1) offer(0)
local ok, err = pcall(function() for t = 2, 70 do tick(2, t) end end)
expect(ok and #votes == 1, "kept things of another shape: no error", err or #votes)
-- The leader, no stop left.
base(1) tick(1, 1) memory.stop = 99 memory.run = { n = 1, instance = "rfk", down = setmetatable({}, { __index = function() return true end }), back = setmetatable({}, { __index = function() return true end }) }
offer(0) tick(1, 2)
local early, left
for t = 3, 220 do tick(1, t) if memory.phase == "leave" then left = left or t end end
early = left and left < 2 + 4 * (11 + 30)
expect(left and not early and left <= 62 + 4 * 30, "the leader leaves half a minute after the last of us has answered", tostring(left) .. " " .. tostring(memory.phase) .. " " .. table.concat(said, " | "))
base(1) tick(1, 1) memory.stop = 99 memory.run = { n = 1, instance = "rfk", down = setmetatable({}, { __index = function() return true end }), back = setmetatable({}, { __index = function() return true end }) }
tick(1, 2) tick(1, 3)
expect(memory.phase == "leave", "nothing rolled for: out at once", memory.phase)
if bad > 0 then error("failed: " .. bad) end
