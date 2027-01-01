-- The party's instance is kept across a restart, and a door on another
-- continent with no way there (three "no path" refusals) sends the party to
-- the nearest instance its level suits here, or to the inn (dgh, 2026-12-23
-- 17:17-17:37: a restart forgot "instance sfk"; Ragdan asked for a path to
-- the Wailing Caverns from Silverpine every 11 s for 20 minutes).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal" }
local function base(name, extra)
  said, told, used, cast = {}, {}, {}, {}
  if not (extra and extra.keep_kept) then kept = nil end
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
  include("instances").instances.gnomer.outside.cut_off = "the door is under the hill, its lift not on the walking map"   -- the mark its row had until by_lift.lua: the rule is for doors that have it
  if not (extra and extra.no_input) then on_input("instance stocks") end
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


-- Kalimdor (y < 0 here) refused; Silverpine walkable.
local NOPATH = function(x, y) if y < 0 then return false, "no path: destination is too far for one route" end return true end
local moved_to
local function outside(name, level, extra, ticks, map)
  extra = extra or {}
  extra.no_input = true
  base(name, extra)
  memory.woke, memory.inside = "used", nil
  memory.phase, memory.stop = "travel", 1
  memory.on_map, memory.arrived = 0, 0
  for tick = 1, ticks do
    local o = obs_of(60000 + tick, "0000000000000300", 1, { map = map or 0, x = -755, y = 1497, z = 17, level = level, in_combat = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -751, y = 1495, z = 17, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = level, dead = false }
    end
    decide(o)
  end
end
local function count_said(text) local n = 0 for _, s in ipairs(said) do if string.find(s, text, 1, true) then n = n + 1 end end return n end

-- 1. The input is kept; a restart (memory empty, no input) takes it up again.
base("Ragdan")
expect(type(kept) == "table" and kept.assigned == "stocks", "the instance from the input is kept", kept and tostring(kept.assigned))
base("Ragdan", { keep_kept = true, no_input = true })
expect(memory.instance == "stocks", "after a restart: the kept instance, not the party's default", tostring(memory.instance))

-- 2. Level 26 in Silverpine, sent to the Wailing Caverns (Kalimdor): after
--    three refusals, said once, to Shadowfang Keep, the nearest that suits, kept.
--    Asked first (2c): five minutes to be placed, standing, and no stall.
local tries = 0
outside("Ragdan", 26, { move_to = function(x, y) if y < 0 then tries = tries + 1 return false, "no path: destination is too far for one route" end return true end }, 400)
expect(memory.instance ~= "sfk" and not (kept and kept.assigned == "sfk") and has("place us at its door, please; in five minutes Shadowfang Keep instead") and not has("stalled") and
       not has("): Shadowfang Keep instead, "), "asked first: the given instance kept five minutes, no stall", tostring(memory.instance) .. " | " .. table.concat(said, " | "))
expect(tries <= 4, "the unreachable door is not asked of the planner again while we wait", tostring(tries))
-- 2e. The planner finds a way to the door's numbers on OUR map (they are a
--     place on the other continent): not walked, asked from the first tick.
do
  local walked = 0
  outside("Ragdan", 26, { move_to = function() walked = walked + 1 return true end }, 400)
  expect(walked == 0 and has("it is on map 1, we are on map 0; not walked") and has("place us at its door, please; in five minutes Shadowfang Keep instead"),
         "a door on another map, a path to its numbers on ours: not walked, a placement asked", walked .. " | " .. table.concat(said, " | "):sub(1, 500))
end
-- 2f. The five minutes run out in the middle of a shop round: no change of
--     instance while the list lasts; once it is gone, the change.
do
  base("Ragdan", { no_input = true, move_to = NOPATH })
  memory.woke, memory.inside = "used", nil
  memory.phase, memory.stop = "travel", 1
  memory.on_map, memory.arrived = 0, 0
  local function run(from, to, list)
    for tick = from, to do
      local o = obs_of(60000 + tick, "0000000000000300", 1, { map = 0, x = -755, y = 1497, z = 17, level = 26, in_combat = false })
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                       x = -751, y = 1495, z = 17, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
      end
      if list and tick > from + 40 then memory.shop = { x = -755, y = 1497, z = 17, map = 0, made_gap = 0, smith = { x = -755, y = 1497, map = 0, entry = 0 } } end
      decide(o)
    end
  end
  run(1, 1400, true)
  expect(memory.instance ~= "sfk" and not has("): Shadowfang Keep instead, "), "five minutes over, a shop round under way: the instance is kept", tostring(memory.instance) .. " | " .. table.concat(said, " | "):sub(-400))
  memory.shop = false
  run(1401, 1500, false)
  expect(memory.instance == "sfk", "the round over: the other instance is taken", tostring(memory.instance) .. " | " .. table.concat(said, " | "):sub(-400))
