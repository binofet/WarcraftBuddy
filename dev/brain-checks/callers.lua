-- Units that bring others into a fight (dga Gnomeregan fight 29, 2026-12-24
-- 00:32-00:34: the Mobile Alert System 50 yards off summoned a pair every ten
-- seconds for two minutes, nobody went to it, a wipe). Killed first, gone to
-- when it stays back, never put to sleep, stopped when it calls; learned from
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
local SPELLS = { [355] = "Taunt", [72] = "Shield Bash", [9999] = "Summon Helper", [133] = "Fireball", [118] = "Polymorph", [34931] = "Mana Burn" }
local EFFECTS = { [9999] = { 28, 0, 0 }, [34931] = { 62, 0, 0 }, [72] = { 68, 0, 0 } }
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
      return SPELLS[id] and { name = SPELLS[id], cost = 1, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = id == 72 and 5 or 30, range_min = 0,
                              range_friend = 0, effects = EFFECTS[id] or { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { EFFECTS[id] and EFFECTS[id][1] == 68 and 6 or 0, 0, 0 } } or nil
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
local function fight(units, secs, mem, map)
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
  local o = { tick = 40000, time = 10000, guid = ME, map = map or 90, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 40, max_power = 100,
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
local BOT = "f1300007ac000001"
local NEAR = "f1300007ac000002"

-- 1. The alarm bot 50 yards off and a Leprous Defender at 4, the fight 5 s
--    on: the bot is the target, the leader goes to it and says so.
base()
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 40, 30) }, 5)
expect(memory.target == BOT, "the alarm bot 50 yards off is the target, not the Defender at 4", memory.target)
expect(has("caller staying back: going to Mobile Alert System, 50 yards") and moved and moved.x > 20, "going to it, and said", table.concat(said, " | "))
expect(memory.anchor and memory.anchor.x == 40 and memory.plan == "hold", "the party's anchor moves to it", memory.anchor and memory.anchor.x)
-- 1b. Gone to, it runs: 8 yards on, the anchor stays; 25 yards on, it moves
--     (dgh Gnomeregan 2026-12-24 18:28:56-18:29:35: four moves in 40 s).
memory.fought = nil
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 46, 35) }, 20,
      { anchor = { x = 40, y = 30, z = 0 }, caller_went = BOT, caller_anchor = BOT })
expect(memory.anchor and memory.anchor.x == 40, "the caller 8 yards from the anchor we took to it: the anchor stays", memory.anchor and memory.anchor.x)
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 60, 45) }, 25,
      { anchor = { x = 40, y = 30, z = 0 }, caller_went = BOT, caller_anchor = BOT })
expect(memory.anchor and memory.anchor.x == 60, "25 yards from it: the anchor moves", memory.anchor and memory.anchor.x)
memory.caller_anchor = 7
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 46, 35) }, 20, { caller_anchor = 7 })
expect(memory.caller_anchor == BOT, "caller_anchor of another shape: no error, set anew", tostring(memory.caller_anchor))
-- 1b2. Once gone to it is ours to the end: nine yards off now and moving,
--      seventeen from the anchor, and one it called on us (dg4h, Gnomeregan,
--      2026-12-26 01:00:56: "hangs back, 17 yards from where we fight", and it
--      called on, whole; a wipe). The anchor goes to it.
said = {}
fight({ foe(BOT, 7849, "Mobile Alert System", 9, 0, { moving = true }), foe("f130001f1e00aa01", 6234, "Mechanized Guardian", 3, 0) }, 12,
      { anchor = { x = -8, y = 0, z = 0 }, caller_went = BOT, caller_anchor = BOT, target = BOT })
expect(memory.target == BOT and not has("hangs back") and memory.anchor and memory.anchor.x == 9,
       "nine yards from the summoner we went to: on it still, the anchor by it", tostring(memory.target) .. " " .. tostring(memory.anchor and memory.anchor.x) .. " " .. table.concat(said, " | "))
-- One never gone to, as near: the head is chosen as before, the anchor stands.
said, memory.caller_went, memory.caller_anchor, memory.fought = {}, nil, nil, nil
fight({ foe(BOT, 7849, "Mobile Alert System", 9, 0, { moving = true }), foe("f130001f1e00aa01", 6234, "Mechanized Guardian", 3, 0) }, 12,
      { anchor = { x = 0, y = 0, z = 0 } })
expect(memory.anchor and memory.anchor.x == 0 and not has("caller staying back"), "one that came to us: the anchor stands", table.concat(said, " | "))

-- 1c. The bot among others not in the fight, the fight 5 s on: one that
--     summons is gone to at once (Thrall, 2026-12-24 18:40; dgh Gnomeregan
--     18:28:42: held 13 s, five on us by then, a wipe).
base()
local IDLE = "f1300007ac000003"
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 40, 30),
        foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) }, 5, { late = IDLE })
expect(has("Mobile Alert System summons while it lives: going to it") and has("caller staying back: going to") and memory.target == BOT,
       "a summoner among others, the fight 5 s on: gone to at once", table.concat(said, " | "))
expect(memory.anchor and memory.anchor.x == 40, "the anchor goes with us", memory.anchor and memory.anchor.x)
-- 1d. The same, the fight 12 s on: one that summons is gone to after all
--     (dga Gnomeregan 13:16-13:18: held 77 s, a Leprous pair every ~10 s, a wipe).
base()
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 40, 30),
        foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) }, 13, { late = IDLE })
expect(has("Mobile Alert System summons while it lives: going to it") and memory.target == BOT,
       "a summoner among others, the fight 12 s on: gone to", table.concat(said, " | "))
-- 1d2. One with next to no health among others, one of ours who shoots within
--      thirty yards of it: left to them for six seconds, then gone to. (dg4a,
--      Gnomeregan, 2026-12-26 04:09:39: the tank among six for a machine that
--      fell to 98 damage; a wipe.)
local function frail(hp, class, mem, x)
  base()
  local list = { foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", x or 20, 0, { health = hp, max_health = hp }),
                 foe(IDLE, 6223, "Leprous Defender", 24, 4, { target = "0000000000000000", in_combat = false }) }
  list[102] = { guid = "0000000000000402", class = class, is_player = true, hostile = false, dead = false, x = -6, y = 0, z = 0, distance = 6, health = 900, max_health = 900 }
  mem = mem or {}
  mem.late = IDLE
  fight(list, 13, mem)
end
frail(98, 8)
expect(has("ours who shoot take it, degzan") and memory.target ~= BOT and not has("going to"), "98 health among others, our mage 26 yards from it: the tank stays",
       tostring(memory.target) .. " " .. table.concat(said, " | "))
frail(98, 8, { frail = { guid = BOT, at = 9993 } })
expect(has("going to it") and memory.target == BOT, "alive after six seconds: gone to", table.concat(said, " | "))
frail(98, 4)
expect(has("going to it") and memory.target == BOT, "nobody who shoots: gone to at once", table.concat(said, " | "))
frail(98, 8, nil, 40)
expect(has("going to it") and memory.target == BOT, "too far for the mage: gone to at once", table.concat(said, " | "))
frail(900, 8)
expect(has("going to it") and memory.target == BOT, "one of common health: gone to at once, as before", table.concat(said, " | "))
frail(98, 8, { frail = 7 })
expect(has("ours who shoot take it"), "memory of another shape: no error", table.concat(said, " | "))
-- 1e. Held among others (one that calls for help, not a summoner): round a corner on our way in, out of its sight
--     (dga Gnomeregan 13:16:51-13:17:59: Leprous Defenders shot from 25-32
--     yards for 77 s while we held in their sight; Thrall).
base({ sight = function(x, y) if type(x) == "number" and x < -15 then return false end return true end })
memory.trail = { { x = -40, y = 0, z = 0 }, { x = -30, y = 0, z = 0 }, { x = -20, y = 0, z = 0 }, { x = -10, y = 0, z = 0 } }
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 9045, "Scarshield Acolyte", 40, 30),
        foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) }, 5, { late = IDLE })
