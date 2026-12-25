-- Stepping away from a frozen or rooted creature: the step runs to its end,
-- nothing is pressed facing away from the target (the server refuses that,
-- reason 134), and the cast after it goes off facing the creature. In a small
-- world where walking turns us the way we walk and only face_unit turns us back.
-- (21 Dec, hw: Dunzin, mage 14, pressed every other Frostbolt facing away
-- after Frost Nova and died four times with 70% of its mana.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local ME, MOB, bad = "0000000000000001", "0000000000000002", 0
local CAST = { Frostbolt = 10, Wrath = 6 }                -- ticks
local ROOT = { ["Frost Nova"] = 32, ["Entangling Roots"] = 48 }
local FACING = { ["Wing Clip"] = true, ["Raptor Strike"] = true, ["Mongoose Bite"] = true, ["Arcane Shot"] = true, ["Auto Shot"] = true,
                  Frostbolt = true, ["Fire Blast"] = true, Wrath = true, Moonfire = true }
local function run(class, kit, ticks, rooted, how)
  how = how or {}
  local MOB0 = how.at or 3
  inc, memory = {}, {}
  local names, ids = {}, {}
  for i, n in ipairs(kit) do names[i] = n ids[n] = i end
  local w = { tick = 0, x = 0, y = 0, facing = 0, mob = { x = MOB0, y = 0 }, root = 0, cool = {}, log = {}, refused = 0, faced = 0, press = nil, casting = nil, far = 0 }
  local function gap() return math.sqrt((w.x - w.mob.x) ^ 2 + (w.y - w.mob.y) ^ 2) end
  local function toward(x, y) return math.atan2(y - w.y, x - w.x) end
  local function bearing()
    local b = toward(w.mob.x, w.mob.y) - w.facing
    while b > math.pi do b = b - 2 * math.pi end
    while b < -math.pi do b = b + 2 * math.pi end
    return b
  end
  local n = 0
  local none = function() return true end
  wb = setmetatable({ spell_count = function() return #kit end,
    spellbook = function() local t = {} for i, s in ipairs(kit) do t[i] = { id = i, name = s, level = 1, passive = false } end return t end,
    spell = function(i) local s = names[i] return s and { name = s, cost = 0, cost_percent = 0, power_type = 0, cast_time = (CAST[s] or 0) / 4,
      cooldown = (s == "Vanish" and 180) or ROOT[s] and 25 or (s == "Fire Blast" and 8 or 0), range_min = 0, range = ROOT[s] == 32 and 10 or 30, range_friend = 0, passive = false,
      points = { 0, 0, 0 }, auras = { s == "Wing Clip" and 33 or 0, 0, 0 }, effects = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function(i) return math.max((w.cool[i] or 0) - w.tick, 0) / 4 end, creature = function() return { type = 1, rank = 0 } end,
    auras = function(g)
      local t = {}
      if g == MOB and w.root > w.tick then t[#t + 1] = { spell = w.rooted_by, harmful = true, mine = true } end
      if g == MOB and (w.clip or 0) > w.tick then t[#t + 1] = { spell = ids["Wing Clip"], harmful = true, mine = true } end
      if (g == ME or g == "me") and how.hidden then t[#t + 1] = { spell = ids.Vanish, harmful = false, mine = true } end
      if g == MOB and (w.chill or 0) > w.tick then t[#t + 1] = { spell = ids.Frostbolt, harmful = true, mine = true } end
      return t
    end,
    combo_points = function() return 0 end, mounted = function() return false end, item = function() return nil end, pet = function() return nil end,
    companion = function() return nil end, channeling = function() return false end,
    stop = function() w.goal = nil end,
    -- The turn is at once, the walk shows from the tick after next: the next
    -- observation still has us standing, facing the way we did.
    move_to = function(x, y) w.goal = { x = x, y = y, from = w.tick } w.seen = w.facing w.facing = toward(x, y) w.log[#w.log + 1] = "step" w.steps = w.steps or {} w.steps[#w.steps + 1] = { x = x, y = y } end,
    approach = function(_, d)   -- asked again on the way, it keeps walking
      if not (w.goal and w.goal.mob) then w.goal = { mob = true, from = w.tick, d = d or 2.5 } w.log[#w.log + 1] = "walk" end
    end,
    face_unit = function() w.faced = w.faced + 1 w.facing = toward(w.mob.x, w.mob.y) end,
    cast = function(i, g)
      local s = names[i]
      n = n + 1
      if CAST[s] and w.goal and w.goal.mob then   -- a cast while walking in
        w.refused_moving = (w.refused_moving or 0) + 1
        w.log[#w.log + 1] = s .. " REFUSED moving"
        w.press = { id = n, spell = i, stage = "failed", reason = 51 }
        return n
      end
      if w.goal and not w.goal.mob then w.goal = nil end   -- a press stops the walk
      if FACING[s] and math.abs(bearing()) > math.pi / 2 then
        w.refused = w.refused + 1
        w.log[#w.log + 1] = s .. " REFUSED facing"
        w.press = { id = n, spell = i, stage = "failed", reason = 134 }
        return n
      end
      w.log[#w.log + 1] = s .. string.format("@%.0f", gap())
      w.cool[i] = w.tick + (ROOT[s] and 100 or (s == "Fire Blast" and 32 or 0))
      if s == "Wing Clip" then w.clip = w.tick + 40 end
      if ROOT[s] then w.root, w.rooted_by = w.tick + ROOT[s], i end
      if CAST[s] then w.casting, w.until_ = i, w.tick + CAST[s] w.press = { id = n, spell = i, stage = "started" }
      else w.press = { id = n, spell = i, stage = "launched" } end
      return n
    end }, { __index = function() return none end })
  if rooted then w.root, w.rooted_by = rooted, ids["Entangling Roots"] end
  if how.setup then how.setup(w) end
  local engine = include("class")
  for t = 1, ticks do
    w.tick = t
    local late = w.goal and w.goal.from == t - 1
    if w.goal and not late then
      local g = w.goal.mob and w.mob or w.goal
      local d = math.sqrt((g.x - w.x) ^ 2 + (g.y - w.y) ^ 2)
      if d < (w.goal.mob and w.goal.d or 0.5) then w.goal = nil else local s = math.min(1.75, d) w.x, w.y = w.x + (g.x - w.x) / d * s, w.y + (g.y - w.y) / d * s end
      if w.casting then w.casting = nil w.press.stage = "failed" w.press.reason = 40 w.log[#w.log + 1] = "interrupted" end
    end
    if w.casting and t >= w.until_ then
      if names[w.casting] == "Frostbolt" then w.chill = t + 36 end   -- slowed for nine seconds
      w.casting = nil w.press.stage = "launched"
    end
    local coming = not how.still and w.root <= t and gap() > 2
    if coming then   -- it comes at us, a little slower than we walk
      local v = ((w.clip or 0) > t or (w.chill or 0) > t) and 0.6 or 1.2   -- half as fast when slowed
      local d = gap() w.mob.x, w.mob.y = w.mob.x + (w.x - w.mob.x) / d * v, w.mob.y + (w.y - w.mob.y) / d * v
    end
    if w.root > t then w.far = math.max(w.far, gap()) end
    local unit = { guid = MOB, entry = 5, target = not how.still and ME or nil, hostile = true, is_player = false, class = 1, level = 14, dead = false, health = 900, max_health = 900,
      x = w.mob.x, y = w.mob.y, z = 0, distance = gap(), bearing = late and 0 or bearing(), targeting_me = not how.still, moving = coming, unit_flags = 0x80000,
      power_type = 1, max_power = 1 }
    local units = { unit }
    for i, o in ipairs(how.others or {}) do
      units[#units + 1] = { guid = string.format("%016X", 0x10 + i), entry = 6, hostile = true, is_player = false, class = 1, level = 14, dead = false, health = 900, max_health = 900,
        x = o.x, y = o.y, z = 0, distance = math.sqrt((o.x - w.x) ^ 2 + (o.y - w.y) ^ 2), bearing = 0, targeting_me = false, moving = false,
        unit_flags = o.fighting and 0x80000 or 0, power_type = 1, max_power = 1 }
    end
    engine.fight({ guid = ME, class = class, tick = t, time = t / 4, level = 14, health = (how.hp or 0.8) * 1000, max_health = 1000, power = 800, max_power = 1000, power_type = 0,
      base_mana = 1000, x = w.x, y = w.y, z = 0, facing = late and w.seen or w.facing, moving = w.goal ~= nil and not late, in_combat = true, move_remaining = 0, units = units, auras = {},
      items = how.items or {}, presses = { w.press }, casting_spell = w.casting, attack_target = MOB, attacking = false }, unit)
  end
  return w
end
local function expect(ok, what, w) if ok then print("ok", what) else bad = bad + 1 print("WRONG", what, table.concat(w.log, ", ")) end end
local w = run(8, { "Frostbolt", "Frost Nova", "Fire Blast" }, 60)
local log = table.concat(w.log, ", ")
expect(log:find("Frost Nova", 1, true) and log:find("step", 1, true), "mage: Frost Nova on what is in melee, then a step away", w)
expect(w.refused == 0, "mage: nothing pressed facing away from it", w)
expect(w.far >= 10, "mage: the step carries it out of melee while it is frozen", w)
expect(select(2, log:gsub("Frostbolt@", "")) >= 2, "mage: Frostbolts go off after the step", w)
w = run(8, { "Frostbolt", "Frost Nova", "Fire Blast" }, 120)
log = table.concat(w.log, ", ")
expect(w.refused == 0 and select(2, log:gsub("Frost Nova", "")) >= 2, "mage, longer: Frost Nova again when it comes back, nothing refused", w)
expect(log:find("Fire Blast", 1, true) ~= nil, "mage, longer: Fire Blast on what is in melee between the novas", w)
w = run(11, { "Wrath", "Entangling Roots", "Moonfire" }, 40, 48)
log = table.concat(w.log, ", ")
expect(log:find("step", 1, true) and w.refused == 0 and w.far >= 10, "druid: steps away from what is rooted, nothing pressed facing away", w)
local bow = { { guid = "bow", entry = 1, worn = true, slot = 17, inventory_type = 15 } }
w = run(3, { "Auto Shot", "Arcane Shot", "Wing Clip", "Raptor Strike" }, 60, nil, { items = bow })
log = table.concat(w.log, ", ")
expect(log:find("Wing Clip", 1, true) and log:find("step", 1, true) and w.refused == 0, "hunter: Wing Clip in melee, a step away, nothing pressed facing away", w)
expect(log:find("Auto Shot@1[0-9]") or log:find("Arcane Shot@1[0-9]"), "hunter: shoots from range after the step", w)
w = run(4, { "Sinister Strike", "Vanish", "Sprint" }, 30, nil, { hp = 0.3, hidden = true, setup = function() memory.fled = 1 end })
log = table.concat(w.log, ", ")
expect(log:find("step", 1, true) and w.faced == 0 and log:find("Sinister", 1, true) == nil and w.mob.x ~= w.x and math.sqrt((w.x - w.mob.x) ^ 2 + (w.y - w.mob.y) ^ 2) > 10,
       "rogue after Vanish: steps away, presses nothing, does not turn back", w)
-- Walking in to cast: not toward what is already coming and in reach, and no
-- cast on the tick a walk is ordered (the server sees us moving: 51).
w = run(8, { "Frostbolt", "Fire Blast" }, 24, nil, { at = 28 })
log = table.concat(w.log, ", ")
expect(not log:find("walk", 1, true) and (w.refused_moving or 0) == 0 and log:find("Frostbolt@2", 1, true), "mage: a creature coming at it from 28 yd, Frostbolts without walking", w)
w = run(8, { "Frostbolt", "Fire Blast" }, 40, nil, { at = 28, still = true })
log = table.concat(w.log, ", ")
expect(log:find("walk", 1, true) and (w.refused_moving or 0) == 0 and log:find("Frostbolt@", 1, true), "mage: walks in to one standing at 28 yd, no cast while walking, then Frostbolt", w)
-- A step looks where it leads (Oultok in the Ramparts, 25 Dec 14:10:05: off a
-- frozen caster, to within 23 yards of two packs standing there).
local MAGE = { "Frostbolt", "Frost Nova", "Fire Blast" }
local function nearest(w, o)
  local n
  for _, s in ipairs(w.steps or {}) do local d = math.sqrt((s.x - o.x) ^ 2 + (s.y - o.y) ^ 2) if not n or d < n then n = d end end
  return n
end
w = run(8, MAGE, 12)
expect(w.steps and w.steps[1].x < -10 and math.abs(w.steps[1].y) < 0.5, "nobody else about: straight away, as before", w)
local pack = { x = -34, y = 0 }
w = run(8, MAGE, 12, nil, { others = { pack } })
expect(w.steps and nearest(w, pack) >= 25 and math.abs(w.steps[1].y) > 5, "a pack 34 yards behind, not fighting: aside, 25 yards from it at least", w)
w = run(8, MAGE, 12, nil, { others = { { x = -34, y = 0, fighting = true } } })
expect(w.steps and math.abs(w.steps[1].y) < 0.5, "one behind that fights already: straight away", w)
w = run(8, MAGE, 12, nil, { others = { { x = -30, y = 0 }, { x = 0, y = 30 }, { x = 0, y = -30 } } })
expect(not w.steps and table.concat(w.log, ", "):find("Frost", 1, true), "packs on every side: no step, it casts where it stands", w)
do   -- the same place, on a getaway (a rogue's): it runs on, straight away
  local class = include("class")
  local there
  local E = { guid = MOB, entry = 5, hostile = true, is_player = false, level = 14, dead = false, health = 900, max_health = 900, x = 5, y = 0, z = 0, distance = 5, bearing = 0,
              targeting_me = true, target = ME, unit_flags = 0x80000, power_type = 1, max_power = 1 }
  local units = { E }
  for i, at in ipairs({ { -30, 0 }, { 0, 30 }, { 0, -30 } }) do
    units[i + 1] = { guid = "p" .. i, entry = 6, hostile = true, is_player = false, level = 14, dead = false, health = 900, max_health = 900, x = at[1], y = at[2], z = 0, distance = 30,
                     bearing = 0, targeting_me = false, unit_flags = 0, power_type = 1, max_power = 1 }
  end
  memory = { fled = 8 }
  wb.move_to = function(x, y) there = { x = x, y = y } end
  class.fight({ guid = ME, class = 4, tick = 9, time = 2.25, level = 14, health = 300, max_health = 1000, power = 100, max_power = 100, power_type = 3, base_mana = 0, x = 0, y = 0, z = 0,
                facing = 0, moving = false, in_combat = true, move_remaining = 0, units = units, auras = {}, items = {}, presses = {}, attack_target = MOB, attacking = false }, E)
  expect(there and there.x < -20 and math.abs(there.y) < 0.5, "a rogue getting away, packs on every side: runs on", { log = { there and there.x .. " " .. there.y or "stood" } })
end
w = run(8, MAGE, 12, nil, { others = { { x = 20, y = 0 } } })
expect(w.steps and math.abs(w.steps[1].y) < 0.5, "a pack beyond the target: straight away from both", w)
if bad > 0 then error("failed: " .. bad) end
