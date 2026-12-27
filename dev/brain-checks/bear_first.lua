-- A druid tank is a bear on the way back with a pull, not only once the fight has
-- come to its place. Nordan, Stratholme, 2026-12-27 09:03:01 to 09:03:15: seven on
-- him over thirty yards, in caster form all the way, dead. (raid/tank.lua, M.ready.)
SIGHT, COOL, DEAD, MANA = function() return true end, 0, false, 4000
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, cast, moved = {}, nil, {}, nil
local none = function() end
local SPELLS = { [355] = "Taunt", [72] = "Shield Bash", [9999] = "Summon Helper", [133] = "Fireball", [118] = "Polymorph", [9634] = "Dire Bear Form", [6795] = "Growl" }
local EFFECTS = { [9999] = { 28, 0, 0 } }
local BOOK = { { id = 9634, name = "Dire Bear Form", level = 40, passive = false }, { id = 6795, name = "Growl", level = 10, passive = false } }
local FORM = false
local FIVE = { "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }
local function base(extra)
  said, cast, moved = {}, {}, nil
  local t = {
    name = FIVE[1],
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return BOOK end, spell_count = function() return #BOOK end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function(id) return id == 355 and COOL or 0 end, mounted = function() return false end,
    move_to = function(x, y) moved = { x = x, y = y } return true end, approach = function() return true end,
    tell = function() end, use_item = function() end,
    cast = function(id, g) cast[#cast + 1] = (SPELLS[id] or id) .. "@" .. tostring(g) end,
    path = function() return { length = 10, points = 2 } end, sight = function(g) return SIGHT(g) end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = id == 9634 and 35 or 0, power_type = id == 9634 and 0 or 1, cooldown = 0, cast_time = 0, range = id == 72 and 5 or 30, range_min = 0,
                              range_friend = 0, effects = EFFECTS[id] or { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local ME = "0000000000000300"
local function foe(guid, entry, name, x, y, extra)
  local u = { guid = guid, entry = entry, name = name, hostile = true, dead = false, health = 900, max_health = 900, x = x, y = y, z = 0,
              distance = math.sqrt(x * x + y * y), target = ME, in_combat = true, level = 28, unit_flags = 0, npc_flags = 0, dynamic_flags = 0,
              faction = 16, power = 0, max_power = 0, power_type = 1, moving = false, casting_spell = 0, cast_remaining = 0 }
  for k, v in pairs(extra or {}) do u[k] = v end
  -- As the client tells it: a flag, and no `in_combat` on a unit.
  u.unit_flags, u.in_combat = u.in_combat and 0x80000 or 0, nil
  return u
end
-- The leader in a fight under way `secs` seconds, at 0 0, the anchor beside him.
local function fight(units, secs, mem)
  memory.phase, memory.stop, memory.since = "fight", 1, 39000
  memory.on_map, memory.arrived = 90, 0
  memory.run = { n = 16, at = 1, last_fight = 0, pulls = 29, down = {} }
  memory.plan, memory.anchor, memory.expect = "hold", { x = 0, y = 0, z = 0 }, 2
  memory.fighting, memory.fought, memory.seen = 10000 - secs, {}, {}
  for _, u in ipairs(units) do
    if not (mem and mem.late == u.guid) then memory.fought[u.guid] = true end
    memory.seen[u.guid] = { x = u.x, y = u.y, z = 0, far = 0, tick = 39999 }
    memory.call_still = memory.call_still or {}
    memory.call_still[u.guid] = u.moving and 0 or 12
  end
  for k, v in pairs(mem or {}) do if k ~= "late" then memory[k] = v end end
  local o = { tick = 40000, time = 10000, guid = ME, map = 90, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = MANA, max_power = 4000,
              power_type = 0, base_mana = 2000, level = 40, class = 11, money = 10000, free_slots = 20, items = {}, units = units, party = {}, errands = {},
              presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  local names = { FIVE[2], FIVE[3], FIVE[4], FIVE[5] }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 6,
                   x = -6, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 28, dead = false }
  end
  memory.now = o.time
  for _, m in ipairs(o.party) do m.x, m.y, m.distance = 0, 15, 15 end
  if DEAD then o.party[4].dead = true end
  decide(o)
  return o
end

local function pressed(text) for _, c in ipairs(cast) do if c == text .. "@nil" then return true end end return false end
local function scene(mem, auras)
  base(auras and { auras = auras } or nil)
  local m = { anchor = { x = -25, y = 0, z = 0 }, plan = "back", phase = "pull", since = 39996 }
  for k, v in pairs(mem or {}) do m[k] = v end
  return fight({ foe("f1300028c9000021", 10441, "Mangled Cadaver", 3, 0), foe("f1300028c9000022", 10441, "Mangled Cadaver", 5, 2) }, 1, m)
end
local function all() return table.concat(said, " | ") .. " cast " .. table.concat(cast, " ") .. " moved " .. tostring(moved and moved.x) end
scene()
expect(pressed("Dire Bear Form"), "on the way back with two on him: the bear", all())
scene({ camp_at = { [9634] = 39998 } })
expect(not pressed("Dire Bear Form") and moved and moved.x == -25, "just pressed: walks on", all())
scene(nil, function(g) return g == ME and { { spell = 9634 } } or {} end)
expect(not pressed("Dire Bear Form") and moved and moved.x == -25, "a bear already: walks on", all())
MANA = 300 scene()
expect(not pressed("Dire Bear Form") and moved and moved.x == -25, "no mana for it: walks on", all())
-- A five of the raid's own, for whom it was written (Uther, 2026-12-27: Sevdan's and Nordan's first blows, no change by 1771).
FIVE, MANA = { "Sevdan", "Sevmir", "Sevtok", "Sevsyn", "Sevbel" }, 4000
scene()
expect(pressed("Dire Bear Form"), "a five marked raid: the bear just the same", all())
if bad > 0 then error("failed: " .. bad) end