end
-- 2g. A lead's order names the instance ("instance wc"): asked for five minutes, then the next one
--     we can reach (Thrall, 28 Dec: Degdan's five stood fifteen hours); the wait begins anew after a restart.
do
  local function run(from, to)
    for tick = from, to do
      local o = obs_of(60000 + tick, "0000000000000300", 1, { map = 0, x = -755, y = 1497, z = 17, level = 26, in_combat = false })
      for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
        o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                       x = -751, y = 1495, z = 17, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 26, dead = false }
      end
      decide(o)
    end
  end
  base("Ragdan", { no_input = true, move_to = NOPATH })
  on_input("instance wc")
  memory.woke, memory.inside = "used", nil
  memory.phase, memory.stop = "travel", 1
  memory.on_map, memory.arrived = 0, 0
  run(1, 1100)
  expect(memory.instance == "wc" and count_said("a lead's order names it; place us at its door, please; in five minutes the next one we can reach") == 1 and not has("instead of"),
         "a lead's order: the instance kept while we ask", tostring(memory.instance) .. " | " .. table.concat(said, " | "):sub(-500))
  expect(type(kept) == "table" and kept.ordered == "wc", "the order is kept beside the instance", kept and tostring(kept.ordered))
  run(1101, 1400)
  expect(memory.instance == "sfk" and has("not placed in 5 minutes: Shadowfang Keep instead of Wailing Caverns"), "not placed: the next one we can reach", tostring(memory.instance) .. " | " .. table.concat(said, " | "):sub(-500))
  expect(kept.assigned == "sfk" and kept.ordered == nil, "and that is kept, as no order", tostring(kept.assigned) .. " " .. tostring(kept.ordered))
  kept = { assigned = "wc", ordered = "wc" }
  base("Ragdan", { keep_kept = true, no_input = true, move_to = NOPATH })
  memory.woke, memory.inside = "used", nil
  memory.phase, memory.stop = "travel", 1
  memory.on_map, memory.arrived = 0, 0
  run(1, 1100)
  expect(memory.instance == "wc" and not has("instead of"), "after a restart: still the ordered instance", tostring(memory.instance) .. " | " .. table.concat(said, " | "):sub(-300))