expect(has("holding out of Scarshield Acolyte's sight: round a corner 20 yards back") and memory.anchor and memory.anchor.x == -20,
       "held among others: the anchor round a corner, out of its sight", table.concat(said, " | ") .. " anchor " .. tostring(memory.anchor and memory.anchor.x))
-- 1f. Then what it called is down, one other left in the fight: all go for it.
local J1, J2 = "f1300007ac000021", "f1300007ac000022"
base()
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(J1, 6223, "Leprous Defender", 6, 2), foe(J2, 7603, "Leprous Assistant", 5, -2),
        foe(BOT, 9045, "Scarshield Acolyte", 40, 30), foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) },
      5, { late = IDLE })
expect(memory.caller_corner == BOT and not has("going to it"), "held while what it called fights", table.concat(said, " | "))
said = {}
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 9045, "Scarshield Acolyte", 40, 30),
        foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) }, 6,
      { late = IDLE, caller_corner = BOT, caller_held = BOT, caller_peak = 4 })
expect(has("what it called is down, 1 other in the fight: going to it") and memory.target == BOT,
       "what it called down, one other left: all go for it", table.concat(said, " | "))
-- 1g. Two of them asleep, nothing dead: held (dg5a, the Blood Furnace, 2026-12-25 18:51:25, a wipe).
base()
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 9045, "Scarshield Acolyte", 40, 30),
        foe(J1, 6223, "Leprous Defender", 16, 2, { target = "0000000000000000", in_combat = true }),
        foe(J2, 7603, "Leprous Assistant", 15, -2, { target = "0000000000000000", in_combat = true }),
        foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) }, 6,
      { late = IDLE, caller_corner = BOT, caller_peak = 4 })
expect(not has("what it called is down") and has("not going to Scarshield Acolyte") and memory.target ~= BOT,
       "two asleep and none dead: not gone to", table.concat(said, " | "))
-- 1e2. A summoner among others: no corner, it is gone to after 12 s (Thrall 13:28).
base({ sight = function(x, y) if type(x) == "number" and x < -15 then return false end return true end })
memory.trail = { { x = -40, y = 0, z = 0 }, { x = -30, y = 0, z = 0 }, { x = -20, y = 0, z = 0 }, { x = -10, y = 0, z = 0 } }
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 40, 30),
        foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) }, 5, { late = IDLE })
expect(not has("holding out of") and not (memory.anchor and memory.anchor.x == -20), "a summoner among others: no corner",
       table.concat(said, " | "))
-- 1g. Any one that shoots and does not come, 28 yards off: the leash falls
--     back round a corner, not 18 yards in its sight (Thrall, 13:25).
local SHOOTER = "f1300007ac000031"
base({ sight = function(x, y) if type(x) == "number" and x < -15 then return false end return true end })
memory.trail = { { x = -40, y = 0, z = 0 }, { x = -30, y = 0, z = 0 }, { x = -20, y = 0, z = 0 }, { x = -10, y = 0, z = 0 } }
fight({ foe(SHOOTER, 6223, "Leprous Defender", 28, 0), foe(IDLE, 6223, "Leprous Defender", 34, 6, { target = "0000000000000000", in_combat = false }) }, 20,
      { late = IDLE, leash = { ticks = 19 }, anchor = { x = 0, y = 0, z = 0 }, plan = "hold" })
expect(has("falling back round a corner") and memory.anchor and memory.anchor.x == -20,
       "one that shoots and does not come: falling back round a corner", table.concat(said, " | ") .. " anchor " .. tostring(memory.anchor and memory.anchor.x))
-- 1e3. Two places asked: the corner is out of the caller's sight, not
--      ours (a crumb we cannot see but it can is passed by).
local asked2 = {}
base({ sight = function(x, y, z, x2, y2, z2)
  if x2 then asked2[#asked2 + 1] = x2 return not (x <= -30) end
  return not (x < -15)
end })
memory.trail = { { x = -40, y = 0, z = 0 }, { x = -30, y = 0, z = 0 }, { x = -20, y = 0, z = 0 }, { x = -10, y = 0, z = 0 } }
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 9045, "Scarshield Acolyte", 40, 30),
        foe(IDLE, 6223, "Leprous Defender", 48, 36, { target = "0000000000000000", in_combat = false }) }, 5, { late = IDLE })
expect(asked2[1] == 40 and memory.anchor and memory.anchor.x == -30, "two places asked: the corner out of the caller's sight",
       table.concat(said, " | ") .. " anchor " .. tostring(memory.anchor and memory.anchor.x))
-- 1h. Our trail ends with the walk out to the pull: falling back along it
--     would lead toward them. Not taken (dga Gnomeregan 14:06:37).
base({ sight = function() return true end })
memory.trail = { { x = 30, y = 0, z = 0 }, { x = 20, y = 0, z = 0 }, { x = 10, y = 0, z = 0 } }
fight({ foe(SHOOTER, 6223, "Leprous Defender", 28, 0), foe(IDLE, 6223, "Leprous Defender", 34, 6, { target = "0000000000000000", in_combat = false }) }, 20,
      { late = IDLE, leash = { ticks = 19 }, anchor = { x = 0, y = 0, z = 0 }, plan = "hold" })
expect(not has("falling back") and memory.anchor and memory.anchor.x == 0, "the trail back leads toward them: not fallen back along it",
       table.concat(said, " | ") .. " anchor " .. tostring(memory.anchor and memory.anchor.x))
-- 1h2. The way we came leads toward others who are not in the fight: not
--       fallen back there (the Alliance 36s, the Cathedral, 2026-12-26 07:09:27).
--       With them beyond the shooter, back as before.
for _, w in ipairs({ { -50, false }, { 62, true } }) do
  base({ sight = function() return true end })
  memory.trail = { { x = -40, y = 0, z = 0 }, { x = -30, y = 0, z = 0 }, { x = -20, y = 0, z = 0 }, { x = -10, y = 0, z = 0 } }
  fight({ foe(SHOOTER, 6223, "Leprous Defender", 28, 0), foe(IDLE, 6223, "Leprous Defender", 34, 6, { target = "0000000000000000", in_combat = false }),
          foe("f1300007ac000099", 6223, "Leprous Defender", w[1], 0, { target = "0000000000000000", in_combat = false }) }, 20,
        { late = IDLE, leash = { ticks = 19 }, anchor = { x = 0, y = 0, z = 0 }, plan = "hold" })
  expect((has("falling back") ~= nil) == w[2], w[2] and "others beyond the shooter only: fallen back" or "others where we came from: not fallen back toward them",
         table.concat(said, " | ") .. " anchor " .. tostring(memory.anchor and memory.anchor.x))
end
-- 1i. Five were seen by it from nearer; from the anchor only two are. The five
--     count, so we wait on and do not step to and fro (Bixdan, 2026-12-25 21:25).
for _, seen in ipairs({ false, 5 }) do
  base({ sight = function() return true end })
  memory.trail = {}
  fight({ foe(SHOOTER, 6223, "Leprous Defender", 28, 0), foe(IDLE, 6223, "Leprous Defender", 34, 6, { target = "0000000000000000", in_combat = false }) }, 1,
        { late = IDLE, leash = { ticks = 300, risky = seen or nil }, anchor = { x = 0, y = 0, z = 0 }, plan = "hold" })
  expect((memory.phase == "pull") == (seen == 5), seen and "five seen by it before: we wait on" or "one by it and fifty seconds gone: to it", tostring(memory.phase))
