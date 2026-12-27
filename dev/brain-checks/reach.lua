-- Presses the server would refuse for range or sight, held back: a cast that
-- takes time at a player running away (97), and nothing more at a unit we had
-- no line of sight to a moment ago until we move (47). Buffs on ourselves by
-- name, not on whatever is selected. (wsg, 22 Dec: some 80 of 255 refusals.)
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local HOLDS = { [900] = { 12, 0, 0 }, [901] = { 27, 0, 0 }, [902] = { 7, 0, 0 } }
local function run(class_id, kit, how)
  inc, memory = {}, how.memory or {}
  local names, book, pressed = {}, {}, {}
  local last
  for i, name in ipairs(kit) do names[100 + i] = name; book[i] = { id = 100 + i, name = name, level = 10 } end
  local none = function() return true end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      if HOLDS[i] then return { name = "hold", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0, range_min = 0, range_friend = 0,
                                effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = HOLDS[i], targets = { 0, 0, 0 } } end
      local n = names[i]
      return n and { name = n, cost = how.rage and 10 or 30, cost_percent = 0, power_type = how.rage and 1 or 0, cooldown = 0, cast_time = (how.casts and how.casts[n]) or 0, range = 30, range_min = 0, range_friend = 40,
                     effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end,
    auras = function(g) if g == "me" and how.hold then return { { spell = how.hold, harmful = true } } end return {} end,
    item = function() return nil end, channeling = function() return false end, attack = function() end, stop = function() pressed[#pressed + 1] = "stop" end, face_unit = function(g) pressed[#pressed + 1] = "face " .. g end,
    approach = function(g) if how.walks then pressed[#pressed + 1] = "approach " .. g end end, combo_points = function() return 0 end,
    sight = function(g, y, z)
      if z then if how.spot then return how.spot(g, y, z) end return true end
      if how.sight then return how.sight[g] end return true
    end,
    group = function() return {} end, is_ours = function() return false end, advice = function() return nil end,
    cast = function(id, guid)
      pressed[#pressed + 1] = names[id] .. (how.show_on and ("@" .. tostring(guid)) or "")
      last = how.answer and { id = #pressed, spell = id, stage = "failed", reason = how.answer, interrupted = how.late or false } or nil
      if how.answer and how.once then how.answer = nil end
      return #pressed
    end },
    { __index = function() return none end })
  local class = include("class")
  for t = 1, how.ticks or 8 do
    local d = (how.d or 15) + (how.away or 0) * t
    local foe = { guid = "foe", hostile = true, dead = false, health = 600, max_health = 1000, x = d, y = (how.side or 0) * t, z = 0, distance = d, bearing = 0,
                  targeting_me = not how.away, target = "me", moving = how.away ~= nil or how.side ~= nil, is_player = not how.creature, level = 60, reach = how.reach }
    class.fight({ guid = "me", class = class_id, tick = t, time = t / 4, level = 60, health = 900, max_health = 1000, dead = how.dead or false,
                  power = 500, max_power = 1000, power_type = how.rage and 1 or 0, base_mana = 1000, x = 0, y = 0, z = 0, in_combat = true, move_remaining = how.route and t <= how.route and 12 or 0,
                  attack_target = "foe", units = how.friends and (type(how.friends) == "function" and how.friends(t, foe) or { foe, how.friends[1], how.friends[2] }) or { foe },
                  auras = {}, presses = { how.under and { id = 1, spell = 100 + how.under, stage = "started" } or last }, casting_spell = how.under and 100 + how.under or nil,
                  items = {} }, foe)
  end
  AVOIDED = class.avoided({ tick = (how.ticks or 8) + 1 }, "foe")
  return table.concat(pressed, ", ")
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local SHAM = { "Lightning Bolt", "Flame Shock", "Earth Shock" }
local p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 20 })
expect(p:find("Lightning Bolt", 1, true) ~= nil, "a player standing at 20 yd: Lightning Bolt", p)
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 20, away = 0.8 })
expect(not p:find("Lightning Bolt", 1, true) and p:find("Shock", 1, true), "a player running off from 20 yd: shocks, no Lightning Bolt", p)
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 8, away = 0.5 })
expect(p:find("Lightning Bolt", 1, true) ~= nil, "a player walking off at 8 yd, well in reach: Lightning Bolt", p)
p = run(8, { "Arcane Explosion", "Frostbolt", "Fire Blast" }, { casts = { Frostbolt = 2.5 }, d = 6 })
expect(not p:find("Arcane Explosion", 1, true) and p ~= "", "a mage with one foe at its feet: no Arcane Explosion", p)
p = run(8, { "Arcane Explosion", "Frostbolt", "Fire Blast" }, { casts = { Frostbolt = 2.5 }, d = 20 })
expect(not p:find("Arcane Explosion", 1, true), "a mage with the foe at 20 yd: no Arcane Explosion", p)
p = run(8, { "Frostbolt", "Fire Blast" }, { answer = 47, once = true, ticks = 12 })
expect(select(2, p:gsub(",", "")) == 0, "no line of sight to it, standing still: nothing more at it for three seconds", p)
p = run(8, { "Frostbolt", "Fire Blast" }, { sight = { foe = false }, ticks = 12 })
expect(p == "", "the map says no line of sight to the foe: nothing pressed at it", p)
p = run(8, { "Frostbolt", "Fire Blast" }, { sight = { foe = true } })
expect(p:find("Frostbolt", 1, true) ~= nil, "the map says clear: Frostbolt", p)
local function mate(g, hp) return { guid = g, hostile = false, dead = false, health = hp, max_health = 1000, x = 10, y = 0, z = 0, distance = 10,
                                      bearing = 0, is_player = true, level = 60 } end
