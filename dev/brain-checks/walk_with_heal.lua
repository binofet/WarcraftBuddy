-- The healer mends the one we walk with, once the party is safe. (The
-- Disciple of Naralex, 2026-12-25 15:26:52 to 15:27:50: dead without a heal.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL = "0000000000000300", "0000000000000401"
local said, went, healed
local cast = {}

local where
local function load_as(name)
  said, went, healed = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  cast = {}
  wb = setmetatable({ name = name,  log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. (where or "wcd") .. "")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 43, 0
  include("combat").support = function() return false end
  include("camp").press = function(_, spell, guid) if spell == "Heal" then cast[#cast + 1] = tostring(guid) return true end return false end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 43, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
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


local HIM = "f130000e5e000089"
-- The priest at 0, the tank at 8, he at 12 with foes on him.
local function priest(o2)
  where = o2.where
  load_as("Berbel")
  for t = 6001, 6024 do
    local o = base(t, HEAL, 5, 0)
    o.power = o2.mana or 900
    add(o, "Husdan", LEAD, 1, 8, o2.tank or 580)
    add(o, "Berzin", "0000000000000402", 8, -2, o2.mate or 600)
    o.units[#o.units + 1] = { guid = HIM, entry = 3678, name = "Disciple of Naralex", hostile = o2.hostile or false, dead = false, health = o2.his or 500,
      max_health = 1299, x = o2.at or 12, y = 0, z = 0, distance = o2.at or 12, level = 20, unit_flags = 0x80000, npc_flags = 1, dynamic_flags = 0, faction = 35 }
    for i = 1, 2 do foe(o, i, 10, o2.on or LEAD) end
    memory.now = o.time
    on_message("Husdan", string.format("st %s 43 8.0 0.0 0.0 f1300006ac000001 %.1f 0.0 0.0 none 0 0 0", o2.phase or "fight", o2.phase and -20 or 8))
    decide(o)
  end
  local n = 0
  for _, g in ipairs(cast) do if g == HIM then n = n + 1 end end
  return n > 0
end
local function all() return table.concat(cast, ",") .. " / " .. table.concat(said, " | ") end
expect(priest({}), "he at 38%, all of ours well: healed", all())
expect(table.concat(said, " "):find("mending Disciple of Naralex", 1, true), "and said", all())
expect(not priest({ his = 1200 }), "he at 92%: not", all())
expect(not priest({ tank = 400 }), "the tank at 67%: the tank first", all())
expect(not priest({ mate = 300 }), "another of ours at half: that one first", all())
expect(not priest({ mana = 200 }), "our mana at a fifth: kept for the party", all())
expect(not priest({ at = 45 }), "he out of reach: not", all())
expect(not priest({ hostile = true }), "one who is no friend: not", all())
expect(not priest({ phase = "pull" }), "the tank bringing a pack: heals wait, his too", all())
expect(not priest({ where = "wc" }), "a dungeon with nobody to walk with: not", all())
-- Greater Heal before Heal, for him and for the tank mended early: thrice the health for the same mana (Quagmirran, 2026-12-26 07:32:43).
local function first(knows, opt)
  local asked = {}
  local was = load_as
  load_as = function(name)
    was(name)
    include("camp").press = function(_, spell, guid)
      if spell == "Greater Heal" and not knows or not string.find(spell, "Heal", 1, true) then return false end
      asked[#asked + 1] = spell .. " " .. tostring(guid) return true
    end
  end
  priest(opt)
  load_as = was
  return tostring(asked[1])
end
expect(first(true, {}) ~= "nil" and string.find(first(true, {}), "^Greater Heal"), "the one we walk with: Greater Heal by one who knows it", first(true, {}))
expect(string.find(first(false, {}), "^Heal "), "by one who does not: Heal", first(false, {}))
expect(first(true, { tank = 400 }) == "Greater Heal " .. LEAD, "the tank at 67%: Greater Heal by one who knows it", first(true, { tank = 400 }))
expect(first(false, { tank = 400 }) == "Heal " .. LEAD, "by one who does not: Heal, as before", first(false, { tank = 400 }))
-- Those of the place who fight beside us (Zul'Farrak's captives): Bly first, whose death ends the event; the server's no is
-- remembered; the party's own scratches wait, its wounds do not. (Ragdan's five, 30 Dec 2026: nobody healed them.)
local B, R = "f130001db4000001", "f130001db5000002"
local function stair(o2)
  where = "zf"
  load_as("Berbel")
  local presses, calls = {}, {}
  include("combat").support = function() calls[#calls + 1] = "support" return o2.scratch or false end
  include("camp").press = function(o, spell, guid)
    if spell ~= "Heal" then return false end
    cast[#cast + 1] = tostring(guid) presses = { { spell = 2054, stage = guid == o2.refused and "failed" or "launched", reason = guid == o2.refused and 12 or nil, at = o.tick } }
    return true
  end
  wb.spell = function(id) return id == 2054 and { name = "Heal", cost = 0, cost_percent = 0, effects = { 10, 0, 0 }, points = { 700, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 }, cast_time = 3, range = 40, power_type = 0 } or nil end
  if o2.blind then wb.sight = function(g) return g ~= B end end
  for t = 6001, 6024 do
    local o = base(t, HEAL, 5, 0)
    o.map, o.presses = 209, presses
    for _, p in ipairs(presses) do p.age = (t - p.at) / 4 end
    memory.on_map = 209
    add(o, "Husdan", LEAD, 1, 8, o2.tank or 580)
    add(o, "Berzin", "0000000000000402", 8, -2, o2.mate or 600)
    local function captive(guid, entry, name, hp, x)
      o.units[#o.units + 1] = { guid = guid, entry = entry, name = name, hostile = false, dead = hp <= 0, health = hp, max_health = 10000, x = x, y = 0, z = 0, distance = x,
                                level = 45, unit_flags = 0x80000, npc_flags = 1, dynamic_flags = 0, faction = 35 }
    end
    captive(B, 7604, "Sergeant Bly", o2.bly or 5000, 12)
    captive(R, 7605, "Raven", o2.raven or 10000, 11)
    for i = 1, 2 do foe(o, i, 10, o2.on or LEAD) end
    memory.now = o.time
    on_message("Husdan", "st fight 209 8.0 0.0 0.0 f1300006ac000001 8.0 0.0 0.0 none 0 0 0")
    decide(o)
  end
  local n = {}
  for _, g in ipairs(cast) do n[g] = (n[g] or 0) + 1 end
  return n
end
local n = stair({ scratch = true })
expect((n[B] or 0) > 0, "Bly at half, ours nearly whole: healed before our scratches", all())
local went = 0
for _, s in ipairs(said) do if s:find("our Heal on Sergeant Bly went through: 50% health at the press", 1, true) then went = went + 1 end end
expect(went == 1, "the server's answer to it is said, once", went .. " " .. all())
n = stair({ bly = 6000, raven = 2000 })
expect((n[B] or 0) > 0 and not n[R], "Raven worse off: Bly first all the same", all())
n = stair({ bly = 9000, raven = 2000, refused = R })
expect(n[R] == 1 and table.concat(said, " "):find("Raven cannot be healed by us", 1, true), "Raven refused by the server: tried once, and said", (n[R] or 0) .. " " .. all())
n = stair({ refused = R })
expect((n[B] or 0) > 1, "and Bly healed on", all())
n = stair({ refused = B })
expect(n[B] == 1 and not table.concat(said, " "):find("went through", 1, true), "Bly himself refused: once, and no word of a heal gone through", all())
n = stair({ tank = 400 })
expect(not n[B], "the tank at 67%: the tank first", all())
n = stair({ mate = 300 })
expect(not n[B], "another of ours at half: that one first", all())
n = stair({ blind = true })
expect(not n[B], "Bly out of our sight: not pressed", all())
n = stair({ bly = 0, raven = 10000 })
expect(not n[B] and not n[R], "Bly dead: nothing", all())
-- Between two fights: after ours, to the mark ours are kept at.
do
  load_as("Berbel")
  local W, F, got = include("ward_heal"), include("field"), nil
  local o = base(7000, HEAL, 5, 0)
  o.units[1] = { guid = B, entry = 7604, name = "Sergeant Bly", hostile = false, dead = false, health = 8000, max_health = 10000, x = 12, y = 0, z = 0, distance = 12, unit_flags = 0 }
  local press = function(_, spell, g) if spell == "Heal" then got = g return true end return false end
  F.beside = { [7604] = "ends" }
  expect(W.rest(o, 0.85, press) and got == B, "between two fights, Bly at 80%: mended", got)
  got = nil
  include("camp").press = press
  o.in_combat = false
  expect(include("camp").care(o, "healer") and got == B, "and by the healer's own round between fights", got)
  got, F.beside = nil, nil
  expect(not W.rest(o, 0.85, press) and got == nil, "a place where nobody fights beside us: nothing", got)
end
if bad > 0 then error("failed: " .. bad) end