end
-- 2. A caller on the move toward us is not gone to; one that patrolled before
--    (far 30 from where first seen) and stands now is (dga, 01:12).
base()
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 6226, "Leprous Machinesmith", 40, 30, { moving = true }) }, 5,
      { run = { n = 16, at = 1, last_fight = 0, pulls = 29, down = {}, callers = { [6226] = true } } })
expect(not has("caller staying back"), "a caller walking (one that calls, not a summoner): not gone to", table.concat(said, " | "))
base()
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 40, 30) }, 5)
memory.seen[BOT].far = 30
said, moved = {}, nil
memory.caller_went = nil
memory.call_still = { [BOT] = 12 }
decide({ tick = 40001, time = 10000.25, guid = ME, map = map or 90, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900, power = 40, max_power = 100,
         power_type = 1, base_mana = 0, level = 28, class = 1, money = 10000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {},
         objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false,
         units = { foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 7849, "Mobile Alert System", 40, 30) } })
expect(has("caller staying back: going to Mobile Alert System"), "patrolled before, standing now: gone to", table.concat(said, " | "))
-- 2a. The one beside it lies beyond the twenty-four shown (the Sunken Temple,
--     1 January 2027, 16:06:45: a High Priest 49 yards off, a Deathwalker idle
--     ten yards from him, seventeen creatures nearer to the tank; gone to, a wipe).
for _, beside in ipairs({ 10, 40 }) do
  local BY = "f1300007ac0000b1"
  base({ foes = function()
    return { { guid = BY, entry = 6223, level = 28, health = 900, max_health = 900, hostile = true, dead = false, in_combat = false, is_player = false,
               x = 40, y = 30 + beside, z = 0, distance = math.sqrt(1600 + (30 + beside) ^ 2) } }
  end })
  local units = { foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, 6226, "Leprous Machinesmith", 40, 30) }
  while #units < 24 do
    units[#units + 1] = foe(string.format("f1300007ac0001%02x", #units), 2110, "Black Rat", -10, #units / 4,
                            { hostile = false, target = "0000000000000000", in_combat = false, health = 8, max_health = 8, level = 1 })
  end
  fight(units, 20, { run = { n = 16, at = 1, last_fight = 0, pulls = 29, down = {}, callers = { [6226] = true } } })
  if beside == 10 then
    expect(has("caller staying back among 1 not in the fight: not going to Leprous Machinesmith") and memory.anchor and memory.anchor.x ~= 40,
           "one idle beside it, beyond the full list: not gone to, our place stays", table.concat(said, " | "))
  else
    expect(has("caller staying back: going to Leprous Machinesmith"), "the one beyond the list stands far from it: gone to", table.concat(said, " | "))
  end
end
-- 2b. One that calls but does not summon, standing 50 yards off, and two or
--     more others on us: the tank stays by the party, forty seconds at most
--     (dg5a, the Blood Furnace, 2026-12-25 17:03:34: a wipe).
do
  local G2, G3 = "f1300007ac000012", "f1300007ac000013"
  local function case(n, extra, id, name)
    base()
    local units = { foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(BOT, id or 6226, name or "Leprous Machinesmith", 40, 30) }
    if n >= 2 then units[3] = foe(G2, 6223, "Leprous Defender", 5, 2) end
    if n >= 3 then units[4] = foe(G3, 6223, "Leprous Defender", 5, -2) end
    local mem = { run = { n = 16, at = 1, last_fight = 0, pulls = 29, down = {}, callers = { [6226] = true } } }
    for k, v in pairs(extra or {}) do mem[k] = v end
    fight(units, 20, mem)
    return has("caller staying back: going to")
  end
  expect(not case(3) and has("3 others on us: not going to Leprous Machinesmith"), "three others on us: the tank stays", table.concat(said, " | "))
  expect(case(1), "one other: gone to", table.concat(said, " | "))
  expect(case(3, { caller_wait = { guid = BOT, since = 39800 } }), "held fifty seconds: gone to", table.concat(said, " | "))
  expect(not case(3, { caller_wait = { guid = BOT, since = 30000 } }), "a hold of a fight long before: held anew", table.concat(said, " | "))
  expect(not case(3, { caller_wait = 7 }), "memory of another shape: held, no error", table.concat(said, " | "))
  -- One of two others marked for sleep: out of it once the spell is on it, not
  -- while it is cast (dg5h, the Blood Furnace, 2026-12-25 22:22:33: a wipe).
  expect(not case(2, { sleeper = G2 }) and has("2 others on us"), "the sleep of one only begun: the tank stays", table.concat(said, " | "))
  local was_include = include
  include = function(n)
    local m = was_include(n)
    if n == "camp" and not m.sleep_stub then
      m.sleep_stub = true
      local aura = m.aura
      m.aura = function(guid, name, ...) if guid == G2 and name == "Polymorph" then return { spell = 118 } end return aura(guid, name, ...) end
    end
    return m
  end
  expect(case(2, { sleeper = G2 }), "asleep in truth: one other, gone to", table.concat(said, " | "))
  include = was_include
  expect(case(3, nil, 7849, "Mobile Alert System"), "one that summons while it lives: gone to at once, as before", table.concat(said, " | "))
end
-- 3. A late joiner after a summoning cast of one that no list knows: that one
--    is learned, for the run and kept across restarts.
base()
kept = { assigned = "gnomer" }
local X, J = "f1300007ac000010", "f1300007ac000011"
fight({ foe(X, 5555, "Gnome Shouter", 30, 0), foe(J, 5556, "Gnome Helper", 33, 3) }, 15, { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "cast Summon Helper" } }, caller_seen = { ["callers:5555"] = { n = 1, fight = -1 } } })
expect(has("learned caller: Gnome Shouter (entry 5555): Gnome Helper cast Summon Helper"), "learned from its cast", table.concat(said, " | "))
expect(memory.run.callers and memory.run.callers[5555] and kept.callers and kept.callers["5555"] == "Gnome Shouter" and kept.assigned == "gnomer",
       "kept for the run and across restarts, the rest of the kept file left", kept.callers and kept.callers["5555"])
expect(has("first joiner after 15 s; callers in the fight: Gnome Shouter at 100% health, 30 yards"), "the first joiner tells the callers' health", table.concat(said, " | "))
-- 3e. Seen once: not learned, said; seen again in another fight: learned
--     (Thrall, 2026-12-24, after a third false caller).
base()
kept = { assigned = "gnomer" }
fight({ foe(X, 5555, "Gnome Shouter", 30, 0), foe(J, 5556, "Gnome Helper", 33, 3) }, 15, { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "cast Summon Helper" } } })
expect(not has("learned caller") and has("caller seen once: Gnome Shouter (entry 5555)") and not (kept.callers and kept.callers["5555"]),
       "seen once: not learned, said", table.concat(said, " | "))
