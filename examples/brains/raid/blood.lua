-- One who drinks from all of us by the clock and is healed by whoever does not
-- carry a poison (Hakkar). It comes from a creature that leaves a cloud where it
-- falls: a hunter fetches one in time, a tank keeps it, it dies among us shortly
-- before he drinks, and everyone steps into the cloud.
-- A stop's `blood` (data.lua): `every` so many seconds from the first blow,
-- `son` and `cloud` (entries), `posts` where the sons are, `aura` the poison,
-- `fetchers` who take turns.
local camp = include("dungeon/camp")
local M = {}
-- Seconds before he drinks. To a son it is some 160 yards, down a ramp and round: 22 seconds
-- there and 22 back. The poison stays ninety seconds, so it need not be close.
M.FETCH, M.KILL, M.STEP, M.LATE = 80, 45, 45, 25

-- Seconds until he drinks next, and the how manieth time that is.
function M.due(tick, met, b)
  local t = (tick - met) / 4
  return b.every - t % b.every, math.floor(t / b.every) + 1
end

-- For the leader: the sons are left until it is time, then they go first.
function M.order(foes, b, left)
  local sons, rest = {}, {}
  for _, u in ipairs(foes) do
    if u.entry == b.son then sons[#sons + 1] = u else rest[#rest + 1] = u end
  end
  if #sons == 0 or #rest == 0 then return foes end
  return left <= M.KILL and sons or rest
end

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Whose turn it is to fetch: by turns, whoever of them lives.
local function turn(b, n, alive)
  for i = 0, #b.fetchers - 1 do
    local name = b.fetchers[(n + i) % #b.fetchers + 1]
    if alive(name) then return name end
  end
end

-- how: me, holds (he is ours to hold), go, stand, say, alive(name). True: this tick is spent.
function M.run(obs, foes, boss, b, met, how)
  local left, n = M.due(obs.tick, met, b)
  local spot, engaged
  -- Only one that fell in this fight, before our eyes: the hunters came in sight of a son dead since
  -- the try before, took it for the cloud and turned back, twice (24 Dec 12:19).
  local up = memory.son_up
  if type(up) ~= "table" or up.met ~= met or obs.tick < up.tick then up = nil memory.son_up = nil end
  if memory.cloud_met ~= met then memory.cloud_met, memory.cloud_at = met, nil end
  for _, u in ipairs(obs.units) do
    if u.entry == b.cloud and not u.dead and u.x then memory.cloud_at = { x = u.x, y = u.y, z = u.z, tick = obs.tick } end
    if u.entry == b.son and u.dead and u.x and up and up.guid == u.guid and obs.tick - up.tick < 40 then
      memory.son_up = nil
      memory.cloud_at = { x = u.x, y = u.y, z = u.z, tick = obs.tick }
    end
  end
  for _, u in ipairs(foes) do if u.entry == b.son and not u.dead then engaged = u memory.son_up = { guid = u.guid, tick = obs.tick, met = met } end end
  local c = memory.cloud_at
  if c and obs.tick >= c.tick and obs.tick - c.tick < 80 then spot = c end
  if spot and left <= M.STEP and not how.holds then
    local has = false
    for _, a in ipairs(wb.auras(obs.guid) or {}) do has = has or a.spell == b.aura end
    if not has then
      if flat(obs, spot) > 1.5 then
        if memory.stepped ~= n then memory.stepped = n how.say(string.format("into the poison, %.0f s before he drinks", left)) end
        how.go(spot)
        return true
      end
      return false                              -- in it, and fighting on
    end
  end
  -- Fetching: there, one shot, and back to the others with it behind us.
  local f = memory.fetch
  if f and (f.n ~= n or obs.tick < f.at) then f = nil memory.fetch = nil end
  if engaged and engaged.target == obs.guid and flat(obs, boss) > 12 then
    how.go(boss)
    return true
  end
  if engaged or spot or left > M.FETCH or left < M.LATE or turn(b, n, how.alive) ~= how.me then return false end
  if not f then
    f = { n = n, at = obs.tick, post = n % #b.posts + 1, since = obs.tick }
    memory.fetch = f
    how.say(string.format("fetches a son, %.0f s before he drinks", left))
  end
  -- One of those at the posts, on that floor, with nobody beside it: the nearest of all was
  -- below us, and no shot went off (24 Dec 11:58).
  local p = b.posts[f.post]
  local son
  for _, u in ipairs(obs.units) do
    if u.entry == b.son and not u.dead and u.x and flat(u, p) < 45 and math.abs((u.z or p.z) - p.z) < 8 and (not son or u.distance < son.distance) then
      local alone = true
      for _, v in ipairs(obs.units) do
        if v.hostile and not v.dead and v.entry ~= b.son and v.x and flat(u, v) < 12 and math.abs((v.z or p.z) - (u.z or p.z)) < 8 then alone = false end
      end
      if alone then son = u end
    end
  end
  if son and son.distance < 30 and math.abs((obs.z or p.z) - p.z) < 8 then
    if obs.moving then how.stand() return true end
    if not f.shot then f.shot = true how.say(string.format("a son in reach, %.0f yards, %.0f s before he drinks", son.distance, left)) end
    if not (camp.press(obs, "Arcane Shot", son.guid) or camp.press(obs, "Serpent Sting", son.guid)) then wb.attack(son.guid) end
    return true
  end
  -- It walks about; but after it only once we have been at the place. On the way there the one seen
  -- changed from tick to tick, and the way to it led back: a hunter paced 40 seconds in the canal, 35
  -- yards short, and he drank from twenty without the poison (26 Dec 23:08:46, 122,000 health).
  if flat(obs, p) < 6 then f.there = true end
  if son and f.there and flat(obs, p) < 45 and math.abs((obs.z or p.z) - p.z) < 8 then how.go(son) return true end
  if flat(obs, p) < 6 then
    if not f.none then f.none = true how.say(string.format("no son at the place, %.0f s before he drinks", left)) end
    if obs.tick - f.since > 60 then f.post, f.since = f.post % #b.posts + 1, obs.tick end      -- none here: the other place
    how.stand()
    return true
  end
  how.go(p)
  return true
end

return M
