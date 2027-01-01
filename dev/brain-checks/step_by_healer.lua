-- Off bad ground the tank keeps to where his healer sees him (step_off.lua). Ragdan's five, Maraudon, 29 Dec 2026, 04:26:47:
-- straight away from each cloud, 45 yards from the healer and out of its sight; dead.
local bad, inc, said = 0, {}, ""
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local SPELLS = {
  [30914] = { name = "Poison", cast_time = 0, radius = 0, duration = 60, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 30915, 0, 0 }, points = { 0, 0, 0 } },
  [30915] = { name = "Poison", cast_time = 0, radius = 12, effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 650, 0, 0 } },
  [5728] = { name = "Stoneskin", cast_time = 0, radius = 30, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 5729, 0, 0 }, points = { 0, 0, 0 } },
  [5729] = { name = "Stoneskin", cast_time = 0, radius = 30, effects = { 6, 0, 0 }, auras = { 14, 0, 0 }, triggers = { 0, 0, 0 }, points = { 4, 0, 0 } },
}
-- The Stone Keeper's Sand Storm, as the client has it.
SPELLS[10092] = { name = "Sand Storm", cast_time = 0, radius = 0, duration = 0, effects = { 6, 6, 0 }, auras = { 23, 42, 0 }, triggers = { 10093, 10134, 0 }, points = { 1, 1, 0 } }
SPELLS[10093] = { name = "Harsh Winds", cast_time = 0, radius = 5, duration = 1, effects = { 6, 6, 2 }, auras = { 33, 27, 0 }, triggers = { 0, 0, 0 }, points = { -85, 1, 20 } }
local LYING = { targets = {}, effects = {}, auras = {}, triggers = {}, duration = 60 }   -- as the client has it
SPELLS[30916] = LYING

