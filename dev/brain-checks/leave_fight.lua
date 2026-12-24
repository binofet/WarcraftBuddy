-- On the way out with no stops left, a fight by the meeting place keeps us
-- on our way out: the run ends once all are out, not back in (dga
-- Gnomeregan 2026-12-24 02:30:11: a Caverndeep Invader at the door turned
-- the phase to "fight", and the leader took the party back in to "no stops
-- left").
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

local ME = "0000000000000156"
local function leader_out(tick, units)
  local o = obs_of(tick, ME, 0, -232.8, 1566.0, 76.9)
  o.is_leader, o.party_leader = true, ME
  o.units = units or {}
  o.in_combat = units ~= nil and #units > 0
  for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = -232, y = 1567, z = 77, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 26, dead = false }
  end
  return o
end
base("Ragdan")
wb.combo_points = function() return 0 end
memory.woke, memory.inside, memory.phase = "used", true, "leave"
memory.stop = 99
memory.on_map, memory.arrived = 0, 0
memory.run = { n = 1, at = 1, last_fight = 0, pulls = 10, kills = 12, down = {} }
memory.heard = {}
for _, n in ipairs({ "ragmir", "ragtok", "ragsyn", "ragbol" }) do memory.heard[n] = { time = 9999, map = 0, role = "damage" } end
local foe = { guid = "f130000000000001", entry = 1, name = "Invader", hostile = true, dead = false, health = 900, max_health = 900,
              x = -230, y = 1566, z = 77, distance = 3, target = ME, in_combat = true, level = 26, unit_flags = 0, npc_flags = 0,
              dynamic_flags = 0, faction = 16, power = 0, max_power = 0, power_type = 1, moving = false, casting_spell = 0, cast_remaining = 0 }
for t = 40000, 40008 do memory.now = t / 4 decide(leader_out(t, { foe })) end
expect(memory.phase == "leave", "a fight outside on the way out: still on our way out", tostring(memory.phase))
for t = 40009, 40020 do memory.now = t / 4 decide(leader_out(t)) end
expect(has("run 1 end") and not has("in: entering"), "after it: the run ends, nobody goes back in", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
