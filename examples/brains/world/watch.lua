-- The watch (world/watch.lua): a few of a town's own stand watch at its inn door
-- and on the road toward the enemy, answer calls for help first (rally.lua),
-- and fight enemy players who come near. Joel: "PVP is a good skill to defend
-- your artisans and everyone else".
--
--   local watch = include("watch")
--   if watch.step(obs, inn, rally) then return end   -- true while this one is on watch
--
-- Who: 20-minute shifts on the machine's clock (obs.time, the same for every
-- process). Each shift every character of the town ranks the town's roster
-- (rally.roster: name, town, keen) by a hash of name and shift, the keen
-- (soldiers and duelists) ahead; the first QUOTA[town] are on watch. Everyone
-- ranks the same roster, so no messages are needed; nobody stands all night.
--
-- Where: by rank, the inn door (15 yd from the innkeeper toward the enemy), the
-- road (60 yd), the road a little aside. After five quiet minutes at a post a
-- watcher walks the roads within 150 yd of the inn, a turn every two minutes.
--
-- Log: "watch: on at <inn>, post <n>" and "watch: off at <inn>, <m> min, answered <k>".
-- State is in memory.watch.
local M = {}

local combat = include("combat")
local travel = include("travel")

local SHIFT = 1200              -- seconds a shift lasts
local QUIET = 1200              -- ticks at a post with nothing before walking the roads (5 min)
local TURN = 480                -- ticks between patrol points (2 min)
local HEARD = 75                -- seconds a "watch here" counts
local STANDBY = 3               -- ranks after the quota that may step up for an empty post
local NEAR = 30                 -- yards: an enemy player this near a watcher is fought
M.QUOTA = { ["Innkeeper Shay"] = 3, ["Innkeeper Anderson"] = 2 }               -- Tarren Mill, Southshore
M.OWNER = { ["Innkeeper Shay"] = "horde", ["Innkeeper Anderson"] = "alliance" }   -- A watch only at our own side's inn
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
M.ENEMY = { ["Innkeeper Shay"] = { name = "Innkeeper Anderson", x = -857, y = -571 },
            ["Innkeeper Anderson"] = { name = "Innkeeper Shay", x = -6, y = -942 } }

local last                      -- The latest observation, for messages between ticks.

local function store()
  memory.watch = memory.watch or {}
  return memory.watch
end

-- A hash in [0, 1) that mixes every character (Park-Miller steps; exact in doubles).
local function hash(text)
  local h = 1
  for i = 1, #text do h = ((h + string.byte(text, i)) * 48271) % 2147483647 end
  for _ = 1, 3 do h = (h * 48271) % 2147483647 end
  return h / 2147483647
