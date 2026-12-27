-- The tank walks back from a pull with all of it at his heels (dungeon/haul.lua;
-- the Horde 61s at Watchkeeper Gargolmar, 2026-12-25 16:33:02 to 16:33:10).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL = "0000000000000300", "0000000000000401"
local said, went, healed

local function load_as(name)
  said, went, healed = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 34, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 34, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
           power_type = class == 1 and 1 or 0, base_mana = 300, level = 24, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function add(o, name, guid, class, x, hp)
  local d = math.abs(x - o.x)
  o.units[#o.units + 1] = { guid = guid, name = name, class = class, is_player = true, hostile = false, dead = false, x = x, y = 0, z = 0, distance = d,
                            health = hp, max_health = 600, unit_flags = 0x80000 }
  o.party[#o.party + 1] = { name = name, guid = guid, unit = #o.units, in_view = true, online = true, distance = d, x = x, y = 0, z = 0, health = hp,
                            max_health = 600, power = 900, max_power = 1000, power_type = 0, level = 24, dead = false }
end
local function foe(o, i, x, on)
  o.units[#o.units + 1] = { guid = "f1300006ac00000" .. i, entry = 1707, name = "Defias Captive", hostile = true, dead = false, health = 900, max_health = 900,
    x = x, y = 0, z = 0, distance = math.abs(x - o.x), target = on, targeting_me = on == o.guid, in_combat = true, level = 23, unit_flags = 0x80000,
    npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0, moving = false }
end


-- The priest at 0 behind the corner, the tank `far` yards off with three on him.
local function priest(hp, far, seen, on, phase)
  load_as("Degmir")
  wb.sight = function() return seen end
  local first
  for t = 6001, 6024 do
    local o = base(t, HEAL, 5, 0)
    add(o, "Degdan", LEAD, 1, far, hp)
    for i = 1, 3 do foe(o, i, far + 3, on) end
    memory.now = o.time
    on_message("Degdan", string.format("st %s 34 %.1f 0.0 0.0 f1300006ac000001 -20.0 0.0 0.0 none 0 0 0", phase or "pull", far))
    decide(o)
    if not first and #went > 0 then first = went[#went] end
  end
  local n = 0
  for _, t in ipairs(said) do if string.find(t, "struck on his way back", 1, true) then n = n + 1 end end
  return table.concat(went, ", "), n
end
local all, n = priest(500, 50, false, LEAD)
expect(string.find(all, "to " .. LEAD, 1, true) and n == 1, "fifty yards off, out of sight, struck, at 83%: up to him, said once", n .. " " .. all)
expect(not string.find(all, "-20 0", 1, true), "and not to the corner meanwhile", all)
all, n = priest(580, 50, false, LEAD)
expect(n == 0, "at 97%: not yet", n)
all, n = priest(500, 50, false, "0000000000000999")
expect(n == 0, "nothing on him: no", n)
all, n = priest(500, 30, true, LEAD)
expect(n == 0, "in reach and in sight: no", n)
for _, far in ipairs({ 79, 107 }) do   -- Ouldan, the Slave Pens, 2026-12-26 14:00:54 to 14:01:07
  all, n = priest(500, far, false, LEAD)
  expect(string.find(all, "to " .. LEAD, 1, true) and n == 1, far .. " yards off, struck: up to him all the same", n .. " " .. all)
end
priest(250, 30, true, LEAD)
expect(healed > 0, "in reach at 42%: healed", healed)

-- In sight on the way: the step ends and the heal comes; and he does not walk off again.
load_as("Degmir")
local seen = false
wb.sight = function() return seen end
local stopped = 0
wb.stop = function() stopped = stopped + 1 end
for t = 6001, 6030 do
  seen = t >= 6020
  if t == 6020 then healed, went = 0, {} end
  local o = base(t, HEAL, 5, 0)
  o.moving = t > 6013
  add(o, "Degdan", LEAD, 1, 33, t >= 6020 and 250 or 480)
  for i = 1, 3 do foe(o, i, 36, LEAD) end
  memory.now = o.time
  on_message("Degdan", "st pull 34 33.0 0.0 0.0 f1300006ac000001 -20.0 0.0 0.0 none 0 0 0")
  decide(o)
end
expect(stopped > 0 and healed >= 8, "he comes into sight: stopped, healed at once", stopped .. " " .. healed)
expect(not string.find(table.concat(went, ", "), "-20 0", 1, true), "and stays there", table.concat(went, ", "))