p = run(7, { "Lesser Healing Wave" }, { sight = { foe = true, hidden = false, seen = true }, show_on = true,
        friends = { mate("hidden", 200), mate("seen", 400) }, ticks = 12 })
expect(p:find("Lesser Healing Wave@seen", 1, true) and not p:find("@hidden", 1, true), "two teammates hurt, the worse behind a wall: heal the one in sight", p)
p = run(7, { "Lesser Healing Wave" }, { sight = { foe = true, hidden = false }, show_on = true,
        friends = { mate("hidden", 200) }, ticks = 12 })
expect(not p:find("@hidden", 1, true), "the only hurt teammate behind a wall: no heal pressed at them", p)
p = run(8, { "Frostbolt", "Fire Blast" }, { answer = 12, once = true, late = true, ticks = 16 })
expect(not AVOIDED and select(2, p:gsub(",", "")) >= 1, "a player gone bad mid-cast (an Ice Block): a pause, not left for ten minutes", p)
p = run(8, { "Frostbolt", "Fire Blast" }, { answer = 12, once = true, ticks = 4 })
expect(p == "Frostbolt", "a player refused as no target: nothing more at it for two seconds", p)
p = run(8, { "Frostbolt", "Fire Blast" }, { answer = 12, once = true, creature = true, ticks = 4 })
expect(AVOIDED, "a creature refused as no target at the press: still left alone", tostring(AVOIDED))
-- Running along a wall at 6 yd/s: in 2.5 s it is 15 yd on, behind the wall past y = 8.
local WALL = function(x, y, z) return y < 8 end
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 20, side = 1.5, spot = WALL, ticks = 8 })
expect(not p:find("Lightning Bolt", 1, true) and p:find("Shock", 1, true), "a player running behind a wall: shocks, no Lightning Bolt to lose", p)
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 20, side = 0.2, spot = WALL, ticks = 8 })
expect(p:find("Lightning Bolt", 1, true) ~= nil, "a player walking slowly, still in sight at the cast's end: Lightning Bolt", p)
p = run(8, { "Frostbolt" }, { casts = { Frostbolt = 2.5 }, route = 1, ticks = 3 })
expect(p:find("stop", 1, true) == 1, "a walk ordered, not started yet: stop before Frostbolt", p)
-- A teammate riding off at 9 yd/s from 25 yd: by the end of a 2 s heal 43 yd off, past 40.
local function rider(t, foe)
  return { foe, { guid = "mate", hostile = false, dead = false, health = 300, max_health = 1000, x = 25 + 2.25 * t, y = 0, z = 0,
                  distance = 25 + 2.25 * t, bearing = 0, moving = true, is_player = true, level = 60 } }
