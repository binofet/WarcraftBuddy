-- Riding a lift, one rule for them all. Near a lift the way on foot to a goal is
-- set beside the way by the lift, once a goal; where the walk does not get
-- there, or is much longer, we take the lift: to its landing, wait till it
-- stands level with us, board, off at the other end, and walk on (travel.lua).
-- wb.transports() shows a lift only from near by, so where they stand is
-- written here: the published spawn, and for each end a spot on the map level
-- with the deck and with a whole way to the ground around (sixteen of sixteen
-- found and routed offline, 25 Dec). A new lift is a new row.
local M = {}

M.LIFTS = {
  -- entry, map, where it hangs, its landing below, its landing above
  { entry = 47296, map = 1, x = -1028.0, y = -28.4, foot = { -1027.1, -19.5, 69.7 }, top = { -1034.9, -24.4, 141.1 }, at = "Thunder Bluff, east" },
  { entry = 47297, map = 1, x = -1037.3, y = -49.2, foot = { -1037.3, -57.2, 69.7 }, top = { -1044.2, -45.2, 141.0 }, at = "Thunder Bluff, east" },
  { entry = 4171, map = 1, x = -1308.4, y = 185.3, foot = { -1312.4, 178.4, 68.9 }, top = { -1308.4, 177.3, 130.4 }, at = "Thunder Bluff, west" },
  { entry = 4170, map = 1, x = -1286.2, y = 189.7, foot = { -1279.3, 193.7, 68.9 }, top = { -1286.2, 181.7, 130.5 }, at = "Thunder Bluff, west" },
  { entry = 11898, map = 1, x = -4665.4, y = -1827.7, foot = { -4669.4, -1820.8, -43.7 }, top = { -4657.4, -1827.7, 85.9 }, at = "the Great Lift" },
  { entry = 11899, map = 1, x = -4670.8, y = -1849.6, foot = { -4670.8, -1841.6, -43.8 }, top = { -4663.9, -1853.6, 85.8 }, at = "the Great Lift" },
  { entry = 11898, map = 1, x = -5399.2, y = -2504.6, foot = { -5395.2, -2497.7, -39.9 }, top = { -5406.1, -2500.6, 89.4 }, at = "Freewind Post" },
  { entry = 11899, map = 1, x = -5382.5, y = -2489.4, foot = { -5375.9, -2486.4, -40.2 }, top = { -5386.5, -2482.5, 89.4 }, at = "Freewind Post" },
  -- Its deck stands at 249.4 and 349.5 (the spawn's height and the client's TransportAnimation.dbc); both
  -- landings on its north side, a whole way from the upper to Kharanos and from the lower to the dungeon's door.
  { entry = 80023, map = 0, x = -5164.2, y = 650.4, foot = { -5164, 660, 248.0 }, top = { -5164, 660, 348.6 }, at = "Gnomeregan", from = "top" },
}
local NEAR = 600            -- yards to a landing before a lift is weighed at all
local AGAIN = 240           -- ticks: the same goal is weighed again
local WAIT = 150            -- yards of walking a wait and a ride are worth
local GAIN = 100            -- and so much shorter the way must be
local STAND = 480           -- ticks at a landing with no lift to board: given up (its round is 120)
local REST = 2400           -- that lift, or a goal it was ridden for three times, for ten minutes
local OFTEN, SPAN = 2, 7200 -- rides up to one place that has no way on foot, and in how many ticks: no more than so many
local LONG = 9600           -- ticks from the choice to the far landing