end
-- 2d. Asking and standing, the party gone: the others are invited all the same.
do
  local invited = {}
  base("Ragdan", { no_input = true, move_to = NOPATH, invite = function(n) invited[#invited + 1] = n end })
  memory.woke, memory.inside = "used", nil
  memory.phase, memory.stop = "travel", 1
  memory.on_map, memory.arrived = 0, 0
  for tick = 1, 400 do
    local o = obs_of(60000 + tick, "0000000000000300", 1, { map = 0, x = -755, y = 1497, z = 17, level = 26, in_combat = false })
    memory.now = o.time
    for _, n in ipairs({ "ragmir", "ragtok", "ragsyn", "ragbol" }) do on_message(n, "hi 0 dps 0 0 0 0 0 0 - 0 100 -") end
    decide(o)
  end
  expect(has("place us at its door, please") and #invited > 0, "asking to be placed with the party gone: the others are invited", #invited .. " | " .. table.concat(said, " | "))
end
outside("Ragdan", 26, { move_to = NOPATH }, 1400)
expect(count_said("three refusals") == 0 and count_said("we are on map 0; not walked") == 1, "the door on another map: said once, the planner not tried three times", table.concat(said, " | "))
local went = has(": Shadowfang Keep instead, ")
expect(went and string.find(went, "Shadowfang", 1, true) and memory.instance == "sfk" and kept and kept.assigned == "sfk",
       "the nearest instance on this continent for level 26, kept", went or table.concat(said, " | "))
expect(count_said("cannot go to -740 -2214") <= 1, "not asked again every eleven seconds", tostring(count_said("cannot go to -740 -2214")))

-- 2b. Restarted inside Shadowfang Keep (map 33) with the Wailing Caverns
--     kept: the instance we stand in, not the inn (dgh 21:40).
outside("Ragdan", 26, { move_to = NOPATH }, 120, 33)
went = has("instead")
expect(went and string.find(went, "Shadowfang", 1, true) and memory.instance == "sfk" and not has("waiting at the inn"),
       "inside Shadowfang Keep: that one, not the inn", went or table.concat(said, " | "))

-- 3. Level 9: nothing here suits; to the inn, said once.
moved_to = {}
outside("Ragdan", 9, { move_to = function(x, y) moved_to[#moved_to + 1] = { x = x, y = y } return false, "no path: destination is too far for one route" end,
                        services = function(flags) return flags == 0x10000 and { { entry = 6739, x = 500, y = 1600, z = 50, distance = 1260 } } or {} end }, 120)
expect(count_said("waiting at the inn") == 1, "no instance for the level: the inn, said once", table.concat(said, " | "))
expect(moved_to[#moved_to] and moved_to[#moved_to].x == 500, "walking to the inn", moved_to[#moved_to] and moved_to[#moved_to].x)

-- 3b. Level 60 at the foot of Blackrock Spire, its assignment unreachable:
--     never into Lower or Upper Blackrock Spire, which are Joel's.
local function outside_at(level, x, y, ticks, move_to)
  base("Ragdan", { no_input = true, move_to = move_to })
  memory.woke, memory.inside, memory.phase, memory.stop, memory.on_map, memory.arrived = "used", nil, "travel", 1, 0, 0
  for tick = 1, ticks do
    local o = obs_of(60000 + tick, "0000000000000300", 1, { map = 0, x = x, y = y, z = 287, level = level, in_combat = false })
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = x, y = y, z = 287, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = level, dead = false }
    end
    decide(o)
  end
end
outside_at(60, -7522, -1235, 120, function(x, y) if y < -2000 then return false, "no path: destination is too far for one route" end return true end)
expect(memory.instance ~= "lbrs" and memory.instance ~= "ubrs" and not (kept and (kept.assigned == "lbrs" or kept.assigned == "ubrs")),
       "level 60 by the Spire: never Lower or Upper Blackrock Spire", tostring(memory.instance) .. " | " .. (has("instead") or "-"))

-- 4. Kept and remembered values of another shape: no error.
base("Ragdan", { no_input = true })
kept, memory.nopath, memory.stranded = { assigned = 5 }, "x", 3
local ok, err = pcall(function()
  base("Ragdan", { keep_kept = true, no_input = true })
  memory.nopath, memory.stranded = "x", 3
  outside("Ragdan", 26, { move_to = NOPATH, keep_kept = true }, 30)
end)
expect(ok, "values of another shape: no error", tostring(err))
-- 5. Gnomeregan kept, the party on Kalimdor: its door cannot be walked to from
--    anywhere, so it is kept and placement asked, not another in its stead
--    (dgh Orgrimmar 2026-12-24 18:33-20:44: Blackfathom Deeps six times).
kept = { assigned = "gnomer" }
outside("Ragdan", 28, { move_to = function() return false, "no path: the destination is not on walkable ground" end, keep_kept = true }, 160, 1)
expect(memory.instance == "gnomer" and not has("instead") and has("PLACE US") and has("we keep it; place us at its door"),
       "an instance reached only by placement: kept, placement asked, no other in its stead", tostring(memory.instance) .. " | " .. table.concat(said, " | "))
expect(count_said("we keep it") == 1, "asked once in five minutes", tostring(count_said("we keep it")))
memory.stranded = 3
local ok5, err5 = pcall(function()
  for tick = 1, 60 do decide(obs_of(70000 + tick, "0000000000000300", 1, { map = 1, x = -755, y = 1497, z = 17, level = 28, in_combat = false })) end
end)
expect(ok5, "memory.stranded of another shape: no error", tostring(err5))
-- 6. The three temporary fives: each led by its warrior, at its dungeon.
local inst = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))()
for _, t in ipairs({ { "husdan", "bertok", "rfc" }, { "baxhil", "baxbel", "wc" }, { "guxdan", "bexhil", "wc" } }) do
  local p, q = inst.party_of(t[1]), inst.party_of(t[2])
  expect(p and p == q and p[1] == t[1] and #p == 5 and p.instance == t[3] and inst.instances[t[3]], "a temporary five: " .. t[1] .. " leads to " .. t[3], p and p.instance)
end
if bad > 0 then error("failed: " .. bad) end
