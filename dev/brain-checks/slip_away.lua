-- A rogue whose Vanish or Blind has just ended the fight gets away from what
-- it fled before it rests (Tirion, 26 Dec: a level 42 vanished at 32% health,
-- ate two yards from a Shadowforge Digger of 35 and was dead 17 s later).
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local NAMES = { [1] = "Vanish", [2] = "Sprint", [3] = "Sinister Strike", [9] = "Vanish" }

-- how: fled (ticks ago), hidden, hp, at (the foe's distance), combat, class, fight (through class.fight, not the rest)
local function scene(how)
  inc, memory = { bars = false }, { fled = how.fled and 100 - how.fled or nil, fled_from = how.from }
  local did = { cast = {}, stops = 0 }
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 3 end,
    spellbook = function() return { { id = 1, name = "Vanish", level = 10 }, { id = 2, name = "Sprint", level = 10 }, { id = 3, name = "Sinister Strike", level = 10 } } end,
    spell = function(i) return NAMES[i] and { name = NAMES[i], cost = 0, cost_percent = 0, power_type = 3, cooldown = 0, cast_time = 0, range = i == 3 and 5 or 0, range_friend = 0,
      range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return 0 end,
    auras = function(g) return g == "me" and how.hidden and { { spell = 9, harmful = false } } or {} end,
    stop_attack = function() did.stops = did.stops + 1 end,
    move_to = function(x, y) did.x = x end,
    cast = function(i) did.cast[NAMES[i]] = true return i end }, { __index = function() return none end })
  local class = include("class")
  local e = { guid = "foe", hostile = not how.neutral, dead = false, health = 1000, max_health = 1000, x = how.at or 2, y = 0, z = 0, distance = how.at or 2, bearing = 0,
              moving = false, targeting_me = how.fight or false, is_player = false, entry = 1234, level = 35, unit_flags = 0 }
  local o = { guid = "me", class = how.class or 4, tick = 100, time = 25, level = 42, health = (how.hp or 0.32) * 1000, max_health = 1000, power = 100, max_power = 100, moving = false,
              power_type = 3, base_mana = 0, x = 0, y = 0, z = 0, in_combat = how.combat or how.fight or false, units = how.gone and {} or { e }, items = {}, auras = {}, presses = {}, party = {} }
  if how.fight then class.fight(o, e) else did.used = class.slip(o) end
  return did
end

local d = scene{ fled = 1, hidden = true }
expect(d.used and d.x and d.x < -20, "hidden, what it fled two yards off: away from it", d.x)
expect(d.stops > 0 and not d.cast["Sprint"], "with no swing of its own, and no Sprint while hidden", d.stops)
d = scene{ fled = 1 }
expect(d.used and d.x and d.cast["Sprint"], "seen after all: Sprint, and away", d.x)
d = scene{ fled = 40 }
expect(not d.used and not d.x, "seen, ten seconds on: the rest has its turn", d.x)
d = scene{ fled = 1, hidden = true, at = 30 }
expect(not d.used, "nothing within 25 yards: the rest has its turn")
d = scene{ hidden = true }
expect(not d.used and not d.x, "nothing fled: no getaway", d.x)
d = scene{ fled = 1, hidden = true, combat = true }
expect(not d.used, "in a fight: that is the fight's to do")
d = scene{ fled = 1, class = 1 }
expect(not d.used, "a class without a getaway: nothing")
d = scene{ fight = true }
expect(d.cast["Vanish"] and d.stops > 0 and memory.fled == 100, "Vanish pressed in a fight: our own swing is stopped with it", d.stops)
expect(memory.fled_from.foe and memory.fled_from.foe.x == 2, "and whom we fled is remembered, with the place", memory.fled_from.foe)
d = scene{ fled = 1, hidden = true, neutral = true }
expect(not d.used, "one never called hostile that we did not fight: no getaway")
d = scene{ fled = 1, hidden = true, neutral = true, from = { foe = { x = 2, y = 0, z = 0 } } }
expect(d.used and d.x and d.x < -20, "one never called hostile that we fled: away from it", d.x)
d = scene{ fled = 1, hidden = true, gone = true, from = { foe = { x = 2, y = 0, z = 0 } } }
expect(d.used and d.x and d.x < -20, "out of sight: away from where it stood", d.x)
d = scene{ fled = 1, hidden = true, gone = true, from = { foe = { x = 26, y = 0, z = 0 } } }
expect(not d.used, "26 yards from there: the rest has its turn", d.x)
d = scene{ fled = 1, hidden = true, at = 30, from = { foe = { x = 2, y = 0, z = 0 } } }
expect(not d.used, "in sight and 30 yards off: where it stands now counts", d.x)
d = scene{ fled = 1, hidden = true, from = 7 }
expect(d.used, "another shape in memory: no error")

if bad > 0 then error(bad .. " wrong") end
