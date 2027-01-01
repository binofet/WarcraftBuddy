-- The way back from a far inn to the instance's door by named places
-- (instances.lua, hearth_out.inn.<side>.by), where the straight way leads
-- over ground too dangerous for the party. Southshore to the Scarlet
-- Monastery: straight on it is the Alterac mountains, ogres and Syndicate of
-- level 35 to 40 (Thrall, 2026-12-25: by Silverpine and Tirisfal, as players
-- of that level go). The same from where a ship sets us down (across.<side>.road).
--
-- Which place is next is read from where we stand: the nearest leg's far
-- end. It never turns back on a leg already walked, unless we were set down
-- somewhere else (a placement, the stone, a graveyard).
local M = {}

local OFF = 800     -- yards from every leg: not on this road
local ABOVE = 8     -- levels: ground so far above us is not walked over (party.lua, for the door)
local ASK = 120     -- ticks an answer may take: as there
local THERE = 25    -- yards: at a named place, on to the next
local JUMP = 150    -- yards between two calls: set down elsewhere

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function to_leg(p, a, b)
  local vx, vy = b.x - a.x, b.y - a.y
  local len = vx * vx + vy * vy
  local t = len > 0 and math.max(0, math.min(1, ((p.x - a.x) * vx + (p.y - a.y) * vy) / len)) or 0
  return flat(p, { x = a.x + t * vx, y = a.y + t * vy })
end

-- Is `place` the instance's door or its meeting place?
local function at_door(out, place)
  return type(out.door) == "table" and flat(place, out.door) < 8 or type(out.meet) == "table" and flat(place, out.meet) < 8
end

-- Far from every leg, on a road that is the only way we know (from the ship): back to it where a whole way leads to
-- its next place over ground fit for us. True, false, or nil while the planner is at it. (Four fives of residents,
-- 29 Dec 2026: 1,650 yards off it after a shop round, "the ground between not known to us", given up.)
local function back_to(obs, r, to, say)
  local b = r.back
  if type(b) ~= "table" or type(b.since) ~= "number" or obs.tick < b.since or b.x ~= to.x then
    b = { since = obs.tick, x = to.x }
    r.back = b
  end
  if b.ok ~= nil then return b.ok == true end
  if not rawget(wb, "path") then return false end
  local way, why = wb.path(to.x, to.y, to.z or obs.z)
  if way == nil and why == "planning" and obs.tick - b.since < ASK then return nil end
  local whole = type(way) == "table" and not way.partial
  local top = whole and include("field").way_top(obs, way) or nil
  b.ok = whole and not (top and top >= obs.level + ABOVE)
  say(obs, string.format("the road is far off: %s to %.0f %.0f%s: %s", whole and "a whole way" or "no whole way", to.x, to.y,
                         top and string.format(", over ground up to level %d", top) or "", b.ok and "back to it" or "not walked"))
  return b.ok
end

-- The named place to walk to on the way to `place`; nil: straight there. Second: true while we wait for the planner.
-- `only`: the only way we know, so also from far off it.
function M.by(obs, place, out, inn, say, only)
  if type(inn) ~= "table" or type(inn.by) ~= "table" or #inn.by == 0 or type(out) ~= "table" then return nil end
  if obs.dead or obs.ghost or obs.map ~= out.map or obs.map ~= inn.map or type(place) ~= "table" or type(place.x) ~= "number" or
     type(place.y) ~= "number" or not at_door(out, place) then return nil end
  local stops = { inn }
  for _, p in ipairs(inn.by) do stops[#stops + 1] = p end
  stops[#stops + 1] = place
  local leg, best
  for i = 1, #stops - 1 do
    local d = to_leg(obs, stops[i], stops[i + 1])
    if not best or d < best then leg, best = i, d end
  end
  if best > OFF and not only then memory.road = nil return nil end
  while leg < #stops - 1 and flat(obs, stops[leg + 1]) < THERE do leg = leg + 1 end
  local r = memory.road
  if type(r) ~= "table" or r.inn ~= inn.x or type(r.leg) ~= "number" or type(r.x) ~= "number" or type(r.y) ~= "number" or r.leg > #stops - 1 or
     flat(obs, r) > JUMP then r = { inn = inn.x, leg = 0 } end
  if leg > r.leg then r.leg, r.asked, r.since = leg, nil, obs.tick end
  r.x, r.y = obs.x, obs.y
  memory.road = r
  local next_one = stops[r.leg + 1]
  if best > OFF then
    if flat(obs, next_one) >= flat(obs, place) then return nil end     -- the door is nearer than the road: straight there
    local ok = back_to(obs, r, next_one, say)
    if not ok then return nil, ok == nil end
  end
  -- What the planner says of this leg, once (thirty seconds at most; the
  -- walk does not wait for it). One that is not whole is named with both
  -- ends, for whoever keeps the list.
  if not r.asked then
    local way, why
    if rawget(wb, "path") then way, why = wb.path(next_one.x, next_one.y, next_one.z or obs.z) end
    if way ~= nil or why ~= "planning" or type(r.since) ~= "number" or obs.tick < r.since or obs.tick - r.since > 120 then
      r.asked = true
      local whole = type(way) == "table" and not way.partial
      say(obs, string.format("the road, leg %d of %d: from %.0f %.0f %.0f to %.0f %.0f %.0f, %.0f yards straight: %s", r.leg, #stops - 1, obs.x, obs.y,
                             obs.z or 0, next_one.x, next_one.y, next_one.z or 0, flat(obs, next_one),
                             whole and "a whole way" or "NO WHOLE WAY (" .. (type(way) == "table" and "it ends short" or tostring(why)) .. ")"))
    end
  end
  if r.leg >= #stops - 1 then return nil end
  return { x = next_one.x, y = next_one.y, z = next_one.z }
end

return M
