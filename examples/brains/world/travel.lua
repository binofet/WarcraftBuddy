-- Getting from place to place, for both factions.
--
--   local travel = include("travel")
--   travel.to(obs, { map=, x=, y=, z= }, within)  -- one call a tick: "there", "going" or "stuck"
--
-- "stuck" is an answer, not an end: the caller should go and do something
-- else for a while. Calling again later starts afresh.

local M = {}

local PROGRESS_TICKS = 24     -- six seconds without moving two yards: blocked
local REPLAN_TICKS = 60       -- ask for the route again this often on the way
local GIVE_UP = 5             -- blocked this many times in a row on one journey
local NEARER_TICKS = 240      -- a minute moving without coming ten yards nearer: going round in circles

-- A place off a map has no height of its own: tried in turn above and below.
local HEIGHTS = { 0 }
for i = 1, 14 do HEIGHTS[2 * i], HEIGHTS[2 * i + 1] = 11 * i, -11 * i end

local function state()
  memory.travel = memory.travel or {}
  return memory.travel
end

local function flat(ax, ay, bx, by)
  return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- Our own spot beside a creature or trader, the same for one character every
-- time: Joel's waves of fifty newcomers in Northshire (23 December) all stood
-- on one point by each trainer. Units only (they carry a guid): a pier, a
-- dock or a corpse keeps its exact place.
function M.beside(place, within)
  if not place.guid or (within or 5) < 4 or type(wb.name) ~= "string" or wb.name == "" then return nil end
  local h = 0
  for i = 1, #wb.name do h = (h * 31 + string.byte(wb.name, i)) % 1000003 end
  local a = (h % 360) * math.pi / 180
  local r = math.min(within - 1.5, 3.5) - (math.floor(h / 360) % 3) * 0.5
  return place.x + r * math.cos(a), place.y + r * math.sin(a)
end

function M.distance(obs, place)
  if place.map and place.map ~= obs.map then return math.huge end
  return flat(obs.x, obs.y, place.x, place.y)
end

-- Off the line for a moment: a point a dozen yards away, a different side each time.
local function sidestep(obs, s)
  local a = (s.blocked * 2.39996) + (tonumber(string.sub(obs.guid, -4), 16) or 0)
  wb.move_to(obs.x + 12 * math.cos(a), obs.y + 12 * math.sin(a), obs.z)
  s.aside = obs.tick + 10
end

-- ---------------------------------------------------------------- ground that killed us

local KEEP_OFF = 60           -- routes are bent round this many yards of where we died twice at this level
local KEEP_OFF_ONCE = 40      -- and this many of where we died once
local TOO_NEAR = 45           -- a route still this near leads through it: not taken
local HOT_ABOVE = 4           -- ground whose creatures reach this far over our level is shunned (wb.ground_levels)
-- Up to level 5, three levels over us is already too far: newcomers of level
-- 1-2 walking Northshire to Goldshire met level 5-6 Mangy Wolves and Defias
-- Cutpurses by the road; nineteen died there in half an hour (23 December).
-- Two was too tight: a level 2 could not get back into Shadowglen past its
-- level-5 creatures (Henmir), and ground three over was most refusals.
local function above(level) return (level or 1) <= 5 and 3 or HOT_ABOVE end
local HOT_RADIUS, HOT_STEP = 75, 75
local HOT_GOAL, HOT_GOALS = 240, 32     -- a goal refused as hot is not judged again for a minute; so many remembered
local JUDGE_FROM = 150        -- walks shorter than this are not judged
local JUDGE_AGAIN = 200       -- a way cut short is judged again this near its end