end
p = run(7, { "Healing Wave" }, { casts = { ["Healing Wave"] = 2 }, friends = rider, show_on = true, ticks = 8 })
expect(not p:find("@mate", 1, true), "a teammate riding off at 9 yd/s from 25 yd: no 2 s heal that lands past reach", p)
-- Our Frostbolt under way at "other", now at our side; the fight's foe is in front.
local function flank(t, foe)
  return { foe, { guid = "other", hostile = true, dead = false, health = 600, max_health = 1000, x = 0, y = 4, z = 0, distance = 4, bearing = 1.6,
                  moving = true, is_player = true, level = 60 } }
end
p = run(8, { "Frostbolt" }, { casts = { Frostbolt = 2.5 }, under = 1, friends = flank, memory = { pressed_on = "other" }, ticks = 1 })
expect(p == "face other", "our cast at a player come round to our side: face it", p)
-- Near the edge of a 30 yd reach (past 24), on the move: a long cast only if it is coming at us.
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 26, side = 0.3, ticks = 8 })
expect(not p:find("Lightning Bolt", 1, true) and p:find("Shock", 1, true), "a player at 26 of 30 yd moving across: shocks, no Lightning Bolt", p)
p = run(7, SHAM, { casts = { ["Lightning Bolt"] = 2.5 }, d = 28, away = -0.5, ticks = 8 })
expect(p:find("Lightning Bolt", 1, true) ~= nil, "a player at 28 yd coming at us: Lightning Bolt", p)
-- Held for where it is going, nothing else to press: walk in, never stand.
p = run(7, { "Lightning Bolt" }, { casts = { ["Lightning Bolt"] = 2.5 }, d = 26, side = 0.3, ticks = 3, walks = true })
expect(p:find("approach foe", 1, true) ~= nil and not p:find("Lightning Bolt", 1, true), "only a long cast, held at a player at the edge: walks in", p)
-- A teammate riding off at the edge, worse hurt, and one near that a heal reaches now: heal the near one.
local function two(t, foe)
  return { foe, { guid = "far", hostile = false, dead = false, health = 200, max_health = 1000, x = 33 + 0.5 * t, y = 0, z = 0, distance = 33 + 0.5 * t,
                  bearing = 0, moving = true, is_player = true, level = 60 },
                { guid = "near", hostile = false, dead = false, health = 400, max_health = 1000, x = 10, y = 0, z = 0, distance = 10,
                  bearing = 0, moving = false, is_player = true, level = 60 } }
end
p = run(7, { "Lesser Healing Wave" }, { casts = { ["Lesser Healing Wave"] = 1.5 }, friends = two, show_on = true, ticks = 8 })
expect(p:find("@near", 1, true) and not p:find("@far", 1, true), "the worse hurt riding off at the edge, one hurt near: heal the near one", p)
-- One we keep out of the reach of (dungeon/aloof.lua): both bodies count, as
-- the server counts them. (Broggok, dg5a, 2026-12-26 04:16:54.)
local OUT = function() return { aloof = { guid = "foe", out = true, back = 0 } } end
p = run(8, { "Frostbolt" }, { creature = true, d = 32, reach = 2.2, walks = true, memory = OUT() })
expect(p:find("Frostbolt", 1, true) and not p:find("approach", 1, true), "32 yards from one we keep off, his girth 2.2: cast from there", p)
p = run(8, { "Frostbolt" }, { creature = true, d = 36, reach = 2.2, walks = true, memory = OUT() })
expect(p:find("approach", 1, true) and not p:find("Frostbolt", 1, true), "36 yards: nearer first", p)
p = run(8, { "Frostbolt" }, { creature = true, d = 32, reach = 2.2, walks = true, ticks = 4 })
-- (One second of it: we never get anywhere in this scene, and then it is no_nearer.lua's.)
expect(p:find("approach", 1, true) and not p:find("Frostbolt", 1, true), "any other at 32 yards: nearer first, as before", p)
p = run(8, { "Frostbolt" }, { creature = true, d = 32, reach = 2.2, walks = true, memory = { aloof = "x" } })
expect(p:find("approach", 1, true), "memory of another shape: as before", p)
p = run(8, { "Frostbolt" }, { creature = true, d = 32, walks = true, memory = OUT() })
expect(p:find("approach", 1, true), "its girth not known: as before", p)
if bad > 0 then error("failed: " .. bad) end