local moves = {}
HEALER = { x = 0, y = 15 }
local BOSS = "f1300043e400000e"
-- One of ours beside Broggok, `t` changes the cloud; where it was sent.
local function fight(name, class, t, ticks, me)
  said, moves = "", {}
  for k in pairs(inc) do inc[k] = nil end
  local cloud = { guid = "f1300044fe0000d3", entry = 17662, name = "Broggok Poison Cloud", hostile = false, is_player = false, in_party = false, dead = false, health = 60,
                  max_health = 60, level = 60, x = 0, y = 1, z = 0, distance = 1, unit_flags = 0x2060100, moving = false, facing = 0, aura = 30914 }
  for k, v in pairs(t or {}) do cloud[k] = v end
  wb = setmetatable({ name = name, log = function(s) said = said .. s .. "\n" end, kept = function() return nil end, keep = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    spell = function(id) return SPELLS[id] end, auras = function(g) return g == cloud.guid and { { spell = cloud.aura, harmful = false, mine = cloud.own or false } } or {} end,
    casts = function(g) return CASTS and g == BOSS and CASTS() or {} end,
    move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end, approach = function() return true end,
    sight = function(x, y) if type(x) == "number" and BLIND then return not BLIND(x, y) end return true end,
    walkable = WALK, path = function(x, y) return { length = math.sqrt(x * x + y * y), partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bf")
  memory.woke, memory.inside, memory.shop = "used", true, false
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 9, down = {} }
  memory.on_map, memory.arrived, memory.stop, memory.anchor = 542, 0, 3, { x = 2, y = 0, z = 0 }
  local names = { "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }
  for tick = 1, ticks or 12 do
    local n = 8000 + tick
    local o = { tick = n, time = n / 4, guid = "00000000000008b0", map = 542, x = 0, y = 0, z = 0, facing = 0, health = 5000, max_health = 5800, power = 500, max_power = 1000,
                power_type = 1, level = 63, class = class, money = 100000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units = { { guid = BOSS, entry = 17380, name = "Broggok", hostile = true, dead = false, health = 40000, max_health = 60000, level = 63, x = 2, y = 0, z = 0, distance = 2,
                  target = name == "Ourdan" and o.guid or "0000000000000401", targeting_me = name == "Ourdan", unit_flags = 0x80000, moving = false, facing = 0, reach = 2 }, cloud }
    for k, v in pairs(me or {}) do o[k] = v end
    memory.now = o.time
    for i, m in ipairs(names) do
      if m ~= name then
        o.party[#o.party + 1] = { name = m, guid = string.format("%016x", 0x400 + i), unit = nil, in_view = true, online = true, distance = 15, x = m == "Ourmir" and HEALER.x or m == "Ourdan" and TANK and TANK.x or 15, y = m == "Ourmir" and HEALER.y or m == "Ourdan" and TANK and TANK.y or 0, z = 0, health = 4000,
                                  max_health = 4000, power = 3000, max_power = 3000, power_type = 0, level = 63, dead = m == "Ourmir" and HEALER.dead or false }
        on_message(m, string.format("hi 542 %s 0 0 0 1 0 0 - 0", m == "Ourmir" and "healer" or m == "Ourdan" and "tank" or "dps"))
      end
    end
    decide(o)
  end
  local far = 0
  for _, m in ipairs(moves) do far = math.max(far, math.sqrt((m.x - cloud.x) ^ 2 + (m.y - cloud.y) ^ 2)) end
  return far
end
local function last() return moves[1] or { x = 0, y = 0 } end
local function off(p) return math.sqrt((p.x - HEALER.x) ^ 2 + (p.y - HEALER.y) ^ 2) end
-- The cloud lies at 0 1, we at 0 0: straight away is toward y = -14.
HEALER = { x = 0, y = 30 }
local d = fight("Ourdan", 1)
expect(#moves > 0 and d >= 10 and off(last()) <= 30.01, "healer 30 yards behind the cloud: out of it, and no farther from the healer", d .. " " .. off(last()))
HEALER = { x = 0, y = -30 }
d = fight("Ourdan", 1)
expect(d >= 10 and last().y < -9 and math.abs(last().x) < 1, "the healer on the straight way off: that way", last().x .. " " .. last().y)
HEALER = { x = 3, y = 0 }
d = fight("Ourdan", 1)
expect(d >= 10 and off(last()) < 18, "the healer beside us: out all the same", d .. " " .. off(last()))
HEALER = { x = 0, y = 30 }
BLIND = function(x, y) return x > 2 end
d = fight("Ourdan", 1)
expect(d >= 10 and last().x < 2 and off(last()) <= 30.01, "a wall on one side: the other, in the healer's sight", last().x .. " " .. last().y)
BLIND = function() return true end
d = fight("Ourdan", 1)
expect(d >= 10 and off(last()) < 25, "seen from nowhere: the spot nearest the healer", off(last()))
BLIND = nil
WALK = function(x, y, z) if x < 0 then return x, y, z end end
d = fight("Ourdan", 1)
expect(d >= 10 and last().x < 0, "only where one can stand", last().x .. " " .. last().y)
WALK = nil
HEALER = { x = 0, y = 30, dead = true }
d = fight("Ourdan", 1)
expect(d >= 10 and last().y < -9, "the healer dead: straight away, as before", last().x .. " " .. last().y)
HEALER = { x = 0, y = 30 }
d = fight("Ourtok", 4)
expect(d >= 10 and last().y < -9, "one who is not the tank: straight away, as before", last().x .. " " .. last().y)
-- The healer, the cloud at 0 1 between her and the tank (Ragdan's five, 29 Dec 2026, 12:40:10).
local function gap_of(p) return math.sqrt((p.x - TANK.x) ^ 2 + (p.y - TANK.y) ^ 2) end
local function crosses(p)      -- the straight way from there to the tank: how near the cloud
  local dx, dy = TANK.x - p.x, TANK.y - p.y
  local part = math.max(0, math.min(1, ((0 - p.x) * dx + (1 - p.y) * dy) / (dx * dx + dy * dy)))
  return math.sqrt((p.x + dx * part) ^ 2 + (p.y + dy * part - 1) ^ 2)
end
for _, at in ipairs({ { 0, 16 }, { 14, 10 }, { -20, 12 } }) do
  TANK = { x = at[1], y = at[2] }
  d = fight("Ourmir", 5, nil, 4)
  expect(#moves > 0 and d >= 10 and crosses(last()) >= 10, "the healer off it, the tank beyond it at " .. at[1] .. " " .. at[2] .. ": no cloud between them", last().x .. " " .. last().y .. ", " .. crosses(last()) .. " from it")
end
TANK = { x = 0, y = -12 }
d = fight("Ourmir", 5, nil, 4)
expect(d >= 10 and last().y < 0 and gap_of(last()) <= 13, "the tank on the straight way off: that way", last().x .. " " .. last().y)
TANK = { x = 0, y = 2 }
d = fight("Ourmir", 5, nil, 4)
expect(d >= 10 and #moves > 0, "the tank in the cloud himself: out of it all the same", d)
TANK = nil
if bad > 0 then error("failed: " .. bad) end