local once = memory.caller_seen
fight({ foe(X, 5555, "Gnome Shouter", 30, 0), foe(J, 5556, "Gnome Helper", 33, 3) }, 15, { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "cast Summon Helper" } }, caller_seen = once })
expect(not has("learned caller"), "the same fight again: still once", table.concat(said, " | "))
fight({ foe(X, 5555, "Gnome Shouter", 30, 0), foe(J, 5556, "Gnome Helper", 33, 3) }, 25, { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "cast Summon Helper" } }, caller_seen = once })
expect(has("learned caller: Gnome Shouter (entry 5555)") and kept.callers and kept.callers["5555"], "seen in another fight: learned", table.concat(said, " | "))
fight({ foe(X, 5555, "Gnome Shouter", 30, 0), foe(J, 5556, "Gnome Helper", 33, 3) }, 15, { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "cast Summon Helper" } }, caller_seen = { ["callers:5555"] = "x" } })
expect(true, "a sighting of another shape: no error")
-- 3b. Nothing but a cast teaches: not standing beside it, not a run off at low
--     health, and what was kept of those is not read (the leaders' lists held
--     against the published scripts, 2026-12-26).
base()
local K = kept
kept = { assigned = "gnomer", fleers = { ["10391"] = "Skeletal Berserker" } }
fight({ foe(X, 5555, "Gnome Shouter", 30, 0), foe(J, 5556, "Gnome Helper", 33, 3) }, 15, { late = J, caller_seen = { ["callers:5555"] = { n = 1, fight = -1 } } })
expect(not has("learned caller") and not has("caller seen once") and not kept.callers, "one it came beside: not learned", table.concat(said, " | "))
fight({ foe(X, 10391, "Skeletal Berserker", 6, 0), foe(J, 10383, "Broken Cadaver", 40, 30) }, 15,
      { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "ran off at low health" } }, caller_seen = { ["fleers:10391"] = { n = 1, fight = -1 } } })
expect(not has("learned caller") and not has("caller seen once") and not kept.callers, "one that ran off: not learned", table.concat(said, " | "))
fight({ foe(X, 10391, "Skeletal Berserker", 6, 0, { health = 90, moving = true }), foe(NEAR, 5558, "Gnome Mage", 4, 2) }, 5)
expect(not has("it runs for help"), "kept as one that flees by an older policy: not taken for one", table.concat(said, " | "))
kept = K
-- 3c. "forget caller <entry>": out of the run and the kept file.
base()
memory.run = { callers = { [5555] = "Gnome Shouter" } }
on_input("forget caller 5555")
expect(not memory.run.callers[5555] and kept.callers and kept.callers["5555"] == nil and kept.assigned == "gnomer", "forget caller: gone from both, the rest kept",
       tostring(kept.callers and kept.callers["5555"]))
kept.callers = { ["5555"] = "Gnome Shouter" }
-- 4. Learned and kept: after a restart (memory empty) it is a caller still.
base()
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(X, 5555, "Gnome Shouter", 20, 20, { moving = false }) }, 5)
expect(memory.target == X, "a kept caller is the target after a restart", memory.target)
-- 5. A joiner first seen far from everyone, 10 s after a summoning cast: the
--    caster is learned. 30 s after it: nothing learned.
base()
kept = nil
fight({ foe(X, 5557, "Gnome Caster", 6, 0), foe(J, 5556, "Gnome Helper", 40, 30) }, 15,
      { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "cast Summon Helper" } }, caller_seen = { ["callers:5557"] = { n = 1, fight = -1 } } })
expect(has("learned caller: Gnome Caster (entry 5557): Gnome Helper cast Summon Helper"), "learned from a summoning cast 10 s before", table.concat(said, " | "))
base()
kept = nil
fight({ foe(X, 5557, "Gnome Caster", 6, 0), foe(J, 5556, "Gnome Helper", 40, 30) }, 15,
      { late = J, call_marks = { [X] = { tick = 40000 - 120, how = "cast Summon Helper" } } })
