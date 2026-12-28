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
-- The word outlives a restart: it stands in the character's own store as far_lessons. An empty memory reads it back once; a memory
-- from before this rule writes its own there. ("far lessons on" used to be gone after every restart, and nobody was told.)
local function keep_word()
  if not (rawget(wb, "kept") and rawget(wb, "keep")) then return end
  local k, on = wb.kept(), memory.far_lessons == true
  k = type(k) == "table" and k or {}
  if (k.far_lessons == true) == on then return end
  k.far_lessons = on or nil
  wb.keep(k)                                       -- it replaces the whole table: read first, then written
end
local function recall()
  if memory.far_lessons_read then return end
  memory.far_lessons_read = true
  if memory.far_lessons then return keep_word() end
  local k = rawget(wb, "kept") and wb.kept()
  if type(k) == "table" and k.far_lessons == true then
    memory.far_lessons = true
    wb.log("resident: lessons across the sea: on, as before the restart")
  end
end
errands.far_gate = function(obs)
  recall()
  if not memory.far_lessons then return false end
  may_ride(obs)
  return true
end
function M.step(obs, side)
  side_of = side
  recall()
  if M.on() then may_ride(obs) return true end      -- after a reload or a restart on the way, too
  if opened then ride.allow, opened = opened.was, nil end
  return false
end
function M.input(text)
  local want = string.match(text, "^far lessons (o[nf]+)$")
  if want ~= "on" and want ~= "off" then return false end
  memory.far_lessons = want == "on" or nil         -- one on the way comes home all the same
  memory.far_lessons_read = true
  keep_word()
  wb.log("resident: lessons across the sea: " .. want)
  return true
end
return M
