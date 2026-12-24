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
if bad > 0 then error(bad .. " wrong") end
