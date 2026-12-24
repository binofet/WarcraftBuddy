-- A member inside with no group, the leader inside another copy: it goes out
-- after fifteen seconds; outside it does not go back in until it is grouped.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local moves, said = {}, {}
local none = function() end
wb = setmetatable({ name = "Hoxsyn", log = function(s) said[#said + 1] = s end, move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } return true end,
  spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
  spawns = function() return {} end }, { __index = function() return none end })
memory = { shop = false }
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local brd = include("instances").instances.brd
local function step(tick, map, p, party)
  memory.now = tick / 4
  on_message("hoxdan", string.format("st ready 230 500 -20 -70 none 500 -20 -70 none 0 0"))
  decide({ tick = tick, time = tick / 4, guid = "0000000000000688", map = map, x = p.x, y = p.y, z = p.z, facing = 0, health = 900, max_health = 900, power = 100, max_power = 100,
    power_type = 3, level = 60, class = 4, money = 0, free_slots = 9, items = {}, units = {}, objects = {}, party = party or {}, errands = {}, presses = {}, auras = {},
    in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
end
local function went(x) for _, m in ipairs(moves) do if m.x == x then return true end end return false end
local inside = { x = 470, y = 5, z = -70 }
for tick = 1, 50 do step(tick, 230, inside) end
expect(not went(brd.exit.x), "it waits a while for the invitation")
for tick = 51, 110 do step(tick, 230, inside) end
expect(went(brd.exit.x), "then goes out of the copy it is alone in")
local why_out = 0 for _, l in ipairs(said) do if string.find(l, "to the door at", 1, true) and string.find(l, "out: alone in a copy", 1, true) then why_out = why_out + 1 end end
expect(why_out == 1, "the walk to the door says why, once", table.concat(said, " | "))
moves = {}
for tick = 111, 170 do step(tick, 0, brd.outside.meet) end
expect(not went(brd.outside.door.x), "outside with no group it stays out")
local lead = { { name = "Hoxdan", guid = "0000000000000685", is_leader = true, online = true, in_view = false, health = 1, max_health = 1, power = 0, max_power = 0, power_type = 1, dead = false } }
for tick = 171, 200 do step(tick, 0, brd.outside.meet, lead) end
expect(went(brd.outside.door.x), "and goes in once it is grouped")
-- The leader on its way from the meeting place to a gate farther than six
-- yards keeps on to the gate.
wb.name = "Nordan"
memory = { shop = false, phase = "enter", since = 200, run = { n = 1 }, heard = {} }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local gate = include("instances").instances.strat.outside
local four = {}
for i, n in ipairs({ "Normir", "Nortok", "Norsyn", "Norbel" }) do
  four[i] = { name = n, guid = "000000000000070" .. i, online = true, in_view = true, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 3, dead = false,
    distance = 5, x = gate.meet.x, y = gate.meet.y, z = gate.meet.z }
end
moves = {}
for tick = 201, 230 do step(tick, 0, { x = gate.meet.x - 2, y = gate.meet.y - 14, z = gate.meet.z }, four) end
expect(went(gate.door.x) and not went(gate.meet.x) and memory.phase == "enter", "past the meeting place the leader goes on to the gate", memory.phase)
if bad > 0 then error("failed: " .. bad) end
