-- In combat with nobody on us (held_by.lua): the shooters kill what holds us, where it is.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, shot, walked
local function fish(o) local u = { guid = "f130004ff1000019", entry = 20465, name = "Underbog Frenzy", hostile = true, health = 5000, max_health = 5000,
  distance = 20, x = 20, y = 0, z = -13, unit_flags = 0x80000 } for k, v in pairs(o or {}) do u[k] = v end return u end
local function run(ticks, units, o)
  o = o or {}
  said, shot, walked, memory = {}, 0, 0, { held_by = o.shape and "x" or nil }
  wb = setmetatable({ log = function() end, sight = function() return not o.blind end, creature = function(e) return { type = e == 14881 and 8 or 7 } end,
    approach = function() walked = walked + 1 return true end }, { __index = function() return function() end end })
  local M, held = include("held_by"), false
  for t = 1, ticks do
    held = M.step({ tick = t, time = t / 4, guid = "me", in_combat = not (o.out and t >= o.out), dead = o.dead or false, ghost = false, party = {}, units = units, x = 0, y = 0, z = 0, moving = false },
                  o.foes or {}, o.melee ~= true, function(_, u) shot = shot + 1 end, function(_, s) said[#said + 1] = s end, o.healer)
  end
  return held
end
expect(run(30, { fish() }) == false and shot == 0, "the first seconds: it may let go by itself", shot)
expect(run(60, { fish() }) == true and shot > 0 and #said == 1 and string.find(said[1], "Underbog Frenzy, 20 yards off", 1, true), "then our shooters kill it, said once", table.concat(said, "|"))
expect(run(60, { fish() }, { melee = true }) == false and shot == 0 and #said == 1, "tank, rogue and healer: said, and on", shot)
expect(run(60, { fish({ distance = 45 }) }) == false and shot == 0, "too far to shoot: not walked to", shot)
expect(run(60, { fish() }, { blind = true }) == false and shot == 0, "out of sight: not shot at", shot)
expect(run(60, { fish({ unit_flags = 0 }) }) == false and shot == 0 and string.find(said[1] or "", "nobody in view", 1, true), "one at peace is left alone", table.concat(said, "|"))
expect(run(60, { fish({ hostile = false }) }) == false and shot == 0, "a friend who fights: left alone", shot)
expect(run(60, { fish() }, { foes = { {} } }) == false and shot == 0 and #said == 0, "in a fight of ours: that comes first", shot)
expect(run(60, { fish() }, { out = 20 }) == false and shot == 0 and #said == 0, "out of combat: nothing", shot)
expect(run(60, { fish() }, { dead = true }) == false and shot == 0, "dead: nothing", shot)
expect(run(60, { fish() }, { shape = true }) == true, "a memory of another shape: no error", "")
-- A critter that one of our traps caught (Ourdan, the Mana-Tombs, 2026-12-26 23:35:34).
local function spider(o)
  local u = fish({ guid = "f130003a2100001a", entry = 14881, name = "Spider", hostile = false, health = 9, max_health = 9, level = 1, distance = 48, x = 48, z = 0 })
  for k, v in pairs(o or {}) do u[k] = v end
  return u
end
expect(run(60, { spider() }) == true and walked > 0 and shot == 0, "a critter in the fight 48 yards off: walked to", walked)
expect(run(60, { spider({ distance = 20, x = 20 }) }) == true and shot > 0 and walked == 0, "twenty yards off: shot from here", shot)
expect(run(60, { spider({ distance = 20, x = 20 }) }, { melee = true }) == true and shot == 0 and walked > 0, "by one who does not shoot: walked to", walked)
expect(run(60, { spider({ distance = 3, x = 3 }) }, { melee = true }) == true and shot > 0, "and struck", shot)
-- One in a wall, 3.4 yards off and no nearer (Sevsyn, Scholomance, 29 Dec 2026, 13:45:44).
expect(run(60, { spider({ distance = 3.4, x = 3.4 }) }, { blind = true }) == true and shot == 0, "in a wall beside us: tried for a while", shot)
expect(run(200, { spider({ distance = 3.4, x = 3.4 }) }, { blind = true }) == false and shot == 0 and string.find(table.concat(said, "|"), "Spider holds us in combat, and thirty seconds brought us no nearer than 3 yards", 1, true),
       "thirty seconds and no nearer: on without it, said", table.concat(said, "|"))
do
  local M = include("held_by")
  expect(not M.going({ tick = 200 }), "and the party waits no more", tostring(memory.at_critter))
  wb.sight = function() return true end
  M.step({ tick = 201, time = 50, guid = "me", in_combat = true, party = {}, units = { spider({ distance = 28, x = 28 }) }, x = 0, y = 0, z = 0, moving = false }, {}, true, function() shot = shot + 1 end, function() end)
  expect(shot == 1, "in sight later on our way: shot", shot)
end
expect(run(60, { spider({ unit_flags = 0 }) }) == false and walked == 0, "one at peace: left alone", walked)
expect(run(60, { spider(), fish({ guid = "f2", unit_flags = 0, distance = 60, x = 60, z = 0, level = 65 }) }) == false and walked == 0, "where another would notice us: not", walked)
expect(run(30, { spider() }, { healer = true, melee = true }) == false and walked == 0, "the healer: not at once", walked)
expect(run(3, { spider() }) == true and walked > 0 and #said == 0, "the others at once: it never lets go", walked)
expect(run(30, { spider(), fish() }) == false and walked == 0 and shot == 0, "not while an enemy fights beside it", walked .. " " .. shot)
expect(run(60, { spider(), fish({ guid = "f2", unit_flags = 0, distance = 24, x = 24, z = 0, level = 1 }) }) == false and walked == 0, "nor past one on the way who would notice us", walked)
-- Seen in the fight, and not among the units shown after it (Scholomance, 28 December 2026, 09:46:19).
do
  local function rats(o)
    o = o or {}
    local went, holding = nil, false
    said, shot, walked, memory = {}, 0, 0, { critters_hold = o.shape and 7 or nil }
    wb = setmetatable({ log = function() end, sight = function() return true end, creature = function(e) return { type = e == 14881 and 8 or 7 } end,
      move_to = function(x, y) went = x .. " " .. y return not o.no_way end }, { __index = function() return function() end end })
    local M, x = include("held_by"), 0
    for t = 1, o.ticks or 40 do
      local fight = t <= 10
      local units = fight and { spider({ unit_flags = 0x80000, distance = 26, x = 26 }), fish({ distance = 5, x = 5, z = 0 }) } or o.after or {}
      if fight and o.dies and t > 5 then units[1].dead, units[1].health = true, 0 end
      x = fight and 0 or o.far or -20
      local ob = { tick = t, time = t / 4, guid = "me", in_combat = not (o.free and t > 10), dead = false, ghost = false, party = {}, units = units, x = x, y = 0, z = 0, moving = false, level = 55 }
      M.step(ob, fight and { units[2] } or {}, true, function() shot = shot + 1 end, function(_, s) said[#said + 1] = s end, false)
      holding = M.going(ob)
    end
    return went, holding
  end
  local went, holding = rats()
  expect(went == "26 0" and holding, "a critter of the fight, not shown any more: back to it, and the party waits", tostring(went) .. " " .. tostring(holding))
  expect(#said >= 1 and said[1]:find("Spider, 46 yards off, was in the fight and holds us in combat: back to it", 1, true), "said once", table.concat(said, "|"))
  expect(rats({ dies = true }) == nil, "it died in the fight: no")
  expect(rats({ free = true }) == nil, "we are out of combat: no")
  expect(rats({ far = -60 }) == nil, "farther than we are shown anything: no")
  expect(rats({ after = { fish({ guid = "f2", unit_flags = 0, distance = 20, x = 0, z = 0, level = 55 }) } }) == nil, "past an enemy: no")
  went, holding = rats({ no_way = true })
  expect(went and not holding, "no way there: asked once, nobody waits", tostring(went) .. " " .. tostring(holding))
  went, holding = rats({ ticks = 100 })
  expect(holding, "on the way for twenty seconds: still waited for", tostring(holding))
  went, holding = rats({ ticks = 200 })
  expect(went and not holding, "thirty seconds and no nearer: given up, nobody waits for ever", tostring(holding))
  expect(pcall(rats, { shape = true }), "memory of another shape: no error")
end
expect(run(90, { spider() }, { healer = true, melee = true }) == true and walked > 0, "nobody else has done it: the healer too", walked)
-- One that mended itself whole for want of a way to us is let be: it goes home once
-- nobody touches it (Degdan's five, Shadowfang Keep, 2026-12-27 15:48:26 to 16:09:16).
local function evader(o)
  o = o or {}
  local modes, stops, faced = {}, 0, 0
  said, shot, walked, memory = {}, 0, 0, { no_fight = { evades = { ["f130004ff1000019"] = { x = 20, y = 0 } } }, let_be = o.shape and 7 or nil }
  wb = setmetatable({ log = function() end, sight = function() return true end, creature = function() return { type = 7 } end, pet = function() return "pet1" end,
    pet_mode = function(m) modes[#modes + 1] = m end, pet_follow = function() end, stop_attack = function() stops = stops + 1 end, face = function() faced = faced + 1 end },
    { __index = function() return function() end end })
  local M = include("held_by")
  for t = 1, 80 do
    M.step({ tick = t, time = t / 4, guid = "me", in_combat = t < 70, party = {}, units = { fish({ distance = 5, x = 5, z = 0, bearing = 0 }) }, x = 0, y = 0, z = 0,
             attack_target = "f130004ff1000019", attacking = true, level = 40 }, t > (o.fight or 99) and { {} } or {}, true, function() shot = shot + 1 end,
           function(_, s) said[#said + 1] = s end)
  end
  return table.concat(modes, " "), stops, faced
end
local modes, stops, faced = evader()
expect(shot == 0 and stops > 0 and faced > 0 and string.find(table.concat(said, "|"), "finds no way to us", 1, true), "one that evades us: nobody shoots, nobody strikes", shot .. " " .. stops .. " " .. faced)
expect(modes == "passive defensive", "the pet is called off, and let loose again when it is over", modes)
modes = evader({ fight = 30 })
expect(modes == "passive defensive", "a fight begins meanwhile: the pet fights again", modes)
expect(pcall(evader, { shape = true }), "memory of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
