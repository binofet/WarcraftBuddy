-- Getting from place to place, for both factions.
--
--   local travel = include("travel")
--   travel.to(obs, { map=, x=, y=, z= }, within)  -- one call a tick: "there", "going" or "stuck"
--
-- "stuck" is an answer, not an end: the caller should go and do something
-- else for a while. Calling again later starts afresh.

local M = {}

local PROGRESS_TICKS = 24     -- six seconds without moving two yards: blocked
local LATE_TICKS = 12         -- a route planned off the loop is walked by then, nearly always
local REPLAN_TICKS = 60       -- ask for the route again this often on the way
local GIVE_UP = 5             -- blocked this many times in a row on one journey
local NEARER_TICKS = 240      -- a minute moving without coming ten yards nearer: going round in circles

-- A place off a map has no height of its own: tried in turn above and below.
local HEIGHTS = { 0 }
for i = 1, 14 do HEIGHTS[2 * i], HEIGHTS[2 * i + 1] = 11 * i, -11 * i end

-- The flight points we know and the fares we were told, over a restart, under
-- k.travel.air beside the walls. Dunhil, who had flown to Camp Taurajo twice,
-- walked along the edge of Thunder Bluff after one (Rexxar, 25 Dec).
local function keep_air(a)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept() or {}
  k.travel = type(k.travel) == "table" and k.travel or {}
  local known, fares = {}, {}
  for id, n in pairs(type(a.known) == "table" and a.known or {}) do
    if type(id) == "number" and type(n) == "table" then known[id] = { map = n.map, x = n.x, y = n.y, z = n.z, name = n.name } end
  end
  for way, fare in pairs(type(a.fares) == "table" and a.fares or {}) do fares[way] = fare end
  k.travel.air = { known = known, fares = fares }
  wb.keep(k)
end

-- Once in a memory: what was kept, beside what we know already.
local function recall_air(s)
  s.air_kept = true
  local k = wb.kept and wb.kept()
  local kept = type(k) == "table" and type(k.travel) == "table" and k.travel.air
  kept = type(kept) == "table" and kept or {}
  local new = false              -- known here, and never written
  for id in pairs(type(s.air) == "table" and type(s.air.known) == "table" and s.air.known or {}) do
    if type(kept.known) ~= "table" or not kept.known[id] then new = true end
  end
  for id, n in pairs(type(kept.known) == "table" and kept.known or {}) do
    if type(id) == "number" and type(n) == "table" and type(n.map) == "number" and type(n.x) == "number" and type(n.y) == "number" and type(n.z) == "number" then
      if type(s.air) ~= "table" then s.air = {} end
      if type(s.air.known) ~= "table" then s.air.known = {} end
      s.air.known[id] = s.air.known[id] or n
    end
  end
  if type(s.air) ~= "table" then return end
  for way, fare in pairs(type(kept.fares) == "table" and kept.fares or {}) do
    if type(fare) == "number" then
      if type(s.air.fares) ~= "table" then s.air.fares = {} end
      s.air.fares[way] = s.air.fares[way] or fare
    end
  end
  if new then keep_air(s.air) end
end

local function state()
  memory.travel = memory.travel or {}
  if not memory.travel.air_kept then recall_air(memory.travel) end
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
  s.on = nil                       -- what is left of this step says nothing of the way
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

-- Ground no way of ours may take: the bare terrain at height 59.5 that runs
-- on under Stormwind, reached by a slope in the mountains west of the Burning
-- Steppes (-7100 538 123 down to -7168 576 60). The server lets us walk it,
-- no player is meant to. Found by Hanzin; fifty-five newcomers were on it
-- between noon and two (25 Dec). The harbor's ramp has a point at the same
-- height, at y 1003: hence the bounds. Who stands on it may walk off it.
local SLOPE = { x = -7168, y = 576, r = 60 }
local function under_city(x, y, z)
  return math.abs(z - 59.5) < 0.6 and x > -9100 and x < -7200 and y > 380 and y < 900
end
local function sunk(obs, points)
  if obs.map ~= 0 or under_city(obs.x, obs.y, obs.z) or flat(obs.x, obs.y, SLOPE.x, SLOPE.y) < SLOPE.r then return false end
  for _, p in ipairs(points) do
    if under_city(p[1], p[2], p[3]) or (p[3] < 70 and flat(p[1], p[2], SLOPE.x, SLOPE.y) < SLOPE.r) then return true end
  end
  return false
end

