-- Foes that stand and shoot. They do not come to the tank, and he cannot
-- hold what he does not reach: the Alliance 61s' healer died to two Bleeding
-- Hollow Archers 33 yards off (Hellfire Ramparts, 2026-12-25 13:04:44), the
-- pull made "round a corner" they could still see from there. So:
--   learned: one that stands over twenty yards from whom it fights, four
--     seconds long; kept by its kind (entry), over a restart too;
--   pulled: a pack with such a kind in it is fought round a corner that is
--     seen from no further than sixteen yards on the way to it;
--   where there is none: those of us who fight from range kill them first,
--     the pets on the second.
local field = include("field")
local M = {}

local OFF, SURE = 20, 4        -- yards from its target; seconds of it
local NEAR = 16                -- yards: what field.come takes as come to us

-- The kinds we know, by entry.
local function kinds()
  if type(memory.los_kinds) ~= "table" then
    local set = {}
    local k = wb.kept and wb.kept()
    if type(k) == "table" and type(k.shooters) == "table" then
      for entry, name in pairs(k.shooters) do
        if tonumber(entry) then set[tonumber(entry)] = type(name) == "string" and name or "?" end
      end
    end
    memory.los_kinds = set
  end
  return memory.los_kinds
end

local function learn(entry, name)
  kinds()[entry] = name
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.shooters) ~= "table" then k.shooters = {} end
  k.shooters[tostring(entry)] = name
  wb.keep(k)   -- it replaces the whole table: read first, then written
end

function M.known(unit) return unit ~= nil and unit.entry ~= nil and kinds()[unit.entry] ~= nil end

-- Where each of ours stands, by guid.
local function places(obs)
  local at = { [string.lower(obs.guid or "")] = obs }
  local ours = field.ours(obs)
  for _, u in ipairs(obs.units or {}) do
    if ours[u.guid] and type(u.x) == "number" then at[string.lower(u.guid)] = u end
  end
  return at
end

-- Called in every fight, by the leader and the members. Fills
-- memory.los_still: how long each foe has stood off from whom it fights.
function M.watch(obs, foes, sleeper, say)
  local still = memory.los_still
  if type(still) ~= "table" or type(still.time) ~= "number" or type(still.at) ~= "table" or obs.time < still.time or obs.time - still.time > 5 then
    still = { time = obs.time, at = {} }
  end
  if obs.time == still.time and memory.los_still == still then return end   -- once a second is enough
  local at, next_at = places(obs), {}
  for _, u in ipairs(foes or {}) do
    local on = type(u.target) == "string" and at[string.lower(u.target)]
    if on and not u.dead and not u.moving and u.guid ~= sleeper and not field.held(obs, { u }) and type(u.x) == "number" and field.gap(u, on) > OFF then
      local since = type(still.at[u.guid]) == "number" and still.at[u.guid] or obs.time
      next_at[u.guid] = since
      if obs.time - since >= SURE and u.entry and not kinds()[u.entry] then
        learn(u.entry, u.name or "?")
        say(obs, string.format("%s stands and shoots, %.0f yards from whom it fights: its kind is pulled round a corner from now on", u.name or u.entry, field.gap(u, on)))
      end
    end
  end
  memory.los_still = { time = obs.time, at = next_at }
end

-- One that stands off and shoots, for some seconds now, and that those of us
-- with range can reach from here.
function M.standing(obs, foes)
  local still = type(memory.los_still) == "table" and type(memory.los_still.at) == "table" and memory.los_still.at or {}
  for _, u in ipairs(foes or {}) do
    if M.known(u) and type(still[u.guid]) == "number" and obs.time - still[u.guid] >= 2 and not u.dead and (u.distance or 99) <= 30 and
       (not wb.sight or type(u.x) ~= "number" or wb.sight(obs.x, obs.y, obs.z, u.x, u.y, u.z or obs.z) ~= false) then return u end
  end
end

