-- Lessons on another continent, a resident's side of it. All 18 of our Horde hunters and shamans live on the Eastern Kingdoms
-- and had never seen a trainer: the nearest there is about 9,500 yd off (Muradin, 26 Dec). errands.lua makes the trip; it is
-- memory.errands.far from setting out until home again, and nobody sets out unless errands.far_gate says so.
--   far.step(obs, side)   -- each tick, before anything of the town's; true while the trip is on: the town keeps out of it
--   far.input(text)       -- "far lessons on", "far lessons off": one by name first, watched, then the others
local ride, errands = include("ride"), include("errands")
local M = {}
local opened            -- { was = ride.allow before us }: given back when the trip is over
local side_of = function() return nil end
function M.on() return type(memory.errands) == "table" and type(memory.errands.far) == "table" end
local function may_ride(obs)
  ride.side = side_of(obs)
  if not ride.allowed() then opened, ride.allow = { was = ride.allow }, true end
end
errands.far_gate = function(obs)
  if not memory.far_lessons then return false end
  may_ride(obs)
  return true
end
function M.step(obs, side)
  side_of = side
  if M.on() then may_ride(obs) return true end      -- after a reload or a restart on the way, too
  if opened then ride.allow, opened = opened.was, nil end
  return false
end
function M.input(text)
  local want = string.match(text, "^far lessons (o[nf]+)$")
  if want ~= "on" and want ~= "off" then return false end
  memory.far_lessons = want == "on" or nil         -- one on the way comes home all the same
  wb.log("resident: lessons across the sea: " .. want)
  return true
end
return M