local function flat(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function store()
  memory.travel = memory.travel or {}
  local s = memory.travel
  if type(s.lifts) ~= "table" then s.lifts = {} end
  return s.lifts
end

-- Does this client know lifts? wb.transports shows one only from near by and
-- was there before them; but a quest's `players` came in half an hour after
-- them (7a71dda5, 25 Dec), so where that is, they are. Older clients run on
-- for hours after a load of these files. Not known yet: no, and asked again.
local PROBE = 6504
local knows
local function client_knows()
  if knows == nil then
    local q = wb.quest and wb.quest(PROBE)
    if type(q) == "table" then
      knows = q.players ~= nil
      if knows then wb.log("lifts: this client shows them") end
    end
  end
  return knows == true
end

-- The walk to this place by the lift chosen for it, in yards, until we are on that lift; and the choice let go.
function M.chosen(place)
  local r = store().ride
  if type(r) == "table" and not r.aboard and r.length and flat(r.x, r.y, place.x, place.y) <= 40 then return r.length end
end
function M.leave() store().ride = nil end

-- Do lifts carry us at all? Not on an older client, nor, until the next
-- restart, once we stood at a landing and none came.
function M.ride_them() return client_knows() and store().none ~= true end

-- The lift's row and the transport itself, by what it is and where it hangs.
local function seen(row)
  for _, t in ipairs(wb.transports and wb.transports() or {}) do
    if t.lift and t.entry == row.entry and flat(t.x, t.y, row.x, row.y) < 6 then return t end
  end
end
-- Standing at a landing's height, and for how many more seconds.
local function stands(t, z)
  if not t.waiting or math.abs(t.z - z) > 3.5 then return nil end
  for _, stop in ipairs(t.stops or {}) do
    if math.abs(stop.z - t.z) < 1 and stop.leaves_in < stop.arrives_in then return stop.leaves_in end
  end
  return 0
end

-- Up twice in half an hour to a place only lifts reach: not a third time, for
-- whatever goal. Dungor (29) rode up Thunder Bluff and down again nine times in
-- 35 minutes for no experience: up there a quest with its work far off, looked
-- for in vain; from the foot, bound for another town, it was near again (25
-- Dec). Down is never refused.
local function place_of(row) return string.match(row.at, "^[^,]+") end
local function ups(obs, s, row, more)
  local key = place_of(row)
  if type(s.ups) ~= "table" then s.ups = {} end
  local kept = {}
  for _, t in ipairs(type(s.ups[key]) == "table" and s.ups[key] or {}) do
    if type(t) == "number" and t <= obs.tick and obs.tick - t < SPAN then kept[#kept + 1] = t end
  end
  if more then kept[#kept + 1] = obs.tick end
  s.ups[key] = kept[1] and kept or nil
  return #kept
end

-- Does a lift join where we are to a place near by, one of us above and one
-- below? No route is asked: for one who found the way on foot to end short.
-- (Whether it is ridden just now is M.to's to say.)
function M.leads(obs, place)
  if not place.z or (place.map and place.map ~= obs.map) or not M.ride_them() then return false end
  for _, row in ipairs(M.LIFTS) do
    if row.map == obs.map then
      for from, to in pairs({ foot = "top", top = "foot" }) do
        local a, b = row[from], row[to]
        if flat(obs.x, obs.y, a[1], a[2]) < NEAR and flat(place.x, place.y, b[1], b[2]) < NEAR and
           math.abs(obs.z - a[3]) < math.abs(obs.z - b[3]) and math.abs(place.z - b[3]) < math.abs(place.z - a[3]) then return true end
      end
    end
  end
  return false
end

-- The same from however far off: the far landing, or nil. For one still on the way to the lift
-- (dungeon/by_lift.lua). Near a landing our height says which side we are on; farther off it says nothing
-- (Southshore lies lower than Gnomeregan's deep room), and we are where the world comes from: the foot
-- of a mesa, `from = "top"` where the lift goes down into the ground.
function M.over(obs, place)
  if not M.ride_them() then return nil end
  for _, row in ipairs(M.LIFTS) do
    if row.map == obs.map then
      for from, to in pairs({ foot = "top", top = "foot" }) do
        local a, b = row[from], row[to]
        if flat(place.x, place.y, b[1], b[2]) < NEAR and math.abs(place.z - b[3]) < math.abs(place.z - a[3]) then
          local ours
          if flat(obs.x, obs.y, a[1], a[2]) < NEAR then ours = math.abs(obs.z - a[3]) < math.abs(obs.z - b[3])
          else ours = (row.from or "foot") == from end
          if ours then return { map = row.map, x = b[1], y = b[2], z = b[3] } end
        end
      end
    end
  end
end

-- The way by a lift for this goal: the row and which end is ours; "planning"
-- while the routes are worked out; nil for none.
local function weigh(obs, s, place)
  local w = s.look
  if type(w) ~= "table" or obs.tick < w.at or obs.tick - w.at >= AGAIN or flat(w.x, w.y, place.x, place.y) > 40 or math.abs(w.z - place.z) > 15 then
    w = { at = obs.tick, x = place.x, y = place.y, z = place.z, ends = {} }
    s.look = w
    for i, row in ipairs(M.LIFTS) do
      if row.map == obs.map and not (s.rest and s.rest[i] and obs.tick < s.rest[i]) then
        for from, to in pairs({ foot = "top", top = "foot" }) do
          local a, b = row[from], row[to]
          local d = flat(obs.x, obs.y, a[1], a[2])
          if d < NEAR then w.ends[#w.ends + 1] = { i = i, from = from, to = to, d = d + flat(b[1], b[2], place.x, place.y) } end
        end
      end
    end
    table.sort(w.ends, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.i * 2 + (a.from == "top" and 1 or 0) < b.i * 2 + (b.from == "top" and 1 or 0) end)
    if #w.ends == 0 then w.done = true end
  end
  if w.done then return w.often and "stuck" or nil end
  -- One question at a time; each is answered now or in a tick or two.
  w.asked = (w.asked or 0) + 1
  if w.asked > 40 then w.done = true return nil end
  local function no(why) if type(why) == "string" and string.find(why, "planning", 1, true) then return "planning" end end
  local function left(way)               -- from where a way ends to the goal
    local p = way.points[#way.points]
    return p and math.sqrt((p[1] - place.x) ^ 2 + (p[2] - place.y) ^ 2 + (p[3] - place.z) ^ 2) or 1e9
  end
  if not w.foot then
    local way, why = wb.path(place.x, place.y, place.z)
    if not way then if no(why) then return "planning" end w.done = true return nil end
    local gap = left(way)
    w.foot = { length = way.length, short = way.partial and gap > 15 and gap or nil }
  end
  while w.ends[1] do
    local e = w.ends[1]
    local row = M.LIFTS[e.i]
    if not w.foot.short and e.d + WAIT + GAIN > w.foot.length then break end        -- in a straight line already longer
    if not e.walk then
      local a = row[e.from]
      local way, why = wb.path(a[1], a[2], a[3])
      if not way and no(why) then return "planning" end
      local p = way and way.points[#way.points]
      e.walk = way and p and flat(p[1], p[2], a[1], a[2]) < 5 and math.abs(p[3] - a[3]) < 4 and way.length or false
    end
    if e.walk then
      local b = row[e.to]
      local way, why = wb.path_from(b[1], b[2], b[3], place.x, place.y, place.z)
      if not way and no(why) then return "planning" end
      if way then
        local gap = left(way)
        local whole = not way.partial or gap <= 15
        if whole and (w.foot.short or e.walk + WAIT + way.length + GAIN < w.foot.length) or
           not whole and w.foot.short and gap + GAIN < w.foot.short then
          w.done = true
          return e, e.walk + way.length
        end
      end
    end
    table.remove(w.ends, 1)
  end
  w.done = true
  return nil
end

local function rest(obs, s, i) s.rest = type(s.rest) == "table" and s.rest or {} s.rest[i] = obs.tick + REST end

-- Aboard: off at the end we ride to, once it stands there. First of all we do
-- in a tick (life.lua), whoever walked us here. True while aboard a lift.
function M.aboard(obs)
  if not (wb.riding and wb.transports and wb.alight) then return false end
  local guid = wb.riding()
  if not guid then return false end
  local t
  for _, u in ipairs(wb.transports()) do if u.guid == guid then t = u end end
  if not t or not t.lift then return false end
  local s = store()
  local r = type(s.ride) == "table" and s.ride or nil
  if obs.moving then wb.stop() end
  if not t.waiting then return true end
  if r and M.LIFTS[r.i] then
    local to = M.LIFTS[r.i][r.to]
    r.aboard = r.aboard or obs.tick
    -- Its end; after three rounds wherever it stands.
    if stands(t, to[3]) then
      local ok, why = wb.alight(to[1], to[2], to[3])
      if not ok and not r.off_said then r.off_said = true wb.log("lift: cannot step off: " .. tostring(why)) end
      return true
    end
    if obs.tick - r.aboard < 360 and obs.tick >= r.aboard then return true end
  end
  wb.alight()                                            -- not ours to know where to: the landing it stands at
  return true
end

-- Standing still for a lift: at its landing till it comes, or while the ways are
-- worked out. No sign of being stuck: hunting grounds were given up every two
-- seconds at the landing, and givers up there said to be out of reach (25 Dec).
function M.waits(obs)
  local s = store()
  local r = type(s.ride) == "table" and s.ride or nil
  local function now(t) return type(t) == "number" and obs.tick >= t and obs.tick - t <= 4 end
  return now(s.thinking) or (r ~= nil and r.stood ~= nil and now(r.seen))
end

-- For travel.to: "going" while a lift is our way, else nil. `walk` is its own. `ghosts`: for one too.
function M.to(obs, place, within, walk, ghosts)
  if not (wb.transports and wb.board and wb.alight and wb.riding and wb.path and wb.path_from) or not place.z or (obs.dead or obs.ghost) and not (ghosts and obs.ghost) or
     (place.map and place.map ~= obs.map) or not M.ride_them() then return nil end
  local s = store()
  local r = type(s.ride) == "table" and s.ride or nil
  if r and (not M.LIFTS[r.i] or obs.tick < r.at or obs.tick - (r.seen or r.at) > 1200) then r, s.ride = nil, nil end
  if wb.riding() then return M.aboard(obs) and "going" or nil end
  if r then
    local row = M.LIFTS[r.i]
    local a, b = row[r.from], row[r.to]
    if r.aboard then                                     -- off it: where are we?
      local there = flat(obs.x, obs.y, b[1], b[2]) < 30 and math.abs(obs.z - b[3]) < 8
      wb.log(string.format("lift: %s of %s in %.0f s%s", r.to == "top" and "up at the top" or "down at the foot", row.at, (obs.tick - r.at) / 4,
        there and "" or string.format(", but at %.0f %.0f %.0f", obs.x, obs.y, obs.z)))
      s.ride, s.look = nil, nil
      if r.to == "top" and r.only and there then ups(obs, s, row, true) end
      -- Three rides for one goal in ten minutes: up and down for nothing.
      local g = s.rides
      if type(g) ~= "table" or obs.tick < g.at or obs.tick - g.at > REST or flat(g.x, g.y, r.x, r.y) > 40 then g = { at = obs.tick, x = r.x, y = r.y, n = 0 } end
      g.n = g.n + 1
      s.rides = g
      if g.n >= 3 or not there then
        for i, o in ipairs(M.LIFTS) do if o.at == row.at then rest(obs, s, i) end end
        s.rides = nil
        wb.log("lift: " .. row.at .. " rested ten minutes")
      end
      return nil
    end
    if flat(r.x, r.y, place.x, place.y) > 40 or math.abs(r.z - place.z) > 15 then
      s.ride, r = nil, nil                               -- another goal: weighed anew
    elseif obs.tick - r.at > LONG then
      wb.log("lift: not at " .. row.at .. " in forty minutes: left")
      rest(obs, s, r.i)
      s.ride = nil
      return nil
    else
      r.seen = obs.tick
      if flat(obs.x, obs.y, a[1], a[2]) > 3 or math.abs(obs.z - a[3]) > 3 then
        r.stood = nil
        local how = walk(obs, { map = row.map, x = a[1], y = a[2], z = a[3] }, 2)
        if how == "stuck" then rest(obs, s, r.i) s.ride = nil wb.log("lift: no way to " .. row.at) return nil end
        if how ~= "there" or math.abs(obs.z - a[3]) > 3.5 then return "going" end
      end
      if obs.moving then wb.stop() end
      r.stood = r.stood or obs.tick
      local t = seen(row)
      if t then r.shown = true end
      local for_s = t and stands(t, a[3])
      if for_s and for_s >= 2 and not (r.tried and obs.tick - r.tried < 4) then
        r.tried = obs.tick
        local ok, why = wb.board(t.guid)
        if ok then r.aboard = obs.tick
        elseif not r.said then r.said = true wb.log("lift: cannot board: " .. tostring(why)) end
      elseif obs.tick - r.stood > STAND then
        if not r.shown then s.none = true end
        wb.log(string.format("lift: none boarded at %s in two minutes%s", row.at, r.shown and "" or ": none shown, not tried again"))
        rest(obs, s, r.i)
        s.ride = nil
        return nil
      end
      return "going"
    end
  end
  if obs.in_combat then return nil end
  local e, length = weigh(obs, s, place)
  if e == "planning" then s.thinking = obs.tick return "going" end
  if e == "stuck" then return "stuck" end
  if not e then return nil end
  local row, foot = M.LIFTS[e.i], s.look.foot                -- (foot: the way on foot)
  if e.to == "top" and foot.short and ups(obs, s, row) >= OFTEN then
    if not (type(s.ups_said) == "number" and obs.tick >= s.ups_said and obs.tick - s.ups_said < SPAN) then
      s.ups_said = obs.tick
      wb.log(string.format("lift: up at %s twice in half an hour: not again for now", place_of(row)))
    end
    s.look.often = true
    return "stuck"
  end
  s.ride = { only = foot.short and true or nil, i = e.i, from = e.from, to = e.to, at = obs.tick, seen = obs.tick, x = place.x, y = place.y, z = place.z, length = length }
  wb.log(string.format("lift: %s by %s to %.0f %.0f, %.0f yd to walk (%s)", e.to == "top" and "up" or "down", row.at, place.x, place.y, length,
    foot.short and "no way on foot" or string.format("%.0f on foot", foot.length)))
  return "going"
end

return M