expect(not has("learned caller"), "30 s before: nothing learned", table.concat(said, " | "))
-- A mine its layer has just laid (Gnomeregan's 8035, `not_foes`): nobody
-- called it, and nothing is learned (dg4a, 2026-12-25 21:23:29: the Agent
-- dead, and only its mines left to fight).
base()
kept = nil
fight({ foe(X, 6212, "Dark Iron Agent", 6, 0, { dead = true, health = 0 }), foe(J, 8035, "Dark Iron Land Mine", 6, 1) }, 15,
      { late = J, call_marks = { [X] = { tick = 40000 - 40, how = "cast Dark Iron Land Mine" } }, caller_seen = { ["callers:6212"] = { n = 1, fight = -1 } } })
expect(not has("learned caller") and not (kept and kept.callers), "a mine laid: its layer is no caller", table.concat(said, " | "))
-- 6. A summoning cast is marked when seen; a Fireball is not.
base()
kept = nil
fight({ foe(X, 5557, "Gnome Caster", 6, 0, { casting_spell = 9999, cast_remaining = 2 }), foe(NEAR, 5558, "Gnome Mage", 5, 2, { casting_spell = 133, cast_remaining = 2 }) }, 5)
expect(memory.call_marks and memory.call_marks[X] and not memory.call_marks[NEAR], "a summoning marked, a Fireball not", memory.call_marks and tostring(memory.call_marks[NEAR]))
-- 7. A known caller casting in reach: Shield Bash on it.
base()
kept = { callers = { ["5555"] = "Gnome Shouter" } }
fight({ foe(X, 5555, "Gnome Shouter", 3, 0, { casting_spell = 9999, cast_remaining = 2 }) }, 5)
local bashed = false
for _, c in ipairs(cast) do if c == "Shield Bash@" .. X then bashed = true end end
expect(bashed, "Shield Bash on a caller starting its call", table.concat(cast, ",") .. " | " .. table.concat(said, " | "))
-- 7b. One that burns our mana, beside the tank and out of its reach (Ourdan, the Mana-Tombs, 23:17:49).
for _, d in ipairs({ 3, 12 }) do
  base()
  kept = nil
  fight({ foe(NEAR, 6223, "Leprous Defender", 3, 0), foe(X, 18331, "Ethereal Darkcaster", d, 1, { casting_spell = 34931, cast_remaining = 1.8 }) }, 5)
  bashed = false
  for _, c in ipairs(cast) do if c == "Shield Bash@" .. X then bashed = true end end
  expect(bashed == (d == 3), "a Mana Burn " .. d .. " yards off: " .. (d == 3 and "Shield Bash" or "out of reach"), table.concat(cast, ",") .. " | " .. table.concat(said, " | "))
end
-- 7c. A cast that hurts (Nexus-Prince Shaffar, 2026-12-27 00:07:10): the tank's own stop, unless one is there it is kept for.
do
  local was, bash = BOOK, EFFECTS[72]
  EFFECTS[133], EFFECTS[72], EFFECTS[6552], EFFECTS[853] = { 2, 0, 0 }, { 68, 0, 0 }, { 68, 0, 0 }, { 6, 0, 0 }
  SPELLS[6552], SPELLS[853] = "Pummel", "Hammer of Justice"
  local function known(...)
    local t = { { id = 355, name = "Taunt", level = 10, passive = false } }
    for _, id in ipairs({ ... }) do t[#t + 1] = { id = id, name = SPELLS[id], level = 12, passive = false } end
    return t
  end
  local function bolt(what, want, others, opt)
    opt = opt or {}
    BOOK = opt.book or known(72)
    base({ cooldown = function(id) return id == 72 and opt.cooling or 0 end })
    local plain = wb.spell
    wb.spell = function(id) local f = plain(id) if f then f.targets = { id == 7267 and 1 or 6, 0, 0 } end if f and id == 7267 then f.auras = { 12, 0, 0 } f.range = 50000 end if f and id == 853 then f.auras = { 12, 0, 0 } f.range = 10 end if f and id == 6552 then f.range = 5 end return f end
    kept = opt.kept
    local list = { foe(X, 18344, "Nexus-Prince Shaffar", opt.far or 3, 0, { casting_spell = opt.spell or 133, cast_remaining = 0.9 }) }
    for _, u in ipairs(others or {}) do list[#list + 1] = u end
    if opt.wrong then memory.fighting = 9750 memory.bolt_wrong = opt.wrong end
    fight(list, 5)
    local hit
    for _, c in ipairs(cast) do local n = string.match(c, "^(.+)@" .. X .. "$") if n and n ~= "Taunt" and not hit then hit = n end end
    expect((hit or false) == want, what, tostring(hit) .. " | " .. table.concat(cast, ",") .. " | " .. table.concat(said, " | "))
  end
  bolt("a Fireball beside the tank: Shield Bash", "Shield Bash")
  expect(has("Shield Bash on Nexus-Prince Shaffar, its Fireball"), "and it is said", table.concat(said, " | "))
  bolt("a paladin: Hammer of Justice, from its own range", "Hammer of Justice", nil, { book = known(853), far = 9 })
  bolt("both known: what interrupts before what stuns", "Shield Bash", nil, { book = known(853, 72) })
  bolt("the interrupt not ready: the stun", "Hammer of Justice", nil, { book = known(72, 853), cooling = 4 })
  -- Shield Bash and Pummel on one cooldown; the client counts it for the one pressed. (Ourdan, 00:39:01.)
  local function shared(what, want, press, cooling, mem)
    BOOK = known(6552, 72)
    base({ cooldown = function(id) return id == 72 and cooling or 0 end })
    local plain = wb.spell
    wb.spell = function(id) local f = plain(id) if f then f.targets = { 6, 0, 0 } f.cooldown = 12 end return f end
    memory.bolt_shared = mem
    local obs = { time = 9755, presses = { press } }
    local fine, out = pcall(function() return include("bolt").wrong(obs) end)
    expect(fine and (out[6552] or false) == want, what, tostring(fine and out[6552] or out))
  end
  local late = { spell = 6552, reason = 67, age = 0.2 }
  shared("Pummel refused as not ready while Shield Bash cools: not until that one is ready", true, late, 10)
  shared("Shield Bash ready again: Pummel too", false, late, 0)
  shared("learned before: no press needed to know it", true, nil, 10, { [6552] = 72 })
  shared("refused before Shield Bash was pressed: they do not share", false, { spell = 6552, reason = 67, age = 9 }, 10)
  shared("bolt_shared of another shape: no error", false, nil, 10, 7)
  SPELLS[7267], EFFECTS[7267] = "Grovel", { 6, 0, 0 }
  bolt("Grovel stuns whoever casts it: never", false, nil, { book = known(7267) })
  bolt("Grovel known too, the interrupt not ready: nothing", false, nil, { book = known(7267, 72), cooling = 4 })
  SPELLS[7267], EFFECTS[7267] = nil, nil
  bolt("what we know stops nothing: none", false, nil, { book = known() })
  bolt("out of reach: not", false, nil, { far = 9 })
  bolt("not ready: not", false, nil, { cooling = 4 })
  bolt("a cast that does no damage: not", false, nil, { spell = 118 })
  bolt("the refusals kept in another shape: no error", "Shield Bash", nil, { wrong = 3 })
  bolt("a caller in the fight: kept for it", false, { foe(NEAR, 5555, "Gnome Shouter", 4, 0) }, { kept = { callers = { ["5555"] = "Gnome Shouter" } } })
  bolt("one that burns mana in the fight: kept for it", false, { foe(NEAR, 18331, "Ethereal Darkcaster", 4, 0) },
       { kept = { menders = { ["18331"] = { name = "Ethereal Darkcaster", spell = 34931, burns = true } } } })
  do   -- Pummel refused for the stance: the next one, in the same fight.
    BOOK = known(6552, 72)
    base()
    memory.fighting = 100
    local plain = wb.spell
    wb.spell = function(id) local f = plain(id) if f then f.targets = { 6, 0, 0 } end return f end
    local M, u = include("bolt"), foe(X, 18344, "Nexus-Prince Shaffar", 3, 0, { casting_spell = 133, cast_remaining = 0.9 })
    local o = { tick = 1000, time = 250, guid = ME, units = { u }, presses = { { spell = 6552, reason = 94, age = 0.2 } }, power = 1000, power_type = 1, base_mana = 0, moving = false }
    M.stop(o, { u }, function() return false end, function() end)
    expect(cast[1] == "Shield Bash@" .. X, "Pummel refused for the stance: Shield Bash", table.concat(cast, ","))
  end
  EFFECTS[133], EFFECTS[72], EFFECTS[6552], EFFECTS[853], SPELLS[6552], SPELLS[853], BOOK = nil, bash, nil, nil, nil, nil, was
end
base()
kept = { menders = { ["18331"] = { name = "Ethereal Darkcaster", spell = 34931, burns = true } } }
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(X, 18331, "Ethereal Darkcaster", 6, 0) }, 20, { target = NEAR })
expect(memory.target == X and has("it burns our mana"), "one that burns our mana: before any other", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- 8. Kept callers of another shape: no error, nothing a caller.
base()
kept = { callers = "x" }
fight({ foe(NEAR, 6223, "Leprous Defender", 4, 0), foe(X, 5555, "Gnome Shouter", 20, 20) }, 5)
expect(memory.target == NEAR, "kept callers of another shape: no error, the near one first", memory.target)
-- 9. Four on us and a mage to sleep one: never a caller, though the second
--    caller is the one with mana that is not the target (main slept it).
base()
kept = { callers = { ["5555"] = "Gnome Shouter" } }
memory.heard = { degzan = { control = true, time = 10000, dead = false } }
local X2 = "f1300007ac000021"
fight({ foe(NEAR, 6223, "Leprous Defender", 3, 0), foe("f1300007ac000020", 6223, "Leprous Defender", 4, 1),
        foe(X, 5555, "Gnome Shouter", 5, 0, { power_type = 0, max_power = 500, power = 500 }),
        foe(X2, 5555, "Gnome Shouter", 6, 0, { power_type = 0, max_power = 500, power = 500 }) }, 5)
expect(memory.target == X and memory.sleeper and memory.sleeper ~= X2, "two callers: one the target, the other not put to sleep",
       tostring(memory.target) .. " " .. tostring(memory.sleeper))
-- K. One target until it is dead (dga Gnomeregan 2026-12-24 18:36:47-18:37:23:
--    the head went Nullifier, Agent, Nullifier in 15 s).
local KA, KB, MINE = "f1300007ac0000a1", "f1300007ac0000a2", "f1300007ac0000a3"
base()
fight({ foe(KA, 6223, "Leprous Defender", 12, 0), foe(KB, 6223, "Leprous Technician", 3, 0, { health = 400 }) }, 20, { target = KA })
expect(memory.target == KA and not has("kill order:"), "ours at 12 yards and full, another at 3 and hurt: ours stays", tostring(memory.target))
-- K2. Another that calls for help: the head changes, and says why.
base()
memory.run = nil
local o = fight({ foe(KA, 6223, "Leprous Defender", 12, 0), foe(KB, 6226, "Leprous Machinesmith", 3, 0) }, 20, { target = KA })
memory.run.callers = { [6226] = true }
decide(o)
expect(memory.target == KB and has("kill order: Leprous Machinesmith now, not Leprous Defender at 100%: it calls for help"),
       "a caller in the fight when ours is none: the head changes, said", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- K2a. Another that mends its own (menders.lua; the Cathedral, 2026-12-26 15:26): the head changes, and says why.
for _, m in ipairs({ { 900, true, "ours at full health" }, { 300, false, "ours at a third: finished first" } }) do
  base()
  kept = { menders = { ["4303"] = { name = "Scarlet Abbot", spell = 6064 } } }
  local ours = foe(KA, 6223, "Leprous Defender", 4, 0, { health = m[1] })
  fight({ ours, foe(KB, 4303, "Scarlet Abbot", 6, 0) }, 20, { target = KA })
  expect((memory.target == KB) == m[2] and (has("kill order: Scarlet Abbot now, not Leprous Defender at 100%: it mends the others") ~= nil) == m[2],
         "one that mends the others, " .. m[3], tostring(memory.target) .. " | " .. table.concat(said, " | "))
end
base()
kept = { menders = { ["4303"] = { name = "Scarlet Abbot", spell = 6064 } } }
fight({ foe(KA, 6223, "Leprous Defender", 3, 0), foe(KB, 4303, "Scarlet Abbot", 8, 0) }, 20)
expect(memory.target == KB, "no target yet: the one that mends first", tostring(memory.target))
base()
kept = nil
-- K2b. The same caller 33 yards off, ours beside us: ours stays, and nothing flips.
base()
memory.run = nil
local o = fight({ foe(KA, 6223, "Leprous Defender", 4, 0), foe(KB, 6226, "Leprous Machinesmith", 33, 0), foe(MINE, 6223, "Leprous Defender", 4, 2), foe("f1300007ac0000a4", 6223, "Leprous Defender", 4, -2) }, 20, { target = KA, leash = { ticks = 800 } })
memory.run.callers = { [6226] = true }
memory.leash = { ticks = 800 }
for _ = 1, 8 do o.tick, o.time = o.tick + 1, o.time + 0.25 decide(o) end
expect(memory.target == KA and not has("kill order: Leprous Machinesmith now"), "a caller 33 yards off, ours beside us: ours stays", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- K3. Ours 30 yards off, another at 3: changed, said.
base()
fight({ foe(KA, 6223, "Leprous Defender", 30, 0), foe(KB, 6223, "Leprous Technician", 3, 0) }, 20, { target = KA, leash = { ticks = 800 } })
expect(memory.target == KB and has("ours is 30 yards off"), "ours 30 yards off with another at 3: changed, said", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- M. A mine (instances.lua, not_foes) nearer than the other and on our healer: not the target, nothing pressed on it.
base()
cast = {}
fight({ foe(KA, 6223, "Leprous Defender", 8, 0), foe(MINE, 8035, "Dark Iron Land Mine", 2, 1, { target = "0000000000000401", health = 5, max_health = 5 }) }, 20)
local on_mine = false
for _, c in ipairs(cast) do if string.find(c, MINE, 1, true) then on_mine = c end end
expect(memory.target == KA and not on_mine, "a mine nearer than the other, on our healer: not the target, nothing pressed on it", tostring(on_mine))
-- M2. Only the mine left: the list stays (the fight is not lost sight of).
base()
fight({ foe(MINE, 8035, "Dark Iron Land Mine", 9, 9, { health = 5, max_health = 5 }) }, 20)
-- Until 2026-12-26 it was his target then: he walked onto one (dg4a, 03:59:16).
expect(memory.target ~= MINE and #cast == 0, "only the mine in the fight: no target for the tank, nothing pressed on it", tostring(memory.target))
-- K4. Ours under half its health: a caller does not take the head (dga
--     Gnomeregan 2026-12-24 18:53:37: off a Guardian at 32%).
base()
local o4 = fight({ foe(KA, 6223, "Leprous Defender", 3, 0, { health = 300 }), foe(KB, 6226, "Leprous Machinesmith", 5, 0) }, 20, { target = KA })
memory.run.callers = { [6226] = true }
said = {}
decide(o4)
expect(memory.target == KA and not has("kill order:"), "ours at 33%: a caller does not take the head", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- K5. One that hung back in this fight does not take the head again; a value of another shape is no error.
base()
local o5 = fight({ foe(KA, 6223, "Leprous Defender", 3, 0), foe(KB, 6226, "Leprous Machinesmith", 5, 0) }, 20, { target = KA })
memory.run.callers = { [6226] = true }
memory.hung_back = { [KB] = true }
said = {}
decide(o5)
expect(memory.target == KA and not has("kill order:"), "a caller that hung back in this fight: not the head again", tostring(memory.target) .. " | " .. table.concat(said, " | "))
memory.hung_back = 7
decide(o5)
expect(memory.target == KB, "hung_back of another shape: no error, the caller is the head", tostring(memory.target))
-- K6. Ours 30 yards from the anchor among those that did not come: said once, on to what came.
base()
fight({ foe(KA, 6226, "Leprous Machinesmith", 30, 0, { target = "0000000000000401" }), foe(KB, 6223, "Leprous Defender", 3, 0) }, 20, { target = KA })
expect(has("kill order: Leprous Machinesmith hangs back, 30 yards from where we fight: on to what came") and memory.target == KB and
       type(memory.hung_back) == "table" and memory.hung_back[KA], "ours hangs back: said, kept for the fight", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- K7. A fleer at 8% and 28 yards off does not take the head from ours at 3 (dgh
--     Gnomeregan 2026-12-24 19:13:26: four swaps in one second); at 15 yards it does.
base()
local o7 = fight({ foe(KA, 6223, "Leprous Defender", 3, 0), foe(KB, 4807, "Blackfathom Myrmidon", 28, 0, { health = 70, moving = true }) }, 20,
                 { target = KA, leash = { ticks = 800 } })
said = {}
decide(o7)
expect(memory.target == KA and not has("kill order:"), "a fleer at 8%, 28 yards off: not the head", tostring(memory.target) .. " | " .. table.concat(said, " | "))
o7.units[2].x, o7.units[2].distance = 15, 15
decide(o7)
expect(memory.target == KB and has("it runs for help at low health"), "the same at 15 yards: the head, said", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- K7a. Two such at once, both beside us: the one we are on until it is dead
--      (dg3h, Blackfathom 2026-12-26 03:35:15: the head changed every tick).
base()
local o7a = fight({ foe(KA, 4807, "Blackfathom Myrmidon", 3, 0, { health = 90 }), foe(KB, 4807, "Blackfathom Myrmidon", 5, 0, { health = 60 }) }, 20,
                  { target = KA, leash = { ticks = 800 } })
said = {}
decide(o7a) decide(o7a) decide(o7a)
expect(memory.target == KA and not has("kill order:"), "two fleers near their end: on to the end of the first", tostring(memory.target) .. " | " .. table.concat(said, " | "))
o7a.units[1].health = 500
decide(o7a)
expect(memory.target == KB, "ours not near its end: the fleer that is", tostring(memory.target))
-- K7b. The Cathedral's last fight: on Whitemane, who heals them both, until
--      she is dead. Mograine summons nobody (dga, 2026-12-26 05:38:25: "it
--      summons while it lives", off her at 96%; all five dead).
base()
fight({ foe(KA, 3977, "High Inquisitor Whitemane", 6, 0, { health = 860 }), foe(KB, 3976, "Scarlet Commander Mograine", 3, 0) }, 20, { target = KA })
expect(memory.target == KA and not has("kill order:"), "Mograine back on his feet: on with Whitemane", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- K8. A summoner in the fight is the head over a caller we are on, at any health of ours and though it hung
--     back (dga Gnomeregan 2026-12-24 19:52-19:54: a Mobile Alert System never the head in 90 s).
base()
fight({ foe(KA, 6233, "Mechanized Sentry", 3, 0, { health = 300 }), foe(BOT, 7849, "Mobile Alert System", 8, 0, { moving = true }) }, 20,
      { target = KA, hung_back = { [BOT] = true } })
expect(memory.target == BOT and has("kill order: Mobile Alert System now, not Mechanized Sentry at 33%: it summons while it lives"),
       "a summoner over a caller at 33%, though it hung back: the head, said", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- P. Another came first than the one we were pulling: said (dga Gnomeregan 2026-12-24 19:52:31).
base()
fight({ foe(KA, 6233, "Mechanized Sentry", 8, 0), foe(KB, 6223, "Leprous Defender", 30, 0, { target = "0000000000000000", in_combat = false }) }, 0,
      { fighting = false, fought = false, pulling = KB, plan = "far", late = KB })
expect(has("we were pulling Leprous Defender, 30 yards off; Mechanized Sentry came first, 22 yards from it"),
       "another came first than the one we pulled: said", table.concat(said, " | "))
-- P2. The one we pulled came: nothing more said.
base()
fight({ foe(KA, 6233, "Mechanized Sentry", 8, 0) }, 0, { fighting = false, fought = false, pulling = KA, plan = "far" })
expect(not has("we were pulling") and not has("no pull of ours"), "the one we pulled came first: nothing said of it", table.concat(said, " | "))
-- S. A summoner in combat 30 yards off with none of us its target is one of the fight's enemies, and the head
--    (dgh Gnomeregan 2026-12-24 20:36: a Mobile Alert System in no list of enemies, a wipe).
base()
fight({ foe(KA, 6223, "Leprous Defender", 3, 0), foe(BOT, 7849, "Mobile Alert System", 30, 0, { target = "0000000000000000", in_combat = true }) }, 20,
      { target = KA, late = BOT })
expect(has("Mobile Alert System is in combat 30 yards off with none of us its target") and memory.target == BOT and
       has("going to Mobile Alert System"), "a summoner in combat, nobody its target: an enemy of the fight, the target, gone to",
       tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- S2. The same out of combat: left alone.
base()
fight({ foe(KA, 6223, "Leprous Defender", 3, 0), foe(BOT, 7849, "Mobile Alert System", 30, 0, { target = "0000000000000000", in_combat = false }) }, 20,
      { target = KA, late = BOT })
expect(memory.target == KA and not has("is in combat"), "a summoner out of combat: not in the fight", tostring(memory.target))
-- G. A summoner that walks about, 40 yards off, a nearer caller standing still at 12: the summoner is gone to
--    (dga Gnomeregan 2026-12-24 21:12: never still, never gone to; four died).
base()
fight({ foe(KA, 6226, "Leprous Machinesmith", 12, 0), foe(BOT, 7849, "Mobile Alert System", 40, 0, { moving = true }) }, 20, { target = KA })
expect(memory.target == BOT and has("going to Mobile Alert System, 40 yards") and moved and moved.x > 20,
       "a summoner that walks about: the target, gone to", tostring(memory.target) .. " | " .. table.concat(said, " | "))
-- T. The fight we opened on a summoner from range: while one of its pack is
--    on a caster the tank does not walk off to the summoner, and his Taunt
--    goes on that one (dga Gnomeregan 2026-12-24 22:57:43).
local CASTER = "0000000000000403"
base()
fight({ foe(BOT, 7849, "Mobile Alert System", 28, 0), foe(KA, 6212, "Dark Iron Agent", 18, 0, { target = CASTER }) }, 5, { opened_on = BOT })
expect(not has("going to Mobile Alert System") and has("the tank takes what comes first") and has("taunt on the way: Dark Iron Agent"),
       "an opening: the tank takes what is on a caster first", table.concat(said, " | ") .. " | " .. table.concat(cast, " "))
-- T2. All that came is on the tank: to the summoner, as before.
base()
fight({ foe(BOT, 7849, "Mobile Alert System", 28, 0), foe(KA, 6212, "Dark Iron Agent", 4, 0) }, 5, { opened_on = BOT })
expect(has("going to Mobile Alert System"), "an opening, all on the tank: to the summoner", table.concat(said, " | "))
-- T3. A Taunt is never spent on one that summons.
base()
fight({ foe(BOT, 7849, "Mobile Alert System", 28, 0, { target = CASTER }), foe(KA, 6212, "Dark Iron Agent", 4, 0) }, 5)
expect(not has("taunt on the way: Mobile Alert System"), "no Taunt on a summoner", table.concat(said, " | "))
-- T4. memory.opened_on of another shape: no error.
base()
local okT, errT = pcall(fight, { foe(BOT, 7849, "Mobile Alert System", 28, 0), foe(KA, 6212, "Dark Iron Agent", 18, 0, { target = CASTER }) }, 5, { opened_on = 7 })
expect(okT, "opened_on of another shape: no error", tostring(errT))
-- O. One that calls once and is done (the row's calls_once; dg5a, the Blood
--    Furnace, 2026-12-26 03:45:11): not gone to, though learned; its call is
--    stopped, its Fireball not.
local function once(extra, x)
  base()
  include("instances").instances.gnomer.calls_once = { [17395] = true }
  kept.callers = { ["17395"] = "Shadowmoon Summoner" }
  fight({ foe(KA, 17395, "Shadowmoon Summoner", x or 40, 0, extra), foe(KB, 6223, "Leprous Defender", 3, 0) }, 20, { target = KB, leash = { ticks = 800 } })
  include("instances").instances.gnomer.calls_once = nil
  kept.callers = nil
end
once()
expect(memory.target == KB and not has("going to Shadowmoon Summoner") and not has("it calls for help"), "one that called once, 40 yards off: not gone to",
       tostring(memory.target) .. " | " .. table.concat(said, " | "))
once({ casting_spell = 9999, cast_remaining = 1.2 }, 4)
expect(has("on caller Shadowmoon Summoner, calling"), "its call: stopped", table.concat(said, " | "))
-- What stops it comes out of our own book by what it does (bolt.lua): Concussion Blow, which
-- the list of names had as "Concussive Blow", and never Grovel, which stuns its caster.
do
  local book, plain = BOOK, base
  local function with(...)
    BOOK = { BOOK[1] }
    for _, one in ipairs({ ... }) do BOOK[#BOOK + 1] = { id = one[1], name = one[2], level = 20, passive = false } SPELLS[one[1]], EFFECTS[one[1]] = one[2], { 6, 0, 0 } end
    base = function(extra)
      plain(extra)
      local facts = wb.spell
      wb.spell = function(id) local f = facts(id) for _, one in ipairs(with_these) do if f and one[1] == id then f.auras, f.targets = { 12, 0, 0 }, { one[3], 0, 0 } end end return f end
    end
    with_these = { ... }
    once({ casting_spell = 9999, cast_remaining = 1.2 }, 4)
    for _, one in ipairs({ ... }) do SPELLS[one[1]], EFFECTS[one[1]] = nil, nil end
    BOOK, base = book, plain
  end
  with({ 12809, "Concussion Blow", 6 })
  expect(has("Concussion Blow on caller Shadowmoon Summoner, calling"), "Concussion Blow known: stopped with it", table.concat(said, " | "))
  with({ 7267, "Grovel", 1 })
  expect(not has("on caller Shadowmoon Summoner"), "only Grovel known: not pressed", table.concat(said, " | "))
  with_these = nil
end
once({ casting_spell = 133, cast_remaining = 1.2 }, 4)
expect(not has("on caller Shadowmoon Summoner"), "its Fireball: no stop kept for a call is spent", table.concat(said, " | "))
expect(include("instances").instances.bf.calls_once[17395], "the Blood Furnace's row says so")
-- L. One whose death takes the others along (Archaedas and his Vault Warders,
--    Uldaman, dga, 2026-12-26 12:00:51: 6,524 damage on the Warders, he left at 7,554).
local LORD, W1, W2, SMALL = "f130000abc0000b1", "f1300027880000b2", "f1300027880000b3", "f130001c8d0000b4"
local function there() base() include("instances").instances.gnomer.last_blow = include("instances").instances.ulda.last_blow end   -- the scenes play in Gnomeregan
local function lord(health, x) return foe(LORD, 2748, "Archaedas", x or 4, 0, { health = health, max_health = 22860 }) end
local function warder(g, y, health) return foe(g, 10120, "Vault Warder", 3, y, { health = health or 5836, max_health = 5836 }) end
there()
fight({ lord(8000), warder(W1, 1), warder(W2, -1) }, 20, { target = W1 })
expect(memory.target == LORD and has("kill order: Archaedas now, not Vault Warder at 100%: at its death no more are woken"), "he at 8,000, two Warders at 5,836: him",
       tostring(memory.target) .. " | " .. table.concat(said, " | "))
there()
fight({ lord(8000), warder(W1, 1), warder(W2, -1) }, 20, {})
expect(memory.target == LORD, "nobody chosen yet: him too", tostring(memory.target))
there()
fight({ lord(8000), warder(W1, 1), warder(W2, -1), foe(SMALL, 7309, "Earthen Custodian", 3, 3, { health = 349, max_health = 349 }) }, 20, { target = LORD })
expect(memory.target == SMALL, "a Custodian of 349 comes: it first", tostring(memory.target))
there()
fight({ lord(8000), warder(W1, 1, 1500), warder(W2, -1) }, 20, { target = W1 })
expect(memory.target == W1 and not has("kill order:"), "the Warder we are on nearly down: to its end", tostring(memory.target) .. " | " .. table.concat(said, " | "))
there()
fight({ lord(900), warder(W1, 1, 1500), foe(SMALL, 7309, "Earthen Custodian", 3, 3, { health = 349, max_health = 349 }) }, 20, { target = LORD })
expect(memory.target == LORD, "he at 900 of 22,860: him, even before a Custodian", tostring(memory.target))
there()
fight({ lord(8000, 32), warder(W1, 1) }, 20, { target = W1 })
expect(memory.target == W1, "he 32 yards off, the Warder beside us: the Warder", tostring(memory.target))
base()
fight({ lord(8000), warder(W1, 1), warder(W2, -1) }, 20, { target = W1 })
expect(memory.target == W1, "a dungeon whose row does not say it: the usual order", tostring(memory.target))
-- One with whom all it called go (Landslide and his Shardlings, Maraudon, 29 December 2026): it first, though each has little left.
local function mara() base() include("instances").instances.gnomer.last_blow = include("instances").instances.mara.last_blow end
local function slide(health, x) return foe(LORD, 12203, "Landslide", x or 4, 0, { health = health, max_health = 14500 }) end
local function shard(g, y, health) return foe(g, 11783, "Theradrim Shardling", 3, y, { health = health or 1848, max_health = 1848 }) end
mara()
fight({ slide(12177), shard(W1, 1), shard(W2, -1), shard(SMALL, 3) }, 20, { target = W1 })
expect(memory.target == LORD and has("all it called go with it"), "Landslide at 84%, three Shardlings: him", tostring(memory.target) .. " | " .. table.concat(said, " | "))
mara()
fight({ slide(12177), shard(W1, 1, 300), shard(W2, -1) }, 20, { target = LORD })
expect(memory.target == LORD, "on him already, one Shardling nearly down: him still", tostring(memory.target))
mara()
fight({ slide(12177, 32), shard(W1, 1) }, 20, { target = W1 })
expect(memory.target == W1, "he 32 yards off, a Shardling beside us: the Shardling", tostring(memory.target))
mara()
fight({ shard(W1, 1), shard(W2, -1) }, 20, { target = W1 })
expect(memory.target == W1, "Shardlings without him: the usual order", tostring(memory.target))
base()
include("instances").instances.gnomer.last_blow = "x"
fight({ lord(8000), warder(W1, 1) }, 20, { target = W1 })
expect(memory.target == W1, "a row of another shape: no error", tostring(memory.target))
-- R. Who runs off when low, by what is seen (ran_off.lua): near one of us
--    under 30%, then 15 yards from all of us: known at once, and kept.
local RUNNER = "f1300007ac0000c1"
local function step(list, tick)
  for _, u in ipairs(list) do include("ran_off").see({ tick = tick }, u, u.distance, include("instances").instances.gnomer, function(_, t) said[#said + 1] = t end) end
end
local function runner(x, health, entry) return foe(RUNNER, entry or 6223, "Leprous Defender", x, 0, { health = health }) end
base()
kept = nil
step({ runner(3, 200) }, 100) step({ runner(12, 180) }, 104)
expect(not include("ran_off").known(6223), "12 yards off: not yet", "known")
step({ runner(16, 180) }, 108)
expect(include("ran_off").known(6223) and kept and kept.ran_off and kept.ran_off["6223"] and has("learned: Leprous Defender (entry 6223) runs off when low"),
       "16 yards off at 20%: learned, kept, said", table.concat(said, " | "))
local before = kept
base()
kept = before
fight({ foe(KA, 5558, "Gnome Mage", 6, 0), foe(KB, 6223, "Leprous Defender", 8, 0, { health = 200 }) }, 20, { target = KA })
expect(memory.target == KB and has("it runs for help at low health"), "after a restart it is known still: the one at 22% is finished first", tostring(memory.target) .. " | " .. table.concat(said, " | "))
base()
kept = nil
step({ runner(20, 200) }, 100) step({ runner(25, 100) }, 104)
expect(not include("ran_off").known(6223), "never near one of us when low (one that shoots): not learned", "known")
step({ runner(3, 200) }, 200) step({ runner(5, 700) }, 204) step({ runner(18, 700) }, 208)
expect(not include("ran_off").known(6223), "healed again before it went: not learned", "known")
step({ runner(3, 200, 7800) }, 300) step({ runner(18, 200, 7800) }, 304)
expect(not include("ran_off").known(7800), "a boss of the row: not learned", "known")
kept = { ran_off = "x" }
base()
local fine, err = pcall(step, { runner(3, 200) }, 400)
expect(fine and not include("ran_off").known(6223), "kept of another shape: no error", err)
kept = nil
-- Zul'Farrak, Ragdan's five, 30 December 2026, 03:29:13: Sezz'ziz stood 27 yards from the anchor, "hangs back", at 7% nobody
-- went after him, and trolls came beside him two by two for three minutes: 21 at once, all five dead. Gone to, and the head.
base()
on_input("instance zf")
memory.woke, memory.inside = "used", true
local SEZZ, NEK = "f130001c6b00aa01", "f130001e7400aa02"
fight({ foe(NEK, 7796, "Nekrum Gutchewer", 3, 0), foe(SEZZ, 7275, "Shadowpriest Sezz'ziz", 24, 0) }, 5, { target = NEK, on_map = 209 }, 209)
expect(memory.target == SEZZ and moved and moved.x > 20 and memory.anchor and memory.anchor.x > 20,
       "a boss who has others come while he lives: gone to, the anchor with us, not kept to our place",
       tostring(memory.target) .. " " .. tostring(moved and moved.x) .. " " .. table.concat(said, " | "))
-- What the table says is what ours have seen: nothing that only a script names.
base()
local t = include("callers")
local odd = {}
for e, c in pairs(t) do if type(c) ~= "table" or not c.name or not (c.how == "ran off" or c.how == "summoned" or c.how == "summons") then odd[#odd + 1] = e end end
expect(#odd == 0 and t[7849].how == "summons" and t[622].how == "summoned" and t[4291].how == "ran off" and not t[4279] and not t[1706],
       "the table: the Alert System, an Engineer, a Diviner; not Odo, not a Prisoner who never ran", table.concat(odd, ","))
if bad > 0 then error("failed: " .. bad) end
