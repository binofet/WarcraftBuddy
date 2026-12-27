-- A volley on the tank (dungeon/haul.lua; the Alliance 61s in the Blood Furnace,
-- 2026-12-25 17:24:52: seven fireballs, 96% to 38% in three seconds, dead four
-- seconds on with Shield Wall ready, whose own line is 20%).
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



-- The tank at his place, in the fight. `falls` = his health tick by tick.
local function tank(falls, opt)
  opt = opt or {}
  load_as("Degdan")
  local pressed = {}
  local camp = include("camp")
  local known = opt.known or { ["Shield Wall"] = 871 }
  camp.known = function(n) return known[n] end
  camp.press = function(_, n) pressed[#pressed + 1] = n return true end
  wb.spell = function(id) return (id == 15242 or id == 2054) and { name = "x", effects = { id == 15242 and 2 or 10, 0, 0 }, points = { 160, 0, 0 }, auras = { 0, 0, 0 },
    targets = { 6, 0, 0 }, cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 3, range = 40, range_min = 0, range_friend = 40 } or nil end
  if opt.cooling then wb.cooldown = function() return 90 end end
  memory.phase, memory.stop, memory.since = "fight", 1, 49990
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = 0, y = 0, z = 0 }, 8, { pull = 8 }, 12490
  if opt.shape then memory.volley, memory.haul_kept = { 5, { tick = "a" }, { hp = {} } }, "x" end
  for i, hp in ipairs(falls) do
    local o = base(50000 + i, LEAD, 1, 0)
    o.health = hp
    add(o, "Degmir", HEAL, 5, -20, 500)
    for f = 1, opt.foes or 5 do foe(o, f, f == 1 and 3 or 18, opt.on or LEAD) end
    for f = 1, opt.bolts or 0 do o.units[#o.units - f + 1].casting_spell, o.units[#o.units - f + 1].cast_remaining = opt.spell or 15242, 1.5 end
    memory.now = o.time
    decide(o)
  end
  local n = 0
  for _, p in ipairs(pressed) do if p == "Shield Wall" or p == "Last Stand" then n = n + 1 end end
  return n, table.concat(said, " | ")
end
local function fall(from, to, ticks, stay)
  local t = {}
  for i = 0, ticks do t[#t + 1] = from + (to - from) * i / ticks end
  for _ = 1, stay or 0 do t[#t + 1] = to end
  return t
end
local film = { 575, 519, 519, 519, 519, 389, 349, 227 }   -- the film's own fall, of 600
local n, lines = tank(film)
expect(n == 1 and string.find(lines, "falling fast", 1, true), "the film's volley: Shield Wall, and said", n .. " " .. lines)
expect(tank(fall(575, 227, 8, 10)) == 1, "once, not again while it lasts")
expect(tank(fall(575, 227, 60)) == 0, "the same fall in fifteen seconds: the healer's work")
expect(tank(fall(600, 370, 6)) == 0, "a fall to 62%: not yet")
expect(tank(film, { foes = 2 }) == 0, "two on us: kept")
local whole_life = fall(600, 600, 4)
n, lines = tank(whole_life, { bolts = 4 })
expect(n == 1 and string.find(lines, "4 bolts on their way to us at 100%", 1, true), "four bolts under way at us, unhurt: before they land, and said", n .. " " .. lines)
expect(tank(whole_life, { bolts = 3 }) == 0, "three: the healer's work")
expect(tank(whole_life, { bolts = 4, on = HEAL }) == 0, "four at somebody else: kept")
expect(tank(whole_life, { bolts = 4, spell = 2054 }) == 0, "four heals: kept")
expect(tank(whole_life, { bolts = 4, cooling = true }) == 0, "not ready: not pressed")
expect(tank(film, { on = HEAL }) == 0, "on somebody else: kept")
expect(tank(film, { cooling = true }) == 0, "not ready: not pressed")
expect(tank(film, { known = {} }) == 0, "knows none: goes on")
expect(tank(film, { shape = true }) == 1, "memory of another shape: no error")

-- On the way back to our ground, three on his heels and the rest standing among others far off
-- (Hoxdan, Stratholme, 2026-12-27 07:25:56): under four tenths what he keeps is pressed on this walk too.
do
  local function walk(from, to, opt)
    opt = opt or {}
    load_as("Degdan")
    local pressed, camp = {}, include("camp")
    camp.known = function(n) return n == "Shield Wall" and 871 or nil end
    camp.press = function(_, n) pressed[#pressed + 1] = n return true end
    if opt.cooling then wb.cooldown = function() return 90 end end
    memory.phase, memory.stop, memory.since = "pull", 1, 49990
    memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
    memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = -60, y = 0, z = 0 }, 7, { pull = 7 }, 12490
    local slow = fall(from, to, 56)
    for i, hp in ipairs(slow) do
      local at = -0.6 * i   -- slowed, as he was
      local o = base(50000 + i, LEAD, 1, at)
      o.health = hp
      add(o, "Degmir", HEAL, 5, -30, 600)
      for f = 1, 3 do foe(o, f, at + 2, LEAD) end
      for f = 4, 7 do foe(o, f, 30, LEAD) end
      for f = 8, 9 do foe(o, f, 32, nil) o.units[#o.units].unit_flags, o.units[#o.units].in_combat = 0, false end
      if opt.idle then for _, u in ipairs(o.units) do if u.hostile and u.distance < 3 then u.x, u.distance = at + 25, 25 end end end
      memory.now = o.time
      decide(o)
    end
    local n = 0
    for _, p in ipairs(pressed) do if p == "Shield Wall" then n = n + 1 end end
    return n, table.concat(said, " | ") .. " went " .. (went[1] or "-")
  end
  local n, lines = walk(600, 180)
  expect(n >= 1 and string.find(lines, "struck on the way back", 1, true), "walking back to our ground, the rest standing far off, under 40% left: Shield Wall, and said", n .. " " .. lines)
  expect(walk(600, 300) == 0, "half of it left: kept", "")
  expect(walk(600, 180, { cooling = true }) == 0, "not ready: not pressed", "")
  expect(walk(600, 180, { idle = true }) == 0, "none within reach of him: kept", "")
end

-- Before a boss the tank waits for what he keeps, however few come with him (Nexus-Prince
-- Shaffar and three Beacons, the Alliance 65s, 2026-12-26 23:48:09).
load_as("Degdan")
do
  local H, lines, left = include("haul"), {}, 110
  wb.cooldown = function() return left end
  local function wait(tick, expect_n, boss, guid)
    return H.await({ tick = tick, time = tick / 4 }, expect_n, guid or "a", function(n) return n == "Shield Wall" and 871 or nil end, function(_, s) lines[#lines + 1] = s end, boss)
  end
  expect(wait(100, 4, true) == true and string.find(lines[1] or "", "a pull of 4, a boss among them: Shield Wall ready in 110 s", 1, true), "a boss and three: waited for, said", table.concat(lines, "|"))
  expect(wait(101, 4, false, "b") == false, "the same four with no boss: as before", "")
  left = 0
  expect(wait(540, 4, true) == false, "ready: on", "")
  left = 280
  expect(wait(1000, 4, true, "c") == true and wait(2000, 4, true, "c") == true, "280 seconds off: waited for, past two minutes", "")
  expect(wait(1000 + 4 * 282, 4, true, "c") == false, "and it does not come: no longer than was said", "")
  memory.wall_wait = { guid = "d", at = 3000, left = "x" }
  expect(wait(3001, 4, true, "d") == true, "remembered in another shape: no error", "")
end
if bad > 0 then error("failed: " .. bad) end
