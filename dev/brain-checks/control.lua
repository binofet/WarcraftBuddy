-- Putting one chosen enemy out of the fight, and getting away after Vanish,
-- in a small world with distances, cooldowns and a trap that has to be walked over.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local ME, MOB, bad = "0000000000000001", "0000000000000002", 0
local function world(class, level, kit, start)
  inc, memory = {}, {}
  local w = { class = class, tick = 0, x = 0, y = 0, hp = start.hp or 1, mob = { x = start.at, y = 0 }, auras = { [ME] = {}, [MOB] = {} },
              cool = {}, log = {}, fighting = start.fighting or false }
  local names, ids = {}, {}
  local function id(n) if not ids[n] then names[#names + 1] = n ids[n] = #names end return ids[n] end
  for _, n in ipairs(kit) do id(n) end
  local function put(who, name, harmful) table.insert(w.auras[who], { spell = id(name), harmful = harmful, mine = true }) end
  local function drop(who, name) for i, a in ipairs(w.auras[who]) do if names[a.spell] == name then table.remove(w.auras[who], i) end end end
  local function has(who, name) for _, a in ipairs(w.auras[who]) do if names[a.spell] == name then return true end end end
  local function gap() return math.sqrt((w.x - w.mob.x) ^ 2 + (w.y - w.mob.y) ^ 2) end
  w.drop = drop
  local COOL = { ["Freezing Trap"] = 30, ["Frost Trap"] = 30, Stealth = 10, Vanish = 180 }
  local none = function() return true end
  wb = setmetatable({ spell_count = function() return #kit end,
    spellbook = function() local t = {} for i, n in ipairs(kit) do t[i] = { id = id(n), name = n, level = 1, passive = false } end return t end,
    spell = function(i) local n = names[i] return n and { name = n, cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = COOL[n] or 0, range_min = 0,
      range = n:find("Shot") and 35 or n == "Sap" and (start.sap or 5) or 5, range_friend = 0, passive = false, points = { 0, 0, 0 }, auras = { n == "Freezing Trap Effect" and 12 or 0, 0, 0 }, effects = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function(i) return math.max((w.cool[names[i]] or 0) - w.tick / 4, 0) end, creature = function() return { type = 7, rank = 0 } end,
    auras = function(g) return w.auras[g] or {} end, combo_points = function() return 0 end, mounted = function() return false end, item = function() return nil end,
    pet = function() return nil end, companion = function() return nil end, stop = function() w.goal = nil end,
    move_to = function(x, y) w.goal = { x = x, y = y } end, approach = function(_, d) w.goal = { mob = true, d = d } end,
    attack = function() w.swing = true end, stop_attack = function() w.swing = false end,
    cast = function(i, g)
      local n = names[i]
      w.log[#w.log + 1] = n
      w.press = { spell = i, stage = "launched" }
      w.cool[n] = w.tick / 4 + (COOL[n] or 0)
      if n == "Stealth" or n == "Vanish" then put(ME, n, false) if n == "Vanish" then w.fighting, w.mob.mad = false, false end
      elseif n == "Sap" then
        w.sapped_from = gap()
        if gap() > (start.sap or 5) or w.fighting or not (has(ME, "Stealth") or has(ME, "Vanish")) then w.log[#w.log + 1] = "REFUSED" else put(MOB, "Sap", true) end
      elseif n == "Freezing Trap" then w.trap = { x = w.x, y = w.y, at = w.tick + 8 }
      elseif n:find("Shot") or n == "Cheap Shot" then
        drop(ME, "Stealth") drop(ME, "Vanish")
        if n == "Cheap Shot" then w.opened = true end
        if has(MOB, "Freezing Trap Effect") then drop(MOB, "Freezing Trap Effect") w.broke = true end
        w.mob.mad, w.fighting = true, true
      end
    end }, { __index = function() return none end })
  function w.step()
    w.tick = w.tick + 1
    if w.goal then
      local g = w.goal.mob and w.mob or w.goal
      local d = math.sqrt((g.x - w.x) ^ 2 + (g.y - w.y) ^ 2)
      if d < (w.goal.mob and (w.goal.d or 2.5) or 0.5) then w.goal = nil else local s = math.min(1.75, d) w.x, w.y = w.x + (g.x - w.x) / d * s, w.y + (g.y - w.y) / d * s end
    end
    local m = w.mob
    if m.mad and not has(MOB, "Freezing Trap Effect") and not has(MOB, "Sap") and gap() > 2 then
      local d = gap() m.x, m.y = m.x + (w.x - m.x) / d * 1.75, m.y + (w.y - m.y) / d * 1.75
      if w.trap and w.tick >= w.trap.at and (m.x - w.trap.x) ^ 2 + (m.y - w.trap.y) ^ 2 < 4 then put(MOB, "Freezing Trap Effect", true) w.trap = nil end
    end
    local unit = { guid = MOB, entry = 5, target = m.mad and ME or "0", hostile = true, is_player = start.player or false, class = 1, level = level, dead = false, health = 900, max_health = 900,
      x = m.x, y = m.y, z = 0, distance = gap(), bearing = 0, targeting_me = m.mad or false, moving = false, unit_flags = m.mad and 0x80000 or 0, power_type = 1, max_power = 1 }
    return { guid = ME, class = class, tick = w.tick, time = w.tick / 4, level = level, health = 1000 * w.hp, max_health = 1000, power = 100, max_power = 100, power_type = class == 4 and 3 or 0,
      base_mana = 100, x = w.x, y = w.y, z = 0, moving = w.goal ~= nil, in_combat = w.fighting, move_remaining = 0, units = { unit }, auras = {}, items = {}, presses = { w.press } }, unit
  end
  w.gap, w.has = gap, has
  return w
end
local function expect(ok, what, w) if ok then print("ok", what) else bad = bad + 1 print("WRONG", what, table.concat(w.log, ", ")) end end
local function control(class, level, kit, start)
  local w, state = world(class, level, kit, start), nil
  local engine = include("class")
  for t = 1, 160 do local o, u = w.step() state = engine.control(o, u) if state == "held" then w.after = (w.after or 0) + 1 if w.after > 20 then break end end end
  return w, state
end
local w, s = control(4, 20, { "Stealth", "Sap", "Cheap Shot", "Vanish" }, { at = 25 })
expect(s == "held" and w.has(MOB, "Sap") and not w.opened, "rogue saps the chosen one", w)
w, s = control(4, 20, { "Stealth", "Sap", "Cheap Shot" }, { at = 25, fighting = true })
expect(s == nil and #w.log == 0, "no Sap once the fight is on", w)
do   -- loses stealth on the way in: hides again, and never presses Sap in the open
  local w = world(4, 20, { "Stealth", "Sap", "Cheap Shot" }, { at = 25 })
  local engine, s, lost = include("class"), nil, false
  for t = 1, 118 do
    local o, u = w.step()
    if not lost and w.gap() < 10 then w.drop(ME, "Stealth") lost = true end
    s = engine.control(o, u)
    if s == "held" then break end
  end
  local refused = table.concat(w.log, " "):find("REFUSED")
  expect(lost and s == "held" and not refused, "seen on the way in: hides again before it saps", w)
  w = world(4, 20, { "Stealth", "Sap" }, { at = 25 })
  engine = include("class")
  for t = 1, 60 do
    local o, u = w.step()
    if w.gap() < 8 then u.unit_flags = 0x80000 end    -- the target starts a fight with somebody else
    s = engine.control(o, u)
  end
  expect(s == nil and not table.concat(w.log, " "):find("Sap"), "no Sap once the target is fighting", w)
end
-- Sap from the edge of its reach, not the target's face (dga Gnomeregan, 24
-- Dec: walked in to 2.5 yd, five Saps in a row seen and failed).
w, s = control(4, 20, { "Stealth", "Sap", "Cheap Shot" }, { at = 25, sap = 10 })
expect(s == "held" and w.has(MOB, "Sap") and (w.sapped_from or 0) >= 6, "a 10-yard Sap goes from 6 yd or more", w)
w, s = control(4, 20, { "Stealth", "Sap", "Cheap Shot" }, { at = 25, sap = 5 })
expect(s == "held" and w.has(MOB, "Sap") and (w.sapped_from or 9) <= 5, "a melee-range Sap still walks in", w)
w, s = control(3, 30, { "Freezing Trap", "Frost Trap", "Concussive Shot", "Arcane Shot" }, { at = 25 })
expect(s == "held" and w.has(MOB, "Freezing Trap Effect") and not w.broke, "hunter freezes the chosen one and leaves it frozen", w)
w = world(4, 40, { "Stealth", "Vanish", "Cheap Shot", "Sinister Strike" }, { at = 3, hp = 0.2, player = true, fighting = true })
w.mob.mad = true
local engine, far = include("class"), 0
for t = 1, 50 do local o, u = w.step() engine.fight(o, u) far = math.max(far, w.gap()) end
expect(w.has(ME, "Vanish") and not w.opened and far > 20, "nearly dead: vanishes and leaves instead of opening again", w)
-- The pet: sent at an enemy, called back once that one is frozen, and not sent again.
w = world(3, 30, { "Freezing Trap" }, { at = 20 })
local sent, back = 0, 0
wb.pet = function() return "00000000000000aa" end
wb.pet_attack = function() sent = sent + 1 end
wb.pet_follow = function() back = back + 1 end
engine = include("class")
local o, u
for t = 1, 10 do o, u = w.step() engine.fight(o, u) end
local before = sent
local real = wb.auras
wb.auras = function(g) return g == MOB and { { spell = 99, harmful = true } } or real(g) end
local spell = wb.spell
wb.spell = function(i) return i == 99 and { name = "Freezing Trap Effect", auras = { 12, 0, 0 } } or spell(i) end
for t = 1, 100 do o, u = w.step() engine.fight(o, u) end
expect(engine.held(MOB), "held() sees the ice", w)
wb.auras = real
expect(not engine.held(MOB), "held() sees it gone on a tick the engine has not run", w)
expect(before >= 1 and sent == before and back == 1, "the pet leaves a frozen enemy alone", w)
if bad > 0 then error("failed: " .. bad) end
