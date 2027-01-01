-- Over a gap in the walking map on the party's own errands in a town: the
-- portal of Stormwind's mage tower, the stairs of the keep. Which gaps there
-- are, and which side a place is on, is world/travel.lua's (gap_to); the walk
-- is the party's (go), since travel.to may fly or go home by the stone, which
-- takes one of five away. (The Alliance 23s, 2026-12-25 13:49:48: the mage's
-- trainer in that tower, "no way on foot".)
-- And the flooded stairs of the Temple of Atal'Hakkar: a dive (the gap's `dive`),
-- from bend to bend. Ghosts take that one too: after a wipe inside it is their
-- only way back.
local M = {}

local REST = 2400    -- ticks: a gap that did not take us is let be ten minutes
local STAND = 20     -- ticks: stood in a portal so long and still here
local MOST = 1920    -- ticks: eight minutes on the way to one gap and no nearer to it

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- In the water between the two ends: on to the next bend. False when it does not take us.
local function dive(obs, w, gap)
  local way = {}
  for i, p in ipairs(gap.dive) do way[w.inward and i or #gap.dive + 1 - i] = p end
  way[#way + 1] = w.to
  local p = way[w.leg]
  -- (At the surface a body lies 1.2 yards under it: the ends, the surface itself, are never reached to the yard.)
  if p and w.leg < #way and flat(obs, p) < 1.5 and math.abs(obs.z - p.z) < 1.5 then w.leg = w.leg + 1 p, w.sent = way[w.leg], nil end
  if not p then return false end
  if obs.moving and w.sent then w.stood = 0 return true end
  w.stood = w.stood + 1
  local ok, why = wb.swim_to(p.x, p.y, p.z)
  w.sent = ok and true or nil
  if not ok then w.why = tostring(why) end
  return w.stood <= STAND
end

-- Where to walk instead of straight to `place`: the near end of the gap
-- between. Second value true: nothing to order this tick (the planner works,
-- or we stand in the portal, or step over). Nil: no gap, walk as ever.
function M.by(obs, place, say)
  if type(place) ~= "table" or type(place.x) ~= "number" or type(place.y) ~= "number" or type(place.z) ~= "number" or obs.dead and not obs.ghost then return nil end
  local ok, travel = pcall(include, "world/travel")
  if not ok or type(travel) ~= "table" or type(travel.gap_to) ~= "function" then return nil end
  local w = memory.gap_walk
  if type(w) ~= "table" or type(w.to) ~= "table" or type(w.to.x) ~= "number" or type(w.to.z) ~= "number" or type(w.at) ~= "number" or obs.tick < w.at then w = nil end
  if w and (type(w.stood) ~= "number" or w.leg ~= nil and type(w.leg) ~= "number") then w = nil end
  if w and flat(obs, w.to) < (w.portal and 8 or 2) and math.abs(obs.z - w.to.z) < (w.leg and 3 or 8) then
    -- Over: which side we are on is asked anew, not believed for a minute.
    say(obs, (w.portal and "through " or "over ") .. tostring(w.name))
    if type(memory.travel) == "table" then memory.travel.side_us = nil end
    w = nil
  end
  memory.gap_walk = w
  local rest = type(memory.gap_let) == "table" and memory.gap_let or {}
  if w and w.leg then                        -- under way: not asked again which side a swimmer is on
    for _, g in ipairs(travel.gaps or {}) do
      if g.name == w.name and g.dive and g.map == obs.map and wb.swim_to then
        if dive(obs, w, g) then return nil, true end
        say(obs, string.format("%s does not take us (%s), at %.0f %.0f %.0f: let be for ten minutes", g.name, w.why or "not moving", obs.x, obs.y, obs.z))
        rest[g.name] = obs.tick + REST
      end
    end
    memory.gap_let, memory.gap_walk = rest, nil
    return nil
  end
  local gap, inward = travel.gap_to(obs, { map = obs.map, x = place.x, y = place.y, z = place.z }, true)
  if gap == nil then return nil, true end
  if not gap or obs.ghost and not gap.dive then memory.gap_walk = nil return nil end
  local till = rest[gap.name]
  if type(till) == "number" and obs.tick < till and obs.tick >= till - REST then return nil end
  local from = gap.enter and (inward and gap.enter or gap.leave) or not gap.enter and (inward and gap.out or gap.into)
  local to = inward and gap.into or gap.out
  if not w or w.name ~= gap.name or w.inward ~= inward then
    w = { name = gap.name, inward = inward, portal = gap.enter ~= nil, to = to, at = obs.tick, stood = 0 }
    say(obs, string.format("%s by %s, %.0f yards to it", inward and "in" or "out", gap.name, flat(obs, from)))
  end
  memory.gap_walk = w
  -- The clock runs only while we come no nearer. (Ragdan's five, 1 Jan 2027 09:41:50: from Grom'gol
  -- 4,541 yards to the flooded stairs; at the seven yards a second they made, more than eight minutes with nothing wrong.)
  local left = flat(obs, from)
  if type(w.near) ~= "number" or left < w.near - 1 then w.near, w.at = left, obs.tick end
  local at_it = flat(obs, from) <= 1.5 and math.abs(obs.z - from.z) < 4
  if at_it and gap.dive then
    w.leg, w.stood = 1, 0
    return nil, true
  end
  if at_it then
    w.stood = (type(w.stood) == "number" and w.stood or 0) + 1
    if not w.portal and w.stood == 1 then wb.step(to.x, to.y, to.z) end
  end
  if (w.stood or 0) > STAND or obs.tick - w.at > MOST then
    rest[gap.name] = obs.tick + REST
    memory.gap_let, memory.gap_walk = rest, nil
    say(obs, gap.name .. " does not take us: let be for ten minutes")
    return nil
  end
  -- Stepping over, between the two ends: left alone.
  if at_it or (w.stood or 0) > 0 and not w.portal then w.stood = w.stood + (at_it and 0 or 1) return nil, true end
  return { x = from.x, y = from.y, z = from.z }
end

return M
