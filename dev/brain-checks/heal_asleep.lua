-- The healer while the last enemy is asleep and the fight is still on: nobody is in the
-- list of foes then, and a hurt tank is healed all the same. (asleep.lua, the breather.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { [118] = "Polymorph", [6358] = "Seduction", [686] = "Shadow Bolt", [348] = "Immolate" }
local kind, held, book, cast, petcast, bar, PET = 7, {}, {}, {}, {}, nil, "F140000000000009"
local function fresh(name)
  for k in pairs(inc) do inc[k] = nil end
  held, cast, petcast = {}, {}, {}
  wb = setmetatable({ name = name, log = none, keep = function() return true end, kept = none,
    spellbook = function() return book end, spell_count = function() return #book end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = kind, rank = 1 } end, uses = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function(g) return held[g] and { { spell = held[g] } } or {} end,
    spell = function(id)
      return NAMES[id] and { name = NAMES[id], cost = id == 6358 and 0 or 75, cost_percent = id == 6358 and 24 or 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
        range_friend = 40, effects = { id == 9474 and 10 or 6, 0, 0 }, points = { 400, 0, 0 }, auras = { id == 348 and 3 or 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
    cast = function(id, g) cast[#cast + 1] = { id = id, on = g } return true end,
    pet = function() return bar and PET or nil end, pet_spells = function() return bar or {} end, pet_attack = function(g) petcast[#petcast + 1] = "attack " .. g end,
    pet_cast = function(id, g) petcast[#petcast + 1] = id .. " " .. g end, pet_autocast = none, pet_mode = none, pet_follow = none,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
end
local function foe(i, x, target)
  return { guid = "F130001CB700000" .. i, entry = 7351, name = "Cultist", hostile = true, dead = false, is_player = false, health = 3700, max_health = 3700,
    x = x, y = 0, z = 0, distance = x, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x80000, target = target }
end


local function id(i) return foe(i, 1).guid end
local function healer(what, tank, mine, phase, full, calm)
  book = { { id = 2061, name = "Flash Heal", level = 20 }, { id = 2054, name = "Heal", level = 16 }, { id = 139, name = "Renew", level = 8 }, { id = 686, name = "Smite", level = 1 } }
  NAMES[2061], NAMES[2054], NAMES[139] = "Flash Heal", "Heal", "Renew"
  local druid = what == "nobody"   -- as Paxmir: a priest's own file mends between fights, a druid's does not
  if druid then book = { { id = 5185, name = "Healing Touch", level = 1 } } NAMES[5185] = "Healing Touch" end
  bar = nil
  fresh(druid and "Paxmir" or "Degmir")
  local TANK, MAP = druid and "Paxdan" or "Degdan", druid and 329 or 129
  local sp = wb.spell
  wb.spell = function(id) local f = sp(id) if f and (id == 2061 or id == 2054 or id == 5185) then f.effects = { 10, 0, 0 } end if f and id == 139 then f.auras = { 8, 0, 0 } end return f end
  local LEAD, ME = "0000000000000401", "0000000000000402"
  if what == "held" then held[id(2)] = 118 end
  local br
  for tick = 1, 24 do
    local t = tick + 2000
    local o = { tick = t, time = t / 4, guid = ME, map = MAP, x = 0, y = 0, z = 0, facing = 0, health = mine, max_health = 1178, power = 800, max_power = 2824,
      power_type = 0, base_mana = 800, level = 37, class = 5, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
      objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = foe(2, 5, what ~= "held" and ME or nil)
    if what == "held" then o.units[1].unit_flags = 0xC0000 end
    if what == "nobody" then o.units[1].hostile, o.units[1].unit_flags, o.units[1].distance, o.units[1].x = false, 0, 60, 60 end
    if calm then o.in_combat = false end
    if druid then o.class = 11 end
    o.units[2] = { guid = LEAD, name = TANK, class = 1, is_player = true, hostile = false, dead = false, x = 13, y = 1, z = 0, distance = 13, health = tank, max_health = 1845 }
    o.party[1] = { name = TANK, guid = LEAD, unit = 2, in_view = true, online = true, distance = 13, x = 13, y = 1, z = 0, health = tank, max_health = 1845,
      power = 300, max_power = 1000, power_type = 1, level = 37, dead = false }
    memory.now = o.time
    on_message(TANK, string.format("st %s %d 13.0 1.0 0.0 %s 13.0 0.0 0.0 %s 0 %d 0 none", phase or "fight", MAP, id(1), id(2), full and 1 or 0))
    decide(o)
    br = memory.branch
  end
  local n, foes = 0, 0
  for _, c in ipairs(cast) do if c.on == LEAD then n = n + 1 elseif c.on ~= ME then foes = foes + 1 end end
  return n, foes, br
end
local n, on, br = healer("held", 500, 1178)
expect(n > 0 and on == 0, "the last one asleep, the tank hurt: healed", n .. " " .. on .. " " .. tostring(br))
n, on, br = healer("held", 1845, 1178)
expect(n == 0 and on == 0, "nobody hurt: nothing pressed, the mana comes back", n .. " " .. on .. " " .. tostring(br))
n, on, br = healer("awake", 500, 1178)
expect(n > 0, "one awake on us: healed as before", n .. " " .. on .. " " .. tostring(br))
-- Between two fights, still held in combat by nobody in view (Paxdan's five, Scholomance, 29 Dec 2026: twelve minutes).
n, on, br = healer("nobody", 1572, 1178, "ready", true)   -- 85.2%
expect(n > 0 and on == 0, "held in combat by nobody, the tank under the mark waited for: healed", n .. " " .. on .. " " .. tostring(br))
n, on, br = healer("nobody", 1572, 1178, "ready", true, true)
expect(n > 0, "the same out of combat: healed", n .. " " .. on .. " " .. tostring(br))
n, on, br = healer("nobody", 900, 1178, "ready")
expect(n > 0, "held in combat, no big pull, the tank at half: healed", n .. " " .. on .. " " .. tostring(br))
n, on, br = healer("nobody", 1700, 1178, "ready", true)   -- 92%
expect(n == 0 and on == 0, "over the mark: nothing pressed", n .. " " .. on .. " " .. tostring(br))
if bad > 0 then error("failed: " .. bad) end
