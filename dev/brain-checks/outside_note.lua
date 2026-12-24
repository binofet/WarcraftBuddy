-- One of us outside while the leader is inside, past five minutes: the
-- leader says so once a minute, and the member says whether it has a route
-- to the door (dgh, 2026-12-24: Ragsyn outside Shadowfang Keep 00:14-01:52
-- with no route in, and no line said so).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function base(name, path)
  said = {}
  wb = setmetatable({
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() return true end,
    path = path or function() return { length = 10, points = 2 } end, sight = function() return true end, spell = function() return nil end,
  }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, map, x, y, z)
  return { tick = tick, time = tick / 4, guid = guid, map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 100, power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end

-- 1. The leader inside, Ragsyn heard on map 0 for six minutes: said.
base("Ragdan")
memory.woke, memory.inside, memory.phase, memory.stop = "used", true, "walk", 3
memory.on_map, memory.arrived = 33, 0
memory.run = { n = 1, at = 1, last_fight = 0, pulls = 10, down = {} }
local o = obs_of(40000, "0000000000000156", 33, -240, 2160, 100)
o.is_leader, o.party_leader = true, "0000000000000156"
o.party[1] = { name = "Ragsyn", guid = "0000000000000158", unit = 255, in_view = false, online = true, distance = 500, x = -246, y = 1616, z = 0,
               health = 900, max_health = 900, power = 0, max_power = 100, power_type = 2, level = 26, dead = false }
memory.heard = { ragsyn = { time = 9999, map = 0 } }
memory.out_members = { ragsyn = { at = 10000 - 360, said = 0 } }
memory.now = o.time
decide(o)
expect(has("ragsyn has been outside 6 minutes, on map 0"), "the leader says who has been outside six minutes", table.concat(said, " | "))
-- 2. Four minutes: not yet.
base("Ragdan")
memory.woke, memory.inside, memory.phase, memory.stop = "used", true, "walk", 3
memory.on_map, memory.arrived = 33, 0
memory.run = { n = 1, at = 1, last_fight = 0, pulls = 10, down = {} }
memory.heard = { ragsyn = { time = 9999, map = 0 } }
memory.out_members = { ragsyn = { at = 10000 - 240, said = 0 } }
decide(o)
expect(not has("has been outside"), "four minutes: nothing said yet", table.concat(said, " | "))
-- 3. The member outside six minutes, its path to the door ending short: says no route.
base("Ragsyn", function() return { length = 0, points = 2, partial = true } end)
memory.woke = "used"
memory.outdoor_at, memory.outdoor_last, memory.outdoor_said = 10000 - 360, 10000 - 1, 0
memory.on_map, memory.arrived = 0, 0
local m = obs_of(40000, "0000000000000158", 0, -246.1, 1616.0, 73.3)
m.party[1] = { name = "Ragdan", guid = "0000000000000156", unit = 255, in_view = false, online = true, distance = 500, x = -240, y = 2160, z = 0,
               health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, level = 26, dead = false, is_leader = true }
m.party_leader = "0000000000000156"
memory.now = m.time
on_message("Ragdan", "st walk 33 -240.0 2160.0 100.0 none -240.0 2160.0 100.0 none 0 0 0")
decide(m)
expect(has("outside 6 minutes, the leader inside; route to the door: none (it ends short); at -246 1616 73"), "the member says it has no route",
       table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
