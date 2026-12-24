-- raid/raise.lua: a priest out of a fight raises the dead in reach, once each
-- fifteen seconds, never in a fight; and party.lua's tank netted on the way
-- back with a pull calls the fight where it stands.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local cast, said, told, released, taken, offer = {}, {}, {}, 0, 0, nil
local SPELLS = { { id = 1, name = "Resurrection", level = 60 } }
local none = function() end
wb = setmetatable({ name = "Maldan", log = function(t) said[#said + 1] = t end, tell = function(n, t) told[n] = t end,
  spellbook = function() return SPELLS end, spell_count = function() return #SPELLS end,
  spell = function() return { name = "Resurrection", cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, range = 30, dispel = 0, auras = {}, effects = {}, targets = {} } end,
  cast = function(id, guid) cast[#cast + 1] = guid return true end, items = function() return {} end, release = function() released = released + 1 end,
  resurrect_offer = function() if offer then return offer, "Malmir" end end, accept_resurrect = function() taken = taken + 1 end,
  move_to = function() return true end }, { __index = function() return none end })
for _, n in ipairs({ "uses", "auras", "skills", "talents", "sellers", "services", "spawns" }) do wb[n] = function() return {} end end
for _, n in ipairs({ "combo_points", "cooldown", "talent_points" }) do wb[n] = function() return 0 end end
local function look(tick, more)
  local o = { tick = tick, time = tick / 4, guid = "0000000000000001", map = 230, x = 500, y = -50, z = -62, facing = 0, class = 5, level = 60, health = 4000, max_health = 4000,
    power = 900, max_power = 1000, power_type = 0, base_mana = 900, money = 0, free_slots = 9, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, bar = {},
    objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local body = { guid = "d1", is_player = true, hostile = false, dead = true, health = 0, max_health = 4000, distance = 10, x = 505, y = -50, z = -62, class = 1, unit_flags = 0 }
memory = {}
local raise = include("raid/raise")
expect(not raise.run(look(1, { units = { body }, in_combat = true })) and #cast == 0, "nobody is raised in a fight")
expect(raise.run(look(10, { units = { body } })) and cast[1] == "d1", "out of it a priest raises the dead", cast[1])
raise.run(look(30, { units = { body } }))
expect(#cast == 1, "not the same one again at once", #cast)
local to
wb.approach = function(guid, yards) to = guid .. " " .. yards return true end
raise.run(look(64, { units = { body } }))
expect(to == "d1 4" and #cast == 1, "cast to the end and still dead: up to the body", to)
body.distance = 4
raise.run(look(72, { units = { body } }))
expect(#cast == 2, "and raised again from there", #cast)
body.distance = 10

-- The dead tank with a healer standing waits, and takes the offer.
memory = { shop = false, heard = { malmir = { time = 1, map = 230, role = "healer", dead = false } } }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local healer = { name = "Malmir", guid = "h1", online = true, in_view = true, dead = false, health = 4000, max_health = 4000, power = 900, max_power = 1000, power_type = 0, distance = 9, x = 500, y = -40, z = -62 }
for tick = 1, 100 do memory.now = tick / 4 decide(look(tick, { class = 1, power_type = 1, dead = true, health = 0, party = { healer } })) end
expect(released == 0, "no release while a healer stands", released)
offer = "h1"
decide(look(101, { class = 1, power_type = 1, dead = true, health = 0, party = { healer } }))
expect(taken == 1, "the offer is taken", taken)

-- The healer stands but does not come (dgh SFK 22:48-22:50: the priest set
-- out on the wall above the door): no release on a timer, five minutes on;
-- the healer's word "release" lets go.
offer, released = nil, 0
memory = { shop = false, heard = { malmir = { time = 1, map = 230, role = "healer", dead = false } } }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
for tick = 1, 1300 do memory.now = tick / 4 decide(look(tick, { class = 1, power_type = 1, dead = true, health = 0, party = { healer } })) end
expect(released == 0, "five minutes dead, a raiser alive: no release of our own", released)
on_message("Malmir", "release")
for tick = 1301, 1310 do memory.now = tick / 4 decide(look(tick, { class = 1, power_type = 1, dead = true, health = 0, party = { healer } })) end
expect(released > 0, "the healer's word: released", released)

-- The healer's side: one dead on another map for four minutes is told.
told, said = {}, {}
wb.name = "Malmir"
memory = { shop = false, heard = { maldan = { time = 1, map = 230, role = "tank", dead = true } } }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local tank = { name = "Maldan", guid = "t1", online = true, in_view = false, dead = true, health = 0, max_health = 4000, power = 0, max_power = 100, power_type = 1 }
for tick = 1, 1000 do
  memory.now = tick / 4
  memory.heard.maldan = { time = tick / 4, map = 230, role = "tank", dead = true }
  decide(look(tick, { map = 0, x = -233, y = 1578, z = 93, party = { tank } }))
end
local told_release = false
for _, l in ipairs(said) do if string.find(l, "maldan dead on map 230, we on map 0 for four minutes: told to release", 1, true) then told_release = true end end
expect(told_release, "the healer away four minutes tells the dead to release", table.concat(said, " | "))
wb.name = "Maldan"

-- Netted 45 yards from the anchor with a pull behind it; the anchor carries
-- no height, as most planned ones do (08:58: the leader threw on every tick).
SPELLS, offer, said = {}, nil, {}
memory = { shop = false, phase = "pull", since = 1, plan = "far", anchor = { x = 500, y = -5 }, run = { n = 1, at = 1, down = {}, pulls = 1 }, fighting = 1, inside = true, woke = "used" }
for k in pairs(inc) do inc[k] = nil end
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local foe = { guid = "f130000000000001", entry = 8890, name = "Anvilrage Warden", hostile = true, dead = false, health = 9000, max_health = 9000, distance = 4, bearing = 0, x = 503, y = -50, z = -62,
  unit_flags = 0x80000, power_type = 1, power = 0, max_power = 0, target = "0000000000000001", targeting_me = true, level = 54, class = 0, moving = false }
for tick = 20, 24 do memory.now = tick / 4 decide(look(tick, { class = 1, power_type = 1, power = 100, rooted = true, in_combat = true, units = { foe } })) end
expect(memory.phase == "fight" and memory.anchor and memory.anchor.y == -50, "a netted tank fights where it stands and moves the anchor there", tostring(memory.phase) .. " " .. table.concat(said, "|"))
if bad > 0 then error("failed: " .. bad) end