end

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The town's roster in rank order for a shift. Kept while the roster (the same table, of the
-- same length: rally.roster), the town and the shift are: hashing sixty names twice a tick
-- was 11% of a resident's Lua time (Rexxar's profile, 25 Dec). Read it, do not write to it.
local kept = {}
function M.order(roster, town, shift)
  if kept.of == roster and kept.n == #roster and kept.town == town and kept.shift == shift then return kept.list end
  local list = {}
  for _, r in ipairs(roster) do
    if r.town == town then list[#list + 1] = { name = r.name, key = hash(r.name .. ":" .. shift) * (r.keen and 0.5 or 1) } end
  end
  table.sort(list, function(a, b) if a.key ~= b.key then return a.key < b.key end return a.name < b.name end)
  kept = { of = roster, n = #roster, town = town, shift = shift, list = list }
  return list
end

-- This character's rank in its town's roster for a shift (1 = first), or nil if it is not listed.
function M.rank(roster, me, town, shift)
  for i, r in ipairs(M.order(roster, town, shift)) do if r.name == me then return i end end
end

-- A post: rank 1 the door, 2 the road, 3 the road aside; patrol points round the inn.
local function post(inn, rank, angle_off, yards)
  local e = M.ENEMY[inn.name]
  local a = e and math.atan2(e.y - inn.y, e.x - inn.x) or 0
  a = a + (angle_off or 0)
  return { map = inn.map, x = inn.x + math.cos(a) * yards, y = inn.y + math.sin(a) * yards, z = inn.z }
end
local POSTS = { { 0, 15 }, { 0, 60 }, { 0.5, 60 } }
local PATROL = { { 0, 120 }, { 0.9, 100 }, { -0.9, 100 }, { 0, 40 } }

function M.step(obs, inn, rally)
  local s = store()
  local town = inn and inn.name
  local quota = town and M.QUOTA[town] or 0
  local mine = ALLIANCE[obs.race] and "alliance" or "horde"
  if town and M.OWNER[town] and M.OWNER[town] ~= mine then quota = 0 end   -- Our home is the enemy's town: no watch there.
  local shift = math.floor((obs.time or 0) / SHIFT)
  local roster = quota > 0 and rally and rally.roster(obs)
  local rank = roster and M.rank(roster, string.lower(wb.name or ""), town, shift) or nil
  -- A post left empty: whoever is on watch tells the next few in rank every 30 s
  -- ("watch here <shift> <rank>", from M.tell on every tick, eating or fighting);
  -- one of those next few steps up when fewer than the quota ahead of it have
  -- been heard from in the last 75 s (a watcher in a battleground, or dead, says
  -- nothing), but not in a shift's first 75 s. A stand-in steps down only after
  -- a full minute with every place ahead of it heard from.
  s.heard = s.heard or {}
  last = obs
  local stepped, ahead = false, 0
  if rank and rank > quota and rank <= quota + STANDBY and (obs.time or 0) - shift * SHIFT >= 75 then
    for r, h in pairs(s.heard) do
      if r < rank and h.shift == shift and obs.time - h.at <= HEARD then ahead = ahead + 1 end
    end
    local standing = s.on and s.on.shift == shift and s.on.rank == rank
    if ahead < quota then
      stepped, s.full_since = true, nil
    elseif standing then
      s.full_since = s.full_since or obs.time
      stepped = obs.time - s.full_since < 60
    end
  end
  local on = rank and (rank <= quota or stepped)
  -- Only those at hand begin a watch: the inn they would run to in need (rally.refuge) is this town's. Of 96
  -- watches begun from midnight to 03:05 on 28 Dec, 24 began with a flight, nine of them Valbel's: come to the Hinterlands
  -- for a quest, it flew back to Southshore at once, and out again after the watch. A post left so counts as empty, and the
  -- next in rank steps up.
  -- Asked anew every 30 s, as often as the watchers tell of themselves.
  if on and not (s.on and s.on.shift == shift) and rally and rally.refuge then
    local away = s.away
    if type(away) ~= "table" or away.shift ~= shift or obs.time < away.at or obs.time - away.at >= 30 then
      local near = rally.refuge(obs)
      away = { shift = shift, at = obs.time, far = not (near and near.name == town) }
      s.away = away
    end
    if away.far then on = false end
  end
  if on then
    s.tell = { shift = shift, rank = rank, to = {} }
    local order = M.order(roster, town, shift)
    for r = rank + 1, quota + STANDBY do
      if order[r] then s.tell.to[#s.tell.to + 1] = order[r].name end
    end
  else
    s.tell = nil
  end
  M.tell(obs)
  if on and (obs.dead or obs.ghost) then          -- Dead on watch: life.lua's; the shift is still ours.
    if rally then rally.watching = false end
    return false
  end
  if not on then
    if s.on then
      wb.log(string.format("watch: off at %s, %.0f min, answered %d", s.on.town, (obs.time - s.on.since) / 60, s.on.answered))
      s.on = nil
    end
    if rally then rally.watching = false end
    return false
  end
  if not s.on or s.on.shift ~= shift then
    if s.on then wb.log(string.format("watch: off at %s, %.0f min, answered %d", s.on.town, (obs.time - s.on.since) / 60, s.on.answered)) end
    local spot = rank <= quota and rank or math.min(ahead + 1, quota)
    s.on = { shift = shift, town = town, since = obs.time, rank = rank, post = spot, answered = 0, quiet = obs.tick, turn = 0 }
    wb.log(string.format("watch: on at %s, post %d%s", town, math.min(spot, #POSTS), rank > quota and " (stepping up for an empty post, rank " .. rank .. ")" or ""))
  end
  local w = s.on
  if rally then
    rally.watching = true
    local a = memory.rally and memory.rally.answer
    if a and a.id ~= w.last then w.last, w.answered = a.id, w.answered + 1 end
    if a then w.quiet = obs.tick return false end   -- Answering a call: rally.lua has it.
  end
  if obs.in_combat then w.quiet = obs.tick return false end   -- A fight: life.lua's.
  -- Hurt or low on mana: life.lua eats and drinks first.
  if obs.health < 0.7 * obs.max_health or (obs.power_type == 0 and (obs.max_power or 0) > 0 and obs.power < 0.5 * obs.max_power) then
    return false
  end
  -- An enemy player near: the watch is for this.
  local enemy, above
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and not u.dead and u.distance < NEAR then
      if u.level <= obs.level + 2 then
        if not enemy or u.distance < enemy.distance then enemy = u end
      else
        above = u
      end
    end
  end
  if enemy then
    w.quiet = obs.tick
    if w.fighting ~= enemy.guid then
      w.fighting = enemy.guid
      wb.log(string.format("watch: at %s, fighting an enemy player of %d (we are %d), %.0f yd", town, enemy.level, obs.level, enemy.distance))
    end
    combat.fight(obs, enemy)
    return true
  end
  w.fighting = nil
  if above and w.declined ~= above.guid then
    w.declined = above.guid
    wb.log(string.format("watch: at %s, an enemy player of %d near (we are %d): not ours to fight", town, above.level, obs.level))
  end
  -- Standing, or after five quiet minutes, walking the roads round the inn.
  local place
  if obs.tick - w.quiet < QUIET then
    local p = POSTS[math.min(w.post or w.rank, #POSTS)]
    place = post(inn, w.rank, p[1], p[2])
  else
    local n = math.floor((obs.tick - w.quiet - QUIET) / TURN) % #PATROL + 1
    local p = PATROL[n]
    place = post(inn, w.rank, p[1] + (w.rank - 1) * 0.3, p[2])
  end
  if apart(obs, place) > 4 then
    local how = travel.to(obs, place, 3)
    if how == "going" then return true end
  end
  if obs.moving then wb.stop() end
  return true
end

-- Every tick, from decide, whatever else the tick does: while on watch and alive,
-- "watch here" every 30 s to the next few in rank. A watcher that eats or fights
-- is still on watch; only one away (a battleground) or dead goes quiet.
function M.tell(obs)
  local s = store()
  local t = s.tell
  last = obs
  if not t or obs.dead or obs.ghost or math.floor((obs.time or 0) / SHIFT) ~= t.shift then return end
  if s.told and obs.time - s.told < 30 and obs.time >= s.told then return end
  s.told = obs.time
  for _, name in ipairs(t.to) do wb.tell(name, string.format("watch here %d %d", t.shift, t.rank)) end
end

-- From on_message: a watcher ahead of us in rank is on watch.
function M.heard(peer, text)
  local shift, rank = string.match(text, "^watch here (%d+) (%d+)$")
  if not shift then return false end
  local s = store()
  s.heard = s.heard or {}
  s.heard[tonumber(rank)] = { shift = tonumber(shift), at = last and last.time or 0 }
  return true
end

return M
