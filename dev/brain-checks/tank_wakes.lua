-- The tank does not walk from what is on us to one that stands by others not
-- in the fight (dungeon/wake.lua; the Horde 62s in the Blood Furnace,
-- 2026-12-25 20:30:44: a Warlock struck thirteen yards off, two Summoners and
-- an Adept with it two seconds later, a wipe).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, cast, moved = {}, nil, {}, nil
local none = function() end
local SPELLS = { [355] = "Taunt", [72] = "Shield Bash", [9999] = "Summon Helper", [133] = "Fireball", [118] = "Polymorph" }
local EFFECTS = { [9999] = { 28, 0, 0 } }
local BOOK = { { id = 355, name = "Taunt", level = 10, passive = false }, { id = 72, name = "Shield Bash", level = 12, passive = false } }
local function base(extra)
  said, cast, moved = {}, {}, nil
  local t = {
    name = "Degdan",
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return BOOK end, spell_count = function() return #BOOK end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y) moved = { x = x, y = y } return true end, approach = function() return true end,
    tell = function() end, use_item = function() end,
    cast = function(id, g) cast[#cast + 1] = (SPELLS[id] or id) .. "@" .. tostring(g) end,
    path = function() return { length = 10, points = 2 } end, sight = function() return true end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = id == 72 and 5 or 30, range_min = 0,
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
  local o = { tick = 40000, time = 10000, guid = ME, map = 90, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 40, max_power = 100,
              power_type = 1, base_mana = 0, level = 28, class = 1, money = 10000, free_slots = 20, items = {}, units = units, party = {}, errands = {},
              presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 6,
                   x = -6, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 28, dead = false }
  end
  memory.now = o.time
  decide(o)
  return o
end
local HAND, LOCK = "f1300043f500000a", "f1300043db00000b"
local HEALER = "0000000000000401"
local on   -- what the tank fights
local function scene(units, mem)
  base()
  on = nil
  local take = function(_, e) on = e and e.guid return true end
  include("combat").fight = take
  include("raid/tank").fight = take
  fight(units, 20, mem)
end
local function idle(guid, x, y) return foe(guid, 990002, "Summoner", x, y, { in_combat = false, target = "0000000000000000" }) end
local function hand() return foe(HAND, 990001, "Adept", 3, 0) end
local function lock(x, extra) return foe(LOCK, 990003, "Warlock", x, 0, extra) end
local S1, S2 = "f1300043f300000c", "f1300043f300000d"

-- One at our side on the tank; a Warlock 14 yards off on the healer, 11 from
-- two that are not in the fight.
scene({ hand(), lock(14, { target = HEALER }), idle(S1, 25, 0), idle(S2, 24, -7) })
expect(on == HAND, "by others not in the fight: the one at hand is fought", on)
expect(has("Warlock stands by others not in the fight, 14 yards off"), "and said", table.concat(said, " | "))
expect(table.concat(cast, " "):find("Taunt@" .. LOCK, 1, true), "taunted from where we stand", table.concat(cast, " "))
scene({ hand(), lock(14, { target = HEALER }) })
expect(on == LOCK, "nobody by it: gone to as before", on)
scene({ hand(), lock(14, { target = HEALER }), idle(S1, 60, 0) })
expect(on == LOCK, "the others far from it: gone to as before", on)
scene({ lock(14, { target = HEALER }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = { [LOCK] = 9998 } } })
expect(on == LOCK, "the last one left, standing still for two seconds: gone to", on)
-- Still coming (the Cathedral, 2026-12-26 15:25:22): waited for where we stand, outside the others' notice.
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = { [LOCK] = 9998 } } })
expect(on == nil and has("Warlock comes to us, 14 yards off, in the notice of others: waited for here"), "the last one, coming to us: waited for", tostring(on) .. " | " .. table.concat(said, " | "))
expect(table.concat(cast, " "):find("Taunt@" .. LOCK, 1, true), "and taunted", table.concat(cast, " "))
scene({ lock(14, { target = HEALER }), idle(S1, 25, 0) })
expect(on == nil, "just come to a stand: waited for a moment more", on)
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 60, 0) })
expect(on == LOCK, "coming, and nobody near it: met as before", on)
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 18, 0) })
expect(on == LOCK, "coming, and we stand in their notice already: met as before", on)
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = "x" })
expect(on == nil, "what is waited for, of another shape: no error", on)
-- "Moving", and on the same spot at every look (the Deadmines, 2026-12-26 20:06 to 20:36).
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = { [LOCK] = 9998 }, was = { [LOCK] = { 14, 0 } } } })
expect(on == LOCK, "moving by the client's word, on one spot for two seconds: gone to", on)
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = { [LOCK] = 9998 }, was = { [LOCK] = { 17, 0 } } } })
expect(on == nil, "three yards nearer than at the last look: waited for", on)
-- A tremble is no walk (Scholomance, 2026-12-28 13:17:47: between 24.5 and 24.7 yards for minutes).
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = { [LOCK] = 9998 }, was = { [LOCK] = { 14.2, 0, 14.2 } }, from = { [LOCK] = { x = 14.1, y = 0 } } } })
expect(on == LOCK, "it trembles where it stands, nearer than at the last look: gone to", on)
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = { [LOCK] = 9998 }, was = { [LOCK] = { 14.5, 0, 14.5 } }, from = { [LOCK] = { x = 18, y = 0 } } } })
expect(on == nil, "half a yard since the last look, four since it was last counted: waited for", on)
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = {}, from = { [LOCK] = "x" } } })
expect(on == nil, "where it was counted, of another shape: no error", on)
scene({ lock(14, { target = HEALER, moving = true }), idle(S1, 25, 0) }, { awaited = { fight = 9980, at = {}, was = { [LOCK] = "x" } } })
expect(on == nil, "where it was, of another shape: no error", on)
-- They came at us, no pull of ours, and run to us: let come (Ragdan, Razorfen Downs, 23:13:16).
local function came(more) local m = { plan = false } for k, v in pairs(more or {}) do m[k] = v end return m end
scene({ lock(40, { moving = true }) }, came())
expect(on == nil and has("1 come to us, the first 40 yards off"), "they came at us and still run to us: let come, nobody by them", tostring(on) .. " | " .. table.concat(said, " | "))
scene({ hand(), lock(40, { moving = true }) }, came())
expect(on ~= nil, "one of them at our side: fought", on)
scene({ lock(40, { moving = true, target = HEALER, x = -7, distance = 7.5 }) }, came())
expect(on == LOCK, "it strikes the healer: gone to", on)
scene({ lock(40) }, came({ awaited = { fight = 9980, at = { [LOCK] = 9998 }, was = { [LOCK] = { 40, 0, 40 } }, near = { [LOCK] = 9998 } } }))
expect(on == LOCK, "it stands off for two seconds: gone to", on)
scene({ lock(42, { moving = true }) }, came({ awaited = { fight = 9980, at = { [LOCK] = 9999 }, was = { [LOCK] = { 40, 0, 40 } }, near = { [LOCK] = 9998 } } }))
expect(on == LOCK, "it moves, and no nearer for two seconds: gone to", on)
scene({ lock(38, { moving = true }) }, came({ awaited = { fight = 9980, at = { [LOCK] = 9999 }, was = { [LOCK] = { 40, 0, 40 } }, near = { [LOCK] = "x" } } }))
expect(on == nil, "nearer than at the last look: let come", on)
-- The way back has no loops: rested and to and fro on one spot, 25 yards back is 25 yards off.
do
  local field = include("field")
  memory.trail = nil
  local function walk(x, y) field.crumb({ map = 189, x = x, y = y, z = 0 }) end
  for x = -60, 0, 5 do walk(x, 0) end
  for _ = 1, 6 do walk(0, 5) walk(0, 10) walk(0, 5) walk(0, 0) end
  local at = field.back({ map = 189, x = 0, y = 0, z = 0 }, 25)
  expect(at and at.x <= -20, "to and fro on one spot: 25 yards back is away from here", at and (at.x .. " " .. at.y))
  expect(#memory.trail == 13, "the loops are dropped, the way in is kept", #memory.trail)
  walk(0, 8)
  field.crumb({ map = 189, x = -30, y = 0, z = 9 })
  expect(#memory.trail == 15, "over an older place on another floor: nothing dropped", #memory.trail)
end
scene({ hand(), lock(7, { target = HEALER }), idle(S1, 20, 0) })
expect(on == LOCK, "at our side already: fought", on)
scene({ hand(), foe(LOCK, 990003, "Rogue", -9, 0, { target = HEALER }), idle(S1, -25, 0) })
expect(on == LOCK, "striking the healer: gone to, whoever stands by", on)
scene({ hand(), lock(14, { target = HEALER }), idle(S1, 25, 0) }, { wake_said = { 1 }, sap = "x" })
expect(on == HAND, "memory of another shape: no error", on)
if bad > 0 then error("failed: " .. bad) end