-- Along the way we came, 12 to 60 yards back: a place none of the pack sees,
-- and seen from no further than sixteen yards on the way to it. Of twelve
-- places asked, the first such.
function M.corner(obs, pack, others)
  if not wb.sight then return nil end
  local trail = memory.trail or {}
  local way = { { x = obs.x, y = obs.y, z = obs.z } }   -- from the pack's side, back
  local first = pack[1]
  table.insert(way, 1, { x = (obs.x + first.x) / 2, y = (obs.y + first.y) / 2, z = ((obs.z or 0) + (first.z or obs.z or 0)) / 2 })
  local walked, asked, from = 0, 0, obs
  for i = #trail, 1, -1 do
    local c = trail[i]
    walked = walked + field.gap(from, c)
    from = c
    if walked > 60 or asked >= 12 then return nil end
    if walked >= 12 and not field.reached(c, others or {}, 25) then
      asked = asked + 1
      local good = true
      for _, u in ipairs(pack) do
        if good and wb.sight(c.x, c.y, c.z, u.x, u.y, u.z or c.z) ~= false then good = false end
      end
      for _, q in ipairs(way) do
        if good and field.gap(q, c) > NEAR and wb.sight(c.x, c.y, c.z, q.x, q.y, q.z) ~= false then good = false end
      end
      if good then return { x = c.x, y = c.y, z = c.z }, walked end
    end
    way[#way + 1] = c
  end
end

-- For the leader's pull: where to fight a pack that has shooters in it, or
-- nil. Asked again only after five seconds or for another pack.
function M.pull(obs, pack, others, say)
  local n, who = 0, nil
  for _, u in ipairs(pack or {}) do if M.known(u) then n, who = n + 1, who or u end end
  if n == 0 or type(pack[1].x) ~= "number" then return nil end
  local p = memory.los_pull
  if type(p) == "table" and p.guid == pack[1].guid and type(p.tick) == "number" and obs.tick >= p.tick and obs.tick - p.tick < 20 then
    return type(p.at) == "table" and type(p.at.x) == "number" and p.at or nil
  end
  local at, walked = M.corner(obs, pack, others)
  local again = type(p) == "table" and p.guid == pack[1].guid
  memory.los_pull = { guid = pack[1].guid, tick = obs.tick, at = at }
  if not again then
    say(obs, at and string.format("%d of %d stand and shoot (%s): fought round a corner %.0f yards back, seen from sixteen yards at most", n, #pack, who.name or who.entry, walked)
                or string.format("%d of %d stand and shoot (%s), no corner to hide behind: those of us with range kill them first", n, #pack, who.name or who.entry))
  end
  return at
end

-- For a member who fights from range: the shooter to kill first, and the
-- next one. Every member picks alike: the lowest health, then the lowest guid.
-- Only what stands off from our ground and can be reached from within
-- twenty yards of it; and what our ground does not see (we are round a corner
-- from it) only from where we stand, in sight and in reach: nobody goes out to
-- it, it comes. (Both Alliance and Horde 61s in the Blood Furnace, 2026-12-25
-- 19:38:51 and 19:40:29: seven imps and a warlock, the tank at the corner and
-- hardly hurt for twelve seconds; the Horde's mage and hunter went thirty
-- yards out after an imp that had stepped out of sight, and all seven had us
-- all in view. A wipe.)
local FROM_HERE = 30
function M.from_here(obs, u, anchor)
  if not wb.sight then return true end
  local z = u.z or obs.z
  if wb.sight(anchor.x, anchor.y, anchor.z or obs.z, u.x, u.y, z) ~= false then return true end
  return u.distance <= FROM_HERE and wb.sight(obs.x, obs.y, obs.z, u.x, u.y, z) ~= false
end

function M.first(obs, foes, anchor, sleeper)
  if type(anchor) ~= "table" or type(anchor.x) ~= "number" then return nil end
  local still = type(memory.los_still) == "table" and type(memory.los_still.at) == "table" and memory.los_still.at or {}
  local list = {}
  for _, u in ipairs(foes or {}) do
    local since = still[u.guid]
    if type(since) == "number" and (M.known(u) or obs.time - since >= SURE) and not u.dead and u.guid ~= sleeper and type(u.x) == "number" and
       u.distance <= 38 and field.gap(u, anchor) > NEAR and M.from_here(obs, u, anchor) then list[#list + 1] = u end
  end
  if #list == 0 or field.gap(obs, anchor) > 20 then return nil end
  table.sort(list, function(a, b)
    local ha, hb = math.floor(20 * a.health / math.max(a.max_health, 1)), math.floor(20 * b.health / math.max(b.max_health, 1))
    if ha ~= hb then return ha < hb end
    return a.guid < b.guid
  end)
  return list[1], list[2]
end

-- At the corner with none of them come yet: we stay, and they come round it,
-- for they have lost sight of us. (The Alliance 61s in the Blood Furnace,
-- 2026-12-25 17:24:48, by the film: seven imps and a warlock, all of them
-- awake, so that nobody stood by to be woken and field.come saw no risk. The
-- tank reached the corner, turned about and ran 37 yards back up to them, out
-- of the healer's sight, while their spells broke off and they set out for
-- us; dead ten seconds after he had stood there.) Twelve seconds in a fight.
local STAY = 48        -- ticks
function M.stay(obs, foes, anchor, leash, say)
  local p = memory.los_pull
  if type(p) ~= "table" or type(p.at) ~= "table" or type(p.at.x) ~= "number" or type(p.at.y) ~= "number" or type(anchor) ~= "table" or
     (p.at.x - anchor.x) ^ 2 + (p.at.y - anchor.y) ^ 2 > 4 then return false end
  local n = type(leash.stay) == "number" and leash.stay or 0
  if n >= STAY then return false end
  leash.stay = n + 1
  if n == 0 then say(obs, string.format("at the corner, %d of them not come yet: we stay, twelve seconds at most", #foes)) end
  if n + 1 == STAY then say(obs, "twelve seconds at the corner and they do not come: to them") end
  return true
end

return M
