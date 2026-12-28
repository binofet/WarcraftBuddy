-- A bomb thrown among us (an object, a trap by its type): off it, whoever we
-- are (the Blood Furnace, 2026-12-25 18:49:09).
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



local function scene(me, opt)
  opt = opt or {}
  load_as(me)
  if opt.row then include("instances").instances.stocks.planted = opt.row end
  local tank = me == "Degdan"
  local first
  wb.move_to = function(x, y) memory.test_went = { x = x, y = y } return true end
  memory.phase, memory.stop, memory.since = "fight", 1, 12490
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = 0, y = 0, z = 0 }, 3, { pull = 3 }, 12490
  for t = 1, opt.ticks or 14 do
    local o = base(50000 + t, tank and LEAD or HEAL, tank and 1 or 5, 0)
    if tank then add(o, "Degmir", HEAL, 5, -4, 500) else add(o, "Degdan", LEAD, 1, 3, 500) end
    foe(o, 1, 4, LEAD)
    o.objects = {}
    if t >= (opt.from or 11) then
      o.objects[1] = { guid = "F11002C675000031", entry = 181877, name = opt.name or "Proximity Bomb", type = opt.type or 6, x = opt.x or 1.5, y = 0.5, z = 0,
                       distance = math.sqrt((opt.x or 1.5) ^ 2 + 0.25), ready = true, marked = false, flags = 0 }
    end
    memory.now, memory.test_went = o.time, nil
    if not tank then on_message("Degdan", string.format("st fight 34 0.0 0.0 0.0 %s 0.0 0.0 0.0 none 0 0", o.units[#o.units].guid)) end
    decide(o)
    if t >= 11 and memory.test_went and not first then first = memory.test_went end
  end
  local off = string.find(table.concat(said, " | "), "off Proximity Bomb", 1, true) or string.find(table.concat(said, " | "), "off Freezing Trap", 1, true)
  return off and first or nil, table.concat(said, " | ")
end
local function far(p) return p and (p.x - 1.5) ^ 2 + (p.y - 0.5) ^ 2 >= 121 end
for _, me in ipairs({ "Degdan", "Degmir" }) do
  local p, t = scene(me)
  expect(far(p), me .. ": a bomb at our feet: over eleven yards from it", (p and p.x .. " " .. p.y or "nil") .. " " .. t)
  p = scene(me, { x = 11.5 })
  expect(not p, me .. ": one far from all of us: no matter", p and p.x)
  p = scene(me, { from = 1 })
  expect(not p, me .. ": one there from the first look: not thrown at us", p and p.x)
  p = scene(me, { name = "Freezing Trap" })
  expect(not p, me .. ": a hunter's trap: stay", p and p.x)
  p = scene(me, { type = 10 })
  expect(not p, me .. ": an object of another kind: stay", p and p.x)
  p = scene(me, { row = { [181877] = 0 } })
  expect(not p, me .. ": one that the place's row calls harmless, just come into sight: stay", p and p.x)
  p = scene(me, { row = { [175124] = 0 } })
  expect(far(p), me .. ": a bomb where another object is harmless: off it all the same", p and p.x)
end
-- The Spire's rookery eggs (27 December 2026): no bombs, in both halves, and remembered as no ground to go round.
local mines = include("mines")
for _, key in ipairs({ "lbrs", "ubrs" }) do
  local here = include("instances").instances[key]
  for entry, held in pairs({ [175124] = false, [181877] = true }) do
    memory = {}
    local o = { tick = 1, time = 100, map = 229, guid = HEAL, x = 0, y = 0, z = 0, units = {}, party = {}, auras = {},
                objects = { { guid = "o", entry = entry, type = 6, name = "Rookery Egg", x = 3, y = 0, z = 0, distance = 3 } } }
    memory.now = 100
    mines.note(o, here)
    local n = 0
    for _, v in pairs(memory) do if type(v) == "table" and v.o then n = n + 1 end end
    expect((n > 0) == held, key .. ": object " .. entry .. (held and " is kept off" or " is no mine"), n)
  end
end
if bad > 0 then error("failed: " .. bad) end
