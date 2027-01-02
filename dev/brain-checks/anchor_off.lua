-- A fighting place beside something planted is not gone back to, and one held
-- in its place by its own strike is not fallen back from (Hungarfen, the
-- Underbog, 2026-12-26 14:48; dungeon/anchor_off.lua, field.held).
-- a late joiner that appears beside one, or after a summoning cast.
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
  include("callers")[9045] = { name = "Scarshield Acolyte", how = "summoned" }   -- a caller for the scenes: none of ours has met one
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
local BOSS, SHROOM, IDLE = "f13000456a00001b", "f1300046460000e1", "f1300007ac000099"
local FACTS = {
  [31673] = { name = "Foul Spores", cast_time = 0, radius = 0, duration = 11, effects = { 6, 6, 35 }, auras = { 23, 26, 4 }, triggers = { 31697, 0, 0 }, points = { 1, 1, 1 }, targets = { 0, 0, 0 } },
  [31697] = { name = "Foul Spores", cast_time = 0, radius = 15, duration = 0, effects = { 9, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 600, 0, 0 }, targets = { 0, 0, 0 } },
}
local function world(aura)
  base({ auras = function(g) return g == BOSS and aura and { { spell = aura } } or {} end, spell = function(id) return FACTS[id] end,
         creature = function(e) return { type = e == 17990 and 10 or 7, rank = 1 } end })
  memory.trail = { { x = -40, y = 0, z = 0 }, { x = -30, y = 0, z = 0 }, { x = -20, y = 0, z = 0 }, { x = -10, y = 0, z = 0 } }
end
local function boss(x) return foe(BOSS, 17770, "Hungarfen", x, 0) end
local idle = foe(IDLE, 6223, "Another", 34, 6, { target = "0000000000000000", in_combat = false })
-- 1. It stands off, held by its own strike: no falling back, no "stands and shoots".
world(31673)
fight({ boss(28), idle }, 20, { late = IDLE, leash = { ticks = 19 }, anchor = { x = 0, y = 0, z = 0 }, plan = "hold" })
expect(not has("falling back") and memory.anchor.x == 0 and not has("stands and shoots"), "held by its own strike: not fallen back from", table.concat(said, " | "))
-- 2. The same with that over: back as ever.
world(nil)
fight({ boss(28), idle }, 20, { late = IDLE, leash = { ticks = 19 }, anchor = { x = 0, y = 0, z = 0 }, plan = "hold" })
expect(has("falling back"), "nothing holds it: fallen back as ever", table.concat(said, " | "))
-- 3. On the walk to the anchor, one planted 6 yards off: stepped off it.
local shroom = foe(SHROOM, 17990, "Underbog Mushroom", 6, 0, { target = "0000000000000000" })
local function planted() return { [SHROOM] = { tick = 1, near = true } } end
world(nil)
fight({ boss(28), shroom, idle }, 5, { late = IDLE, leash = { ticks = 2 }, anchor = { x = 9, y = 0, z = 0 }, plan = "hold", first_seen = planted() })
expect(has("off Underbog Mushroom") and moved and moved.x < 0, "on the walk to our place: off what is planted", table.concat(said, " | ") .. " to " .. tostring(moved and moved.x))
-- 4. Clear of it, the anchor in its reach: we fight where we are.
shroom = foe(SHROOM, 17990, "Underbog Mushroom", 14, 0, { target = "0000000000000000" })
world(nil)
fight({ boss(18), shroom, idle }, 3, { late = IDLE, leash = { ticks = 2 }, anchor = { x = 12, y = 0, z = 0 }, plan = "hold", first_seen = planted(),
        planted_ground = { [SHROOM] = { x = 14, y = 0, reach = 10 } } })
expect(has("our fighting place lies in the reach of Underbog Mushroom") and memory.anchor.x == 0, "our place in its reach: we fight where we stand",
       table.concat(said, " | ") .. " anchor " .. tostring(memory.anchor.x))
-- 5. It is gone: the anchor stays. 6. A shape of another kind kept in memory: no error.
world(nil)
fight({ boss(18), idle }, 3, { late = IDLE, leash = { ticks = 2 }, anchor = { x = 12, y = 0, z = 0 }, plan = "hold", planted_ground = { [SHROOM] = { x = 14, y = 0, reach = 10 } } })
expect(not has("our fighting place") and memory.anchor.x == 12, "what was planted is gone: our place stays", table.concat(said, " | "))
world(nil)
fight({ boss(18), shroom, idle }, 3, { late = IDLE, leash = { ticks = 2 }, anchor = { x = 12, y = 0, z = 0 }, plan = "hold", planted_ground = { [SHROOM] = true } })
expect(memory.anchor.x == 12, "an old shape in memory: no harm", table.concat(said, " | "))
-- 7. Out of a dungeon into a fight before its door: the trail laid inside is no way back out here.
world(nil)
memory.trail.map = 109
local ok, why = pcall(fight, { boss(28), idle }, 2, { late = IDLE, on_map = 109, anchor = { x = -315, y = 97, z = 0 } })
expect(ok and memory.anchor and memory.anchor.x == 0, "through a door with a fight on: its place is where we stand", why)
said = {}
fight({ boss(28), idle }, 20, { late = IDLE, leash = { ticks = 19 }, anchor = { x = 0, y = 0, z = 0 }, plan = "hold" })
expect(not has("falling back") and memory.anchor.x == 0, "out of the dungeon: no falling back along the trail laid inside", table.concat(said, " | "))
if bad > 0 then error(bad .. " wrong") end
