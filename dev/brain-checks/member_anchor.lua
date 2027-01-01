-- Members keep to where we fight (Thrall, 2026-12-24, after dga Gnomeregan
-- 09:55-09:59: most of fifteen joiners came on Degbel and Degmir, out by a
-- Mobile Alert System among the Leprous ones). Not after one more than 20
-- yards from the anchor; a ranged one first finishes one nearly dead it can
-- reach from there.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, cast, moved = {}, {}, {}
local none = function() end
local LEAD, FOE = "000000000000015B", "F130000600000041"
local SPELLS = { [133] = "Fireball", [116] = "Frostbolt" }
local tank_dead  -- set: the tank lies where he fell
local casting    -- set: a cast of the member's is on its way
local walking    -- set: the member is on a walk begun up to the enemy
local stops = 0
local worn_bow   -- set: the member wears a bow, with no arrows in the bags
local function scene(name, class, foe_x, foe_hp, lead_x, foe_on)
  lead_x, foe_on = lead_x or 1, foe_on or LEAD
  said, cast, moved = {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = name,
    log = function(t) said[#said + 1] = t end,
    keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
    item = function(e) return worn_bow and e == 19561 and { class = 2, subclass = 2 } or nil end,
    path = reach and function(x, y) return { partial = false, length = math.sqrt((x - 2) ^ 2 + y ^ 2), points = {} } end or nil,
    approach = function(g) moved[#moved + 1] = g return true end, move_to = function(x) moved[#moved + 1] = x return true end,
    stop = function() stops = stops + 1 return true end,
    cast = function(id, g) cast[#cast + 1] = g return true end, attack = function(g) cast[#cast + 1] = g return true end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 10, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 2, range = 35, range_min = 0,
                              range_friend = 0, effects = { 2, 0, 0 }, points = { 50, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } } or nil
    end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  for _, row in pairs(include("instances").instances) do row.keep_off = reach and { [7849] = reach } or nil end
  memory.woke, memory.inside = "used", true
  if together then memory.lead_fell, memory.go_together = 1500, { fell = 1500, first = "degbel" } end
  stops = 0
  for tick = 1, 30 do
    local t = tick + 6000
    local o = { tick = t, time = t / 4, guid = "0000000000000162", map = 90, x = 2, y = 0, z = 0, facing = 0,
                health = 900, max_health = 900, power = 900, max_power = 1000, power_type = class == 4 and 3 or 0, base_mana = 300, level = 28,
                class = class, money = 10000, free_slots = 20,
                items = worn_bow and { { guid = "w", entry = 19561, worn = true, slot = 17, inventory_type = 15, count = 1 } } or {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
                objects = {}, in_combat = true, moving = walking ~= nil, casting_spell = casting, cast_remaining = casting and 1 or nil, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = FOE, entry = 7849, name = "Mobile Alert System", hostile = true, dead = false, is_player = false,
                   health = foe_hp, max_health = whole or 1000, x = foe_x, y = 0, z = 0, distance = foe_x - 2, unit_flags = 0, target = foe_on,
                   targeting_me = foe_on == "0000000000000162", moving = false }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = lead_x, y = 0, z = 0, distance = math.abs(lead_x - 2),
                   health = 900, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = not gone and 2 or nil, in_view = not gone, online = true, distance = math.abs(lead_x - 2), x = lead_x, y = 0, z = 0,
                   health = tank_dead and 0 or 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 28, dead = tank_dead or false }
    o.party[2] = { name = "Degmir", guid = "0000000000000401", unit = 3, in_view = true, online = true, distance = 4, x = -2, y = 0, z = 0,
                   health = 900, max_health = 900, power = 900, max_power = 1000, power_type = 0, level = 28, dead = false }
    o.units[3] = { guid = "0000000000000401", name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = -2, y = 0, z = 0, distance = 4,
                   health = 900, max_health = 900 }
    if beside then
      o.units[4] = { guid = beside, entry = 6223, name = "Leprous Defender", hostile = true, dead = false, is_player = false, health = 500, max_health = 1000,
                     x = 3, y = 0, z = 0, distance = 1, unit_flags = 0, target = LEAD, targeting_me = false, moving = false }
    end
    if walking and tick == 15 then   -- the walk of the tick before
      stops, memory.closing_on, memory.approach_to = 0, { guid = FOE, d = 38, asked = t - 1 }, walking
    end
    memory.now = o.time
    on_message("Degdan", string.format("st fight 90 %.1f 0.0 0.0 %s 0.0 0.0 0.0 none 0 0 0", lead_x, beside or FOE))
    decide(o)
  end
end
local function has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end
-- 1. A rogue, the target 22 yards from the anchor (the tank beside it, so
--    the old 25-yard leash lets it be): not after it, keeps its place.
scene("Degbel", 4, 22, 900)
expect(has("not after Mobile Alert System: 22 yards from where we fight; keeping to our place"), "a rogue, the target 22 yards out: not after it",
       table.concat(said, " | "))
-- 2. Within 20: fought as before.
scene("Degbel", 4, 15, 900)
expect(not has("not after"), "a rogue, the target 15 yards out: fought", table.concat(said, " | "))
-- 3. A mage, the caller 28 yards out at 20%: shot from our ground.
scene("Degzan", 8, 28, 200)
expect(has("shooting Mobile Alert System from our ground: 20%"), "a mage, the caller 28 yards out at 20%: shot from where we stand",
       table.concat(said, " | "))
-- 4. A caster at 25 yards at 80%, on someone else (Thrall): the mage and the
--    hunter shoot it from our ground; the rogue keeps back.
local OTHER = "0000000000000401"
scene("Degzan", 8, 25, 800, 1, OTHER)
expect(has("shooting Mobile Alert System from our ground: 80%") and not has("not after"), "a mage, a caster 25 yards out at 80%: shot from our ground",
       table.concat(said, " | "))
scene("Degvar", 3, 25, 800, 1, OTHER)
expect(has("shooting Mobile Alert System from our ground: 80%") and not has("not after"), "a hunter, the same: shot from our ground",
       table.concat(said, " | "))
scene("Degbel", 4, 25, 800, 1, OTHER)
expect(has("not after Mobile Alert System: 25 yards"), "a rogue, the same: keeps back", table.concat(said, " | "))
-- 4b. A hunter with a bow and no arrows fights in melee: keeps back like the
--     rogue (dgh Gnomeregan 2026-12-24 17:14: Ragsyn, out of arrows,
--     "shooting Mechanized Guardian from our ground").
worn_bow = true
scene("Degvar", 3, 25, 800, 1, OTHER)
expect(has("not after Mobile Alert System: 25 yards") and not has("shooting"), "a hunter with no arrows, the same: keeps back", table.concat(said, " | "))
worn_bow = nil
-- 4c. (The mage of this scene has no spells on her bars: her word only.) The tank on what is beside him, a caller 28 yards off him: those who
--     shoot take it from our ground, the rogue stays with the tank (dg5a, the
--     Blood Furnace, 2026-12-26 02:14; Thrall).
beside = "f13000184f000077"
for _, w in ipairs({ { "Degzan", 8 }, { "Degvar", 3 } }) do
  scene(w[1], w[2], 29, 1000, 1, OTHER)
  expect(has("we who shoot take it") and (w[2] == 8 or cast[#cast] == FOE), w[1] .. ": a caller 28 yards off the tank: ours", tostring(cast[#cast]) .. " " .. table.concat(said, " | "))
end
scene("Degbel", 4, 29, 1000, 1, OTHER)
expect(not has("we who shoot take it") and cast[#cast] == beside, "a rogue: with the tank", tostring(cast[#cast]) .. " " .. table.concat(said, " | "))
scene("Degvar", 3, 15, 1000, 1, OTHER)
expect(not has("we who shoot take it") and cast[#cast] == beside, "a caller 14 yards off: the tank's target", tostring(cast[#cast]) .. " " .. table.concat(said, " | "))
beside = nil
-- 4d. One that strikes all within so many yards of him (aloof.lua): the
--     hunter goes out of it, the rogue stays.
reach = 30
scene("Degvar", 3, 12, 900, 11)
expect(has("Mobile Alert System strikes all within 30 yards of him: out to") and #cast == 0 and #moved > 0, "a hunter ten yards off: out of his reach", table.concat(said, " | "))
scene("Degbel", 4, 12, 900, 11)
expect(not has("strikes all within") and #cast + #moved > 0, "a rogue: fights on", table.concat(said, " | "))
reach = nil
-- 5. A boss the tank is in melee with, 25 yards from the anchor: all help.
scene("Degbel", 4, 26, 900, 25)
expect(not has("not after"), "a rogue, the tank at a boss 25 yards out: helps", table.concat(said, " | "))
scene("Degzan", 8, 26, 900, 25)
expect(not has("not after") and not has("shooting"), "a mage, the same: helps as ever (the tank's fight)", table.concat(said, " | "))
-- 6. The tank dead, the boss 25 yards from the anchor: no keeping to it.
tank_dead = true
scene("Degbel", 4, 25, 100, 20, OTHER)
expect(not has("not after"), "the tank dead: the rogue goes after what is left", table.concat(said, " | "))
scene("Degzan", 8, 35, 100, 20, OTHER)
expect(not has("not after"), "the tank dead: the mage too", table.concat(said, " | "))
tank_dead = nil
-- 7. The tank out of view, on the way back in from its death; what is on one of
--    us is fought, however far the old place is (the Alliance 36s, the
--    Cathedral, 2026-12-26 06:51:41 to 06:53:10: "170 yards from where we fight;
--    keeping to our place", four dead).
gone = true
for _, w in ipairs({ { "Degbel", 4 }, { "Degzan", 8 } }) do
  scene(w[1], w[2], 26, 900, 200, OTHER)
  local at_it = false
  for _, g in ipairs(moved) do if g == FOE or g == 26 then at_it = true end end
  expect(not has("not after") and not has("from our ground") and (#cast > 0 or at_it), w[1] .. ": the tank out of view: fights what is on one of us",
         #cast .. " " .. tostring(moved[1]) .. " | " .. table.concat(said, " | "))
end
gone = nil
-- 7b. In sight again, a hundred yards off, we still gathered to go to him: the same.
together = true
scene("Degbel", 4, 26, 900, 140, OTHER)
expect(not has("not after") and not has("not following"), "a rogue on the way to him with the others: fights what is on one of us", table.concat(said, " | "))
together = nil
-- One that summons and has next to no health, twenty yards from the tank: ours
-- who shoot take it though the tank has another (frail.lua; dg4a, 04:09:39).
beside = "F130000600000042"
whole = 98
scene("Degzan", 8, 20, 98)
expect(has("we who shoot take it"), "98 health, 19 yards from the tank: the mage takes it", table.concat(said, " | "))
whole = nil
scene("Degzan", 8, 20, 1000)
expect(not has("we who shoot take it"), "one of common health as near: the tank's, as before", table.concat(said, " | "))
beside = nil
-- 8. Another named, whole and not yet the tank's, and we ten yards from our place: there,
--    but not in the middle of a cast (Oultok, the Blood Furnace, 27 Dec 2026, 05:34:13).
local function walks() for _, g in ipairs(moved) do if type(g) == "number" then return true end end return false end
scene("Degzan", 8, 24, 1000, 14, OTHER)
expect(walks(), "a mage, another one named: to our place until the tank has it", table.concat(said, " | "))
casting = 116
scene("Degzan", 8, 24, 1000, 14, OTHER)
expect(not walks(), "the same in the middle of a Frostbolt: the cast first", tostring(moved[1]))
scene("Degzan", 8, 45, 500, 14, OTHER)
expect(has("keeping to our place") and not walks(), "one too far out, in the middle of a cast: the cast first", tostring(moved[1]) .. table.concat(said, " | "))
casting = nil
scene("Degzan", 8, 45, 500, 14, OTHER)
expect(has("keeping to our place") and walks(), "one too far out, no cast: to our place", table.concat(said, " | "))
-- 9. One that aims at us from afar: no walk out to it; one that strikes us by hand: ours
--    (Hoxmir, Scholomance, 28 Dec 2026, 00:40:16).
local US = "0000000000000162"
local function out() for _, g in ipairs(moved) do if g == FOE then return true end end return false end
scene("Degbel", 4, 40, 900, 5, US)
expect(has("keeping to our place") and not out(), "a rogue aimed at from 38 yards: no walk out to it", tostring(moved[1]) .. " " .. table.concat(said, " | "))
-- 10. The healer's walk up to it, begun before it aimed at the healer: ended, once.
walking = FOE
for _, tank in ipairs({ 5, 14 }) do
  scene("Degmir", 2, 40, 900, tank, US)
  expect(stops == 1 and not out(), "a healer on its way to one that now aims at it, the tank " .. tank - 2 .. " yards off: the walk ends", stops)
end
walking = LEAD
scene("Degmir", 2, 40, 900, 14, US)
expect(stops == 0, "on its way to the tank: goes on", stops)
walking = nil
scene("Degzan", 8, 28, 900, 1, US)
expect(has("from our ground"), "a mage aimed at from 26 yards: shoots back from our ground", table.concat(said, " | "))
scene("Degbel", 4, 5, 900, -22, US)
expect(not has("not after"), "one beside us, 27 yards from the place: ours", table.concat(said, " | "))
if bad > 0 then error(bad .. " wrong") end
