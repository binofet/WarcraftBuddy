-- The leader who can raise does, when the healer is dead. (Sevdan's five, Scholomance, 29 Dec 2026: the druid tank stood
-- twelve minutes fifteen yards from the dead priest, with Revive and full mana. dungeon/lead_raise.lua.)
SIGHT, COOL = function() return true end, 0
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, cast, moved = {}, nil, {}, nil
local none = function() end
local SPELLS = { [355] = "Taunt", [72] = "Shield Bash", [9999] = "Summon Helper", [133] = "Fireball", [118] = "Polymorph", [9634] = "Dire Bear Form", [6795] = "Growl", [20747] = "Revive", [10881] = "Resurrection" }
local EFFECTS = { [9999] = { 28, 0, 0 } }
local BOOK = { { id = 9634, name = "Dire Bear Form", level = 40, passive = false }, { id = 6795, name = "Growl", level = 10, passive = false }, { id = 20747, name = "Revive", level = 40, passive = false } }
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
local ME = "0000000000000300"
-- The leader of five, a druid, out of a fight in a dungeon; `d`: how the healer is, how we are.
local function scene(what)
  local form = what.bear
  base({ auras = function(g) return form and g == ME and { { spell = 9634 } } or {} end, cancel_aura = function() form = false end })
  if what.unlearned then BOOK = { BOOK[1], BOOK[2] } end
  memory.phase, memory.stop, memory.since = "ready", 1, 39000
  memory.on_map, memory.arrived = 90, 0
  memory.run = { n = 16, at = 1, last_fight = 0, pulls = 29, down = {} }
  for t = 40000, 40011 do
    local o = { tick = t, time = t / 4, guid = ME, map = 90, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = form and 0 or 4000, max_power = form and 1000 or 4000,
                power_type = form and 1 or 0, base_mana = 2000, level = 40, class = 11, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {},
                presses = {}, auras = {}, objects = {}, in_combat = what.combat or false, moving = false, move_remaining = 0, dead = false, ghost = false }
    for i = 1, 4 do
      local dead = i == 1 and not what.well
      local m = { name = FIVE[i + 1], guid = string.format("%016x", 0x400 + i), unit = i, in_view = true, online = true, distance = 15,
                  x = -15, y = 0, z = 0, health = dead and 0 or 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 40, dead = dead, class = i == 1 and 5 or 8 }
      if i == 2 and what.other then m.class, m.casting_spell = 5, 10881 end
      o.party[i] = m
      local u = {} for k, v in pairs(m) do u[k] = v end
      u.is_player, u.hostile, u.unit = true, false, nil
      o.units[i] = u
    end
    memory.now = o.time
    decide(o)
  end
  local n = 0
  for _, c in ipairs(cast) do if c == "Revive@0000000000000401" then n = n + 1 end end
  return n, form
end
local n, form = scene({})
expect(n == 1, "the healer dead, the leader a druid with Revive: raised, one press", n)
n, form = scene({ bear = true })
expect(n == 1 and not form, "the leader still a bear: out of the form, then raised", n)
n = scene({ combat = true })
expect(n == 0, "in combat: no press", n)
n, form = scene({ well = true })
expect(n == 0, "nobody dead: no press", n)
n = scene({ other = true })
expect(n == 0, "another's raise under way: not two at once", n)
n = scene({ unlearned = true })
expect(n == 0, "Revive never learned: no press, no error", n)
if bad > 0 then error("failed: " .. bad) end