-- Every route near the city is looked at as it is taken, at each height tried:
-- judged once at the start, a goal in the keep whose height was not walkable
-- was then found on the ground 60 yd under it (Tulbel, 25 Dec, 15:36).
-- "low": it ends down there, another height may be the true one; "sunk": it
-- leads through; nil: neither, or not known.
local CITY = { x = -8200, y = 640, r = 1500 }
-- `asked`: this tick's wb.path to the place has been read, `route` is what it gave.
-- An answer is read once; asking again has it planned anew. Asked here a second
-- time, after the look at closed ground, no answer was ever there for both: who
-- had such ground stood still near the city until "stuck" (half the residents'
-- landings at Stormwind, 25 Dec).
local function under(obs, place, z, asked, route)
  if obs.map ~= 0 or obs.ghost or not wb.path or
     (flat(obs.x, obs.y, CITY.x, CITY.y) > CITY.r and flat(place.x, place.y, CITY.x, CITY.y) > CITY.r) then return nil end
  local no
  if not asked then route, no = wb.path(place.x, place.y, z) end
  if not route then return no and string.find(no, "planning", 1, true) and "planning" or nil end
  local last = route.points and route.points[#route.points]
  if last and not route.partial and under_city(last[1], last[2], last[3]) then return "low" end
  return sunk(obs, route.points or {}) and "sunk" or nil
end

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
--
-- One seen a moment ago and now too far off to see still counts, for a minute.
-- Forgotten at once, the way past it was open again, and a few steps on it was
-- seen and the way closed: Guxgor and Dulmir ran eight yards to and fro between
-- two ways of 930 and 1,010 yd, each for minutes (by Moonbrook, 25 Dec).
local SEEN_FOR, NEARER, SAME = 240, 10, 25   -- ticks; yards
local function lately(obs, s, foes)
  local old, new = type(s.lately) == "table" and s.lately or {}, {}
  for _, c in ipairs(foes or {}) do new[#new + 1] = { c[1], c[2], c[3], map = obs.map, at = obs.tick, off = flat(obs.x, obs.y, c[1], c[2]) } end
  local n = #new
  for _, c in ipairs(old) do
    if #new < 48 and type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number" and
       type(c.at) == "number" and c.map == obs.map and obs.tick >= c.at and obs.tick - c.at < SEEN_FOR and
       type(c.off) == "number" and c.off > 40 and
       flat(obs.x, obs.y, c[1], c[2]) > c.off - NEARER then      -- nearer than when seen, and not seen: it is gone, dead, or the one we are after
      local seen = false
      for i = 1, #new do if flat(new[i][1], new[i][2], c[1], c[2]) < (i <= n and SAME or 1) then seen = true break end end
      if not seen then new[#new + 1] = c end
    end
  end
  s.lately = new
  local out = {}
  for i = n + 1, #new do out[#out + 1] = new[i] end
  return out
end

local SAME_LIST = 240           -- ticks
function M.beware(obs, foes)
  local s = state()
  if not wb.avoid then return end
  local list, sign = {}, { obs.map }
  local function add(x, y, r)
    if #list >= 32 then return end
    list[#list + 1] = { x, y, r }
    sign[#sign + 1] = string.format("%.0f,%.0f,%.0f", x / 12, y / 12, r / 8)    -- A few steps of theirs are no news.
  end
  -- Nothing harms a ghost: it goes straight. Urksyn (39) had the spirit healer 50
  -- yd off, was sent 130 to 150 yd round, by the place it had just died at and by
  -- the ground about, and ran to and fro there for six minutes (25 Dec).
  local ghost = obs.ghost and true or false
  if ghost then foes = nil end
  for _, f in ipairs(ghost and {} or closed(obs)) do add(f.x, f.y, memory.genes and memory.genes.keep_off or KEEP_OFF) end      -- an heir's own number (genes.lua)
  if obs.map == 0 and flat(obs.x, obs.y, SLOPE.x, SLOPE.y) < 5000 then add(SLOPE.x, SLOPE.y, SLOPE.r) end
  s.foes = foes
  for _, c in ipairs(foes or {}) do add(c[1], c[2], c[3]) end
  -- Ground of creatures well above us that a route crossed (M.to, judged):
  -- only what the way to the present goal crossed. Every circle ever found
  -- was handed in until we outlevelled it, and round Hillsbrad sixteen of
  -- them closed the lowland road: Duntok (30) was sent from Tarren Mill
  -- over the Alterac foothills (61) to a road point the planner reaches
  -- low, and refused it, with most of an hour's 36 refusals (hw, 25 Dec).
  -- Another goal's way is judged afresh either way (hottest).
  for _, h in ipairs(ghost and {} or s.hot or {}) do
    if h.map == obs.map and h.level > obs.level + above(obs.level) and h.gx and s.x and
       flat(h.gx, h.gy, s.x, s.y) < 40 then add(h.x, h.y, HOT_RADIUS) end
  end
  -- Where we died once at this level: worth a bend already, though never refused.
  local falls = memory.quest and memory.quest.falls or {}
  for i = ghost and 0 or #falls, 1, -1 do
    local f = falls[i]
    if (f.times or 0) == 1 and obs.level <= f.level and f.map == obs.map then add(f.x, f.y, memory.genes and memory.genes.keep_off and memory.genes.keep_off * 2 / 3 or KEEP_OFF_ONCE) end
  end
  for _, c in ipairs(ghost and {} or lately(obs, s, foes)) do add(c[1], c[2], c[3]) end
  table.sort(sign, function(p, q) return tostring(p) < tostring(q) end)
  local now = table.concat(sign, " ")
  -- Two ways to one goal took turns (pacing): for a minute the list stays as it
  -- was told, unless one three levels over us is among them.
  local till = s.same_list
  if type(till) == "number" and obs.tick < till and till - obs.tick <= SAME_LIST and s.told and now ~= s.told then
    local strong = false
    for _, c in ipairs(foes or {}) do strong = strong or c[3] > 20 end
    if not strong then return end
  end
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
-- The hearthstone is the way out. True while it is being cast. The last four
-- such places are counted each by itself: Caldan, on a shelf in the Badlands,
-- was stuck in turn at two ends of it 65 yd apart, and with one place kept each
-- threw the other's count away, for an hour and a half (Tirion, 25 Dec).
local HEARTHSTONE, HOME_SPELL = 6948, 8690
local UNSEAT = 20             -- ticks: getting off a mount before the stone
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

local TRAPS = 4               -- places with no way off kept at once
local function trapped(obs, s)
  local list, t = {}, nil
  for _, o in ipairs(type(s.traps) == "table" and s.traps or {}) do
    if type(o) == "table" and type(o.x) == "number" and type(o.y) == "number" and type(o.n) == "number" and type(o.at) == "number" and
       o.map == obs.map and obs.tick >= o.at and obs.tick - o.at < 7200 then
      if not t and flat(o.x, o.y, obs.x, obs.y) < 40 then t = o else list[#list + 1] = o end
    end
  end
  t = t or { map = obs.map, x = obs.x, y = obs.y, n = 0 }
  t.n, t.at = t.n + 1, obs.tick
  list[#list + 1] = t                                  -- the latest last; the oldest goes
  while #list > TRAPS do table.remove(list, 1) end
  s.traps = list
  if t.n < 3 then return false end
  if M.home(obs, string.format("no way off %.0f %.0f %.0f", obs.x, obs.y, obs.z)) then s.traps = nil return true end
  return false
end

M.trapped = trapped              -- for dev/brain-checks/trapped_places.lua

-- The hearthstone, when it is ready: true when the cast has begun.
function M.home(obs, why)
  if obs.in_combat or wb.cooldown(HOME_SPELL) > 0 then return false end
  -- Home is where we are stuck: the stone would only bring us back (Dunhil,
  -- bound at Camp Narache, stalled at the mesa's edge 330 yd from the inn).
  if wb.home then
    local map, x, y = wb.home()
    if map == obs.map and x and flat(x, y, obs.x, obs.y) < 500 then return false end
  end
  local s = state()
  for _, item in ipairs(holdings(obs)) do
    if item.entry == HEARTHSTONE then
      -- The stone is refused on a mount (reason 64: Hosnus, 25 Dec): off it
      -- first, and M.homing uses the stone once we stand. A mount that would
      -- not let go is not tried again for ten minutes.
      -- In an animal's form likewise (reason 68: Fonmir in Moonglade, 26 Dec 18:14).
      local up = wb.mounted and wb.dismount and wb.mounted()
      if up or M.formed(obs) then
        local u = type(s.unseat) == "table" and s.unseat or nil
        if u and obs.tick >= u.at and obs.tick - u.at < 2400 then return obs.tick - u.at < UNSEAT end
        wb.log(why .. (up and ": off the mount" or ": out of the form") .. " for the hearthstone")
        wb.stop()
        M.afoot(obs)
        s.unseat = { at = obs.tick, why = why }
        return true
      end
      s.unseat = nil
      wb.log(why .. ": the hearthstone")
      wb.stop()
      wb.use_item(item.guid)
      s.homing = obs.tick
      if type(s.air) == "table" then s.air.flown = nil end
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
  if M.jumps().casting(obs) then return true end                 -- a teleport is held still for the same way
  local s = state()
  local u = type(s.unseat) == "table" and s.unseat or nil
  if u and obs.tick >= u.at and obs.tick - u.at < UNSEAT and not obs.in_combat then
    if not (wb.mounted and wb.mounted()) and not M.formed(obs) then return M.home(obs, u.why) end
    if (obs.tick - u.at) % 4 == 0 and obs.tick > u.at then M.afoot(obs) end
    return true
  end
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
M.hottest = hottest           -- life.lua judges a way from the far door of the tunnel by it

local TUNNEL = 369            -- the Deeprun tunnel's map (M.tunnel, below)

-- Where a way comes near a lift that makes it much shorter: that far it is
-- walked, and there lifts.lua weighs the two (within 600 yd of a landing). The
-- way on foot from the Barrens to Freewind Post goes on through a camp of 33 to
-- 35 by Razorfen Downs; Dunmir (29) and Dungor (30) were refused the town for it
-- time and again, and never came near the Great Lift, 1,600 yd shorter (Rexxar,
-- 25 Dec). Returns the points as far as that; nil for one near a landing
-- already: lifts.lua has had its say.
-- A long route may be cut short of the goal by the planner's search: Dunmir's
-- ended 670 yd from Freewind Post, past the camp, and what was left of it was
-- taken for the whole walk (26 Dec, 01:33). Then the walk from the lift on is
-- asked for by itself (lift_asked); "planning" while it is worked out.
local lifts
local LIFT_NEAR, LIFT_GAIN, LIFT_LEVEL = 550, 250, 60
local LIFT_ASK, LIFT_SAID = 40, 240    -- ticks: to wait for that answer, and it holds
local function lift_question(obs, s, place)
  local q = s.lift_ask
  if type(q) == "table" and q.map == obs.map and type(q.x) == "number" and type(q.y) == "number" and type(q.z) == "number" and
     type(q.by) == "number" and type(q.gx) == "number" and type(q.gy) == "number" and type(q.at) == "number" and
     flat(q.gx, q.gy, place.x, place.y) < 40 and obs.tick >= q.at and obs.tick - q.at < LIFT_SAID then return q end
  s.lift_ask = nil
end
-- The answer: "planning", true (the lift is much shorter: walk as far as q), or false.
local function lift_asked(obs, q, place)
  if q.no then return false end
  local way, why = nil, nil
  if wb.path_from and place.z then way, why = wb.path_from(q.x, q.y, q.z, place.x, place.y, place.z) end
  if not way and type(why) == "string" and string.find(why, "planning", 1, true) and obs.tick - q.at < LIFT_ASK then return "planning" end
  local last = way and way.points and way.points[#way.points]
  local on_foot = last and way.length + flat(last[1], last[2], place.x, place.y)
  local better = on_foot ~= nil and q.by + LIFT_GAIN < on_foot
  wb.log(string.format("the way to %.0f %.0f passes a lift at %.0f %.0f: some %.0f yd by it, %s on foot: %s", place.x, place.y, q.x, q.y, q.by,
                       on_foot and string.format("%.0f", on_foot) or "none told", better and "as far as that" or "not for the lift"))
  if not better then q.no = true end
  return better
end
local function as_far_as_lift(obs, s, route, place)
  local points = route.points
  local rule = lifts()
  if not (place.z and rule.LIFTS and rule.ride_them and rule.ride_them()) then return end
  local resting = type(memory.travel.lifts) == "table" and type(memory.travel.lifts.rest) == "table" and memory.travel.lifts.rest or {}
  local rest, px, py = {}, nil, nil                   -- yards of way left from each point
  local left = 0
  for i = #points, 1, -1 do
    local p = points[i]
    if px then left = left + flat(p[1], p[2], px, py) end
    rest[i], px, py = left, p[1], p[2]
  end
  local last = points[#points]
  local cut = route.partial and last and flat(last[1], last[2], place.x, place.y) > 15
  local at, by
  for i, p in ipairs(points) do
    for n, row in ipairs(rule.LIFTS) do
      if row.map == obs.map and not (type(resting[n]) == "number" and obs.tick < resting[n]) then
        for from, to in pairs({ foot = "top", top = "foot" }) do
          local a, b = row[from], row[to]
          local d = flat(p[1], p[2], a[1], a[2])
          if d < LIFT_NEAR and math.abs((p[3] or a[3]) - a[3]) < LIFT_LEVEL and flat(obs.x, obs.y, a[1], a[2]) > LIFT_NEAR + 50 then
            local long = d + flat(b[1], b[2], place.x, place.y)
            if long + LIFT_GAIN < rest[i] then
              local part = {}
              for k = 1, i do part[k] = points[k] end
              return part
            end
            if cut and p[3] and not at then at, by = i, long end      -- the first point near one
          end
        end
      end
    end
  end
  if not at then return end
  local part = {}
  for k = 1, at do part[k] = points[k] end
  if hottest(obs, part, place) then return end
  local q = lift_question(obs, s, place)
  if not q then
    q = { map = obs.map, x = points[at][1], y = points[at][2], z = points[at][3], by = by, gx = place.x, gy = place.y, at = obs.tick }
    s.lift_ask = q
  end
  if q.no then return end
  local how = lift_asked(obs, q, place)
  if how == "planning" then return how end
  return how and { { q.x, q.y, q.z } } or nil
end

-- Before a long walk: "fair" to go on, "bend" while a hot stretch is being
-- planned round, "planning", or "hot" when three bends did not help.
-- From Tirisfal to the south by Silverpine. The short way crosses Alterac by the Stormpike guards of
-- level 61 (105 -181), and the way round them the planner finds next leads by the Bulwark through the
-- Western Plaguelands, 51 to 58: "fair" for one of 55 by the rule above, and both who took it died there
-- alone (Kerzin, 55, and Varbel, 50, 26 Dec). By the Sepulcher it is 6,370 yd to Tarren Mill instead of
-- 4,460, and nothing on it is over 31 (levels.bin, the Horde's enemies). So when the way is found hot,
-- the way on from the Sepulcher is judged by itself; fair, we walk there first (round_west, in M.to).
local WEST = { map = 0, x = 507, y = 1622, z = 126 }
local WEST_NEAR = 100          -- yards: there; the rest is planned from here
local function in_tirisfal(p) return p.x > 1000 and p.y > -800 end       -- the Bulwark is at -750
local function west_due(obs, place)
  return obs.map == 0 and in_tirisfal(obs) and place.z ~= nil and place.x < 700 and flat(place.x, place.y, WEST.x, WEST.y) > JUDGE_FROM
end
local function west_question(obs, s, place)
  local q = s.west_ask
  if type(q) == "table" and type(q.gx) == "number" and type(q.gy) == "number" and type(q.at) == "number" and west_due(obs, place) and
     flat(q.gx, q.gy, place.x, place.y) < 40 and obs.tick >= q.at and obs.tick - q.at < LIFT_SAID then return q end
  s.west_ask = nil
end
-- "planning", true (that way), or false.
local function west_asked(obs, q, place)
  local way, why = wb.path_from(WEST.x, WEST.y, WEST.z, place.x, place.y, place.z)
  if not way and type(why) == "string" and string.find(why, "planning", 1, true) and obs.tick - q.at < LIFT_ASK then return "planning" end
  local x, y, high
  if way then x, y, high = hottest({ map = 0, x = WEST.x, y = WEST.y, level = obs.level, race = obs.race }, way.points, place) end
  local yes = way ~= nil and x == nil
  wb.log(string.format("the way to %.0f %.0f by the Sepulcher: %s", place.x, place.y,
                       yes and "taken" or way and string.format("ground of level %d at %.0f %.0f: no better", high, x, y) or "none told"))
  if not yes then q.no = true end
  return yes
end

local function judge(obs, s, place, z)
  if not (wb.ground_levels and wb.path) or obs.ghost then return "fair" end
  -- The tunnel is not judged. The index has creatures of level 41 near its
  -- middle (0 1404), and Elngor (24) refused to walk it and left by its
  -- hearthstone; Elnzin (23) had walked past there twice, unharmed (25 Dec).
  if obs.map == TUNNEL then return "fair" end
  local u = s.sunk
  if type(u) == "table" and u.map == obs.map and flat(u.x, u.y, place.x, place.y) < 40 and obs.tick >= u.at and obs.tick - u.at < 2400 then return "sunk" end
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
  -- Asked for the walk on from a lift: that first, not the whole way again.
  local q = lift_question(obs, s, place)
  if q and not q.no then
    local how = lift_asked(obs, q, place)
    if how == "planning" then return how end
    if how then
      s.judged, s.lift_ask = { map = obs.map, x = q.x, y = q.y }, nil
      return "fair"
    end
  end
  -- The same for the way on from the Sepulcher.
  local w = west_question(obs, s, place)
  if w and not w.no then
    local how = west_asked(obs, w, place)
    if how == "planning" then return how end
    if how then
      s.west, s.west_ask = { gx = place.x, gy = place.y }, nil
      return "bend"                                  -- M.to walks there first from the next tick on
    end
  end
  local route, no = wb.path(place.x, place.y, z)
  if not route then
    if no and string.find(no, "planning", 1, true) then return "planning" end
    s.judged = true
    return "fair"                                    -- Unwalkable is M.to's own business.
  end
  -- One that runs under Stormwind is refused where it is taken (walk).
  if sunk(obs, route.points) then return "fair" end
  local x, y, high = hottest(obs, route.points, place)
  local part = x and as_far_as_lift(obs, s, route, place)
  if part == "planning" then return part end
  if part and not hottest(obs, part, place) then
    local last = part[#part]
    s.lift_ask = nil
    s.judged = { map = obs.map, x = last[1], y = last[2] }
    return "fair"
  end
  if not x then
    local last = route.points[#route.points]
    if route.partial and last and flat(last[1], last[2], place.x, place.y) > JUDGE_FROM then
      s.judged = { map = obs.map, x = last[1], y = last[2] }
    else
      s.judged = true
    end
    return "fair"
  end
  if wb.path_from and not w and west_due(obs, place) then
    s.west_ask = { gx = place.x, gy = place.y, at = obs.tick }
    return "planning"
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
    local h = s.hot[i]
    -- Those from before the goal was kept with them go: they are told to nobody.
    -- Another goal's stay, for when it is asked again (goals asked in turn).
    if h.map ~= obs.map or h.level <= obs.level + above(obs.level) or not h.gx then table.remove(s.hot, i) end
  end
  if #s.hot >= 16 then table.remove(s.hot, 1) end
  s.hot[#s.hot + 1] = { map = obs.map, x = x, y = y, level = high, gx = place.x, gy = place.y }
  wb.log(string.format("the way to %.0f %.0f crosses ground of level %d at %.0f %.0f: round it", place.x, place.y, high, x, y))
  s.told = nil
  M.beware(obs, s.foes)
  return "bend"
end

-- A refusal that says nothing of the ground: the route is still being planned,
-- or the server still moves us. It holds us up to half a second after a flight
-- sets us down; read as "no ground at this height", those ticks used up the
-- true height and the rest were tried under the hill (Drafay, 4 yd from
-- Hammerfall's flight master; seven landings of 88, 25 Dec).
local function not_yet(why)
  return why ~= nil and (string.find(why, "planning", 1, true) or string.find(why, "the server is moving us", 1, true)) ~= nil
end

-- Running on the spot: fifty routes asked for in two minutes or more, all from
-- within 60 yd and no experience gained. Said once in ten minutes, with the
-- goals asked for, so that such a loop is seen: 126 newcomers paced a giver's
-- 500-yard line in Stormwind and Auberdine for hours, always "moving", a new
-- route every six ticks, and no line told of it (25 Dec).
-- It is ended sooner, after half a minute. Two goals asked in turn, by two parts
-- of the policy that do not know of each other: the nearer is kept and the other
-- refused for five minutes. Soxtok paced Ironforge's hall, 89 routes to the
-- gryphons and 88 to Menethil in two minutes, Dilmir, Fixmir and Naxsyn the same
-- (25 Dec). One goal with a new way every two seconds: the list of enemies to
-- keep off is held for a minute (beware). If that did not help within ten
-- minutes, or cannot (one three levels over us is on it), the goal is refused
-- for five minutes, as above; one within 60 yd never, it may be the step away
-- from that very enemy (life.shun).
local PACE_ROUTES, PACE_WITHIN, PACE_FOR, PACE_AGAIN = 50, 60, 480, 2400
local TURNS, TURNS_FOR, YIELD_FOR = 10, 120, 1200
-- Ten changes from the one to the other in five seconds end it at once: a character turning about on the spot. It is
-- the rate from which the cameras show nobody, 20 in ten seconds; normal play has 8 at most (the coordinator's count
-- over all characters, 26 Dec: wb discover, about_turns_10s).
local TURNS_FAST = 20
-- Who asked for a goal: file and line of the last three callers outside this file, the nearest first, as in
-- "life:38 < band:412 < life:2438". (error() puts the place of the function at a level before its words; the debug
-- library is not needed for it.) Asked once a goal, for the lines below: which two parts of the policy pull us to
-- and fro could only be guessed from them (Rexxar, 26 Dec: 535 such lines read by hand).
-- (The client gives a file's path in 59 letters: in a longer folder the end of the name is cut off, ours too.)
local function place_of(level)
  local _, at = pcall(error, "", level + 1)
  local file, line = string.match(type(at) == "string" and at or "", "([^/]*):(%d+): ?$")
  return file and string.gsub(file, "%.l?u?a?$", ""), line
end
local OURS = place_of(2)
local function asker()
  local list = {}
  for level = 3, 14 do
    local file, line = place_of(level)
    if file and file ~= OURS and #list < 3 then list[#list + 1] = file .. ":" .. line end
  end
  return #list > 0 and table.concat(list, " < ") or "?"
end
local function by(g) return type(g.by) == "string" and " (" .. g.by .. ")" or "" end
local function yields(obs, s, place)
  for _, y in ipairs(type(s.yield) == "table" and s.yield or {}) do
    if type(y) == "table" and y.map == obs.map and type(y.x) == "number" and type(y.y) == "number" and type(y.till) == "number" and
       obs.tick < y.till and y.till - obs.tick <= YIELD_FOR and flat(y.x, y.y, place.x, place.y) < 5 then return true end
  end
  return false
end
local function yield(obs, s, g)
  local list = {}
  for _, y in ipairs(type(s.yield) == "table" and s.yield or {}) do
    if type(y) == "table" and type(y.till) == "number" and obs.tick < y.till and #list < 7 then list[#list + 1] = y end
  end
  list[#list + 1] = { map = obs.map, x = g.x, y = g.y, till = obs.tick + YIELD_FOR }
  s.yield, s.pace = list, nil
end
-- Time lost to ways planned again and again, for the life's record (lineage.lua): the fault
-- is ours, and must not count against anybody's genes. The minute's hold is not in it.
local function lost(s, since) s.lost, s.losses = (s.lost or 0) + since / 4, (s.losses or 0) + 1 end
local function end_pacing(obs, s, p, goal)
  local fast = false
  if goal and p.last ~= goal then
    p.turns, p.last = (p.turns or 0) + 1, goal
    local at = type(p.turned) == "table" and p.turned or {}
    at[#at + 1] = obs.tick
    if #at > TURNS then table.remove(at, 1) end
    p.turned = at
    fast = #at == TURNS and type(at[1]) == "number" and obs.tick - at[1] < TURNS_FAST
  end
  local since = obs.tick - (p.ended or p.at)
  if since < TURNS_FOR and not fast or obs.in_combat then return end
  local a, b
  for _, g in ipairs(p.goals) do
    if not a or g.n > a.n then a, b = g, a elseif not b or g.n > b.n then b = g end
  end
  if b and (p.turns or 0) >= TURNS and a.n + b.n >= 0.8 * p.n and b.n >= 0.25 * p.n then
    if flat(obs.x, obs.y, b.x, b.y) < flat(obs.x, obs.y, a.x, a.y) then a, b = b, a end
    yield(obs, s, b)
    lost(s, since)
    wb.log(string.format("two goals in turn, %.0f %.0f and %.0f %.0f: the nearer kept, the other in five minutes; asked by%s and%s", a.x, a.y, b.x, b.y, by(a), by(b)))
  elseif since >= TURNS_FOR and a and a.n >= 0.8 * p.n and a.n >= TURNS and p.n * 12 > obs.tick - p.at then
    local h, strong = s.held_for, false
    for _, c in ipairs(s.foes or {}) do strong = strong or c[3] > 20 end
    if flat(obs.x, obs.y, a.x, a.y) > PACE_WITHIN and (strong or type(h) == "table" and h.map == obs.map and obs.tick >= h.at and obs.tick - h.at < PACE_AGAIN and flat(h.x, h.y, a.x, a.y) < 5) then
      s.held_for = nil
      yield(obs, s, a)
      lost(s, since)
      wb.log(string.format("still a new way to %.0f %.0f %d times in %.0f s: not there for five minutes", a.x, a.y, a.n, (obs.tick - p.at) / 4))
      return
    end
    s.held_for = { map = obs.map, x = a.x, y = a.y, at = obs.tick }
    lost(s, since)
    s.same_list, p.ended = obs.tick + SAME_LIST, obs.tick + SAME_LIST
    wb.log(string.format("a new way to %.0f %.0f %d times in %.0f s: the enemies to keep off held for a minute", a.x, a.y, a.n, (obs.tick - p.at) / 4))
  end
end
local function pacing(obs, s, place)
  local have = wb.xp and wb.xp() or 0
  local p = s.pace
  if type(p) ~= "table" or type(p.goals) ~= "table" or p.map ~= obs.map or p.xp ~= have or obs.tick < p.at or
     obs.tick - p.at > PACE_AGAIN or flat(p.x, p.y, obs.x, obs.y) > PACE_WITHIN then
    p = { map = obs.map, x = obs.x, y = obs.y, at = obs.tick, xp = have, n = 0, goals = {} }
    s.pace = p
  end
  p.n = p.n + 1
  local goal
  for _, g in ipairs(p.goals) do if flat(g.x, g.y, place.x, place.y) < 5 then goal = g end end
  if goal then goal.n = goal.n + 1
  elseif #p.goals < 8 then p.goals[#p.goals + 1] = { x = place.x, y = place.y, n = 1, by = asker() }
  else p.more = (p.more or 0) + 1 end
  goal = goal or p.goals[#p.goals]
  end_pacing(obs, s, p, flat(goal.x, goal.y, place.x, place.y) < 5 and goal or nil)
  if p.n < PACE_ROUTES or obs.tick - p.at < PACE_FOR then return end
  s.pace = nil
  if type(s.paced) == "number" and obs.tick >= s.paced and obs.tick - s.paced < PACE_AGAIN then return end
  s.paced = obs.tick
  table.sort(p.goals, function(a, b) return a.n > b.n end)
  local to = {}
  for i = 1, math.min(3, #p.goals) do to[i] = string.format("%.0f %.0f (%d)%s", p.goals[i].x, p.goals[i].y, p.goals[i].n, by(p.goals[i])) end
  wb.log(string.format("running on the spot: %d routes in %.0f s within %d yd of %d %.0f %.0f, nothing gained: to %s%s", p.n, (obs.tick - p.at) / 4,
                       PACE_WITHIN, obs.map, p.x, p.y, table.concat(to, ", "), (#p.goals > 3 or p.more) and " and others" or ""))
end

local function walk(obs, place, within)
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
  if yields(obs, s, place) then return "stuck" end      -- (the way to the goal we keep goes on)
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
    s.best, s.best_at, s.road, s.on = math.huge, obs.tick, nil, nil
    if not again or not s.circles then s.circles = 0 end
    s.last_x, s.last_y = place.x, place.y
  elseif obs.tick - s.called > 2 then
    -- Something else had the body in between: that was no failure to move.
    s.at_x, s.at_y, s.at, s.sent = obs.x, obs.y, obs.tick, nil
    s.best, s.best_at, s.road, s.on = math.huge, obs.tick, nil, nil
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
  -- Or less of the way ahead than ever on this journey: a road may first lead
  -- away. Dungor's from the Valley of Trials to Ratchet, 417 yd in a line, is
  -- 2,414 yd round by the coast, and it was given up three times in an hour,
  -- walking all the while (25 Dec). The least is kept when the way is planned
  -- anew, so walking to and fro earns this once and no more. Read only on a
  -- path asked for to the goal (s.on), not on a step aside.
  local ahead = obs.moving and s.on and obs.tick > s.on and obs.move_remaining or 0
  if ahead > 0 then
    if not s.road then s.road = ahead
    elseif ahead < s.road - 10 then s.road, s.best_at = ahead, obs.tick end
  end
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
    s.best, s.best_at, s.sent, s.road = gap, obs.tick, nil, nil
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
    if verdict == "sunk" then
      if obs.moving then wb.stop() end
      s.x = nil
      return "stuck"
    end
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
      local asked, route, no
      if wb.path and not obs.ghost and #closed(obs) > 0 then
        asked = true
        route, no = wb.path(place.x, place.y, z)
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
      local low = under(obs, place, z, asked, route)
      if low == "planning" then s.sent = nil return "going" end
      if low == "sunk" then
        s.sunk = { map = obs.map, x = place.x, y = place.y, at = obs.tick }
        wb.log(string.format("the way to %.0f %.0f runs under Stormwind: not taken", place.x, place.y))
        if obs.moving then wb.stop() end
        s.x = nil
        return "stuck"
      end
      local ok, why
      if low then ok, why = false, "only on the ground under Stormwind"
      else ok, why = wb.move_to(ax or place.x, ay or place.y, z) end
      if not ok and ax and not low and not not_yet(why) then
        ax, ay = nil, nil                -- no ground beside it: to the unit itself
        ok, why = wb.move_to(place.x, place.y, z)
      end
      -- 2: planned off the loop, and till it is ready the old path goes on.
      if ok and not s.on then s.on = obs.tick + (why == 2 and LATE_TICKS or 0) end
      if ok then pacing(obs, s, place) end
      if ok or not_yet(why) then return "going" end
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

-- ---------------------------------------------------------------- flight paths

-- The client's flight paths (wb.taxi_ask, wb.taxi, wb.taxi_board; Thrall, 25
-- Dec). Two things, both inside M.to so that every caller has them:
--   a flight master within 30 yd of a walk is asked once, which learns his
--   node and tells us every node we know;
--   a walk of over 800 yd with a node we know within 400 yd of us and
--   another within 300 yd of the goal is flown.
-- The server decides the rest: a refusal (no money, mounted, shapeshifted)
-- grounds us for ten minutes and the walk goes on as before.
local FLIGHT_MASTER = 0x2000
local FLY_OVER, FLY_NEAR = 800, 300
local FLY_SAVES = 2            -- a flight is taken when it at least halves the walking
-- Or when it is quicker by a minute: walking at a runner's 7 yd a second,
-- flying at 20 over the straight line between the two nodes (374 flights timed
-- on 25 Dec: 25 in the middle, 15 the slowest tenth), 15 s for the master.
-- Halving alone refused Menethil to Southshore, 2,100 yd saved; of 884 such
-- refusals 74 are flown by this, 104 s quicker in the middle.
local FLY_GAIN, FLY_WALK, FLY_AIR, FLY_WAIT = 60, 7, 20, 15
local FLY_COPPER = 0.5         -- and costs no more than a copper for two yards of walking saved
local ASK_WITHIN = 30
local PASS_WITHIN, PASS_FOR = 60, 240   -- a walk to him once begun: held so far out and so long (ticks)
local GROUNDED = 2400          -- ticks: no flight tried again after a refusal
local FLY_PURSE = 3            -- a fare is paid only when it is under a third of what we carry

local function air(s)
  if type(s.air) ~= "table" then s.air = {} end
  local a = s.air
  if type(a.known) ~= "table" then a.known = {} end
  if type(a.asked) ~= "table" then a.asked = {} end
  return a
end

local function rests(obs, till)
  return type(till) == "number" and obs.tick < till and obs.tick > till - GROUNDED - 1
end

-- The nearest flight master in sight. The units are looked over once in
-- eight ticks, not on every tick of a walk (the world tick walks no list it
-- need not); he stands where he stands, so in between we keep who and where
-- and only measure how far he is from us now. On every tick (now) only
-- while we are walking to a node to fly from.
local LOOK_EVERY = 8
local seen_tick, seen
local function master(obs, now)
  if (now and seen_tick ~= obs.tick) or not seen_tick or obs.tick < seen_tick or obs.tick - seen_tick >= LOOK_EVERY then
    seen_tick, seen = obs.tick, nil
    local least
    for _, u in ipairs(obs.units or {}) do
      local flags = u.npc_flags or 0
      if flags >= FLIGHT_MASTER and flags % (2 * FLIGHT_MASTER) >= FLIGHT_MASTER and not u.hostile and not u.dead and
         not u.is_player and u.x and (not least or (u.distance or 1e9) < least) then
        least = u.distance or 1e9
        seen = { guid = u.guid, map = obs.map, x = u.x, y = u.y, z = u.z }
      end
    end
  end
  if seen and seen.map ~= obs.map then seen = nil end
  if seen then seen.distance = flat(obs.x, obs.y, seen.x, seen.y) end
  return seen
end

-- An errand of ours answered since we sent it: "done", "failed", or nil while
-- we wait (ten seconds at most). The errand that stood first when we sent is
-- not ours, whatever it says.
local function answer(obs, sent, kind)
  local e = obs.errands and obs.errands[1]
  if e and e.kind == kind and e.id ~= sent.before and e.guid == sent.guid and e.stage ~= "sent" then
    return e.stage == "done" and "done" or "failed", e
  end
  if obs.tick < sent.at or obs.tick - sent.at > 40 then return "failed" end
  return nil
end

-- What was refused as too dangerous is judged anew: we stand somewhere else now.
function M.afresh()
  local s = state()
  s.x, s.too_hot, s.hot_goals, s.refused, s.no_foot = nil, nil, nil, nil, nil
end

-- Where a flight has set us down for a goal: not flown to again for that goal till we were there (M.to), have flown for another,
-- or left the map or went home by the stone. A flight is weighed by the straight line, and the way on foot may lead back
-- past the master we came from: Bondan, bound for Desolace from Camp Taurajo, had 10,776 yd to walk from Thunder Bluff,
-- and flew there every seven or eight minutes for four hours. Of the newcomers 59 so, 799 flights (27 Dec, 00:00 to 04:17; Rexxar).
local function flown(a, map, place)
  local f = a.flown
  return type(f) == "table" and type(f.to) == "table" and type(f.x) == "number" and type(f.y) == "number" and f.map == map and
         flat(f.x, f.y, place.x, place.y) < 40 and f.to or nil
end

-- True while a flight carries us: nothing is pressed. We have no word of
-- our own flags yet, so: in the air while our place keeps changing (it
-- follows a flight, about 300 yd every ten seconds: Thrall's trial, 25 Dec);
-- set down when it has not changed for five seconds; and if it never
-- changed at all, the flight did not begin: let go after twenty seconds.
local NEVER_UP = 80
-- The flight is granted: we are in the air from here.
local function lift(obs, a, go)
  local to = type(a.known) == "table" and a.known[go.to]
  local far = to and flat(obs.x, obs.y, to.x, to.y) or 0
  a.up = { since = obs.tick, at = obs.tick, x = obs.x, y = obs.y, to = go.to, gx = go.x, gy = go.y }
  a.go, a.plan, a.heading = nil, nil, nil
  -- What it is for, and who asked: 386 of the residents' 1,293 flights of an afternoon (26 Dec, about 14:00 to
  -- 18:32) took off again within three seconds of landing, and no line told why.
  wb.log(string.format("flight: to %s, %.0f yd, %d copper", tostring(to and to.name), far, go.fare or 0) .. (type(go.bound) == "string" and go.bound or ""))
end

-- A client that has wb.flying() (the server's own flag on us, from take-off
-- to landing) is believed when it says yes, and its no after a yes is the
-- landing, with no five seconds' wait. A no that was never a yes proves
-- nothing (the flag may come a moment after the flight is granted, and it
-- had not been seen true in a live flight when this was written): then the
-- place rule above decides, and the set-down line says what the flag read.
function M.flying(obs)
  local a = memory.travel and memory.travel.air
  local up = type(a) == "table" and a.up
  local flag = rawget(wb, "flying")
  local aloft = type(flag) == "function" and flag() == true
  if type(up) ~= "table" then
    -- The flag may say yes before the errand's answer is read: that is our
    -- flight, begun.
    if aloft and type(a) == "table" and type(a.go) == "table" then lift(obs, a, a.go) end
    return aloft                                    -- else a flight we did not begin (a reload in the air)
  end
  if obs.tick >= up.since and obs.tick - up.since < 4800 and not obs.dead and not obs.ghost then
    if flat(obs.x, obs.y, up.x, up.y) > 3 then up.x, up.y, up.at, up.moved = obs.x, obs.y, obs.tick, true end
    if aloft then
      up.flag, up.moved = true, true
      return true
    end
    if up.flag then up.at = obs.tick - 20 end       -- yes, then no: down now
    if up.moved and obs.tick - up.at < 20 then return true end
    if not up.moved and obs.tick - up.since < NEVER_UP then return true end
  end
  local n = a.known and a.known[up.to]
  if not up.moved then
    -- Granted, and we never left: no second try from here for ten minutes.
    a.grounded, a.plan, a.up = obs.tick + GROUNDED, nil, nil
    memory.travel.x = nil
    wb.log("flight: none for ten minutes: granted to " .. tostring(n and n.name) .. ", and we never left the ground")
    return false
  end
  wb.log(string.format("flight: set down at %.0f %.0f%s%s", obs.x, obs.y,
                       n and string.format(", %.0f yd from %s", flat(obs.x, obs.y, n.x, n.y), tostring(n.name)) or "",
                       type(flag) ~= "function" and "" or up.flag and " (wb.flying read true aloft)" or " (wb.flying never read true)"))
  if type(up.gx) == "number" and type(up.gy) == "number" then
    local goal = { x = up.gx, y = up.gy }
    local to = flown(a, obs.map, goal) or {}
    to[up.to] = true
    a.flown = { map = obs.map, x = goal.x, y = goal.y, to = to }
  end
  a.up = nil
  memory.travel.x = nil          -- the walk is planned anew from here
  M.afresh()                     -- what was refused on foot was refused from over there
  return false
end

-- A flight master refuses the mounted (code 8) and the shapeshifted (code
-- 9): every rider was grounded ten minutes at each try (Thrall, 25 Dec).
-- True when a press was made to get down or out; the flight is asked for on
-- a later tick. The forms by their spells: Cat, Bear, Dire Bear, Travel,
-- Aquatic, Moonkin, Tree of Life, the two Flight Forms, Ghost Wolf.
local FORMS = { [768] = true, [5487] = true, [9634] = true, [783] = true, [1066] = true, [24858] = true,
                [33891] = true, [33943] = true, [40120] = true, [2645] = true }
function M.formed(obs)             -- in a form that wb.cancel_aura takes off
  if not wb.cancel_aura then return false end
  for _, au in ipairs(obs.auras or {}) do if FORMS[au.spell] then return true end end
  return false
end
local function afoot(obs)
  if wb.mounted and wb.dismount and wb.mounted() then wb.dismount() return true end
  if wb.cancel_aura then
    for _, au in ipairs(obs.auras or {}) do
      if FORMS[au.spell] then wb.cancel_aura(au.spell) return true end
    end
  end
  return false
end

M.afoot = afoot                -- for jump.lua: down and out before a teleport too
M.FLY_OVER = FLY_OVER

local function grounded(obs, a, why)
  a.grounded, a.plan, a.heading = obs.tick + GROUNDED, nil, nil
  wb.log("flight: none for ten minutes: " .. why)
end

-- The nodes we know nearest to us and to the goal, kept for a minute a goal,
-- and whether the flight between them is worth it: the walking left with
-- the flight (us to the first node, the far node on to the goal) under half
-- the walk without it, or a minute gained in all (FLY_GAIN). It was a node within 400 yd of us and one within 300
-- yd of the goal: in the first hour 62 flight masters were asked on four
-- groups and nobody flew, for few goals lie that near a flight master (25
-- Dec). A far node the wrong side of the goal fails the same test. Weighed
-- and found wanting is said once a goal.
--
-- Two kinds of node are weighed that no board has shown us yet. Every race
-- begins with its own city's node, so a dwarf can fly to Ironforge from the
-- first master it asks. And a master of our side we never spoke to teaches
-- his node when he is asked: he is walked to when no node we know will do,
-- within FLY_LEARN. Fifty dwarves and gnomes stood in Elwynn and Westfall
-- with a quest finished for Ironforge, and never went to Stormwind's master
-- (25 Dec).
local FLY_LEARN = 2500
local BORN_WITH = { [1] = { 2 }, [3] = { 6 }, [7] = { 6 }, [4] = { 26, 27 }, [11] = { 94 },
                    [2] = { 23 }, [8] = { 23 }, [6] = { 22 }, [5] = { 11 }, [10] = { 82 } }
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
-- Points on the client's list where no flight master stands: scenes and quest
-- flights ("CC Prologue - ...", "Filming"), old doubles, the plague towers. On
-- 25 Dec 83 of the newcomers' flights ended at one of these, nobody there. At Nighthaven
-- (left out by name) a druid is carried by a word to Silva or Bunthen; neither shows a board.
local NO_MASTER = { [1] = true, [3] = true, [9] = true, [15] = true, [36] = true, [84] = true, [85] = true, [86] = true, [87] = true, [168] = true }
local charted = {}            -- map -> the client's own list of its nodes
local function chart(obs)
  local list = charted[obs.map]
  if not list then
    list = wb.taxi_nodes and wb.taxi_nodes(obs.map) or nil
    if type(list) ~= "table" then return {} end
    local real = {}
    for _, n in ipairs(list) do if not NO_MASTER[n.id] and not string.find(tostring(n.name), " - ", 1, true) and not string.find(tostring(n.name), "Nighthaven", 1, true) then real[#real + 1] = n end end
    list = real
    charted[obs.map] = list
  end
  return list
end

-- Artisans and dungeon parties include this file as "world/travel", from a
-- folder where "lifts" alone is not found.
local lift_rule
function lifts()
  if not lift_rule then
    local ok, found = pcall(include, "lifts")
    if not ok or type(found) ~= "table" then found = include("world/lifts") end
    lift_rule = found
  end
  return lift_rule
end
local jump_rule
function M.jumps()                 -- found the same way
  if not jump_rule then
    local ok, found = pcall(include, "jump")
    if not ok or type(found) ~= "table" then found = include("world/jump") end
    found.travel = M
    jump_rule = found
  end
  return jump_rule
end

-- On top of Thunder Bluff, for one its lifts do not carry (a client that shows
-- none): no way down. (Undercity has a way out on foot.)
local function bluff(map, p)
  return map == 1 and p.x > -1550 and p.x < -880 and p.y > -420 and p.y < 420 and (p.z or 999) > 100 and not lifts().ride_them()
end

--
-- And where the way on foot was refused or given up (M.to), nothing is weighed
-- against it: a flight that begins and ends with less walking is taken, the far
-- node well nearer the goal than we are. Caldan and Fendan (42, 43), bound for
-- Eastvale from the Badlands with the gold for their mounts, were told "not
-- worth it, 2433 yd of walking left against 4152" when those 4,152 led over
-- ground of level 56 to 60 and were not taken (25 Dec).
local NO_FOOT, FLY_ANYHOW = 2400, 0.6
local function no_foot(obs, place)
  local list = state().no_foot
  for _, n in ipairs(type(list) == "table" and list or {}) do
    if type(n) == "table" and type(n.x) == "number" and type(n.y) == "number" and type(n.at) == "number" and n.map == obs.map and
       obs.tick >= n.at and obs.tick - n.at < NO_FOOT and flat(n.x, n.y, place.x, place.y) < 40 then return true end
  end
  return false
end
local function plan(obs, a, place)
  local p = a.plan
  if type(p) == "table" and flat(p.x, p.y, place.x, place.y) < 40 and obs.tick >= p.at and obs.tick - p.at < 240 then return p end
  p = { x = place.x, y = place.y, at = obs.tick }
  local to, to_d, from, from_d
  local at = {}                -- id -> node: what we know, and what we were born with
  for id, n in pairs(a.known) do if type(n) == "table" and n.map == obs.map then at[id] = n end end
  for _, id in ipairs(BORN_WITH[obs.race] or {}) do
    if not at[id] then for _, n in ipairs(chart(obs)) do if n.id == id then at[id] = n end end end
  end
  -- Not up there for a place below, nor from there when we stand below: Dunhil,
  -- bound for Bloodhoof Village, was flown from Freewind Post to the bluff over
  -- it, walked along its edge and came away by the hearthstone (25 Dec).
  local up, up_there = bluff(obs.map, obs), bluff(obs.map, place)
  local been = flown(a, obs.map, place) or {}
  for id, n in pairs(at) do
    local d = flat(n.x, n.y, place.x, place.y)
    if not been[id] and (not to or d < to_d) and (up_there or not bluff(obs.map, n)) then to, to_d = id, d end
  end
  a.plan = p
  if not to then return p end
  local nodes = 0
  for _ in pairs(a.known) do nodes = nodes + 1 end
  local function shut(id) return type(a.no_way) == "table" and a.no_way[tostring(id) .. ">" .. tostring(to)] == nodes end
  for id, n in pairs(at) do
    -- (Beyond the tunnel is no walk to a master: Hangor, in Ironforge, was sent
    -- on foot to Stormwind's, and refused the ground under the city, 25 Dec.)
    if id ~= to and (up or not bluff(obs.map, n)) and not M.by_tunnel(obs, n) then
      local d = flat(n.x, n.y, obs.x, obs.y)
      if not from or d < from_d then from, from_d = id, d end
    end
  end
  local left = flat(obs.x, obs.y, place.x, place.y)
  local t = at[to]
  local hard = no_foot(obs, place)
  local function gains(n, d)
    if hard and to_d < FLY_ANYHOW * left and d + to_d < left then return true end
    return (d + to_d) * FLY_SAVES < left or
           (left - d - to_d) / FLY_WALK - flat(n.x, n.y, t.x, t.y) / FLY_AIR - FLY_WAIT > FLY_GAIN
  end
  -- The master we are on our way to for this goal is kept: just outside Ironforge's gate it was Thelsamar's, 2,200 yd
  -- off, and seven yards farther out the city's own, whom Mulmir (23) did not know yet. It turned at the gate once a
  -- minute from 00:21 to 04:32, four more likewise (27 Dec; Rexxar). Let go when not walked to for as long as a plan lasts.
  local h = a.heading
  local held = type(h) == "table" and h.map == obs.map and h.to == to and type(h.seen) == "number" and obs.tick >= h.seen and obs.tick - h.seen < 240 and
               type(h.x) == "number" and type(h.y) == "number" and flat(h.x, h.y, place.x, place.y) < 40 and h.from ~= to and not shut(h.from)
  if held then
    local n = at[h.from]
    for _, c in ipairs(not n and chart(obs) or {}) do if c.id == h.from then n = c end end
    held = n ~= nil and not M.by_tunnel(obs, n)
    if held then at[h.from], from, from_d = n, h.from, flat(n.x, n.y, obs.x, obs.y) end
  end
  if not held and (not from or shut(from) or not gains(at[from], from_d)) then
    local new, new_d
    for _, n in ipairs(chart(obs)) do
      if n[ALLIANCE[obs.race] and "alliance" or "horde"] and not at[n.id] and (up or not bluff(obs.map, n)) and not M.by_tunnel(obs, n) then
        local d = flat(n.x, n.y, obs.x, obs.y)
        if d <= FLY_LEARN and (not new or d < new_d) and gains(n, d) then new, new_d = n, d end
      end
    end
    if new then at[new.id], from, from_d = new, new.id, new_d end
  end
  if not from or shut(from) then return p end
  local why
  local f = at[from]
  if held or gains(f, from_d) then
    -- And worth its fare, where a board has told us it: Zulmir flew the
    -- Bulwark to Tarren Mill three times in half an hour at 730 copper to
    -- walk 700 yd less each time (the residents, 25 Dec).
    local fare = type(a.fares) == "table" and a.fares[tostring(from) .. ">" .. tostring(to)]
    p.saved = left - from_d - to_d
    if type(fare) ~= "number" or (fare <= p.saved * FLY_COPPER and fare * FLY_PURSE <= (obs.money or 0)) then
      p.land = { x = t.x, y = t.y }
      p.from, p.to, p.node = from, to, { map = f.map, x = f.x, y = f.y, z = f.z, name = f.name }
      return p
    end
    -- A fare we know to be over a third of the purse is weighed here too,
    -- before the walk to the master: Elnsyn (20) walked to him four times in
    -- an hour to be told 330 copper was too much for its 224 (aw, 25 Dec).
    if fare > p.saved * FLY_COPPER then why = string.format("%d copper to walk %.0f yd less", fare, p.saved)
    else why = string.format("%d copper, and we carry %d", fare, obs.money or 0) end
  elseif from_d + to_d < left then
    why = string.format("%.0f yd of walking left against %.0f", from_d + to_d, left)
  else
    -- The flight would lengthen the walk (a goal by the node we stand near,
    -- the other node across the map): nothing was weighed, nothing is said.
    -- Half of an hour's twenty lines were these.
    return p
  end
  local said = type(a.weighed) == "table" and a.weighed or {}
  for _, w in ipairs(said) do
    if type(w) == "table" and w.map == obs.map and flat(w.x, w.y, place.x, place.y) < 40 then return p end
  end
  if #said >= 16 then table.remove(said, 1) end
  said[#said + 1] = { map = obs.map, x = place.x, y = place.y }
  a.weighed = said
  wb.log(string.format("flight: not worth it, %s (%s to %s)", why, tostring(f.name), tostring(t.name)))
  return p
end

local function by_air(obs, place)
  if not (wb.taxi_board and wb.taxi_ask) or obs.dead or obs.ghost or (place.map and place.map ~= obs.map) then return false end
  if M.distance(obs, place) <= FLY_OVER then return false end
  local a = air(state())
  if rests(obs, a.grounded) then return false end
  local p = plan(obs, a, place)
  return p.from ~= nil and p.to ~= nil and (type(p.node) == "table" or a.known[p.from] ~= nil), p.land
end

-- Would travel.to bring us there otherwise than over the ground between: by a
-- flight worth it from where we stand, or by the Deeprun tunnel (below), to a
-- place that is itself not over us. The way on foot then says nothing of it.
M.by_air = by_air        -- the flight alone; second, where it sets down
function M.flies(obs, place)
  if by_air(obs, place) then return true end
  return M.by_tunnel(obs, place) ~= nil and not M.hot(obs, obs.map, place.x, place.y)
end

-- Can a place be flown to: do we know a node on our map within 300 yd of
-- it, or nearer it than half our own distance to it (the far half of the
-- test a flight is weighed by)? Which node is near us is not asked: a caller
-- ranking towns from afar (life.lua's next_hub and leave_zone) wants to know
-- whether the town can be reached once we have walked to a flight master. Second, how far from us the
-- nearest other node we know is, nil when there is none: the walk a flight
-- there would begin with.
function M.reaches(obs, place)
  local a = memory.travel and memory.travel.air
  if type(a) ~= "table" or type(a.known) ~= "table" or not place or (place.map and place.map ~= obs.map) then return false end
  local by, by_d = nil, math.max(FLY_NEAR, flat(obs.x, obs.y, place.x, place.y) / FLY_SAVES)
  local been = flown(a, obs.map, place) or {}
  for id, n in pairs(a.known) do
    if not been[id] and type(n) == "table" and n.map == obs.map and (bluff(n.map, place) or not bluff(n.map, n)) then
      local d = flat(n.x, n.y, place.x, place.y)
      if d < by_d then by, by_d = id, d end
    end
  end
  if not by then return false end
  local from
  for id, n in pairs(a.known) do
    if type(n) == "table" and n.map == obs.map and id ~= by then
      local d = flat(n.x, n.y, obs.x, obs.y)
      if not from or d < from then from = d end
    end
  end
  return true, from
end

-- Takes the tick ("going") or leaves it to the walk (nil).
function M.lifts_carry() return lifts().ride_them() end
-- A near place the way on foot ends short of: does a lift lead there?
function M.lift_leads(obs, place) return lifts().leads(obs, place) end

-- By a lift where that is the way or much the shorter one (lifts.lua), else on foot.
local function walk_on(obs, place, within)
  return lifts().to(obs, place, within, walk) or walk(obs, place, within)
end

-- Asked for one goal and bound for another by the time he answers: that flight is let go. Ardhil's hunting ground was
-- asked for at Menethil, the mailbox 58 yd off was the next tick's goal, and up it went to Refuge Pointe "for" the
-- mailbox, and back (26 Dec, 23:12). The same 40 yd as a plan's goal.
local function for_another(job, place)
  return type(job.x) == "number" and type(job.y) == "number" and flat(job.x, job.y, place.x, place.y) >= 40
end

local function flight(obs, place)
  if not wb.taxi_board or not wb.taxi_ask or obs.in_combat or obs.dead or obs.ghost then return nil end
  if place.map and place.map ~= obs.map then return nil end
  local s = state()
  -- Nothing learned, nobody to ask, and no way so long that we would seek one.
  if not s.air and not master(obs) and (M.distance(obs, place) <= FLY_OVER or #chart(obs) == 0) then return nil end
  local a = air(s)

  if a.flown and (type(a.flown) ~= "table" or a.flown.map ~= obs.map or flown(a, obs.map, obs)) then a.flown = nil end   -- there, or on another map
  if a.ask then
    local ask = a.ask
    local how = answer(obs, ask, "taxi_ask")
    if not how then return "going" end
    a.ask = nil
    local board = how == "done" and wb.taxi_board() or nil
    if type(board) ~= "table" or type(board.nodes) ~= "table" then
      a.asked[ask.guid] = obs.tick + GROUNDED
      if ask.fly then grounded(obs, a, "the flight master did not answer") end
      return nil
    end
    local count, fare, legs = 0, nil, nil
    for _, n in ipairs(board.nodes) do
      a.known[n.id] = { map = n.map, x = n.x, y = n.y, z = n.z, name = n.name }
      count = count + 1
      if n.id == ask.fly then fare, legs = n.cost or 0, n.legs end
      -- Every fare he shows is remembered: the next flight from here is
      -- weighed before we walk to him.
      if n.legs and n.legs >= 1 and type(n.cost) == "number" then
        if type(a.fares) ~= "table" then a.fares = {} end
        a.fares[tostring(board.here) .. ">" .. tostring(n.id)] = n.cost
      end
    end
    keep_air(a)
    if a.asked[ask.guid] ~= true then
      a.asked[ask.guid], a.plan = true, nil
      local here = a.known[board.here]
      wb.log(string.format("flight: asked at %s, %d places known", tostring(here and here.name or board.here), count))
    end
    if not ask.fly or for_another(ask, place) then return nil end
    local to = a.known[ask.fly]
    if not legs or legs < 1 then
      -- No way from this node to that one over what we know: remembered
      -- until we learn another node, and other flights are not held up for
      -- it. Elnnus walked back to Darkshire's master every ten minutes to
      -- be told again there is no way to Ironforge (25 Dec).
      if type(a.no_way) ~= "table" then a.no_way = {} end
      a.no_way[tostring(board.here) .. ">" .. tostring(ask.fly)] = count
      a.plan = nil
      wb.log(string.format("flight: no way over the %d places we know from %s to %s", count,
                           tostring(a.known[board.here] and a.known[board.here].name or board.here), tostring(to and to.name)))
      return nil
    end
    if type(ask.saved) == "number" and fare > ask.saved * FLY_COPPER then
      a.plan = nil                 -- weighed anew with the fare known, and said there
      return nil
    end
    if fare * FLY_PURSE > (obs.money or 0) then
      grounded(obs, a, string.format("%d copper to %s, and we carry %d", fare, tostring(to and to.name), obs.money or 0))
      return nil
    end
    a.board = { guid = ask.guid, to = ask.fly, at = obs.tick, fare = fare, x = place.x, y = place.y }
  end

  -- He will take us: down from the saddle and out of a form first, a press
  -- a tick, then the flight. Twenty presses for that and no more. What is
  -- counted is presses, not time: something else (a rest, an errand, a
  -- trade) may take the ticks between his answer and the flight, and two
  -- mages were grounded as "still mounted" for that (Gorzin, Zagzin, 25
  -- Dec). Left alone for two seconds, his answer is let go without a word
  -- and the way is weighed anew: we may be bound elsewhere by then.
  if a.board then
    local b = a.board
    local last = b.last or b.at
    if obs.tick < last or obs.tick - last > 8 then a.board, a.plan = nil, nil
    elseif for_another(b, place) then a.board = nil end
  end
  if a.board then
    local b = a.board
    b.last = obs.tick
    if (b.presses or 0) >= 20 then
      a.board = nil
      grounded(obs, a, "still mounted or in a form after twenty presses")
      return nil
    end
    if afoot(obs) then b.presses = (b.presses or 0) + 1 return "going" end
    local e = obs.errands and obs.errands[1]
    if e and e.stage == "sent" and e.age < 6 then return "going" end
    a.board = nil
    wb.taxi(b.guid, b.to)
    a.go = { guid = b.guid, to = b.to, at = obs.tick, before = e and e.id, fare = b.fare, x = place.x, y = place.y,
             bound = string.format("; for %.0f %.0f, asked by (%s)", place.x, place.y, asker()) }
    return "going"
  end

  if a.go then
    local go = a.go
    local how, e = answer(obs, go, "taxi_go")
    if not how then return "going" end
    a.go = nil
    if how ~= "done" then
      grounded(obs, a, "refused" .. (e and e.code and string.format(" (code %d)", e.code) or ""))
      return nil
    end
    lift(obs, a, go)
    return "going"
  end

  -- A walk long enough, and a place we know at each end of it.
  local m = master(obs)
  if not rests(obs, a.grounded) and M.distance(obs, place) > FLY_OVER then
    local p = plan(obs, a, place)
    local from = p.from and p.to and (type(p.node) == "table" and p.node or a.known[p.from])
    if from then
      a.heading = { map = obs.map, x = place.x, y = place.y, from = p.from, to = p.to, seen = obs.tick }
      m = master(obs, true)
      local his = m and flat(m.x, m.y, from.x, from.y) < 80 and m or nil
      if not his and flat(obs.x, obs.y, from.x, from.y) < 15 then
        grounded(obs, a, "no flight master at " .. tostring(from.name))
        return nil
      end
      local how = walk_on(obs, his and { map = obs.map, x = his.x, y = his.y, z = his.z } or
                            { map = from.map, x = from.x, y = from.y, z = from.z }, his and 4 or 10)
      -- The plan goes by straight lines; a lift's way is measured. No farther on foot to him than to the goal itself: Zagdan
      -- (62), up the Great Lift on its way to Orgrimmar, 6,649 yd off, went down again for Marshal's Refuge, 1,603 yd off in a
      -- line and 8,800 to walk (1 Jan 2027, 09:24). Where no way on foot leads to the goal nothing is weighed against it.
      local round = how == "going" and not no_foot(obs, place) and lifts().chosen(from)
      if round and round >= M.distance(obs, place) then
        lifts().leave()
        grounded(obs, a, string.format("%.0f yd to walk to %s, and the goal is %.0f yd off", round, tostring(from.name), M.distance(obs, place)))
        return nil
      end
      if how == "going" then return "going" end
      if how ~= "there" then grounded(obs, a, "no way to " .. tostring(from.name) .. ": " .. tostring(how)) return nil end
      if his then
        local e = obs.errands and obs.errands[1]
        if e and e.stage == "sent" and e.age < 6 then return "going" end
        wb.taxi_ask(his.guid)
        a.ask = { guid = his.guid, at = obs.tick, fly = p.to, saved = p.saved, before = e and e.id, x = place.x, y = place.y }
      end
      return "going"
    end
  end

  -- A flight master we pass, not asked yet. The walk to him is held once
  -- begun: from 6371 550 in Auberdine he is 30 yd off and the way to him
  -- starts away from him, so one step took us out of reach, the walk to our
  -- own goal back into it, 230 routes each in two minutes (eighteen of the
  -- newcomers, 25 Dec). Not there in a minute, or led farther off than
  -- PASS_WITHIN: he rests ten minutes.
  local p = type(a.passing) == "table" and a.passing or nil
  if p and not (m and p.guid == m.guid and obs.tick >= p.seen and obs.tick - p.seen < 40) then p, a.passing = nil, nil end
  if p and (m.distance > PASS_WITHIN or obs.tick - p.at >= PASS_FOR) then
    if a.asked[m.guid] ~= true then a.asked[m.guid] = obs.tick + GROUNDED end
    p, a.passing = nil, nil
  end
  if m and (p or (m.distance or 1e9) <= ASK_WITHIN) and a.asked[m.guid] ~= true and not rests(obs, a.asked[m.guid]) then
    if not p then p = { guid = m.guid, at = obs.tick } a.passing = p end
    p.seen = obs.tick
    local how = walk(obs, { map = obs.map, x = m.x, y = m.y, z = m.z }, 4)
    if how == "going" then return "going" end
    if how ~= "there" then a.asked[m.guid] = obs.tick + GROUNDED return nil end
    local e = obs.errands and obs.errands[1]
    if e and e.stage == "sent" and e.age < 6 then return "going" end
    wb.taxi_ask(m.guid)
    a.ask = { guid = m.guid, at = obs.tick, before = e and e.id }
    return "going"
  end
  return nil
end

-- Gaps in the walking map: a place whose floor is there and whose way is cut,
-- so that no plan leads in or out. `out` and `into` lie a few yards either
-- side of the cut; between them we go straight (wb.step: 25 yd at most, and
-- refused through a wall). Nothing enters this table that one of ours has not
-- walked both ways: `walked` says who and when.
-- The keep of Stormwind: a seam on the stairs at -8469 416. Milton Sheaf
-- (quest 343) stands behind it, and from the city the planner led 2,280 yd to
-- the spot 62 yd under him, again and again (52 newcomers held it, 25 Dec).
-- A portal is such a gap too: `enter` and `leave` are walked into, and the
-- server sets us down at `into` and at `out`. The mage tower of Stormwind:
-- Jennea Cannon (quests 1860 and 1919) stands in the sanctum below it, and
-- every way by the map ended 30 yd over her.
-- Water too: `dive` are the bends between the ends, swum straight from one to
-- the next, in that order on the way in. `reach`: what lies behind it lies
-- within this of its inner end, where GAP_REACH is too short. Only a dungeon's
-- five is led through water (gaps.lua): what lies behind is no place for one alone.
local GAPS = {
  { name = "the stairs of Stormwind Keep", map = 0,
    out = { x = -8472, y = 416, z = 112.2 }, into = { x = -8465, y = 419.2, z = 113.8 },
    walked = "Elnzin, 25 Dec 2026, in 12:51:12 and out 12:52:16" },
  { name = "the portal of Stormwind's mage tower", map = 0,
    enter = { x = -9017.1, y = 877, z = 148.6 }, into = { x = -9018.6, y = 887.7, z = 29.6 },
    leave = { x = -9020.4, y = 889.1, z = 29.6 }, out = { x = -9015.8, y = 874.9, z = 148.6 },
    walked = "Elnzin, 25 Dec 2026, in 12:59:38 and out 13:00:00" },
  -- The stairs in the tower of the Temple of Atal'Hakkar go down into water, at -41.4; at their foot a flooded passage
  -- leads under the wall into the hall, and from there the map has a whole way to the portal (-10175 -3995, 258 yd from
  -- the inner end as the crow flies). The bends by the building's own walls: each leg clear both ways, 0.7 yd to every side.
  { name = "the flooded stairs of the Temple of Atal'Hakkar", map = 0, reach = 270,
    -- (Not -10405 -3835: a ledge of the building lies over the water there, at -39. Ragdan stood on it, 1 Jan 2027 10:03:45:
    -- "a wall is in the way". From here the first bend is clear from every height from -39 down, a yard and a half round about.)
    out = { x = -10408.5, y = -3833.6, z = -41.1 }, into = { x = -10375, y = -3840, z = -41.1 },
    dive = { { x = -10400, y = -3837, z = -47 }, { x = -10382, y = -3840, z = -47 } },
    walked = "Ragdan's five, 1 Jan 2027, in 10:19:20 to 10:20:52 and out 12:35:58 to 12:40:31" },
}
M.gaps = GAPS   -- for dev/brain-checks/gaps.lua
local GAP_REACH = 150         -- yards: what lies behind a gap lies within this of it
local SIDE_FOR = 240          -- ticks: which side a place is on is believed this long
local SIDE_WAIT = 40          -- ticks: the planner's answer is waited for so long
local STEP_FOR = 40           -- ticks: a crossing not done by then has failed
local PORTAL_FOR = 20         -- ticks: stood in a portal so long and still here: it does not carry us

-- Behind the gap: a whole way from its inner end. true, false, or nil while
-- the planner works. `from_us`: asked for where we stand, else for `p`.
local function behind(obs, s, gap, p, from_us)
  if flat(p.x, p.y, gap.into.x, gap.into.y) > (gap.reach or GAP_REACH) then return false end
  if not from_us and not p.z then return false end          -- no height: not to be told apart from the street below
  local key = from_us and "side_us" or "side_goal"
  local m = type(s[key]) == "table" and s[key] or nil
  if m and (m.gap ~= gap.name or obs.tick < m.at or (not from_us and flat(m.x, m.y, p.x, p.y) > 3)) then m = nil end
  -- Swept through a dive behind another: as far from where we asked as its two ends lie apart, asked again. (Ragdan's four,
  -- 1 Jan 2027 10:19:41: in the hall behind their leader, still "outside", and back through the water to begin anew.)
  if m and from_us and gap.dive and type(m.x) == "number" and type(m.y) == "number" and flat(m.x, m.y, p.x, p.y) >= flat(gap.out.x, gap.out.y, gap.into.x, gap.into.y) then m = nil end
  if m and m.inside ~= nil and obs.tick - m.at < SIDE_FOR then return m.inside end
  if not m or m.inside ~= nil then
    m = { gap = gap.name, x = p.x, y = p.y, at = obs.tick }
    s[key] = m
  end
  local route, why
  if from_us then route, why = wb.path(gap.into.x, gap.into.y, gap.into.z)
  else route, why = wb.path_from(gap.into.x, gap.into.y, gap.into.z, p.x, p.y, p.z) end
  if not route and why and string.find(why, "planning", 1, true) and obs.tick - m.at < SIDE_WAIT then return nil end
  m.inside, m.at = (route and not route.partial) and true or false, obs.tick
  return m.inside
end

-- The gap between us and `place`, and whether we go in or out; false when
-- there is none; nil while the planner works.
function M.gap_to(obs, place, five)      -- five: a dungeon's, and through water too
  if not (wb.step and wb.path and wb.path_from) or obs.ghost and not five or (place.map and place.map ~= obs.map) then return false end
  local s = state()
  for _, gap in ipairs(GAPS) do
    local rest = type(s.gap_rest) == "table" and s.gap_rest[gap.name]
    if gap.map == obs.map and (five or not gap.dive) and not (type(rest) == "number" and obs.tick < rest and obs.tick >= rest - 2400) then
      local there = behind(obs, s, gap, place)
      if there == nil then return nil end
      local here = behind(obs, s, gap, obs, true)
      if here == nil then return nil end
      if there ~= here then return gap, there end
    end
  end
  return false
end

local function rest_gap(obs, s, gap, why)
  s.crossing, s.side_us, s.portal = nil, nil, nil
  s.gap_rest = type(s.gap_rest) == "table" and s.gap_rest or {}
  s.gap_rest[gap.name] = obs.tick + 2400
  wb.log(why)
end

-- Through a portal: the server moves us in the middle of the walk to it, so
-- where we are set down is what says that we are through.
local function through_portal(obs, s, gap, inward)
  local to = inward and gap.into or gap.out
  if flat(obs.x, obs.y, to.x, to.y) < 8 and math.abs(obs.z - to.z) < 8 then
    s.side_us = { gap = gap.name, x = obs.x, y = obs.y, at = obs.tick, inside = inward }
    s.x, s.portal = nil, nil
    wb.log("through " .. gap.name)
    return nil
  end
  local from = inward and gap.enter or gap.leave
  local how = walk(obs, { map = gap.map, x = from.x, y = from.y, z = from.z }, 1.5)
  if how ~= "there" then s.portal = nil return how end
  if type(s.portal) ~= "number" or obs.tick < s.portal then s.portal = obs.tick end
  if obs.tick - s.portal < PORTAL_FOR then return "going" end
  rest_gap(obs, s, gap, gap.name .. " does not carry us: rested ten minutes")
  return nil
end

-- Over a gap that lies between us and the place: to its near end by the map,
-- straight across, and the way is planned anew from there. nil: no such gap.
local function across(obs, place, within)
  local s = state()
  local c = type(s.crossing) == "table" and s.crossing or nil
  if c and (obs.tick < c.seen or obs.tick - c.seen > 8) then c, s.crossing, s.side_us = nil, nil, nil end
  if c then
    c.seen = obs.tick
    if flat(obs.x, obs.y, c.x, c.y) <= 2 then
      s.crossing = nil
      s.side_us = { gap = c.gap, x = obs.x, y = obs.y, at = obs.tick, inside = c.inside }
      s.x = nil
      wb.log("over the gap: " .. c.gap)
      return nil
    end
    if obs.tick - c.at < STEP_FOR then return "going" end
    s.crossing, s.side_us = nil, nil
    s.gap_rest = type(s.gap_rest) == "table" and s.gap_rest or {}
    s.gap_rest[c.gap] = obs.tick + 2400
    wb.log("not over the gap in ten seconds: " .. c.gap .. ", rested ten minutes")
    return nil
  end
  if M.distance(obs, place) <= (within or 5) and (not place.z or math.abs(place.z - obs.z) < 12) then return nil end
  local gap, inward = M.gap_to(obs, place)
  if gap == nil then return "going" end
  if not gap then return nil end
  if gap.enter then return through_portal(obs, s, gap, inward) end
  local from, to = inward and gap.out or gap.into, inward and gap.into or gap.out
  if flat(obs.x, obs.y, from.x, from.y) > 1.5 or math.abs(obs.z - from.z) > 4 then
    local how = walk(obs, { map = gap.map, x = from.x, y = from.y, z = from.z }, 1.5)
    if how ~= "there" then return how end
  end
  local ok, why = wb.step(to.x, to.y, to.z)
  if ok then
    s.crossing = { gap = gap.name, x = to.x, y = to.y, inside = inward, at = obs.tick, seen = obs.tick }
    return "going"
  end
  if not_yet(why) then return "going" end
  s.gap_rest = type(s.gap_rest) == "table" and s.gap_rest or {}
  s.gap_rest[gap.name] = obs.tick + 2400
  wb.log("no step over the gap: " .. gap.name .. ": " .. tostring(why))
  return nil
end

-- ---------------------------------------------------------------- the Deeprun tunnel

-- Between Stormwind and Ironforge on foot, by the tunnel of the Deeprun Tram
-- (map 369): the cars cannot be boarded, the walk beside them is 2,570 yd,
-- six minutes. The doors are area triggers. `door` is where one goes in, on
-- map 0; `stop` the way out at that end, on map 369.
-- Only where the entry policy says so (M.tunnels): it must hand every tick
-- on map 369 to M.tunnel, for no other file knows that map.
local ENDS = {
  south = { name = "Stormwind", door = { map = 0, x = -8346, y = 516, z = 91.8 }, stop = { map = TUNNEL, x = 78, y = 2490.9, z = -4.2 } },
  north = { name = "Ironforge", door = { map = 0, x = -4840.3, y = -1330.5, z = 501.9 }, gate = { map = 0, x = -5030, y = -830, z = 495 }, stop = { map = TUNNEL, x = 76, y = 10.5, z = -4.2 } },
}
M.tunnel_ends = ENDS          -- for dev/brain-checks/tunnel.lua
local OTHER = { south = "north", north = "south" }
-- From further off than this the city's gate is walked to first: from Thelsamar
-- (1,700 yd) and the Badlands the planner ends its way to the door 200 yd short,
-- on the mountain over it; to the gate it is whole, and from 1,500 yd so is the door's.
local GATE_FROM = 1400
-- Where the tunnel's floor bends, y and z, along x 0 (from the navigation
-- data, every ten yards). Walked from bend to bend: over the deep slopes lies a
-- second walkable layer, 35 yd up, and the straight way from end to end runs
-- nearer that than the floor. Six of the first 158 newcomers came to stand on
-- it (0 1379 -100 and 0 1122 -100), with no way on but the hearthstone (25 Dec).
local BENDS = { { 60, -13.8 }, { 200, -13.8 }, { 340, -54.2 }, { 580, -54.3 }, { 710, -94.2 }, { 950, -94.7 }, { 1090, -135.4 },
                { 1410, -135.3 }, { 1550, -94.7 }, { 1790, -94.3 }, { 1920, -54.6 }, { 2160, -54.1 }, { 2300, -13.7 }, { 2440, -13.8 } }
M.tunnel_bends = BENDS        -- for dev/brain-checks/tunnel.lua
local function next_bend(obs, out)
  local from, to, by = 1, #BENDS, 1
  if out == "north" then from, to, by = #BENDS, 1, -1 end
  for i = from, to, by do
    if (BENDS[i][1] - obs.y) * by > 8 then return { map = TUNNEL, x = 0, y = BENDS[i][1], z = BENDS[i][2] } end
  end
end

-- Which side of the mountains: Dun Morogh, Loch Modan, the Badlands and all
-- north of them, or Stormwind, Elwynn, Redridge and all south. nil between (the
-- Searing Gorge, the Burning Steppes): those are walked to. The Badlands open on
-- Loch Modan: from five points there a whole way to Thelsamar (Fendan's riding
-- trip was given up at -6877 -2938, 25 Dec).
local function side_of(x, y)
  if x > -6600 or (x > -7300 and y < -2200) then return "north" end
  if x < -8500 or (x < -7900 and y > -600) or (x < -7200 and y > 300) then return "south" end
end

-- The end to go in at for that place; nil when the tunnel does not lead there.
function M.by_tunnel(obs, place)
  if not M.tunnels or obs.map ~= 0 or obs.dead or obs.ghost or (place.map and place.map ~= 0) then return nil end
  local here, there = side_of(obs.x, obs.y), side_of(place.x, place.y)
  if here and there and here ~= there then return here end
end

-- To the door, when the tunnel leads there and no flight does. nil: not our way.
local function to_tunnel(obs, place)
  local into = M.by_tunnel(obs, place)
  if not into then return nil end
  local s = state()
  local t = type(s.tunnel) == "table" and s.tunnel or nil
  if not t or t.into ~= into or flat(t.x, t.y, place.x, place.y) > 40 or obs.tick < t.at or obs.tick - t.at >= 240 then
    t = { into = into, x = place.x, y = place.y, at = obs.tick, air = by_air(obs, place), stood = t and t.stood }
    s.tunnel = t
  end
  -- A flight that came to nothing leaves us the tunnel, not the road round.
  if t.air and rests(obs, air(s).grounded) then t.air = false end
  if t.air then return nil end
  local rest = s.tunnel_rest
  if type(rest) == "number" and obs.tick < rest and obs.tick >= rest - 2400 then return "stuck" end
  local door = ENDS[into].door
  local gate = flat(obs.x, obs.y, door.x, door.y) > GATE_FROM and ENDS[into].gate
  local how = flight(obs, door) or across(obs, door, 1.5) or walk(obs, gate or door, gate and 5 or 1.5)
  if how ~= "there" then t.stood = nil return how end
  if type(t.stood) ~= "number" or obs.tick < t.stood then t.stood = obs.tick end
  if obs.tick - t.stood < PORTAL_FOR then return "going" end
  s.tunnel, s.tunnel_rest = nil, obs.tick + 2400
  wb.log("the tunnel's door at " .. ENDS[into].name .. " does not carry us: rested ten minutes")
  return "stuck"
end

-- In the tunnel: on to the other end, whatever we came for. True while the
-- tick is ours. Where we came in says which end; it is kept, for a fight or a
-- reload in the middle.
function M.tunnel(obs)
  local s = state()
  local t = type(s.in_tunnel) == "table" and s.in_tunnel or nil
  if obs.map ~= TUNNEL then
    if t then
      local e = ENDS[t.out]
      if e and obs.map == 0 and flat(obs.x, obs.y, e.door.x, e.door.y) < 100 then
        wb.log(string.format("through the Deeprun tunnel to %s in %.0f s", e.name, (obs.tick - t.at) / 4))
      else                                   -- by the hearthstone, or after a death: not tried again at once
        s.tunnel_rest = obs.tick + 2400
        wb.log("out of the Deeprun tunnel, but not at " .. (e and e.name or "?") .. ": rested ten minutes")
      end
      s.in_tunnel, s.tunnel, s.x = nil, nil, nil
    end
    return false
  end
  if obs.dead or obs.ghost or obs.in_combat then return false end
  if not t or not ENDS[t.out] or obs.tick < t.at then
    local north = flat(obs.x, obs.y, ENDS.north.stop.x, ENDS.north.stop.y) < flat(obs.x, obs.y, ENDS.south.stop.x, ENDS.south.stop.y)
    t = { out = OTHER[north and "north" or "south"], at = obs.tick }
    s.in_tunnel, s.x = t, nil
    wb.log("in the Deeprun tunnel: on foot to " .. ENDS[t.out].name)
  end
  if t.wait and obs.tick < t.wait and obs.tick >= t.wait - 240 then return true end
  t.wait = nil
  local stop = ENDS[t.out].stop
  local bend = not t.back and next_bend(obs, t.out)
  if bend then
    if walk(obs, bend, 4) ~= "stuck" then t.stood = nil return true end
    t.stood, t.tries = nil, (t.tries or 0) + 1
    wb.log(string.format("not on through the tunnel to %s, at %.0f %.0f %.0f, try %d", ENDS[t.out].name, obs.x, obs.y, obs.z, t.tries))
    if t.tries >= 3 and M.home(obs, "no way on in the Deeprun tunnel") then t.tries = 0 return true end
    t.wait = obs.tick + 120
    return true
  end
  local how = walk(obs, t.back and { map = TUNNEL, x = stop.x - 25, y = stop.y, z = stop.z } or stop, 1.5)
  if how == "going" then t.stood = nil return true end
  if how == "there" and t.back then t.back = nil return true end
  if how == "there" then
    t.stood = t.stood or obs.tick
    if obs.tick - t.stood < PORTAL_FOR then return true end
    t.back = true              -- out of the trigger and into it again
  end
  t.stood, t.tries = nil, (t.tries or 0) + 1
  wb.log(string.format("not out of the tunnel at %s (%s), try %d", ENDS[t.out].name, how, t.tries))
  if t.tries >= 3 and M.home(obs, "no way out of the Deeprun tunnel") then t.tries = 0 return true end
  if how == "stuck" then t.wait = obs.tick + 120 end
  return true
end

local function s_lift(place)
  local l = memory.travel and memory.travel.lifts
  local r = type(l) == "table" and l.ride
  return type(r) == "table" and r.x and flat(r.x, r.y, place.x, place.y) <= 40
end

-- The way by Silverpine (judge): to the Sepulcher first. nil: not on it, or there.
local function round_west(obs, place)
  local s = state()
  local w = s.west
  if w == nil or obs.dead or obs.ghost then return nil end
  if type(w) ~= "table" or type(w.gx) ~= "number" or type(w.gy) ~= "number" or obs.map ~= 0 or obs.x < WEST.x - WEST_NEAR or obs.y < -800 then
    s.west = nil                                       -- carried off, or past it
    return nil
  end
  if (place.map and place.map ~= 0) or flat(w.gx, w.gy, place.x, place.y) > 40 then return nil end      -- another goal in between
  local how = flat(obs.x, obs.y, WEST.x, WEST.y) <= WEST_NEAR and "there" or walk(obs, WEST, WEST_NEAR)
  if how == "going" then return how end
  s.west = nil
  wb.log(how == "there" and "at the Sepulcher: on to the south" or "no way to the Sepulcher")
  return how == "stuck" and how or nil
end

local function onward(obs, place, within)
  if M.flying(obs) then return "going" end
  local jump = M.jumps()
  if jump.busy() or not M.homing(obs) then
    local how = jump.to(obs, place)
    if how then return how end
  end
  if not M.homing(obs) then
    local way = s_lift(place) and lifts().to(obs, place, within, walk)      -- a lift chosen for this goal: held to
    if way then return way end
    local how = M.by_portal(obs, place) or to_tunnel(obs, place) or flight(obs, place) or round_west(obs, place) or lifts().to(obs, place, within, walk) or across(obs, place, within)
    if how then return how end
  end
  local how = walk(obs, place, within)
  if how == "stuck" and not obs.dead and not obs.ghost and not yields(obs, state(), place) and M.jumps().back(obs, place) then return "going" end
  if how ~= "stuck" or obs.dead or obs.ghost or obs.in_combat or (place.map and place.map ~= obs.map) or
     M.distance(obs, place) <= FLY_OVER or no_foot(obs, place) then return how end
  -- No way on foot: then by air, if there is one, though it was not worth it before (plan).
  local s = state()
  local list = {}
  for _, n in ipairs(type(s.no_foot) == "table" and s.no_foot or {}) do
    if type(n) == "table" and type(n.at) == "number" and obs.tick >= n.at and obs.tick - n.at < NO_FOOT and #list < 7 then list[#list + 1] = n end
  end
  list[#list + 1] = { map = obs.map, x = place.x, y = place.y, at = obs.tick }
  s.no_foot = list
  if type(s.air) == "table" then s.air.plan = nil end
  return flight(obs, place) or how
end
function M.to(obs, place, within)
  local how = onward(obs, place, within)
  local a = how == "there" and memory.travel and memory.travel.air
  if type(a) == "table" and flown(a, obs.map, place) then a.flown = nil end     -- been there, as near as was asked
  return how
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

-- Moonglade lies as far north: Fonmir (23), set down there by the teleport, was sent to Darnassus's
-- portal and had no flight after it (26 Dec, 18:01). Of the published spawns north of 8000 the
-- island's begin at y 226, and Moonglade's side ends at -1152.
function M.island(p) return p.map == 1 and p.x > 8000 and (p.y or 0) > -500 end
local function rut_theran(obs) return obs.map == 1 and obs.x > 8300 and obs.x < 9100 and obs.z < 120 end

-- Between Rut'theran at the foot of Teldrassil and the land on top there is no
-- way but Darnassus's portal. Down was ridden on 22 December; up walked by
-- Elnmir on 25 December: into trigger 542 at 15:29:35, set down at 9945 2617
-- 1316. The flight from Auberdine lands at the foot, so with this Darnassus
-- is reached from the mainland. nil: not our way.
local PORTAL_UP = { map = 1, x = 8799.4, y = 969.8, z = 30.2 }
local function at_foot(p)
  if p.z then return p.x > 8300 and p.x < 9100 and p.z < 120 end
  return flat(p.x, p.y, DOCK.x, DOCK.y) < 400          -- no height: about the village only
end
function M.by_portal(obs, place)
  if not M.island(obs) or obs.dead or obs.ghost or (place.map and place.map ~= 1) or not M.island({ map = 1, x = place.x, y = place.y }) then return nil end
  local s, foot = state(), rut_theran(obs)
  if foot == at_foot(place) then s.gate = nil return nil end
  local rest = s.gate_rest
  if type(rest) == "number" and obs.tick < rest and obs.tick >= rest - 2400 then return "stuck" end
  local how = walk(obs, foot and PORTAL_UP or PORTAL, 1.5)
  if how ~= "there" then s.gate = nil return how end
  if type(s.gate) ~= "number" or obs.tick < s.gate then s.gate = obs.tick end
  if obs.tick - s.gate < PORTAL_FOR then return "going" end
  s.gate, s.gate_rest = nil, obs.tick + 2400
  wb.log("Darnassus's portal does not carry us: rested ten minutes")
  return "stuck"
end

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
