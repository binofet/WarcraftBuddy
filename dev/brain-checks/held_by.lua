-- In combat with nobody on us (held_by.lua): the shooters kill what holds us, where it is.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, shot
local function fish(o) local u = { guid = "f130004ff1000019", entry = 20465, name = "Underbog Frenzy", hostile = true, health = 5000, max_health = 5000,
  distance = 20, x = 20, y = 0, z = -13, unit_flags = 0x80000 } for k, v in pairs(o or {}) do u[k] = v end return u end
local function run(ticks, units, o)
  o = o or {}
  said, shot, memory = {}, 0, { held_by = o.shape and "x" or nil }
  wb = setmetatable({ log = function() end, sight = function() return not o.blind end }, { __index = function() return function() end end })
  local M, held = include("held_by"), false
  for t = 1, ticks do
    held = M.step({ tick = t, time = t / 4, guid = "me", in_combat = not (o.out and t >= o.out), dead = o.dead or false, ghost = false, party = {}, units = units, x = 0, y = 0, z = 0, moving = false },
                  o.foes or {}, o.melee ~= true, function(_, u) shot = shot + 1 end, function(_, s) said[#said + 1] = s end)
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
if bad > 0 then error("failed: " .. bad) end
