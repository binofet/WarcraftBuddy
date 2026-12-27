-- A priest's Shackle Undead (dungeon/hold.lua): the leader names an undead one
-- for it when a priest who knows it is along, and the healer presses it when
-- nobody needs a heal. (dga, Razorfen Downs, 2026-12-26 13:45:12 to 13:46:16:
-- four Tomb Reavers on the tank, the healer dry, the tank dead, never shackled.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { [118] = "Polymorph", [9484] = "Shackle Undead", [9474] = "Flash Heal", [6064] = "Heal" }
local kind, held, book, cast, HP, ALONE = 6, {}, {}, {}, 3700, false
local function fresh(name)
  for k in pairs(inc) do inc[k] = nil end
  held, cast = {}, {}
  wb = setmetatable({ name = name, log = none, keep = function() return true end, kept = none,
    spellbook = function() return book end, spell_count = function() return #book end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = kind, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function(g) return held[g] and { { spell = held[g] } } or {} end,
    spell = function(id)
      return NAMES[id] and { name = NAMES[id], cost = 75, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
        range_friend = 40, effects = { id == 9474 and 10 or 6, 0, 0 }, points = { 400, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
    cast = function(id, g) cast[#cast + 1] = { id = id, on = g } return true end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
end
local function foe(i, x, target)
  return { guid = "F130001CB700000" .. i, entry = 7351, name = "Tomb Reaver", hostile = true, dead = false, is_player = false, health = HP, max_health = HP,
    x = x, y = 0, z = 0, distance = x, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x80000, target = target }
end

-- The leader: four on us, and what Degmir and Degzan say they can do.
local function leader(k, priest, mage)
  kind, book = k, {}
  fresh("Degdan")
  on_input("instance rfd")
  memory.on_map, memory.arrived, memory.shop = 129, 0, false
  memory.woke, memory.inside = "used", true
  memory.phase, memory.stop, memory.since = "fight", 2, 1000
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  local ME, named = "0000000000000300", nil
  for tick = 1, 24 do
    local t = tick + 1000
    local o = { tick = t, time = t / 4, guid = ME, map = 129, x = 0, y = 0, z = 0, facing = 0, health = 1845, max_health = 1845, power = 300, max_power = 1000,
      power_type = 1, level = 37, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
      in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.fighting = memory.fighting or o.time - 5
    memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
    for i = 1, 4 do o.units[i] = foe(i, 2 + i, ME) end
    memory.now = o.time
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5, x = -5, y = 0, z = 0,
        health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 37, dead = false }
      on_message(n, string.format("hi 129 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degmir" and priest or n == "Degzan" and mage or 0))
    end
    decide(o)
    named = named or memory.sleeper
    if named and memory.target == named then return "the target" end
  end
  return named
end
expect(type(leader(6, 2, 1)) == "string" and leader(6, 2, 1) ~= "the target", "undead, a priest who can: one is named, not the one we strike", leader(6, 2, 1))
expect(leader(6, 0, 1) == nil, "undead, only a mage: none", leader(6, 0, 1))
expect(leader(7, 2, 0) == nil, "humanoids, only the priest: none", leader(7, 2, 0))
expect(type(leader(7, 2, 1)) == "string", "humanoids, a mage along: one, as before", leader(7, 2, 1))

-- The healer: one named; the tank whole, hurt, or the one already held.
local function healer(tank, on, knows, waits, hidden)
  kind, book = 6, { { id = 9474, name = "Flash Heal", level = 32 }, { id = 6064, name = "Heal", level = 28 } }
  if knows ~= false then book[3] = { id = 9484, name = "Shackle Undead", level = 20 } end
  fresh("Degmir")
  local LEAD = "0000000000000401"
  if waits then include("combat").support = function() return false end end
  if hidden then wb.sight = function(g) return g ~= LEAD end end
  held[foe(2, 1).guid] = on
  local words = {}
  wb.tell = function(_, t) words[#words + 1] = t end
  for tick = 1, 12 do
    local t = tick + 2000
    local o = { tick = t, time = t / 4, guid = "0000000000000402", map = 129, x = 0, y = 0, z = 0, facing = 0, health = 1178, max_health = 1178, power = 2500, max_power = 2824,
      power_type = 0, base_mana = 800, level = 37, class = 5, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
      objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1], o.units[2] = foe(1, 14, LEAD), foe(2, 15, LEAD)
    o.units[3] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 13, y = 1, z = 0, distance = 13, health = tank, max_health = 1845 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 3, in_view = true, online = true, distance = 13, x = 13, y = 1, z = 0, health = tank, max_health = 1845,
      power = 300, max_power = 1000, power_type = 1, level = 37, dead = false }
    memory.now = o.time
    if ALONE then table.remove(o.units, 1) o.party[1].unit = 2 end
    on_message("Degdan", string.format("st fight 129 13.0 1.0 0.0 %s 13.0 0.0 0.0 %s 0 0", foe(1, 1).guid, foe(2, 1).guid))
    decide(o)
    if #cast > 0 then break end
  end
  local c = cast[1]
  return c and NAMES[c.id] or "nothing", c and c.on, include("hold").word({ class = 5 }), include("hold").word({ class = 5 }, true)
end
local what, on, word, in_raid = healer(1845)
expect(what == "Shackle Undead" and on == foe(2, 1).guid, "the tank whole: the healer shackles the one named", what .. " " .. tostring(on))
expect(word == 2 and in_raid == 0, "it says so to the leader, but not in a raid", tostring(word) .. " " .. tostring(in_raid))
what = healer(600)
expect(what ~= "Shackle Undead" and what ~= "nothing", "the tank at a third: a heal first", what)
-- Between two presses the heals wait too (Ragmir, 2026-12-26 23:13:26: Inner Focus, then this).
expect(healer(430, nil, nil, true) ~= "Shackle Undead", "the tank at a quarter, the heals between two presses: not shackled")
expect(healer(1845, nil, nil, true) == "Shackle Undead", "the same, the tank whole: shackled")
expect(healer(1300, nil, nil, true) == "Shackle Undead" and healer(1100, nil, nil, true) ~= "Shackle Undead", "the tank at 70%: shackled; at 60%: not (the priest's own line)")
include("classes/priest").HEALS = 0.5
expect(include("hold").free({ class = 5, health = 60, max_health = 100 }) and not include("hold").free({ class = 5, health = 40, max_health = 100 }), "the line moved in the class file: moved here")
expect(not include("hold").free({ class = 99, health = 40, max_health = 100 }), "another class: no error")
expect(healer(1845, 9484) ~= "Shackle Undead", "held already: not again")
what, on, word = healer(1845, nil, false)
expect(what ~= "Shackle Undead" and word == 0, "not learned: neither pressed nor said", what .. " " .. tostring(word))
-- The first three shackles in play, 2026-12-26 13:58: skeletons of 305 health.
HP = 305
expect(leader(6, 2, 1) == nil, "undead that fall in three blows: none named", leader(6, 2, 1))
HP, ALONE = 3700, true
expect(healer(1845) ~= "Shackle Undead", "the last one left: fought, not shackled")
if bad > 0 then error("failed: " .. bad) end
