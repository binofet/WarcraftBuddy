-- The tank walking back after a pull (the pull phase, where no fight code
-- runs) taunts what is on one of us within 30 yards, the nearest, not the
-- sheep; instant, so the walk goes on (dga Stockade run 11, 2026-12-23:
-- Taunt in 0 of 7 tank stories, a Convict on Degbel while the tank walked).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [355] = "Taunt" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    sight = function() return SIGHT end, move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end


local BOOK = { { id = 355, name = "Taunt", level = 10, passive = false } }
local cd = 0
local HOLDER   -- whom the server's threat list names for the second Convict; nil: no list
local PRESSES = {}   -- obs.presses for the next walk_back
local moved
local function walk_back(foe_on, extra)
  base("Degdan", { spellbook = function() return BOOK end, spell_count = function() return 1 end,
                   threat = function(g) return HOLDER and g == "f1300006ac000036" and { holder = HOLDER, age = 1 } or nil end,
                   cooldown = function() return cd end, move_to = function() moved = true return true end, path = function() return WAY end })
  moved = false
  memory.phase, memory.stop, memory.since = "pull", 1, 49990
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight = "far", { x = -30, y = 0, z = 0 }, 2, { pull = 4 }
  for k, v in pairs(extra or {}) do memory[k] = v end
  local o = obs_of(50000, "0000000000000300", 1, { in_combat = true, power = 320, moving = true, presses = PRESSES })
  local names = { "Degmir", "Degzan", "Degvar", "Degbel" }
  for i, n in ipairs(names) do
    o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 20,
                   x = -25, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
  end
  o.units[1] = { guid = "f1300006ac000049", entry = 1707, name = "Defias Convict", hostile = true, dead = false, health = 900, max_health = 900,
                 x = -4, y = 0, z = 0, distance = 4, target = "0000000000000300", in_combat = true, level = 24, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0 }
  o.units[2] = { guid = "f1300006ac000036", entry = 1707, name = "Defias Convict", hostile = true, dead = false, health = 900, max_health = 900,
                 x = -20, y = 0, z = 0, distance = 20, target = foe_on, in_combat = true, level = 24, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0 }
  for i, m in ipairs(o.party) do o.units[100 + i] = { guid = m.guid, name = m.name, x = m.x, y = 0, z = 0, distance = 20, is_player = true, health = 900, max_health = 900 } end
  memory.now = o.time
  decide(o)
  return o
end
local function taunted() for _, c in ipairs(cast) do if c == "Taunt" then return true end end return false end

