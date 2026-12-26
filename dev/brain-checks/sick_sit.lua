-- Sitting out Resurrection Sickness (world/life.lua sit_out): sat down once
-- when the wait begins (wb.sit, where the binary has it), again after a move.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local sits, said = 0, {}
memory = { life = {} }
wb = setmetatable({ log = function(t) said[#said + 1] = t end, sit = function() sits = sits + 1 end },
  { __index = function() return function() end end })
local life = include("life")
local function obs(tick, sick, moving)
  return { tick = tick, map = 0, x = 0, y = 0, z = 0, level = 20, moving = moving or false, units = {}, objects = {}, party = {},
           auras = sick and { { spell = 15007 } } or {} }
end
local s = memory.life
expect(life.sit_out(obs(10, true), s) == true and sits == 1, "sick, nobody near: sat down", sits)
life.sit_out(obs(11, true), s) life.sit_out(obs(12, true), s)
expect(sits == 1, "once for the wait, not every tick", sits)
life.sit_out(obs(13, true, true), s)
life.sit_out(obs(14, true), s)
expect(sits == 2, "moved: a new wait, sat again", sits)
expect(life.sit_out(obs(15, false), s) == false and s.sick_sat == nil, "well again: no wait, nothing held")
wb.sit = nil
s.sick_sat = nil
expect(life.sit_out(obs(16, true), s) == true, "a binary without wb.sit: the wait as before")
-- In a land far over us: home by the stone, when it is ready.
local top, cool, used, home = 41, 0, 0, 5000
wb.ground_levels = function() return 38, top end
wb.cooldown = function() return cool end
wb.items = function() return { { entry = 6948, guid = "STONE" } } end
wb.use_item = function(g) if g == "STONE" then used = used + 1 end return true end
wb.home = function() return 0, home, 0 end
wb.sit = function() sits = sits + 1 end
local function wait(from, n)
  used, sits = 0, 0
  for t = from, from + n do local o = obs(t, true) o.race, o.class, o.casting_spell = 6, 1, used > 0 and 8690 or nil life.sit_out(o, s) end
end
wait(1000, 20)
expect(used == 1 and sits == 0, "sick at 20 among creatures of 41: the stone, once, and no sitting down over it", used .. " " .. sits)
memory.travel, s.sick_sat, cool = nil, nil, 600
wait(2000, 300)
expect(used == 0 and sits == 1, "the stone not ready: sat out", used .. " " .. sits)
cool = 0
wait(2301, 241)
expect(used == 1, "ready meanwhile: then", used)
memory.travel, s.sick_sat, top = nil, nil, 25
wait(4000, 300)
expect(used == 0, "creatures five levels over: sat out", used)
memory.travel, s.sick_sat, top, home = nil, nil, 41, 100
wait(5000, 300)
expect(used == 0, "home is here: sat out", used)
if bad > 0 then error(bad .. " wrong") end