local function closed(obs)
  local list = {}
  for _, f in ipairs(memory.quest and memory.quest.falls or {}) do
    if (f.times or 0) >= 2 and obs.level <= f.level and f.map == obs.map then list[#list + 1] = f end
  end
  return list
end

-- The harness plans every route, ours and the class engine's, round these:
-- the closed places, and `foes`, circles { x, y, radius } round enemies in
-- sight (quest.shun), which the entry policy hands in every couple of seconds.
-- Told again now and then: the harness forgets them in a restart.
function M.beware(obs, foes)
  local s = state()
  if not wb.avoid then return end
  local list, sign = {}, { obs.map }
  local function add(x, y, r)
    if #list >= 32 then return end
    list[#list + 1] = { x, y, r }
    sign[#sign + 1] = string.format("%.0f,%.0f,%.0f", x / 12, y / 12, r / 8)    -- A few steps of theirs are no news.
  end
  for _, f in ipairs(closed(obs)) do add(f.x, f.y, KEEP_OFF) end
  s.foes = foes
  for _, c in ipairs(foes or {}) do add(c[1], c[2], c[3]) end
  -- Ground of creatures well above us that a route crossed (M.to, judged).
  for _, h in ipairs(s.hot or {}) do
    if h.map == obs.map and h.level > obs.level + above(obs.level) then add(h.x, h.y, HOT_RADIUS) end
  end
  -- Where we died once at this level: worth a bend already, though never refused.
  local falls = memory.quest and memory.quest.falls or {}
  for i = #falls, 1, -1 do
    local f = falls[i]
    if (f.times or 0) == 1 and obs.level <= f.level and f.map == obs.map then add(f.x, f.y, KEEP_OFF_ONCE) end
  end
  table.sort(sign, function(p, q) return tostring(p) < tostring(q) end)
  local now = table.concat(sign, " ")
  if now ~= s.told or not s.told_at or obs.tick < s.told_at or obs.tick - s.told_at > 240 then
    if now ~= s.told and #list > 0 then s.sent = nil end      -- A route under way keeps its old line: ask again.
    s.told, s.told_at = now, obs.tick
    wb.avoid(list)
  end
end

-- How a closed place stands with our routes. Kept here, not on the fall
-- itself: quest.lua keeps the falls across restarts, and ticks start over
-- (a pass or a refusal stamped before a restart held for hours after it).
-- `since` is in seconds played (wb.played), kept across restarts under k.travel.
local WALL_FOR = 1800         -- a closed place refuses routes for half an hour played, then bends them only
local function wall(f)
  local s = state()
  if not s.walls then
    s.walls = {}
    local k = wb.kept and wb.kept() or {}
    for key, since in pairs(type(k.travel) == "table" and type(k.travel.walls) == "table" and k.travel.walls or {}) do
      if type(since) == "number" then s.walls[key] = { since = since } end
    end
  end
  local key = string.format("%d:%d:%d", f.map or 0, math.floor(f.x / 10), math.floor(f.y / 10))
  local w = s.walls[key]
  if not w then w = {} s.walls[key] = w end
  return w, key
end

local function played()
  if not wb.played then return nil end
  local total = wb.played()
  return total
end

local function keep_walls()
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  k.travel = type(k.travel) == "table" and k.travel or {}
  k.travel.walls = {}
  local n = 0
  for key, w in pairs(state().walls or {}) do
    if w.since and n < 64 then k.travel.walls[key], n = w.since, n + 1 end
  end
  wb.keep(k)
end

-- True when the closed place still refuses routes: not passed for now, and
-- not refusing for longer than WALL_FOR played.
local function walls_us(obs, f)
  local w = wall(f)
  if w.pass and obs.tick >= w.pass - 1200 and obs.tick < w.pass then return false end
  local now = played()
  if now and w.since and now - w.since > WALL_FOR then return false end
  return true
end

-- Whether a route passes within `near` yards of a point.
local function passes(obs, points, x, y, near)
  local ax, ay = obs.x, obs.y
  for _, p in ipairs(points) do
    local lx, ly = p[1] - ax, p[2] - ay
    local t = ((x - ax) * lx + (y - ay) * ly) / math.max(lx * lx + ly * ly, 0.01)
    t = math.max(0, math.min(1, t))
    if flat(ax + t * lx, ay + t * ly, x, y) < near then return true end
    ax, ay = p[1], p[2]
  end
  return false
end

M.passes = passes   -- errands.lua: does a route pass near a place?

-- The closed place a route leads through, having found no way round. Not one
-- we stand in already, nor one we are going to: that is the caller's to judge.
local function through(obs, points, place)
  for _, f in ipairs(closed(obs)) do
    if walls_us(obs, f) and flat(obs.x, obs.y, f.x, f.y) > TOO_NEAR and
       flat(place.x, place.y, f.x, f.y) > TOO_NEAR and passes(obs, points, f.x, f.y, TOO_NEAR) then
      return f
    end
  end
end

-- Where we died at this level (once or more) that a route passes near: for
-- errands, which need not walk past it (Dunbel, 16, died twice on a 900 yd
-- walk to a trader through pairs of creatures).
function M.past_falls(obs, points, times)
  for _, f in ipairs(memory.quest and memory.quest.falls or {}) do
    if (f.times or 0) >= (times or 1) and obs.level <= f.level and f.map == obs.map and
       flat(obs.x, obs.y, f.x, f.y) > TOO_NEAR and passes(obs, points, f.x, f.y, TOO_NEAR) then
      return f
    end
  end
end

-- Ground with no way off it: stuck three times within a few steps and half
-- an hour (a goal given up is tired for ten minutes, so the tries come that
-- far apart: Elnfay walked in place in southern Westfall for forty minutes).
-- The hearthstone is the way out. True while it is being cast.
local HEARTHSTONE, HOME_SPELL = 6948, 8690
-- Everything held: wb.items() has no limit; obs.items stops at 64 (Thrall,
-- 24 Dec: Nixwick could not find the pick it carried). Once a tick.
local holdings_obs, holdings_list
local function holdings(obs)
  if not wb.items then return obs.items or {} end
  -- One wb.items() a tick for every file: the list is left on the
  -- observation (obs.held) for the next to ask, and taken from there.
  if obs.held then return obs.held end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  obs.held = holdings_list
  return holdings_list
end

local function trapped(obs, s)
  local t = s.trap
  if t and flat(t.x, t.y, obs.x, obs.y) < 40 and obs.tick >= t.at and obs.tick - t.at < 7200 then t.n = t.n + 1
  else t = { x = obs.x, y = obs.y, n = 1 } s.trap = t end
  t.at = obs.tick
  if t.n < 3 then return false end
  if M.home(obs, string.format("no way off %.0f %.0f %.0f", obs.x, obs.y, obs.z)) then s.trap = nil return true end
  return false
end

-- The hearthstone, when it is ready: true when the cast has begun.
function M.home(obs, why)
  if obs.in_combat or wb.cooldown(HOME_SPELL) > 0 then return false end
  -- Home is where we are stuck: the stone would only bring us back (Dunhil,
  -- bound at Camp Narache, stalled at the mesa's edge 330 yd from the inn).
  if wb.home then
    local map, x, y = wb.home()
    if map == obs.map and x and flat(x, y, obs.x, obs.y) < 500 then return false end
  end
  for _, item in ipairs(holdings(obs)) do
    if item.entry == HEARTHSTONE then
      wb.log(why .. ": the hearthstone")
      wb.stop()
      wb.use_item(item.guid)
      state().homing = obs.tick
      return true
    end
  end
  return false
end

-- A way planned from here to a near place (errands asks only within 400 yd;
-- farther, a short way is the planner's search running out) that ends short
-- of it (wb.path's route.partial). Three different places, all cut short from
-- the same spot within five minutes: we stand off the walkable ground, and
-- nothing planned from here will take us anywhere. Home by hearthstone, when
-- nothing is on us. True when the hearthstone was started.
function M.cut_off(obs, place)
  local s = state()
  local kept = {}
  for _, c in ipairs(s.cut or {}) do
    if c.map == obs.map and obs.tick >= c.at and obs.tick - c.at < 1200 and flat(c.x, c.y, obs.x, obs.y) < 30 and
       flat(c.px, c.py, place.x, place.y) >= 40 then kept[#kept + 1] = c end
  end
  if #kept >= 8 then table.remove(kept, 1) end
  kept[#kept + 1] = { map = obs.map, at = obs.tick, x = obs.x, y = obs.y, px = place.x, py = place.y }
  s.cut = kept
  if #kept < 3 or obs.in_combat then return false end
  if M.home(obs, string.format("every way from %.0f %.0f ends short (%d places)", obs.x, obs.y, #kept)) then
    s.cut = nil
    return true
  end
  return false
end

-- True while the hearthstone is being cast: the caller holds still.
function M.homing(obs)
  local s = state()
  if not s.homing then return false end
  if obs.tick >= s.homing and obs.tick - s.homing < 48 and not obs.in_combat and
     (obs.casting_spell or obs.tick - s.homing < 6) then return true end
  s.homing = nil
  return false
end

-- ---------------------------------------------------------------- ground above us

-- wb.ground_levels reads the creatures that would attack us within about 75
-- yd of a point (reference spawns): a long route is judged by them before we
-- walk it. Dunnus (21) went from the Undercity to Tarren Mill straight over
-- the Alterac foothills, which read 35-36, and died there eleven times.
-- Whose enemies the ground is counted for (wb.ground_levels): by our race
-- when the observation has it, else M.faction, which a policy may set. With
-- neither, nil, said once: the caller judges nothing rather than guess. It was
-- the Horde by default, and Tirion's residents never set M.faction: the
-- Alliance among them were judged as the Horde, and Southshore's own guards
-- made the inn's doorstep "ground of level 45" for level-30 residents (23 Dec).
-- Shared: life.lua's corpse check asks it too.
local ALLIANCE_RACE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
function M.side(obs)
  if obs.race and obs.race > 0 then return ALLIANCE_RACE[obs.race] and "alliance" or "horde" end
  if M.faction then return M.faction end
  local s = state()
  if not s.no_side then
    s.no_side = true
    wb.log("no race and no travel.faction: the ground is not judged")
  end
end
local side = M.side

-- The hottest point of a route more than above(level) over our level, leaving out
-- the first and last HOT_RADIUS yards (where we are and where we go are the
-- caller's to judge). Returns x, y, highest; nil when the way is fair.
local function hottest(obs, points, place)
  local ax, ay, walked, next_at = obs.x, obs.y, 0, HOT_STEP
  local worst, wx, wy
  for _, p in ipairs(points) do
    local dx, dy = p[1] - ax, p[2] - ay
    local len = math.sqrt(dx * dx + dy * dy)
    while len > 0 and walked + len >= next_at do
      local f = (next_at - walked) / len
      local x, y = ax + dx * f, ay + dy * f
      local who = side(obs)
      if not who then return end
      if flat(x, y, obs.x, obs.y) > HOT_RADIUS and flat(x, y, place.x, place.y) > HOT_RADIUS then
        local _, high = wb.ground_levels(obs.map, x, y, who)
        if high and high > obs.level + above(obs.level) and (not worst or high > worst) then worst, wx, wy = high, x, y end
      end
      next_at = next_at + HOT_STEP
    end
    walked, ax, ay = walked + len, p[1], p[2]
  end
  if worst then return wx, wy, worst end
end

-- Before a long walk: "fair" to go on, "bend" while a hot stretch is being
-- planned round, "planning", or "hot" when three bends did not help.
local function judge(obs, s, place, z)
  if not (wb.ground_levels and wb.path) or obs.ghost then return "fair" end
  -- A goal found hot stays so for ten minutes, asked again or not.
  local r = s.too_hot
  if r and r.map == obs.map and flat(r.x, r.y, place.x, place.y) < 40 and obs.tick >= r.at and obs.tick - r.at < 2400 then return "hot" end
  -- And the goals refused before that one, each for a minute: with two or
  -- more hot goals asked in turn, each took the place of the last and all were
  -- judged again and again, three bends and four routes a time (Zosdan, 24
  -- Dec: the same thirty goals refused 34 times each; 90,000 such lines in
  -- born4a's log in twelve hours). A minute only: the way out below counts
  -- other goals refused in the last two minutes, and must see them again.
  for _, g in ipairs(type(s.hot_goals) == "table" and s.hot_goals or {}) do
    if type(g) == "table" and type(g.x) == "number" and type(g.y) == "number" and type(g.at) == "number" and
       g.map == obs.map and flat(g.x, g.y, place.x, place.y) < 40 and obs.tick >= g.at and obs.tick - g.at < HOT_GOAL then return "hot" end
  end
  -- Judged as far as a way cut short by the planner's search (a table, where
  -- it ended): the rest is judged once we come near that end. Dundan (26,
  -- Horde) was judged fair at Splintertree for 3,215 yd to Ratchet on a way
  -- that stopped short of Astranaar, and died to two level-40 Sentinels
  -- (23 Dec).
  local j = s.judged
  if type(j) == "table" then
    if j.map == obs.map and flat(obs.x, obs.y, j.x, j.y) > JUDGE_AGAIN then return "fair" end
    s.judged, s.bends = nil, 0
  elseif j then
    return "fair"
  end
  if M.distance(obs, place) < JUDGE_FROM then s.judged = true return "fair" end
  local route, no = wb.path(place.x, place.y, z)
  if not route then
    if no and string.find(no, "planning", 1, true) then return "planning" end
    s.judged = true
    return "fair"                                    -- Unwalkable is M.to's own business.
  end
  local x, y, high = hottest(obs, route.points, place)
  if not x then
    local last = route.points[#route.points]
    if route.partial and last and flat(last[1], last[2], place.x, place.y) > JUDGE_FROM then
      s.judged = { map = obs.map, x = last[1], y = last[2] }
    else
      s.judged = true
    end
    return "fair"
  end
  s.bends = (s.bends or 0) + 1
  if s.bends > 3 then
    s.judged = true
    -- Already among ground over us, every way out crosses some: past level 5,
    -- once two other goals were refused in two minutes, the least hot way is
    -- taken. Dunsyn (19) rose in Ashenvale ground of 25-32 and refused the
    -- Crossroads, three hubs and thirty quest spots for 47 minutes (23 Dec).
    local recent, least, others = {}, high, 0
    for _, r in ipairs(s.refused or {}) do
      if r.map == obs.map and obs.tick >= r.at and obs.tick - r.at < 480 then
        recent[#recent + 1] = r
        if flat(r.x, r.y, place.x, place.y) >= 40 then others = others + 1 end
        least = math.min(least, r.high)
      end
    end
    -- Once in ten minutes, and never over ground more than five levels over
    -- us: 396 ways taken in the residents' first hour, 71 by Mugsyn alone, and
    -- their deaths rose from 28 to 42 in a hundred calls. Boxed in otherwise:
    -- the hearthstone, when it is ready.
    if obs.level > 5 and others >= 2 then
      if high <= least and high - obs.level <= 5 and (not s.way_out_at or obs.tick < s.way_out_at or obs.tick - s.way_out_at >= 2400) then
        s.refused, s.way_out_at = nil, obs.tick
        wb.log(string.format("the way to %.0f %.0f crosses ground of level %d at %.0f %.0f, the least of %d ways out: taken",
                             place.x, place.y, high, x, y, others + 1))
        return "fair"
      end
      if M.home(obs, string.format("boxed in by ground of level %d and over at %.0f %.0f", least, obs.x, obs.y)) then
        s.refused = nil
        return "planning"
      end
    end
    if #recent >= 8 then table.remove(recent, 1) end
    recent[#recent + 1] = { map = obs.map, x = place.x, y = place.y, at = obs.tick, high = high }
    s.refused = recent
    s.too_hot = { map = obs.map, x = place.x, y = place.y, at = obs.tick }
    local goals = {}
    for _, g in ipairs(type(s.hot_goals) == "table" and s.hot_goals or {}) do
      if type(g) == "table" and type(g.x) == "number" and type(g.y) == "number" and type(g.at) == "number" and obs.tick >= g.at and obs.tick - g.at < HOT_GOAL and #goals < HOT_GOALS - 1 and
         not (g.map == obs.map and flat(g.x, g.y, place.x, place.y) < 40) then goals[#goals + 1] = g end
    end
    goals[#goals + 1] = { map = obs.map, x = place.x, y = place.y, at = obs.tick }
    s.hot_goals = goals
    wb.log(string.format("the way to %.0f %.0f crosses ground of level %d at %.0f %.0f: not taken", place.x, place.y, high, x, y))
    return "hot"
  end
  s.hot = s.hot or {}
  for i = #s.hot, 1, -1 do
    if s.hot[i].map ~= obs.map or s.hot[i].level <= obs.level + above(obs.level) then table.remove(s.hot, i) end
  end
  if #s.hot >= 16 then table.remove(s.hot, 1) end
  s.hot[#s.hot + 1] = { map = obs.map, x = x, y = y, level = high }
  wb.log(string.format("the way to %.0f %.0f crosses ground of level %d at %.0f %.0f: round it", place.x, place.y, high, x, y))
  s.told = nil
  M.beware(obs, s.foes)
  return "bend"
end

function M.to(obs, place, within)
  local s = state()
  within = within or 5
  if M.homing(obs) then return "going" end        -- Ten seconds' cast: hold still.
  if place.map and place.map ~= obs.map then return "stuck" end   -- no transports in the harness yet
  local left = M.distance(obs, place)
  local ax, ay = M.beside(place, within)
  if left <= within and (not place.z or math.abs(place.z - obs.z) < 12) then
    -- Walking on to our own spot beside it, for at most five seconds.
    if ax and obs.moving and flat(obs.x, obs.y, ax, ay) > 1.5 then
      if not s.inside or obs.tick < s.inside then s.inside = obs.tick end
      if obs.tick - s.inside < 20 then return "going" end
    end
    s.x, s.inside = nil, nil
    return "there"
  end
  s.inside = nil
  local fresh = not s.x or flat(s.x, s.y, place.x, place.y) > 3 or obs.tick < s.called or obs.tick - s.called > 40
  if fresh then
    -- The same goal asked for again (a vendor a few yards on, after a fight)
    -- keeps the count of fruitless minutes: Elnmir's errand restarted every
    -- three minutes and so never reached the second.
    local again = s.last_x and flat(s.last_x, s.last_y, place.x, place.y) < 40 and
                  obs.tick - (s.circled or -1e9) < 3600
    s.x, s.y, s.blocked, s.aside, s.sent, s.nearest = place.x, place.y, 0, nil, nil, left
    if not again then s.judged, s.bends = nil, 0 end
    s.at_x, s.at_y, s.at, s.height = obs.x, obs.y, obs.tick, 1
    s.best, s.best_at = math.huge, obs.tick
    if not again or not s.circles then s.circles = 0 end
    s.last_x, s.last_y = place.x, place.y
  elseif obs.tick - s.called > 2 then
    -- Something else had the body in between: that was no failure to move.
    s.at_x, s.at_y, s.at, s.sent = obs.x, obs.y, obs.tick, nil
    s.best, s.best_at = math.huge, obs.tick
  end
  s.called = obs.tick
  -- Coming nearer counts height too: a lift ride goes straight up.
  local gap = place.z and math.sqrt(left ^ 2 + (place.z - obs.z) ^ 2) or left
  if not s.best then s.best, s.best_at, s.circles = gap, obs.tick, 0 end   -- a journey begun before a reload
  if left < s.nearest - 15 then s.nearest, s.blocked = left, 0 end
  -- Walking to and fro moves us, so the two-yard check never fires: count
  -- what matters, coming nearer. Once, step aside and ask the way again;
  -- the second time, give up.
  if gap < s.best - 10 then s.best, s.best_at = gap, obs.tick end
  if obs.tick - s.best_at > NEARER_TICKS then
    s.circles, s.circled = s.circles + 1, obs.tick
    wb.log(string.format("no nearer to %.0f %.0f for a minute at %d %.0f %.0f (%.0f yd left)",
                         place.x, place.y, obs.map, obs.x, obs.y, left))
    if s.circles >= 2 then
      if obs.moving then wb.stop() end
      s.x = nil
      -- Three walks in a row out of one place that never got nearer: home by
      -- hearthstone (Elnmir in Ban'ethil Barrow, full bags, Dolanaar 540 yd off).
      if trapped(obs, s) then return "going" end
      return "stuck"
    end
    -- The first fruitless minute counts too, whatever the goal, every two
    -- minutes from one spot: Elnsyn stood on a Dun Morogh slope for twenty
    -- minutes with a new goal every minute or two, and the count kept per
    -- goal never reached two.
    if obs.tick - (s.walled or -1e9) >= 480 then
      s.walled = obs.tick
      if trapped(obs, s) then return "going" end
    end
    s.best, s.best_at, s.sent = gap, obs.tick, nil
    sidestep(obs, s)
    return "going"
  end
  if flat(obs.x, obs.y, s.at_x, s.at_y) > 2 then
    s.at_x, s.at_y, s.at = obs.x, obs.y, obs.tick
  elseif obs.tick - s.at > PROGRESS_TICKS then
    s.blocked, s.at = s.blocked + 1, obs.tick
    if s.blocked >= GIVE_UP then
      wb.log(string.format("stuck at %d %.0f %.0f %.0f on the way to %.0f %.0f %.0f",
                           obs.map, obs.x, obs.y, obs.z, place.x, place.y, place.z or 0))
      s.x = nil
      if trapped(obs, s) then return "going" end
      return "stuck"
    end
    sidestep(obs, s)
    return "going"
  end
  if s.aside and obs.tick < s.aside then return "going" end
  s.aside = nil
  if not s.sent or obs.tick - s.sent > REPLAN_TICKS or (not obs.moving and obs.tick - s.sent > 3) then
    s.sent = obs.tick
    local verdict = judge(obs, s, place, (place.z or obs.z) + HEIGHTS[s.height])
    if verdict == "planning" or verdict == "bend" then s.sent = nil return "going" end
    if verdict == "hot" then
      if obs.moving then wb.stop() end
      s.x = nil
      -- Up to level 5, ringed by ground over us: refused three times in half an
      -- hour, two minutes apart at least, home by hearthstone. Tuszin (1) rose
      -- at the Kharanos spirit healer and found every way back to Coldridge
      -- over level 5-11 ground: thirty minutes, no experience (23 December).
      if obs.level <= 5 then
        local h = {}
        for _, at in ipairs(s.hot_refused or {}) do
          if obs.tick >= at and obs.tick - at < 7200 then h[#h + 1] = at end
        end
        if #h == 0 or obs.tick - h[#h] >= 480 then h[#h + 1] = obs.tick end
        s.hot_refused = h
        if #h >= 3 and M.home(obs, string.format("walled in by ground over our level at %.0f %.0f", obs.x, obs.y)) then
          s.hot_refused = nil
          return "going"
        end
      end
      return "stuck"
    end
    for _ = 1, 3 do
      local z = (place.z or obs.z) + HEIGHTS[s.height]
      if wb.path and not obs.ghost and #closed(obs) > 0 then
        local route, no = wb.path(place.x, place.y, z)
        if not route and no and string.find(no, "planning", 1, true) then s.sent = nil return "going" end
        local f = route and through(obs, route.points, place)
        if f then
          -- The harness found no way that keeps clear of it. After four
          -- refusals half a minute apart, about two minutes, we go through all
          -- the same: a walled-in character earns nothing, worse than one risky
          -- crossing (Elnbel, by Sentinel Hill, with the only road closed). The
          -- count once was twenty, reached in seconds by one and never by another.
          local w = wall(f)
          if not w.since then w.since = played() keep_walls() end
          if obs.tick < (w.refused_at or 0) then w.refused_at = nil end
          if obs.tick - (w.refused_at or -1e9) >= 120 then
            w.refused, w.refused_at = (w.refused or 0) + 1, obs.tick
          end
          -- Every way out refused: three different goals within half a minute
          -- (Dunsyn, 15, refused four hunting spots in a row, 24 times in twenty
          -- minutes, all within 150 yd). Through it now, not after two minutes.
          s.refusals = s.refusals or {}
          local goal = string.format("%.0f:%.0f", place.x / 10, place.y / 10)
          local goals, fresh = { [goal] = true }, { { goal = goal, at = obs.tick } }
          for _, r in ipairs(s.refusals) do
            if obs.tick >= r.at and obs.tick - r.at < 120 and r.goal ~= goal then goals[r.goal] = true fresh[#fresh + 1] = r end
          end
          s.refusals = fresh
          local distinct = 0
          for _ in pairs(goals) do distinct = distinct + 1 end
          if (w.refused or 0) >= 4 or distinct >= 3 then
            w.refused, w.pass, s.refusals = 0, obs.tick + 1200, {}
            wb.log(string.format("every way out refused: through %.0f %.0f for five minutes", f.x, f.y))
          end
          wb.log(string.format("no way round %.0f %.0f to %.0f %.0f", f.x, f.y, place.x, place.y))
          if obs.moving then wb.stop() end
          s.x = nil
          -- Walled in by places we died: refused again two minutes on, from the
          -- same spot, counts toward the hearthstone (Elnfay, ringed by its
          -- deaths in southern Westfall, explored there for most of two hours).
          if obs.tick - (s.walled or -1e9) >= 480 then
            s.walled = obs.tick
            if trapped(obs, s) then return "going" end
          end
          return "stuck"
        end
      end
      local ok, why = wb.move_to(ax or place.x, ay or place.y, z)
      if not ok and ax and not (why and string.find(why, "planning", 1, true)) then
        ax, ay = nil, nil                -- no ground beside it: to the unit itself
        ok, why = wb.move_to(place.x, place.y, z)
      end
      if ok or (why and string.find(why, "planning", 1, true)) then return "going" end
      s.height = s.height + 1
      if not HEIGHTS[s.height] then
        -- Said once a goal in ten minutes: a trip that ended in seconds
        -- with no word of why (the residents, 24 Dec).
        local said = s.no_way
        if not (type(said) == "table" and flat(said.x, said.y, place.x, place.y) < 40 and obs.tick >= said.at and obs.tick - said.at < 2400) then
          s.no_way = { x = place.x, y = place.y, at = obs.tick }
          wb.log(string.format("no way to %.0f %.0f %.0f: %s", place.x, place.y, z, tostring(why)))
        end
        s.x = nil
        return "stuck"
      end
    end
    s.sent = nil            -- no ground there yet: try the next heights at once
  end
  return "going"
end

-- Teldrassil to Darkshore. The island has no way off on foot: Darnassus's
-- portal down to Rut'theran, the Moonspray from its dock, off at Auberdine.
-- Thrall rode Elnmir across by hand on 22 December with these places.
local MOONSPRAY = 176244
local PORTAL = { map = 1, x = 9947.5, y = 2630.0, z = 1318.6 }
local DOCK = { map = 1, x = 8553, y = 1020, z = 6 }
local DOCK_STOP = { x = 8534, y = 1018 }
local SHORE_STOP = { x = 6594.6, y = 769.8 }
local SHORE = { x = 6604.3, y = 753.6, z = 0.1 }
local LOOP = 1300                       -- the boat's round, 312 s, in ticks

function M.island(obs) return obs.map == 1 and obs.x > 8000 end
local function rut_theran(obs) return obs.map == 1 and obs.x > 8300 and obs.x < 9100 and obs.z < 120 end

local function boat()
  for _, b in ipairs(wb.transports and wb.transports() or {}) do
    if b.entry == MOONSPRAY then return b end
  end
end

-- The stop the boat stands at now, if it is the one near `p`.
local function at_stop(b, p)
  for _, stop in ipairs(b and b.stops or {}) do
    if stop.leaves_in and stop.arrives_in and stop.leaves_in < stop.arrives_in and flat(stop.x, stop.y, p.x, p.y) < 60 then
      return true
    end
  end
  return false
end

-- To Auberdine. True while under way; false when there is nothing to do here
-- (not on the island, a fight, or a crossing given up a while).
function M.sail(obs)
  if not (wb.transports and wb.board and wb.riding and wb.alight) then return false end
  local s = state()
  local riding = wb.riding()
  if riding then
    -- Aboard another boat (a ride of ride.lua's, through life.lua): not ours to steer.
    local b = boat()
    if not (b and b.guid == riding) then return false end
    s.sail = s.sail or { since = obs.tick }
    local sail = s.sail
    if at_stop(boat(), SHORE_STOP) and (not sail.off or obs.tick - sail.off > 8) then
      sail.off = obs.tick
      local ok, why = wb.alight(SHORE.x, SHORE.y, SHORE.z)
      wb.log(ok and "off the boat at Auberdine" or ("cannot step off: " .. tostring(why)))
    end
    return true
  end
  if not M.island(obs) then
    if s.sail then wb.log(string.format("crossed to Darkshore in %.0f s", (obs.tick - s.sail.since) / 4)) s.sail = nil end
    return false
  end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  if s.sail_off and obs.tick < s.sail_off then return false end
  local sail = s.sail
  if not sail then
    sail = { since = obs.tick }
    s.sail = sail
    wb.log("for Darkshore: the portal, then the Moonspray")
  end
  if obs.tick - sail.since > 2 * LOOP + 2400 then
    wb.log("crossing to Darkshore given up: took too long")
    s.sail, s.sail_off = nil, obs.tick + 4800
    return false
  end
  if not rut_theran(obs) then
    local how = M.to(obs, PORTAL, 2)
    if how == "stuck" then
      wb.log("no way to Darnassus's portal")
      s.sail, s.sail_off = nil, obs.tick + 4800
      return false
    end
    return true
  end
  if flat(obs.x, obs.y, DOCK.x, DOCK.y) > 8 then
    local how = M.to(obs, DOCK, 4)
    if how == "stuck" then
      wb.log("no way to Rut'theran's dock")
      s.sail, s.sail_off = nil, obs.tick + 4800
      return false
    end
    return true
  end
  if obs.moving then wb.stop() end
  local b = boat()
  if b and at_stop(b, DOCK_STOP) and flat(b.x, b.y, obs.x, obs.y) < 80 and (not sail.tried or obs.tick - sail.tried > 8) then
    sail.tried = obs.tick
    local ok, why = wb.board(b.guid)
    wb.log(ok and "aboard the Moonspray" or ("cannot board: " .. tostring(why)))
  end
  return true                            -- At the dock: wait for the boat.
end

-- Places a trip to a giver or a trainer does not go: the other side's capitals,
-- ground far above us, and what only a lift reaches. Shared by class_trip.lua
-- and errands' training trip (Rexxar's tables, #399).
-- The other side's capitals: the ground index does not count their insides
-- (Dungor, a Horde shaman, set out for a giver in Ironforge, 24 Dec). Map,
-- x, y, radius.
local CAPITALS = {
  alliance = { { 0, -8900, 560, 900 }, { 0, -4900, -950, 700 }, { 1, 9900, 2350, 900 }, { 530, -3950, -11650, 900 } },
  -- Brill too: its trainers came to Alliance residents from the reference
  -- (Gildan, 40, killed in Brill walking to Austil de Mon; Calsyn, 39, set
  -- out for Marion Call; 24 Dec).
  horde = { { 1, 1600, -4400, 900 }, { 0, 1650, 250, 500 }, { 0, 2260, 290, 250 }, { 1, -1250, 75, 700 }, { 530, 9600, -7300, 900 } },
}
function M.enemy_town(side, map, x, y)
  for _, c in ipairs(CAPITALS[side == "alliance" and "horde" or "alliance"]) do
    if c[1] == map and (x - c[2]) ^ 2 + (y - c[3]) ^ 2 < c[4] ^ 2 then return true end
  end
  return false
end
-- Reached only by a lift (Undercity, from the ruins above): until the client
-- rides transports, what is inside waits on transport (Thrall, 24 Dec: Dunfay
-- gave up "no way on (stuck)" twice there).
local LIFTED = { { 0, 1650, 250, 350 } }
function M.lifted(map, x, y)
  for _, c in ipairs(LIFTED) do
    if c[1] == map and (x - c[2]) ^ 2 + (y - c[3]) ^ 2 < c[4] ^ 2 then return true end
  end
  return false
end
-- Ground whose creatures run over our level + 4, or an enemy capital.
function M.hot(obs, map, x, y, side)
  side = side or (M.side and M.side(obs)) or "horde"
  if M.enemy_town(side, map, x, y) then return true end
  local top
  if wb.ground_levels then top = select(2, wb.ground_levels(map, x, y, side)) end
  return top ~= nil and top > obs.level + 4
end

return M
