-- Before a pull of four: the mage's sheep marked on one, our rogue's Sap on
-- another (stealthed, on one not fighting yet); the Sap holding, the sheep's
-- mark is back in its slot and the sapped one is not fought. A failed sap
-- goes on with the sheep alone; never with Joel's party (Thrall, 2026-12-23,
-- after three deaths with the healer dry on pulls of four).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [6770] = "Sap", [355] = "Taunt", [1161] = "Challenging Shout",
                 [100] = "Charge", [1784] = "Stealth", [62124] = "Hand of Reckoning", [31789] = "Righteous Defense" }
local moved   -- the last place walked to
local function base(name, extra)
  said, kept, told, used, cast, moved = {}, nil, {}, {}, {}, nil
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() if KEPT_BEATS then kept = kept or {} kept.beats = KEPT_BEATS end return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end, uses = function() return {} end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function(id) return COOLS and COOLS(id, (NOW_TICK or 50000) - 50000) or 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end, approach = function(g) moved = { guid = g } return true end,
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
  if not SAP_OFF then on_input("sap on") end
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function sap_said() for _, s in ipairs(said) do if string.match(s, "^DG [%d.]+ sap: ") then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end


local SAPPED = {}
local at_fail   -- the sleeper slot on the tick the sap was said to fail
local ME = "0000000000000300"
local PACK, BOSS, GAP = 4, nil, 1
local SLEEPER   -- a scene forces the sheep's mark
-- For the cases after 6: our rogue in sight, the pack's offset, level and
-- facing, one more foe apart from the pack, whom the spoiled pack turns on,
-- the tank's spells and what wb.path says.
local ROGUE, OFF, LEVEL, FACING, APART, ON, KIT, PATH = nil, 0, 24, 0, nil, nil, nil, nil
TRAIL = nil   -- a global: crumbs every four yards back along -x
local RG = "0000000000000404"
local function pack_of(o, spoil)
  for i = 1, PACK do
    local g = string.format("F13000060000002%d", i)
    o.units[#o.units + 1] = { guid = g, entry = (i == 1 and BOSS) or 1700 + i, name = "Defias Inmate " .. i, hostile = true, dead = false, is_player = false,
                              health = 1500, max_health = 1500, x = 20 + OFF + i, y = i * GAP, z = 0, distance = math.sqrt((20 + OFF + i) ^ 2 + (i * GAP) ^ 2), moving = false,
                              power_type = i == 3 and 0 or 1, max_power = i == 3 and 500 or 0, power = 0, unit_flags = 0,
                              target = (spoil and i ~= 1) and (ON or ME) or nil, level = LEVEL, facing = FACING }
  end
  for _, apart in ipairs({ APART or false, APART2 or false }) do if apart then
    local a = {}
    for k, v in pairs(apart) do a[k] = v end
    if WALKER_MOVES and (o.tick or 0) < 50050 then a.x, a.y = 24, 6 end
    a.distance = math.sqrt(a.x * a.x + a.y * a.y)
    o.units[#o.units + 1] = a
  end end
  if ROGUE then
    local r = { guid = RG, is_player = true, hostile = false, class = 4, level = 25, z = 0, dead = false, health = 900, max_health = 900 }
    for k, v in pairs(ROGUE) do r[k] = v end
    r.distance = math.sqrt(r.x * r.x + r.y * r.y)
    o.units[#o.units + 1] = r
  end
end
local function prepull(ticks, sap_lands, spoil, escort)
  local extra = { auras = function(g) return SAPPED[g] and { { spell = 6770 } } or {} end, path = PATH }
  if KIT then
    extra.spellbook = function() local t = {} for i, n in ipairs(KIT) do for id, name in pairs(SPELLS) do if name == n then t[i] = { id = id, name = n, level = 1, passive = false } end end end return t end
    extra.spell_count = function() return #KIT end
  end
  base("Degdan", extra)
  for k in pairs(SAPPED) do SAPPED[k] = nil end
  if WALKER then include("field").patrols = function(u) return u.guid == WALKER end end
  at_fail = nil
  if escort then
    for _, p in ipairs(include("instances").parties) do if p[1] == "degdan" then p.escort = true end end
  end
  memory.phase, memory.stop, memory.since = "ready", 2, -10000
  memory.on_map, memory.arrived = 34, 0
  if TRAIL then
    memory.trail = { map = 34 }
    for i = 16, 1, -1 do memory.trail[#memory.trail + 1] = { x = -4 * i, y = 0, z = 0 } end
  end
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  for tick = 1, ticks do
    local o = obs_of(50000 + tick, ME, TANK or 1, { in_combat = false, power = 0 })
    pack_of(o, spoil and tick > 20)
    if SLEEPER then memory.sleeper = SLEEPER end
    NOW_TICK = o.tick
    if WALL_WAS and tick == 1 then memory.wall_wait = WALL_WAS end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 %d 1 0 %d - 0", n == "Degmir" and "healer" or "damage", n == "Degzan" and 1 or 0, n == "Degbel" and (SAP_WORD or 1) or 0))
    end
    if SAP_NO and tick == 20 and type(memory.sap) == "table" and memory.sap.guid then on_message("Degbel", "sapno " .. memory.sap.guid .. " no way in unseen") end
    decide(o)
    if at_fail == nil and has("sap failed") then at_fail = memory.sleeper or false end
    if sap_lands and type(memory.sap) == "table" and memory.sap.guid and tick > 12 then SAPPED[memory.sap.guid] = true end
  end
  if escort then
    for _, p in ipairs(include("instances").parties) do if p[1] == "degdan" then p.escort = nil end end
  end
end

-- 0. Off unless asked for; asked for, kept, for a restart or another policy between.
SAP_OFF = true
prepull(60, true)
expect(not has("sap: ") and has("to sleep on the pull: "), "not asked for: no Sap, the sheep as ever", table.concat(said, " | "))
on_input("sap on")
expect(memory.sap_on == true and kept and kept.sap == true, "sap on: kept", kept and tostring(kept.sap))
on_input("sap off")
expect(memory.sap_on == false and kept.sap == nil, "sap off: gone", kept and tostring(kept.sap))
SAP_OFF = nil

-- 1. A pull of four: sheep marked on one, Sap on another; it holds; the mark is back.
prepull(60, true)
local mark, sapline, holds = has("to sleep on the pull: "), has("sap: "), has("sap holds")
local marked = mark and string.match(mark, "to sleep on the pull: (.-),")
local sapname = sapline and string.match(sapline, "sap: (.*)$")
expect(marked and sapname and marked ~= sapname, "the sheep marked on one, the sap on another", table.concat(said, " | "))
expect(holds and memory.sapped and memory.sleeper and memory.sapped ~= memory.sleeper,
       "the sap holds: the sapped kept apart, the sheep's mark back in its slot", tostring(memory.sapped) .. " / " .. tostring(memory.sleeper))
expect(holds and string.find(holds, "rogue %-?[0-9]+ yards from target; 1 of 1 held this run"),
       "the hold line: the rogue's distance, holds against tries this run", tostring(holds))
-- 2. The sap spoiled (the target starts fighting): said, the pull goes on with the sheep alone.
prepull(60, false, true)
local mark2 = has("to sleep on the pull: ") and string.match(has("to sleep on the pull: "), "pull: (.-),")
expect(has("sap failed") and at_fail and memory.sap and at_fail ~= memory.sap.guid and has("fight "),
       "a failed sap: said, and the sheep's mark back", table.concat(said, " | "))
expect(has("0 of 1 held this run"), "a failure counted against the tries", table.concat(said, " | "))
expect(memory.expect == 4, "how many the pull may bring stays written down", tostring(memory.expect))
-- 3. Joel's party: no sap.
prepull(60, true, false, true)
expect(not has("sap: "), "Joel's party: no sap", table.concat(said, " | "))
-- 4. The fight: the sapped one is not the kill target.
prepull(60, true)
local sap_guid = memory.sapped
expect(sap_guid ~= nil and memory.target ~= sap_guid, "the sapped one is not pulled or fought", tostring(memory.target))
-- 5. A boss with one more beside him (Kam Deepfury and his cell): a big pull,
--    with the sheep and the sap, though only two.
for _, stop in ipairs(include("instances").instances.stocks.stops) do if stop.boss and not BOSS then BOSS = stop.boss end end
PACK = 3
prepull(60, true)
expect(has("big pull: ") and has("sap: "), "a boss with two more: a big pull, sheep and sap", table.concat(said, " | "))
-- 5b. Where a big pull is fought: 25 yards back with nobody else about; with
--     another standing 28 yards off beside the way back, on the first ground
--     out of its reach (the Alliance 61s at Watchkeeper Gargolmar,
--     2026-12-25 10:00: fought 25 back among standing packs, a wipe).
TRAIL = true
prepull(60, true)
expect(memory.plan == "far" and memory.anchor and memory.anchor.x == -28, "a big pull, nobody else about: 25 yards back as before",
       tostring(memory.plan) .. " " .. tostring(memory.anchor and memory.anchor.x))
APART = { guid = "F130000600000031", entry = 1799, name = "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500,
          x = -20, y = 20, z = 0, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0, level = 24, facing = 0 }
prepull(60, true)
expect(memory.plan == "far" and memory.anchor and memory.anchor.x == -60, "a big pull, another beside the way back: fought on ground out of its reach",
       tostring(memory.plan) .. " " .. tostring(memory.anchor and memory.anchor.x))
-- ... and in a crowded court, where nothing on the trail is out of all reach:
-- not 25 back beside one that would see us there, but the first ground behind
-- it where none does (the Alliance 36s, the Cathedral, 2026-12-26 05:03).
APART.x, APART.y = -28, 17
APART2 = {}
for k, v in pairs(APART) do APART2[k] = v end
APART2.guid, APART2.x, APART2.y = "F130000600000032", -90, 0
prepull(60, true)
expect(memory.plan == "far" and memory.anchor and memory.anchor.x < -28 and memory.anchor.x >= -44 and has("fought farther back") and has("others in view as we pull from"), "a crowded court: fought where nobody notices us",
       tostring(memory.plan) .. " " .. tostring(memory.anchor and memory.anchor.x))
APART.y, APART2.x = 28, -80
prepull(60, true)
expect(memory.plan == "far" and memory.anchor and memory.anchor.x == -28, "one near the place, but out of its notice: 25 back as before",
       tostring(memory.plan) .. " " .. tostring(memory.anchor and memory.anchor.x))
TRAIL, APART, APART2 = nil, nil, nil
-- ... and two ordinary ones are not.
BOSS = nil
prepull(30, true)
PACK = 4
expect(not has("big pull: "), "three without a boss: not a big pull", table.concat(said, " | "))

-- 6. A kept value of another shape: no error.
local ok, err = pcall(function() base("Degdan") memory.sap, memory.sapped = "x", 7 prepull(30, true) end)
expect(ok, "values of another shape: no error", tostring(err))

-- 7. With our rogue in sight (Thrall, after dga run 13's failed Saps at
--    22:35 and 22:44). Held and failed are counted for the run line.
ROGUE = { x = -4, y = 0 }
prepull(60, true)
expect(has("sap: ") and (memory.run.sap_held or 0) == 1, "the rogue in sight, nothing in the way: the Sap, held, counted",
       (memory.run.sap_held or 0) .. " | " .. table.concat(said, " | "))
prepull(60, false, true)
expect((memory.run.sap_failed or 0) == 1 and type(memory.sap_failed) == "table", "a failed Sap: counted, and kept for the rescue", tostring(memory.run.sap_failed))
-- A death in that fight, told by the dead one's own word, is put down to it
-- (Paxbel, Stratholme, 2026-12-26 06:28:33: sap_fail_deaths=0); one in a
-- later fight is not.
do
  local dead = "hi 34 damage 1 0 0 1 0 0 - 0"
  on_message("Degvar", dead)
  expect(memory.run.sap_fail_deaths == 1, "a death in the fight a failed Sap began: counted to it",
         tostring(memory.run.sap_fail_deaths) .. " deaths " .. tostring(memory.run.deaths) .. " fight " .. tostring(memory.run.pulls))
  memory.run.pulls = memory.run.pulls + 1
  on_message("Degbel", dead)
  expect(memory.run.deaths == 2 and memory.run.sap_fail_deaths == 1, "one in the next fight: not", tostring(memory.run.sap_fail_deaths) .. " of " .. tostring(memory.run.deaths))
end
expect(has("; nearest other Defias Inmate "), "a failed Sap says the nearest other of them", table.concat(said, " | "))
-- 8. Another of them within ten yards of the way in: no Sap (22:44).
ROGUE, APART = { x = 22, y = 32 }, { guid = "F130000600000031", entry = 1790, name = "Defias Prisoner", hostile = true, dead = false, is_player = false,
                                    health = 1500, max_health = 1500, x = 20, y = 18, z = 0, level = 24, unit_flags = 0, moving = false, power_type = 1, max_power = 0, power = 0 }
prepull(30, true)
expect(not sap_said() and has("no sap: ") and has("would see the rogue on the way to"), "another of them on the rogue's way in: no Sap", table.concat(said, " | "))
APART = nil
-- 9. One above the rogue's level: no Sap.
ROGUE, LEVEL = { x = -4, y = 0, level = 23 }, 24
ROGUE.level = 23
prepull(30, true)
expect(not sap_said() and has("above the rogue's level"), "above the rogue's level: no Sap", table.concat(said, " | "))
-- 10. Facing the rogue with no way round behind it: no Sap (22:35); with a way round, the Sap.
ROGUE, FACING = { x = -4, y = 0 }, math.pi
-- Partial only to the spots behind them (x past 24), not to them.
PATH = function(x, y) if x > 24.2 then return { partial = true, length = 90 } end return { partial = false, length = math.sqrt(x * x + y * y) + 4 } end
prepull(30, true)
expect(not sap_said() and has("no sap: "), "facing the rogue, no way round: no Sap", table.concat(said, " | "))
PATH = function(x, y) return { partial = false, length = math.sqrt(x * x + y * y) + 4 } end
prepull(30, true)
expect(sap_said(), "facing the rogue with a way round: the Sap", table.concat(said, " | "))
FACING, PATH = 0, nil
-- 11. The tank, 29 yards and more from them while the rogue goes in, moves
--     to within 22 yards of the Sap point and beyond their reach.
OFF = 8
prepull(14, false)
local spot = has("waiting near the sap at ")
local sx, sy
if spot then sx, sy = string.match(spot, "at (%-?[%d.]+) (%-?[%d.]+),") end
sx, sy = tonumber(sx), tonumber(sy)
local ok11 = sx ~= nil and moved ~= nil and moved.x ~= nil and math.abs(moved.x - sx) < 1 and math.abs(moved.y - sy) < 1
if ok11 then
  local tg
  for i = 1, PACK do if string.find(sap_said() or "", "Defias Inmate " .. i .. "$") then tg = { x = 20 + OFF + i, y = i } end end
  ok11 = tg ~= nil and math.sqrt((sx - (tg.x - 3.5)) ^ 2 + (sy - tg.y) ^ 2) <= 22.5
  for i = 1, PACK do if math.sqrt((sx - (20 + OFF + i)) ^ 2 + (sy - i) ^ 2) < 20.5 then ok11 = false end end
end
expect(ok11, "the tank waits within 22 yards of the Sap point, beyond their reach", tostring(spot) .. " | moved " .. tostring(moved and moved.x) .. " | " .. table.concat(said, " | "))
OFF = 0
-- 12. The Sap fails and they turn on the rogue 23 yards off: the same tick
--     the tank Taunts the first and stands, for the rogue comes to him; two on
--     the rogue beside the tank, Taunt cooling: Challenging Shout.
ROGUE, ON, KIT = { x = 20, y = 12 }, RG, { "Taunt", "Challenging Shout", "Charge" }
prepull(24, false, true)
expect(has("sap failed: we fight here") and has("sap failed: Taunt on") and not (moved and moved.x and math.abs(moved.x - 20) < 1) and
       memory.anchor and memory.anchor.x == 0, "a failed Sap: Taunt on the first on the rogue, and the fight is where we stand", table.concat(said, " | ") .. " | moved " .. tostring(moved and moved.x))
wb.cooldown = function(id) return id == 355 and 6 or 0 end
local o = obs_of(50025, ME, 1, { in_combat = true, power = 0 })
pack_of(o, true)
for i = 1, PACK do o.units[i].x, o.units[i].y, o.units[i].distance = 2 + i, 0, 2 + i end
for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
  o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                 x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
end
said, cast = {}, {}
memory.camp_at = {}
decide(o)
local shouted = false
for _, c in ipairs(cast) do if c == "Challenging Shout" then shouted = true end end
expect(shouted and has("sap failed: Challenging Shout, "), "two and more on the rogue beside the tank, Taunt cooling: Challenging Shout",
       table.concat(cast, ",") .. " | " .. table.concat(said, " | "))

-- 12'. None on the rogue in the tank's sight: no Taunt, to where one is seen, and the
--      fight is there; one in sight: that one, not the nearest. (Vendan, Stratholme,
--      2026-12-27 08:27:23: four of five Taunts refused for sight, the rogue dead.)
do
  prepull(24, false, true)
  local at, seen = 0, function() return false end
  local function step(tick)
    local o = obs_of(tick, ME, 1, { in_combat = true, power = 0, x = at })
    pack_of(o, true)
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
    end
    said, cast, moved = {}, {}, nil
    memory.camp_at, memory.dg_taunt_at, NOW_TICK = {}, nil, tick
    decide(o)
    return o
  end
  wb.cooldown = function() return 0 end
  wb.sight = function(g) return seen(g) end
  local halts = 0
  wb.stop = function() halts = halts + 1 end
  step(50030)
  local taunted = table.concat(cast, ","):find("Taunt", 1, true)
  expect(not taunted and moved and moved.x and math.abs(moved.x - 20) < 1 and has("in our sight: to where we see them"), "none of them in sight: no Taunt, to the rogue",
         table.concat(cast, ",") .. " moved " .. tostring(moved and moved.x) .. " | " .. table.concat(said, " | "))
  at, halts = 6, 0
  seen = function(g) return g == "F130000600000024" end
  step(50034)
  expect(has("sap failed: Taunt on Defias Inmate 4") and halts > 0 and memory.anchor.x == 6 and not (moved and moved.x == 20), "one in sight, not the nearest: that one, and we fight there",
         table.concat(said, " | ") .. " anchor " .. tostring(memory.anchor and memory.anchor.x))
  wb.sight = nil
end

-- 12a. "We fight here", and one has come while the others stand off: that one
--      first, also when the kill order was another's; none here, and the tank
--      goes to them as before. (The Library, 2026-12-26 13:00:01.)
do
  local function later(tick, near, first)
    local x = obs_of(tick, ME, 1, { in_combat = true, power = 0 })
    pack_of(x, true)
    for i = 1, PACK do
      local d = i == 1 and near or 34 + i
      x.units[i].x, x.units[i].y, x.units[i].distance, x.units[i].target = d, 0, d, ME
    end
    x.party = o.party
    for i = 1, 4 do x.units[#x.units + 1] = { guid = o.party[i].guid, is_player = true, x = -4, y = 0, z = 0, distance = 4, health = 900, max_health = 900, level = 25 } end
    memory.sap_failed, memory.sleeper = nil, nil
    memory.target = x.units[first].guid
    said, moved = {}, nil
    decide(x)
    return x
  end
  local x = later(50060, 3, 3)
  expect(memory.leash.ticks >= 9999 and memory.target == x.units[1].guid and has("we fight here: 1 came to us, 3 stand off"),
         "fighting here: the one that came before those who stand off", tostring(memory.target) .. " " .. table.concat(said, " | "))
  later(50061, 3, 3)
  expect(not has("we fight here: 1 came"), "said once a fight", table.concat(said, " | "))
  x = later(50062, 34, 3)
  local far = false
  for i = 1, PACK do far = far or memory.target == x.units[i].guid end
  expect(far and not has("we fight here:"), "nobody here: to them, as before", tostring(memory.target) .. " " .. table.concat(said, " | "))
end

-- 12b. A paladin tank, and they turn from the rogue to another of ours and
--      back: one place for the whole of it, neither to the rogue nor back to
--      the anchor, and his own taunts. (Paxdan, Stratholme, 2026-12-26
--      06:02:12: "orders taking turns: anchor to 3648 -3145, then to the rogue:
--      sap failed to 3653 -3103, 1 s apart"; "pressed in the fight's 2 s:
--      nothing".)
TANK, ROGUE, ON, KIT, TRAIL = 2, { x = 20, y = 12 }, RG, { "Hand of Reckoning", "Righteous Defense" }, true
prepull(24, false, true)
expect(has("sap failed: Hand of Reckoning on"), "a paladin tank: Hand of Reckoning on the first on the rogue", table.concat(said, " | "))
wb.cooldown = function(id) return id == 62124 and 6 or 0 end
local places, went, seen = 0, {}, nil
for tick = 25, 64 do
  local o = obs_of(50000 + tick, ME, 2, { in_combat = true, power = 300, power_type = 0 })
  ON = tick % 8 < 4 and RG or string.format("%016X", 0x401)
  pack_of(o, true)
  for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                   x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
  end
  moved = nil
  decide(o)
  if moved and moved.x then
    local at = string.format("%.0f %.0f", moved.x, moved.y)
    if at ~= seen then places, seen, went[#went + 1] = places + 1, at, at end
  end
end
expect(places == 0, "they turn from the rogue and back to it: the tank sent nowhere", table.concat(went, ", then "))
expect(has("sap failed: Righteous Defense"), "his taunt cooling, two and more on the rogue: Righteous Defense", table.concat(cast, ","))
TANK, ROGUE, ON, TRAIL = nil, nil, nil, nil

-- 12c. What an older script left, and a Sap given up with nobody woken: no rescue in a later fight.
memory.sap_failed = { tick = 1, rogue = RG }
local late = obs_of(50100, ME, 1, { in_combat = true, power = 0 })
ROGUE, ON = { x = 20, y = 12 }, RG
pack_of(late, true)
said = {}
local ok12, err12 = pcall(decide, late)
expect(ok12 and not has("sap failed: we fight here"), "a failure of the old shape: no rescue, no error", tostring(err12) .. " | " .. table.concat(said, " | "))
ROGUE, ON, KIT = nil, nil, nil

-- 13. The rogue: in stealth before one that faces it, round by its side;
--     behind one that faces away, straight to the spot behind it. After a
--     failed Sap, back to the tank at once.
local MOBG = "F130000600000022"
local MOB_AT = 20
local function rogue_tick(tick, facing, phase, mob_on, try)
  base("Degbel", { auras = function(g) return g == RG and { { spell = 1784 } } or {} end })
  memory.sap_try = try
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  local o = obs_of(tick, RG, 4, { in_combat = mob_on ~= nil, power = 100, power_type = 3 })
  o.units[1] = { guid = MOBG, entry = 1702, name = "Defias Insurgent", hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500,
                 x = MOB_AT, y = 0, z = 0, distance = MOB_AT, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0, level = 24, facing = facing,
                 target = mob_on, targeting_me = mob_on == RG }
  o.party[1] = { name = "Degdan", guid = ME, unit = 1, in_view = true, online = true, distance = 25, x = -25, y = 0, z = 0, health = 900, max_health = 900,
                 power = 0, max_power = 100, power_type = 1, level = 25, dead = false }
  memory.now = o.time
  on_message("Degdan", string.format("st %s 34 -25.0 0.0 0.0 none -25.0 0.0 0.0 %s 0 0 0", phase, MOBG))
  decide(o)
  return o
end
rogue_tick(60000, math.pi, "sap")
expect(has("sap: round behind") and moved and moved.x and math.abs(moved.x - 20) < 1 and math.abs(moved.y) >= 9,
       "before its face: round by its side, beyond its sight", table.concat(said, " | ") .. " | moved " .. tostring(moved and moved.x) .. " " .. tostring(moved and moved.y))
rogue_tick(60000, 0, "sap")
expect(moved and moved.x and math.abs(moved.x - 15.5) < 0.6 and math.abs(moved.y) < 1, "behind one that faces away: to the spot behind it",
       tostring(moved and moved.x) .. " " .. tostring(moved and moved.y))
-- 14. Within Sap's reach (10 yards, no facing): no walk round, though it
--     faces us (dga Gnomeregan 01:38-01:46, three failed with the rogue 4 to 8
--     yards off). Five seconds of walking round at most.
MOB_AT = 8
rogue_tick(60000, math.pi, "sap")
expect(not has("sap: round behind") and not (moved and moved.x and math.abs(math.abs(moved.y or 0) - 9) < 1), "8 yards off, facing us: no walk round",
       table.concat(said, " | ") .. " | moved " .. tostring(moved and moved.x) .. " " .. tostring(moved and moved.y))
MOB_AT = 20
-- 14b. The way once made is walked to its end, however long it takes: five
--      seconds of it, then straight at its face, was how Paxbel was seen
--      three times of three (Stratholme, 2026-12-26 05:56 to 06:07).
rogue_tick(60040, math.pi, "sap", nil, { guid = MOBG, tick = 60039, round = 20, way = { { x = 20, y = -13, z = 0 }, { x = 24.5, y = 0, z = 0 } }, leg = 1 })
expect(moved and moved.x == 20 and moved.y == -13, "ten seconds on the way round: on along it", tostring(moved and moved.x) .. " " .. tostring(moved and moved.y))
rogue_tick(60040, math.pi, "sap", nil, { guid = MOBG, tick = 60039, round = 20 })
expect(moved and moved.x and math.abs(moved.y) >= 9, "what an older script left there: the way is made", tostring(moved and moved.x) .. " " .. tostring(moved and moved.y))
rogue_tick(60008, 0, "fight", RG, { guid = MOBG, tick = 60000, round = 3 })
expect(has("sap failed: back to the tank") and moved and moved.guid == ME, "a failed Sap: the rogue back to the tank at once",
       table.concat(said, " | ") .. " | " .. tostring(moved and moved.guid))
-- 15. Another of them by the spot behind the target, facing it: no Sap (dga
--     Gnomeregan 04:05-04:32: six of seven failed "rogue seen by" a packmate).
ROGUE, APART = { x = 19, y = 40 }, { guid = "F130000600000032", entry = 1791, name = "Defias Watcher", hostile = true, dead = false, is_player = false,
                                    health = 1500, max_health = 1500, x = 13, y = 2.5, z = 0, level = 25, unit_flags = 0, moving = false, power_type = 1,
                                    max_power = 0, power = 0, facing = 0 }
prepull(30, true)
expect(not sap_said() and has("would see the rogue"), "one of them by the spot behind it, facing it: no Sap, said", table.concat(said, " | "))
-- Facing away from it: the Sap.
APART.facing = math.pi
prepull(30, true)
expect(sap_said(), "the same one facing away: the Sap", table.concat(said, " | "))
-- 15b. The same one, facing it, is the one marked for the sheep: it sees
--      all the same, not being asleep yet (dgh Gnomeregan 21:49).
APART.facing = 0
SLEEPER = APART.guid
prepull(30, true)
expect(not sap_said() and has("would see the rogue"), "the facing one is the sheep's mark: still no Sap", tostring(memory.sleeper) .. " | " .. table.concat(said, " | "))
SLEEPER = nil
ROGUE, APART = nil, nil
-- 15c. All of them face the rogue: none without a Distract, with one the Sap. Given up
--      by the rogue: said, the sheep's mark back, no failure counted, and they are pulled.
ROGUE, APART, FACING, GAP = { x = -4, y = 2 }, nil, math.pi, 1
SAP_WORD = 2
prepull(30, true)
expect(sap_said(), "all face the rogue, which has a Distract: the Sap", table.concat(said, " | "))
SAP_NO = true
prepull(60, false)
expect(has("sap given up by the rogue: no way in unseen") and (memory.run.sap_failed or 0) == 0 and memory.sleeper ~= memory.sap.guid and has("fight ") == nil and memory.phase ~= "sap",
       "given up by the rogue: said, no failure, on without it", tostring(memory.phase) .. " | " .. table.concat(said, " | "))
SAP_WORD, SAP_NO, FACING, ROGUE = nil, nil, 0, nil
-- 16. A pack of six or more: no Sap (dgh Gnomeregan 21:49: a pack of eleven,
--     the rogue seen, a wipe). Five: as before.
PACK = 7
prepull(30, true)
expect(not sap_said() and has("no sap: a pack of 7"), "a pack of seven: no Sap, said", table.concat(said, " | "))
PACK = 5
prepull(30, true)
expect(sap_said() and not has("no sap: a pack of"), "a pack of five: the Sap as before", table.concat(said, " | "))
-- 17. One that walks a beat among a pack of seven: waited out forty seconds
--     at most, then pulled as it stands (the Alliance 61s' count,
--     2026-12-25 11:10:47: the Watchkeeper on his beat among the next pack).
PACK, WALKER = 7, "F130000600000022"
prepull(100, true)
expect(not has("big pull: ") and has("walks its beat through a pack of"), "a patrol passing through a pack of seven: waited for, said", table.concat(said, " | "))
prepull(260, true)
expect(not has("big pull: ") and has("pulled the moment they are apart"), "still among them after forty seconds: waited on for the moment they part, said",
       table.concat(said, " | "))
prepull(560, true)
expect(has("big pull: "), "still among them after two minutes: pulled as it stands", table.concat(said, " | "))
-- 18. The patrol by itself first: with the wait begun, the walker comes to
--     stand 30 yards from the pack and within our reach: it is the pull,
--     the pack waits its turn (Thrall, 2026-12-25 11:26).
WALKER = nil
PACK = 4
APART = { guid = "F130000600000041", entry = 1799, name = "Defias Walker", hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500,
          x = 24, y = 6, z = 0, moving = true, power_type = 1, max_power = 0, power = 0, unit_flags = 0, level = 24, facing = 0 }
WALKER = APART.guid
prepull(100, true)
expect(has("walks its beat through a pack of") and memory.pulling == nil, "a patrol among the pack: waited for", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
APART.x, APART.y = -8, -24
WALKER_MOVES = true
prepull(100, true)
WALKER_MOVES = nil
expect(has("the patrol first: Defias Walker") and memory.pulling == APART.guid, "the patrol 30 yards from the pack and in our reach: pulled by itself first",
       tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
-- 18b. Just come into sight, not seen to move yet, but of a kind known to
--      walk (the Horde 61s, 2026-12-25 13:10:40): waited for all the same.
WALKER, WALKER_MOVES = nil, nil
APART.x, APART.y, APART.moving = 24, 6, false
prepull(20, true)
expect(memory.pulling ~= nil, "beside the pack, of a kind we do not know: pulled as before", table.concat(said, " | "))
KEPT_BEATS = { ["1799"] = "walks" }
prepull(100, true)
expect(memory.pulling == nil, "of a kind known to walk: waited for", tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
KEPT_BEATS = nil
-- 19. A patrol beside a pack of one: forty seconds and no more.
PACK = 1
APART.x, APART.y = 24, 16
prepull(260, true)
expect(not has("pulled the moment they are apart") and memory.pulling ~= nil, "a patrol beside a pack of one: no two minutes' wait, pulled after forty seconds",
       tostring(memory.pulling) .. " | " .. table.concat(said, " | "))
APART, WALKER = nil, nil
PACK = 4
-- 19. Seven in the pull and Shield Wall not ready (haul.lua, M.await; the
--     Alliance 62s before Keli'dan, 2026-12-25 23:11:20): waited for when it
--     comes within two minutes, two minutes in all at most.
SPELLS[871] = "Shield Wall"
local function wall(pack, left, ticks, spell_known)
  PACK, KIT = pack, spell_known ~= false and { "Shield Wall" } or { "Taunt" }
  COOLS = function(id, tick) return id == 871 and math.max(0, left - tick / 4) or 0 end
  prepull(ticks, true)
  COOLS = nil
end
wall(7, 60, 100)
expect(has("waiting before a pull of 7: Shield Wall ready in 60 s") and memory.pulling == nil and not has("big pull: "), "seven, Shield Wall ready in a minute: waited for, said",
       table.concat(said, " | "))
wall(7, 60, 300)
expect(memory.pulling ~= nil and has("big pull: 7"), "ready: pulled", table.concat(said, " | "))
wall(7, 200, 60)
expect(memory.pulling ~= nil and not has("Shield Wall ready"), "over three minutes to go: not waited for", table.concat(said, " | "))
wall(5, 60, 60)
expect(memory.pulling ~= nil and not has("Shield Wall ready"), "five in the pull: not waited for", table.concat(said, " | "))
wall(7, 0, 60)
expect(memory.pulling ~= nil and not has("Shield Wall ready"), "ready already: pulled at once", table.concat(said, " | "))
wall(7, 60, 60, false)
expect(memory.pulling ~= nil and not has("Shield Wall ready"), "never learned: pulled at once", table.concat(said, " | "))
PACK, KIT = 7, { "Shield Wall" }
COOLS = function(id) return id == 871 and 90 or 0 end   -- it never comes
prepull(600, true)
expect(memory.pulling ~= nil, "it does not come: pulled after two minutes", table.concat(said, " | "))
WALL_WAS = "x"
prepull(40, true)
expect(has("Shield Wall ready in 90 s"), "memory of another shape: as fresh", table.concat(said, " | "))
WALL_WAS, COOLS, KIT, PACK = nil, nil, nil, 4
if bad > 0 then error("failed: " .. bad) end
