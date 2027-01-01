-- Maraudon from where the ship sets each side down: place by place to the door
-- (instances.lua, across.<side>.road; road.lua), as from there the planner sees
-- no whole way. A five that stands elsewhere on Kalimdor goes straight.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local FIVE = { "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }
-- Where the leader is sent, in turn, from `at`.
local function walk(at, race, ticks)
  local me, goal, orders = { x = at.x, y = at.y, z = at.z }, nil, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Ragdan", log = none, path = function(a, b, c) return { points = { { a, b, c } }, length = 1000, partial = false } end,
    move_to = function(a, b, c)
      goal = { x = a, y = b, z = c }
      local l = orders[#orders]
      if not l or math.abs(l.x - a) > 1 or math.abs(l.y - b) > 1 then orders[#orders + 1] = goal end
      return true
    end,
    home = function() return 1, at.x, at.y, at.z, 0 end, step = function() return true end, stop = function() goal = nil end, approach = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance mara")
  memory.shop, memory.woke = false, "used"
  for t = 1001, 1001 + ticks do
    if goal then
      local dx, dy = goal.x - me.x, goal.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d <= 10 then me, goal = { x = goal.x, y = goal.y, z = goal.z }, nil else me = { x = me.x + dx / d * 10, y = me.y + dy / d * 10, z = goal.z } end
    end
    memory.now = t / 4
    local party = {}
    for i, n in ipairs(FIVE) do
      party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = me.x + 1, y = me.y, z = me.z,
                   health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 47, dead = false }
      on_message(string.lower(n), "hi 1 dps 0 0 0 1 0 0 - 0 1000 - 0 - 0.0 -")
    end
    decide({ tick = t, time = t / 4, guid = "0000000000000401", map = 1, x = me.x, y = me.y, z = me.z, facing = 0, health = 900, max_health = 900, power = 100,
             max_power = 100, power_type = 1, base_mana = 0, level = 47, class = 1, race = race, money = 10000, free_slots = 20, items = {}, units = {},
             objects = {}, party = party, errands = {}, presses = {}, auras = {}, in_combat = false, moving = goal ~= nil, move_remaining = 0, dead = false, ghost = false })
    if math.sqrt((me.x + 1461) ^ 2 + (me.y - 2614) ^ 2) < 30 then break end
  end
  local t = {}
  for i, o in ipairs(orders) do if i < 9 then t[i] = string.format("%.0f %.0f", o.x, o.y) end end
  return table.concat(t, ", ")
end
local way = walk({ x = 1331, y = -4649, z = 54 }, 2, 2500)
expect(string.find(way, "^966 924, %-1461 2614"), "the Horde from Orgrimmar's tower: Sun Rock Retreat, then the door", way)
way = walk({ x = 6420.4, y = 822.8, z = 6.2 }, 1, 2500)
expect(string.find(way, "^2720 %-400, 1403 1410, 484 1708, %-1461 2614"), "the Alliance from Auberdine: round Sun Rock Retreat", way)
way = walk({ x = -7149, y = -3765, z = 9 }, 2, 60)
expect(string.find(way, "^%-1461 2614"), "from Tanaris: straight", way)
if bad > 0 then error("failed: " .. bad) end