-- 1. A Convict on Degbel while the tank walks back: Taunt on it, and the walk goes on.
walk_back(string.format("%016x", 0x404))
expect(taunted() and moved and has("taunt on the way: Defias Convict off Degbel"), "on a member while walking back: taunted, said, still walking", table.concat(cast, ",") .. " | " .. table.concat(said, " | "))
-- 1b. On one of the place who fights beside us (the row's `beside`), as off one of ours.
do
  local CAPTIVE = "f130001db4000001"
  local decide_was
  local function beside(with)
    local base_was = base
    base = function(n, x)
      base_was(n, x)
      include("instances").instances.stocks.beside = with
      decide_was = decide
      decide = function(o)
        o.units[3] = { guid = CAPTIVE, entry = 7604, name = "Sergeant Bly", hostile = false, dead = false, is_player = false, health = 9000, max_health = 9000,
                       x = -21, y = 0, z = 0, distance = 21, unit_flags = 0x80000 }
        return decide_was(o)
      end
    end
    walk_back(CAPTIVE)
    base = base_was
  end
  beside({ [7604] = "ends" })
  expect(taunted() and has("off Sergeant Bly"), "on one who fights beside us: taunted off him", table.concat(cast, ",") .. " | " .. table.concat(said, " | "))
  beside(nil)
  expect(not taunted(), "on a stranger: not", table.concat(cast, ","))
end
-- 1a. The same round a corner: refused for sight, so not pressed; the walk goes on.
SIGHT = false
walk_back(string.format("%016x", 0x404))
expect(not taunted() and moved, "on a member, out of our sight: no Taunt, still walking", table.concat(cast, ","))
SIGHT = nil
-- 2. Both on the tank: no Taunt.
walk_back("0000000000000300")
expect(not taunted(), "all on the tank: no Taunt", table.concat(cast, ","))
-- 3. Taunt cooling down: nothing pressed.
cd = 5
walk_back(string.format("%016x", 0x404))
expect(not taunted(), "Taunt cooling down: not pressed", table.concat(cast, ","))
cd = 0
-- 4. The one on the member is the sheep: left alone.
walk_back(string.format("%016x", 0x404), { sleeper = "f1300006ac000036" })
expect(not taunted(), "the sheep: not taunted", table.concat(cast, ","))
-- 5. wb.cooldown reads 0, but our last Taunt went out 6.3 seconds ago (dgh
--    SFK fight 10, 2026-12-24 00:13:05): held. At 8.5 seconds: pressed.
--    In flight, or refused as not ready a second ago: held.
PRESSES = { { id = 9, spell = 355, stage = "launched", reason = 0, age = 6.3 } }
walk_back(string.format("%016x", 0x404))
expect(not taunted(), "a Taunt out 6.3 s ago, the cooldown reading 0: held", table.concat(cast, ","))
PRESSES = { { id = 9, spell = 355, stage = "launched", reason = 0, age = 8.5 } }
walk_back(string.format("%016x", 0x404))
expect(taunted(), "8.5 s after: pressed", table.concat(cast, ","))
PRESSES = { { id = 9, spell = 355, stage = "sent", reason = 0, age = 0.3 } }
walk_back(string.format("%016x", 0x404))
expect(not taunted(), "one still on its way: held", table.concat(cast, ","))
PRESSES = { { id = 9, spell = 355, stage = "failed", reason = 67, age = 1 } }
walk_back(string.format("%016x", 0x404))
expect(not taunted(), "refused as not ready a second ago: held", table.concat(cast, ","))
-- 6. obs.presses holds only the newest four: our Taunt went out 2.5 s ago
--    and has left the list; the kept tick holds it (Varian). An old shape
--    of the kept tick: no error, pressed.
PRESSES = {}
walk_back(string.format("%016x", 0x404), { dg_taunt_at = 50000 - 10 })
expect(not taunted(), "a Taunt 2.5 s ago, out of the presses list: held by the kept tick", table.concat(cast, ","))
walk_back(string.format("%016x", 0x404), { dg_taunt_at = 50000 - 40 })
expect(taunted(), "ten seconds ago: pressed", table.concat(cast, ","))
walk_back(string.format("%016x", 0x404), { dg_taunt_at = "x" })
expect(taunted(), "a kept tick of another shape: no error, pressed", table.concat(cast, ","))
PRESSES = {}
-- 7. It looks at a member for the length of its cast and is ours by the server's threat
--    list: no Taunt (Varian's count, 25 to 27 Dec 2026: 613 of 615 wasted ones).
HOLDER = "0000000000000300"
walk_back(string.format("%016x", 0x404))
expect(not taunted() and moved, "it looks at a member and the list holds us: no Taunt, still walking", table.concat(cast, ","))
HOLDER = string.format("%016X", 0x404)
walk_back(string.format("%016x", 0x404))
expect(taunted(), "the list names the member: taunted", table.concat(cast, ","))
HOLDER = nil
-- 8. It has healed itself whole and no whole way leads us to it: no Taunt, said once; with a
--    way, or never whole again, as before (Kuldan, the Deadmines, 27 Dec 2026).
local ON = string.format("%016x", 0x404)
local function whole(map) return { mended_itself = { on = {}, out = {}, whole = { f1300006ac000036 = true }, map = map or 34, tick = 49999 } } end
WAY = { length = 1, partial = true, points = {} }
walk_back(ON, whole())
expect(not taunted() and moved and has("no Taunt on Defias Convict, 20 yards off: it has healed itself whole"), "whole again and no way to it: no Taunt, said, still walking", table.concat(cast, ",") .. " | " .. table.concat(said, " | "))
walk_back(ON)
expect(taunted(), "no way to it, but it never healed itself: taunted", table.concat(cast, ","))
walk_back(ON, whole(33))
expect(taunted(), "whole again in another place: taunted", table.concat(cast, ","))
walk_back(ON, { mended_itself = { on = {}, out = {}, whole = "x", map = 34, tick = 49999 } })
expect(taunted(), "a kept thing of another shape: no error, taunted", table.concat(cast, ","))
WAY = { length = 20, points = { { 0, 0, 0 }, { -20, 0, 0 } } }
walk_back(ON, whole())
expect(taunted(), "whole again, but a way leads there: taunted", table.concat(cast, ","))
WAY = nil
if bad > 0 then error("failed: " .. bad) end
