-- Inside one dungeon, ordered to another: out by this one's exit first
-- (dungeon/other.lua; the Horde 61s, 2026-12-25 18:01:15).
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


local rows = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances
local E = rows.ramps.exit
local function near_exit(went) for _, p in ipairs(went) do if math.abs(p[1] - E.x) < 1 and math.abs(p[2] - E.y) < 1 then return true end end return false end
local function scene(me, order, map, leader_map)
  base(me)
  local went = {}
  wb.move_to = function(x, y) went[#went + 1] = { x, y } return true end
  on_input("instance " .. order)
  memory.shop, memory.woke, memory.on_map, memory.arrived, memory.inside = false, "used", map, 0, true
  memory.unreachable = string.format("%d:%d", math.floor(rows.bf.outside.door.x), math.floor(rows.bf.outside.door.y))
  for t = 1, 60 do
    local o = obs_of(40000 + t, me == "Ragdan" and "0000000000000156" or "0000000000000157", map, -1340, 1650, 68)
    o.level = 62
    memory.now = o.time
    local other = me == "Ragdan" and "Ragmir" or "Ragdan"
    o.party[1] = { name = other, guid = me == "Ragdan" and "0000000000000157" or "0000000000000156", unit = 255, in_view = false, online = true, distance = 0, x = 0, y = 0,
                   z = 0, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 62, dead = false }
    o.party_leader = "0000000000000156"
    if me ~= "Ragdan" then
      on_message("Ragdan", "in " .. order)
      on_message("Ragdan", string.format("st travel %d -360.0 3072.0 -15.0 none -360.0 3072.0 -15.0 none 0 0 0", leader_map))
    end
    decide(o)
  end
  return near_exit(went), table.concat(said, " | ")
end
local out, lines = scene("Ragdan", "bf", 543)
expect(out and not string.find(lines, "PLACE US", 1, true), "the leader in the Ramparts, ordered to the Blood Furnace: to the exit, no ask", lines)
out, lines = scene("Ragmir", "bf", 543, 530)
expect(out, "one of ours still in there, the leader outside: to the same exit", lines)
local O = assert(loadfile(BRAINS .. "/dungeon/other.lua"))()
local at = { map = 543, x = 0, y = 0 }
expect(O.inside(at, rows, rows.ramps) == nil, "in the one we are bound for: nothing of it")
expect(O.inside({ map = 530, x = 0, y = 0 }, rows, rows.bf) == nil, "outside already: nothing of it")
expect(O.inside({ map = 1, x = 0, y = 0 }, rows, rows.bf) == nil, "in no dungeon, on another continent: as before")
local g = rows.smgy.exit
expect(O.inside({ map = rows.smgy.map, x = g.x + 5, y = g.y }, rows, rows.bf) == rows.smgy, "in the Monastery: the wing whose exit is nearest")
if bad > 0 then error("failed: " .. bad) end