-- The fight laid sixty yards back round a corner: the healer walks there with the
-- others, the tank comes after. It never goes farther than its heals reach him, and
-- is at the place in the end. (Sevdan's five, Stratholme, 2026-12-27 07:12:42.)
local function far_pull(corner, out)
  load_as("Degmir")
  local me, him, goal = out and -30 or -4, 0, nil
  local function sees(a, b) return not (corner and math.min(a, b) < -25 and math.max(a, b) > -10) end
  wb.sight = function(a, _, _, d) if type(a) == "string" then return sees(me, him) end return sees(a, d or me) end
  wb.move_to = function(x) goal = x return true end
  wb.approach = function() goal = him return true end
  wb.stop = function() goal = nil end
  local worst, blind, turns, way = 0, 0, 0, 0
  for t = 6001, 6260 do
    if out and t <= 6060 then him = math.min(32, him + 1.75) end   -- on to the pack first, away from the place
    if t > 6060 then him = math.max(out and -30 or -60, him - 1) end   -- slowed, with three on him
    if goal then
      local d = goal - me
      local step = math.abs(d) <= 1.75 and d or d > 0 and 1.75 or -1.75
      if step ~= 0 then if way * step < 0 then turns = turns + 1 end way = step end
      me = me + step
      if me == goal then goal = nil end
    end
    local o = base(t, HEAL, 5, me)
    o.moving = goal ~= nil
    add(o, "Degdan", LEAD, 1, him, 590)
    if t > 6060 then for i = 1, 3 do foe(o, i, him + 3, LEAD) end end
    memory.now = o.time
    on_message("Degdan", string.format("st pull 34 %.1f 0.0 0.0 f1300006ac000001 %.1f 0.0 0.0 none 0 0 0", him, out and -30 or -60))
    decide(o)
    worst = math.max(worst, math.abs(him - me))
    if not sees(me, him) then blind = blind + 1 end
  end
  return worst, blind, turns, me
end
for _, corner in ipairs({ false, true }) do
  local worst, blind, turns, at = far_pull(corner)
  local got = string.format("farthest %.0f, %d ticks without sight, %d turns, ends at %.0f", worst, blind, turns, at)
  expect(worst <= 38 and blind <= 8, "the fight far back" .. (corner and ", round a corner" or "") .. ": the healer stays where it reaches the tank", got)
  expect(turns <= 4 and at < -50, "and does not run to and fro, and is there with him", got)
end
-- At the place already as he goes on to the pack, 62 yards from it (Sevmir, 08:24:28).
-- 36 yards is where it sets out after him; some more while its first steps are on their way.
do
  local worst, _, turns, at = far_pull(false, true)
  local got = string.format("farthest %.0f, %d turns, ends at %.0f", worst, turns, at)
  expect(worst < 42 and turns <= 4 and at < -20, "the tank walks on away from the place: the healer comes after, and back with him", got)
end

-- The tank at 0, thirty yards short of the place.
local pressed
local function tank(hp, on, known, twice)
  load_as("Degdan")
  pressed = {}
  local camp = include("camp")
  camp.known = function(n) return known[n] end
  camp.press = function(_, n) pressed[#pressed + 1] = n return true end
  memory.phase, memory.stop, memory.since = "pull", 1, 49990
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = -30, y = 0, z = 0 }, 3, { pull = 4 }, 12490
  if twice == "shape" then memory.haul_kept, memory.haul = {}, 7 end
  for t = 50000, twice == true and 50001 or 50000 do
    local o = base(t, LEAD, 1, 0)
    o.moving, o.health = true, hp
    add(o, "Degmir", HEAL, 5, -30, 500)
    for i = 1, 3 do foe(o, i, 3, on) end
    memory.now = o.time
    decide(o)
  end
  local n = 0
  for _, p in ipairs(pressed) do if p == "Shield Wall" or p == "Last Stand" then n = n + 1 end end
  return n, table.concat(went, ", ")
end
local both = { ["Shield Wall"] = 871, ["Last Stand"] = 12975 }
local k, way = tank(200, LEAD, both)
expect(k == 1 and string.find(way, "-30 0", 1, true), "at a third with three on him: one of what he keeps, and walks on", k .. " " .. way)
expect(tank(200, LEAD, both, true) == 1, "not both in one second", k)
expect(tank(400, LEAD, both) == 0, "at two thirds: kept")
expect(tank(200, HEAL, both) == 0, "nothing on him: kept")
expect(tank(200, LEAD, {}) == 0, "knows none: walks on")
expect(tank(200, LEAD, both, "shape") == 1, "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
