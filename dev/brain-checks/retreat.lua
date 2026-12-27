-- After a fight with more about, the party goes back to cleared ground, rests
-- to full and waits twenty quiet seconds; what comes on us with the healer
-- under half is a retreat fight (Thrall's rule after Kam Deepfury's block,
-- 2026-12-23 13:16: a Convict walked in two seconds after a fight, the healer
-- at a fifth, three more, a wipe).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [122] = "Frost Nova" }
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
    move_to = function() return true end, approach = function() return true end,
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


local function party_of(o, healer_share)
  for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
    o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                   x = o.x - 3, y = o.y, z = 0, health = 900, max_health = 900,
                   power = n == "Degmir" and healer_share * 1500 or 900, max_power = n == "Degmir" and 1500 or 900,
                   power_type = 0, level = 25, dead = false }
    memory.now = o.time
    on_message(n, string.format("hi 34 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degzan" and 1 or 0))
  end
end
local function foe(o, g, x, on)
  o.units[#o.units + 1] = { guid = g, entry = 1701, name = "Defias Convict", hostile = true, dead = false, is_player = false, health = 1500,
                            max_health = 1500, x = x, y = 0, z = 0, distance = math.abs(x - o.x), moving = false, power_type = 1, max_power = 0,
                            power = 0, unit_flags = 0, target = on }
end

-- 1. A fight that comes on us with the healer at 40%: a retreat fight, back to
-- the ground cleared last; at 80%, an ordinary one. The healer's share is on
-- the fight line either way.
local function attacked(share)
  base("Degdan")
  memory.phase, memory.run = "ready", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since, memory.cleared = 2, 1000, { x = -20, y = 0, z = 0 }
  for tick = 1, 3 do
    local o = obs_of(9000 + tick, "0000000000000300", 1)
    foe(o, "F130000600000001", 3, o.guid)
    party_of(o, share)
    decide(o)
  end
end
attacked(0.40)
expect(memory.retreat and memory.anchor and memory.anchor.x == -20 and has("retreat fight: the healer at 40%; back to -20 0") and has("healer=40%"),
       "the healer at 40%: a retreat fight, back to the cleared ground", table.concat(said, " | "))
expect((memory.run.dry_starts or 0) == 1 and (memory.run.retreats or 0) == 1, "counted: a dry start, a retreat", tostring(memory.run.dry_starts))
-- 1b. One that comes three seconds after a fight's end is its tail: no
-- retreat even with the healer at 30%, and not a dry start.
local function tail_of(share)
  base("Degdan")
  memory.phase, memory.run = "ready", { n = 1, at = 0, last_fight = 9001 / 4 - 3, pulls = 5, down = {} }
  memory.stop, memory.since, memory.cleared = 2, 1000, { x = -20, y = 0, z = 0 }
  for tick = 1, 3 do
    local o = obs_of(9000 + tick, "0000000000000300", 1)
    foe(o, "F130000600000001", 3, o.guid)
    party_of(o, share)
    decide(o)
  end
end
tail_of(0.30)
expect(not memory.retreat and not has("retreat fight") and (memory.run.tails or 0) == 1 and (memory.run.dry_starts or 0) == 0,
       "three seconds after a fight: its tail, no retreat, not a dry start", table.concat(said, " | "))
attacked(0.80)
expect(not memory.retreat and has("healer=80%") and not has("retreat fight"), "the healer at 80%: an ordinary fight", table.concat(said, " | "))

