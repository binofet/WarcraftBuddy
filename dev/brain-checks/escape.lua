-- A class's way out of a flight (world/life.lua calls M.escape each tick a
-- runner is slowed, dazed or rooted): one instant press or none; nothing
-- single-target at the chaser with more than one enemy on us; no long
-- cooldown when a Daze is all that holds us. Until class.lua calls it, the
-- scene reaches M.escape through the class file's M.travel, which is given
-- the same helpers.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local DAZE, FROST, ROOT, CHEETAH = 1604, 9001, 9002, 9003
local AURAS = { [DAZE] = { "Dazed", 33 }, [FROST] = { "Frostbolt", 33 }, [ROOT] = { "Entangling Roots", 26 }, [CHEETAH] = { "Aspect of the Cheetah", 0 } }
local NAMES = { [1] = "warrior", [2] = "paladin", [3] = "hunter", [4] = "rogue" }

-- spells: { name = { range, range_min } }; how: hp, on_me (auras on us), on_it (auras on the chaser),
-- dist (chaser), more (a second enemy on us), combo, behind (the chaser at our back, as on the run)
-- none (no chaser in range: class.lua passes nil, the enemies still about),
-- why (life.lua's why: struck, slowed, dazed, rooted), memory (kept from earlier ticks)
local function flee(class_id, spells, how)
  inc, memory = { bars = false }, how.memory or {}
  local names, book, pressed = {}, {}, {}
  local id = 100
  for name in pairs(spells) do id = id + 1; names[id] = name; book[#book + 1] = { id = id, name = name, level = 10 } end
  local none = function() return nil end
  local auras = { me = how.on_me or {}, foe = how.on_it or {} }
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      local a = AURAS[i]
      if a then return { name = a[1], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_friend = 30, range_min = 0,
                         effects = { 6, 0, 0 }, points = { 0, 0, 0 }, auras = { a[2], 0, 0 }, targets = { 0, 0, 0 } } end
      local f = names[i] and spells[names[i]]
      return f and { name = names[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = f[1], range_friend = f[1],
                     range_min = f[2] or 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return how.combo or 0 end,
    auras = function(guid)
      local out = {}
      for _, s in ipairs(auras[guid] or {}) do out[#out + 1] = { spell = s, harmful = true } end
      return out
    end,
    pet = function() return nil end, item = function() return nil end,
    cast = function(i) pressed[#pressed + 1] = names[i] return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local cls = include("classes/" .. NAMES[class_id])
  local d = how.dist or 3
  local chaser = { guid = "foe", hostile = true, dead = false, health = 1000, max_health = 1000, x = -d, y = 0, z = 0, distance = d, bearing = how.behind and 3 or 0,
                   moving = true, targeting_me = true, is_player = true, class = 1, level = 30 }
  local units = { chaser }
  if how.more then
    units[2] = { guid = "foe2", hostile = true, dead = false, health = 1000, max_health = 1000, x = -d, y = 1, z = 0, distance = d, bearing = how.behind and 3 or 0,
                 moving = true, targeting_me = true, is_player = true, class = 4, level = 30 }
  end
  local o = { guid = "me", class = class_id, tick = 100, time = 25, level = 30, health = math.floor((how.hp or 0.8) * 1000), max_health = 1000,
              power = 100, max_power = 100, moving = true, move_remaining = 80, power_type = class_id == 4 and 3 or class_id == 1 and 1 or 0,
              base_mana = 500, x = 0, y = 0, z = 0, in_combat = true, units = units, items = {}, auras = {}, presses = {}, party = {} }
  local travel = cls.travel
  cls.travel = function(c) return cls.escape(c, (not how.none) and chaser or nil, how.why) end
  class.travel(o, { remaining = 80 })
  cls.travel = travel
  return table.concat(pressed, ",")
end

-- The chaser in front (turned to, or come round us); behind and on the run,
-- c.cast refuses anything at it today, and what needs no target still goes.
local PAL = { ["Hand of Freedom"] = { 30 }, ["Hammer of Justice"] = { 10 }, ["Divine Shield"] = { 0 } }
expect(flee(2, PAL, { on_me = { FROST } }) == "Hand of Freedom", "paladin, slowed: Hand of Freedom", flee(2, PAL, { on_me = { FROST } }))
expect(flee(2, PAL, { on_me = { FROST }, hp = 0.2 }) == "Divine Shield", "paladin, slowed under a quarter: Divine Shield", flee(2, PAL, { on_me = { FROST }, hp = 0.2 }))
expect(flee(2, PAL, { on_me = { DAZE }, hp = 0.2 }) == "Hand of Freedom", "paladin, only dazed under a quarter: no Divine Shield", flee(2, PAL, { on_me = { DAZE }, hp = 0.2 }))
local P2 = { ["Hammer of Justice"] = { 10 } }
expect(flee(2, P2, { on_me = { ROOT } }) == "Hammer of Justice", "paladin, rooted, a lone chaser: Hammer of Justice", flee(2, P2, { on_me = { ROOT } }))
expect(flee(2, P2, { on_me = { ROOT }, more = true }) == "", "paladin, two on us: no Hammer of Justice", flee(2, P2, { on_me = { ROOT }, more = true }))
expect(flee(2, P2, { on_me = { DAZE } }) == "", "paladin, only dazed: no Hammer of Justice", flee(2, P2, { on_me = { DAZE } }))

-- Rogue
local ROG = { ["Kidney Shot"] = { 5 }, ["Gouge"] = { 5 }, ["Sprint"] = { 0 }, ["Vanish"] = { 0 } }
expect(flee(4, ROG, { on_me = { DAZE }, combo = 2 }) == "Kidney Shot", "rogue, a lone chaser with points on it: Kidney Shot", flee(4, ROG, { on_me = { DAZE }, combo = 2 }))
expect(flee(4, ROG, { on_me = { DAZE } }) == "Gouge", "rogue, a lone chaser, no points: Gouge", flee(4, ROG, { on_me = { DAZE } }))
expect(flee(4, ROG, { on_me = { FROST }, more = true }) == "Sprint", "rogue, two on us, slowed: Sprint", flee(4, ROG, { on_me = { FROST }, more = true }))
expect(flee(4, ROG, { on_me = { DAZE }, more = true, hp = 0.3 }) == "", "rogue, two on us, only dazed: no Sprint, no Vanish", flee(4, ROG, { on_me = { DAZE }, more = true, hp = 0.3 }))
local R2 = { ["Vanish"] = { 0 } }
expect(flee(4, R2, { on_me = { FROST }, more = true, hp = 0.3 }) == "Vanish", "rogue, hurt, no Sprint to hand: Vanish", flee(4, R2, { on_me = { FROST }, more = true, hp = 0.3 }))

-- Hunter
local HUN = { ["Concussive Shot"] = { 35, 5 }, ["Wing Clip"] = { 5 }, ["Frost Trap"] = { 0 } }
expect(flee(3, HUN, { on_me = { DAZE }, dist = 20 }) == "Concussive Shot", "hunter, a lone chaser at 20 yd: Concussive Shot", flee(3, HUN, { on_me = { DAZE }, dist = 20 }))
expect(flee(3, HUN, { on_me = { DAZE }, dist = 3 }) == "Wing Clip", "hunter, a lone chaser in reach: Wing Clip", flee(3, HUN, { on_me = { DAZE }, dist = 3 }))
expect(flee(3, HUN, { on_me = { FROST }, dist = 6, more = true }) == "Frost Trap", "hunter, two on us at 6 yd: Frost Trap", flee(3, HUN, { on_me = { FROST }, dist = 6, more = true }))
expect(flee(3, HUN, { on_me = { FROST }, dist = 3, on_it = { FROST } }) == "", "hunter, the chaser already slowed: nothing", flee(3, HUN, { on_me = { FROST }, dist = 3, on_it = { FROST } }))

-- Warrior
local WAR = { ["Hamstring"] = { 5 }, ["Intimidating Shout"] = { 10 }, ["Piercing Howl"] = { 0 } }
expect(flee(1, WAR, { on_me = { DAZE } }) == "Hamstring", "warrior, a lone chaser in reach: Hamstring", flee(1, WAR, { on_me = { DAZE } }))
expect(flee(1, WAR, { on_me = { FROST }, more = true }) == "Intimidating Shout", "warrior, two on us, slowed: Intimidating Shout", flee(1, WAR, { on_me = { FROST }, more = true }))
expect(flee(1, WAR, { on_me = { DAZE }, more = true }) == "Piercing Howl", "warrior, two on us, only dazed: Piercing Howl, not the Shout", flee(1, WAR, { on_me = { DAZE }, more = true }))
local W2 = { ["Hamstring"] = { 5 } }
expect(flee(1, W2, { on_me = { DAZE }, more = true }) == "", "warrior, two on us: no Hamstring on one", flee(1, W2, { on_me = { DAZE }, more = true }))

expect(flee(1, W2, { on_me = { DAZE }, behind = true }) == "", "warrior, the chaser behind on the run: nothing at it yet", flee(1, W2, { on_me = { DAZE }, behind = true }))
expect(flee(3, HUN, { on_me = { FROST }, dist = 3, behind = true }) == "Frost Trap", "hunter, the chaser behind at 3 yd: Frost Trap all the same", flee(3, HUN, { on_me = { FROST }, dist = 3, behind = true }))

-- No chaser in range (class.lua gives nil): no error, what needs no target still goes.
expect(flee(2, PAL, { on_me = { FROST }, none = true }) == "Hand of Freedom", "paladin, no chaser, slowed: Hand of Freedom", flee(2, PAL, { on_me = { FROST }, none = true }))
expect(flee(2, { ["Hammer of Justice"] = { 10 } }, { on_me = { ROOT }, none = true }) == "", "paladin, no chaser: no Hammer of Justice", flee(2, { ["Hammer of Justice"] = { 10 } }, { on_me = { ROOT }, none = true }))
expect(flee(4, ROG, { on_me = { FROST }, combo = 2, none = true }) == "Sprint", "rogue, no chaser: Sprint, no Kidney Shot", flee(4, ROG, { on_me = { FROST }, combo = 2, none = true }))
expect(flee(3, HUN, { on_me = { FROST }, dist = 3, none = true }) == "Frost Trap", "hunter, no chaser, an enemy within 10 yd: Frost Trap", flee(3, HUN, { on_me = { FROST }, dist = 3, none = true }))
expect(flee(3, HUN, { on_me = { FROST }, dist = 20, none = true }) == "", "hunter, no chaser, none within 10 yd: nothing", flee(3, HUN, { on_me = { FROST }, dist = 20, none = true }))

-- Hunter struck by a player at full speed (life.lua's why.struck): a turn to
-- shoot only in a flight's first two seconds; Cheetah while none is within 35.
local STRUCK = { struck = true }
local LATER = function() return { hunter_flight = { at = 80, seen = 99 } } end
local function hunt(spells, how) how.why = how.why or STRUCK; return flee(3, spells, how) end
expect(hunt(HUN, { dist = 20 }) == "Concussive Shot", "hunter struck, a flight's first tick: Concussive Shot", hunt(HUN, { dist = 20 }))
expect(hunt(HUN, { dist = 20, memory = LATER() }) == "", "hunter struck, five seconds into the flight: no turn to shoot", hunt(HUN, { dist = 20, memory = LATER() }))
expect(hunt(HUN, { dist = 6, more = true, memory = LATER() }) == "Frost Trap", "hunter struck, later, two at 6 yd: Frost Trap all the same", hunt(HUN, { dist = 6, more = true, memory = LATER() }))
expect(hunt(HUN, { dist = 20, memory = { hunter_flight = { at = 80, seen = 50 } } }) == "Concussive Shot", "hunter struck, ten seconds since the last call: a new flight, Concussive Shot", hunt(HUN, { dist = 20, memory = { hunter_flight = { at = 80, seen = 50 } } }))
expect(hunt(HUN, { dist = 20, memory = { hunter_flight = 7 } }) == "Concussive Shot", "hunter struck, an old-shape memory: a new flight", hunt(HUN, { dist = 20, memory = { hunter_flight = 7 } }))
expect(hunt(HUN, { on_me = { DAZE }, why = { dazed = true, struck = true }, dist = 20, memory = LATER() }) == "Concussive Shot", "hunter dazed, later in the flight: Concussive Shot as before", hunt(HUN, { on_me = { DAZE }, why = { dazed = true, struck = true }, dist = 20, memory = LATER() }))
local HC = { ["Concussive Shot"] = { 35, 5 }, ["Aspect of the Cheetah"] = { 0 }, ["Aspect of the Hawk"] = { 0 } }
expect(hunt(HC, { dist = 40, memory = LATER() }) == "Aspect of the Cheetah", "hunter struck, none within 35 yd: Cheetah", hunt(HC, { dist = 40, memory = LATER() }))
expect(hunt(HC, { dist = 20, memory = LATER() }) == "", "hunter struck, one at 20 yd, not in Cheetah: no Cheetah", hunt(HC, { dist = 20, memory = LATER() }))
expect(hunt(HC, { on_me = { CHEETAH }, dist = 20, memory = LATER() }) == "Aspect of the Hawk", "hunter in Cheetah, one at 20 yd: Hawk back on", hunt(HC, { on_me = { CHEETAH }, dist = 20, memory = LATER() }))
expect(hunt(HC, { on_me = { CHEETAH }, dist = 40, memory = LATER() }) == "", "hunter in Cheetah, none within 35 yd: kept", hunt(HC, { on_me = { CHEETAH }, dist = 40, memory = LATER() }))
expect(flee(1, WAR, { on_me = { DAZE }, none = true }) == "", "warrior, no chaser, one enemy about: nothing", flee(1, WAR, { on_me = { DAZE }, none = true }))
expect(flee(1, WAR, { on_me = { FROST }, more = true, none = true }) == "Piercing Howl", "warrior, no chaser, two close: Piercing Howl", flee(1, WAR, { on_me = { FROST }, more = true, none = true }))

-- Struck on the run (life.lua asks from the first blow by a player now, not only once slowed):
-- the defensives that need no target.
local ROGE = { ["Evasion"] = { 0 }, ["Kidney Shot"] = { 5 }, ["Sprint"] = { 0 } }
expect(flee(4, ROGE, { hp = 0.6, combo = 2 }) == "Evasion", "rogue, at 60%, one at our heels: Evasion first", flee(4, ROGE, { hp = 0.6, combo = 2 }))
expect(flee(4, ROGE, { hp = 0.9, combo = 2 }) == "Kidney Shot", "rogue, at 90%: the stun, no Evasion yet", flee(4, ROGE, { hp = 0.9, combo = 2 }))

if bad > 0 then error(bad .. " wrong") end
