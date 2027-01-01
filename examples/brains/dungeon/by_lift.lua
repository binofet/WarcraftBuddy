-- A lift on the way to a dungeon's door: the party rides it, each for himself,
-- as the residents do. Which lifts there are and how one is ridden is
-- world/lifts.lua's; here it is asked with the party's own walk, and for ghosts
-- too. Gnomeregan's door lies under the hill, a hundred yards below the
-- graveyard its dead rise at: until now every five was set down there by hand,
-- and after a wipe its ghosts as well (24 Dec, 04:25, 05:10, 06:05, 11:42, 13:20).
local M = {}

local rule
local function lifts()
  if not rule then
    local ok, found = pcall(include, "lifts")
    rule = ok and type(found) == "table" and found.aboard and found or include("world/lifts")
  end
  return rule
end

local function sound(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" end

-- The far landing when a lift hangs between us and `place`, seen from however
-- far on our side; nil without one.
function M.between(obs, place)
  if not sound(place) or not sound(obs) or place.map and place.map ~= obs.map then return nil end
  return lifts().over(obs, place)
end

local function walk(obs, p, within)
  if (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2 <= within * within and math.abs(p.z - obs.z) < 3.5 then return "there" end
  local key = string.format("%.0f %.0f %.0f", p.x, p.y, p.z)
  if obs.moving and memory.lift_walk == key then return "going" end
  local ok, why = wb.move_to(p.x, p.y, p.z)
  memory.lift_walk = ok and key or nil
  if not ok and type(why) == "string" and string.find(why, "no path", 1, true) then return "stuck" end
  return "going"
end

-- True while the lift is our way to `place`: the tick is spent. Not for one
-- farther off than lifts.lua weighs a lift from: walked on as ever.
function M.go(obs, place)
  local over = M.between(obs, place)
  if not over then memory.lift_walk = nil return false end
  local on = lifts().to(obs, { map = obs.map, x = place.x, y = place.y, z = place.z }, 2, walk, true) == "going"
  if not on then memory.lift_walk = nil end
  return on
end

-- First of all in a tick: aboard a lift, true. Off it, lifts.lua is told at once,
-- where we stand: told later, it finds us far from the landing, takes the ride
-- for a failed one and lets the lift be for ten minutes.
function M.aboard(obs)
  if type(rawget(wb, "riding")) ~= "function" then return false end
  if lifts().aboard(obs) then memory.lift_on = true return true end
  if memory.lift_on then
    memory.lift_on = nil
    lifts().to(obs, { map = obs.map, x = obs.x, y = obs.y, z = obs.z }, 2, walk, true)
  end
  return false
end

-- Standing at a landing for the car: no sign that the way has ended.
function M.waits(obs) return lifts().waits(obs) end

return M