-- 2. The fight over with three more within 45 yards: back to the anchor, then
-- rest, then twenty quiet seconds; one new in sight starts the twenty again.
local moved = {}
base("Degdan", { move_to = function(x, y, z) moved[#moved + 1] = { x = x, y = y } return true end })
memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
memory.anchor, memory.plan = { x = -15, y = 0, z = 0 }, "far"
local settled_at, newcomer_at, over_at, x = nil, nil, nil, 0
for tick = 1, 220 do
  -- Still while the fight lasts; then a yard a tick toward where we were sent.
  if over_at and #moved > 0 then x = math.max(-15, x - 1) end
  local o = obs_of(10000 + tick, "0000000000000300", 1, { in_combat = tick <= 2, x = x })
  if tick == 1 then memory.fighting = o.time - 20 end
  if tick <= 2 then foe(o, "F130000600000001", x + 2, o.guid) end
  for i = 1, 3 do
    o.units[#o.units + 1] = { guid = "F13000060000004" .. i, entry = 1701, name = "Defias Inmate", hostile = true, dead = false, is_player = false,
                              health = 1500, max_health = 1500, x = 30 + i, y = 10, z = 0, distance = 30 + i - x, moving = false, power_type = 1,
                              max_power = 0, power = 0, unit_flags = 0 }
  end
  if tick >= 90 then
    newcomer_at = newcomer_at or tick
    o.units[#o.units + 1] = { guid = "F130000600000050", entry = 1702, name = "Defias Prisoner", hostile = true, dead = false, is_player = false,
                              health = 1500, max_health = 1500, x = 25, y = -10, z = 0, distance = 30, moving = true, power_type = 1,
                              max_power = 0, power = 0, unit_flags = 0 }
  end
  party_of(o, 0.95)
  for _, m in ipairs(o.party) do m.x, m.distance = x - 2, 2 end
  decide(o)
  if not over_at and tick > 2 and not memory.fighting then over_at, moved = tick, {} end
  if not settled_at and has("settled after") then settled_at = tick end
end
local back = false
for _, m in ipairs(moved) do if m.x == -15 then back = true end end
expect(back and has("after a fight with more about: back"), "a fight over with more about: back to the anchor to rest", table.concat(said, " | "))
expect(has("settling: Defias Prisoner came into sight"), "one new in sight is said", table.concat(said, " | "))
expect(settled_at and settled_at >= newcomer_at + 80, "settled only twenty seconds after the last new one", tostring(settled_at))

-- 2a. What this run saw at a rest before is not new again (dg3h, Shadowfang
-- Keep, 2026-12-25: the same two on their rounds, twenty seconds each time),
-- unless it comes close; and the twenty seconds run while we rest.
local function rest(known, walker_x, ready_at, rests, untried)
  base("Degdan")
  if untried then for _, p in ipairs(include("instances").parties) do p.rest_trial = nil end end
  memory.phase, memory.run = "ready", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {}, rest_seen = known, rests = rests }
  memory.stop, memory.since = 2, 1000
  memory.settle = { at = { x = 0, y = 0, z = 0 }, since = 12000 }
  for tick = 1, 400 do
    local o = obs_of(12000 + tick, "0000000000000300", 1, { in_combat = false })
    if tick >= 40 then
      local wx = walker_x(tick)
      o.units[1] = { guid = "F130000600000050", entry = 1702, name = "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 1500,
                     max_health = 1500, x = wx, y = 0, z = 0, distance = wx, moving = true, power_type = 1, max_power = 0, power = 0, unit_flags = 0 }
    end
    party_of(o, tick < ready_at and 0.3 or 0.95)
    decide(o)
    if has("settled after") or not memory.settle then return tick end
  end
  return 999
end
local function far() return 35 end
local t = rest(nil, far, 1)
expect(t >= 118 and t <= 124, "one never seen: twenty seconds more", t)
t = rest({ F130000600000050 = true }, far, 1)
expect(t >= 90 and t <= 96, "one this run saw at a rest before: no more waiting for it", t)
t = rest({ F130000600000050 = true }, function(k) return k < 60 and 35 or 20 end, 1)
expect(t >= 138 and t <= 144, "but come within 25 yards: twenty seconds more", t)
t = rest({ F130000600000050 = true }, far, 200)
expect(t >= 198 and t <= 206, "fifty seconds of rest with nothing new: on at once", t)
t = rest("x", far, 1)
expect(t >= 118 and t <= 124, "another shape in memory: no error", t)
-- Every other rest of a run goes without them, to see what they are worth
-- (fifty runs of 2026-12-27: 373 s a run in them, rested and ready).
t = rest(nil, far, 1, 1)
expect(t <= 20 and has("rested, at once") and memory.run.rests == 2, "the second rest: rested, and on at once", t)
t = rest(nil, far, 60, 1)
expect(t >= 58 and t <= 66 and has("rested, at once"), "but never before the healer is rested", t)
t = rest(nil, far, 1, 2)
expect(t >= 118 and t <= 124 and has("nothing new in sight"), "the third: twenty seconds again", t)
t = rest(nil, far, 1, 1, true)
expect(t >= 118 and t <= 124 and not has("at once") and memory.run.rests == 1, "a party that is not in the trial: twenty seconds every time", t)
t = rest(nil, far, 1, "x")
expect(t >= 118 and t <= 124, "a count of another shape: no error", t)

-- 2b. Settling three minutes in place (the healer slow to fill): waiting,
-- not a stall; the stop is kept (dga, run 7, 13:53: Targorr given up).
base("Degdan")
memory.phase, memory.run = "ready", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
memory.settle = { at = { x = 0, y = 0, z = 0 }, since = 12000 }
for tick = 1, 720 do
  local o = obs_of(12000 + tick, "0000000000000300", 1, { in_combat = false })
  for i = 1, 3 do
    o.units[#o.units + 1] = { guid = "F13000060000004" .. i, entry = 1701, name = "Defias Inmate", hostile = true, dead = false, is_player = false,
                              health = 1500, max_health = 1500, x = 30 + i, y = 10, z = 0, distance = 32, moving = false, power_type = 1,
                              max_power = 0, power = 0, unit_flags = 0 }
  end
  party_of(o, 0.40 + tick / 2000)
  decide(o)
end
expect(not has("stalled") and not has("giving up") and memory.stop == 2, "three minutes settling is waiting, not a stall: the stop kept",
       has("stalled") or tostring(memory.stop))

-- 2c. The ground last cleared 700 yards off (cleared before a wipe and the
--     walk in from the door, dga Gnomeregan 05:14): rest here, said.
base("Degdan")
memory.phase, memory.run = "ready", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
memory.stop, memory.since = 2, 1000
memory.settle = { at = { x = 700, y = 0, z = 0 }, since = 12000 }
for tick = 1, 20 do
  local o2 = obs_of(12000 + tick, "0000000000000300", 1, { in_combat = false })
  party_of(o2, 0.9)
  decide(o2)
end
expect(has("settling: the ground last cleared is 700 yards off; resting here") and memory.settle and memory.settle.at.x == 0,
       "the ground last cleared far off: rest here", table.concat(said, " | ") .. " settle=" .. tostring(memory.settle and memory.settle.at and memory.settle.at.x))
-- 2d. A place six yards off that is not got to: ten seconds, then rest here
--     (dg4h, Blackfathom's lake, 2026-12-25 17:00:10, six minutes). A walk
--     under way is not cut short. Memory of another shape is no error.
local function short_of(moving, short)
  base("Degdan")
  memory.phase, memory.run = "ready", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  memory.settle = { at = { x = 6, y = 0, z = 0 }, since = 12000, short = short }
  for tick = 1, 60 do
    local o2 = obs_of(12000 + tick, "0000000000000300", 1, { in_combat = false })
    o2.moving = moving
    party_of(o2, 0.9)
    decide(o2)
  end
  return has("6 yards short of 6 0 and no nearer: resting here")
end
expect(short_of(false) and memory.settle and memory.settle.at.x == 0, "six yards short and no way: rest here", table.concat(said, " | "))
expect(not short_of(true), "on the way there: walks on", table.concat(said, " | "))
expect(short_of(false, "x"), "memory of another shape: counted afresh", table.concat(said, " | "))
-- 3. The mage in a retreat fight with two on it: Frost Nova.
base("Degzan", { spellbook = function() return { { id = 122, name = "Frost Nova", level = 10 } } end, spell_count = function() return 1 end })
for tick = 1, 4 do
  local LEAD = "000000000000015B"
  local o = obs_of(11000 + tick, "0000000000000403", 8, { power = 1000, max_power = 1000 })
  foe(o, "F130000600000061", 3, o.guid)
  foe(o, "F130000600000062", 4, o.guid)
  o.units[#o.units + 1] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 8, y = 0, z = 0,
                            distance = 8, health = 800, max_health = 900 }
  o.party[1] = { name = "Degdan", guid = LEAD, unit = 3, in_view = true, online = true, distance = 8, x = 8, y = 0, z = 0,
                 health = 800, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
  memory.now = o.time
  on_message("Degdan", string.format("st fight 34 8.0 0.0 0.0 %s 8.0 0.0 0.0 none 0 0 1", "F130000600000061"))
  decide(o)
end
local nova = false
for _, c in ipairs(cast) do if c == "Frost Nova" then nova = true end end
expect(nova and has("frost nova: 2 on us"), "the mage, two on it in a retreat fight: Frost Nova", table.concat(cast, ",") .. " | " .. table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
