-- One who drinks from all of us by the clock and is healed by whoever does not
-- carry a poison (Hakkar). It comes from a creature that leaves a cloud where it
-- falls: a hunter fetches one in time, a tank keeps it, it dies among us shortly
-- before he drinks, and everyone steps into the cloud.
-- A stop's `blood` (data.lua): `every` so many seconds from the first blow,
-- `son` and `cloud` (entries), `posts` where the sons are, `aura` the poison,
-- `fetchers` who take turns.
local camp = include("dungeon/camp")
local M = {}
-- Seconds before he drinks. To a son it is some 120 yards, down a ramp and round: 17 seconds there and 17 back.
M.FETCH, M.KILL, M.STEP, M.LATE = 62, 18, 20, 25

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
  for _, u in ipairs(obs.units) do
    if u.entry == b.cloud and not u.dead and u.x then memory.cloud_at = { x = u.x, y = u.y, z = u.z, tick = obs.tick } end
    if u.entry == b.son and u.dead and u.x and memory.son_up == u.guid then
      memory.son_up = nil
      memory.cloud_at = { x = u.x, y = u.y, z = u.z, tick = obs.tick }
    end
  end
  for _, u in ipairs(foes) do if u.entry == b.son and not u.dead then engaged = u memory.son_up = u.guid end end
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
  local son
  for _, u in ipairs(obs.units) do
    if u.entry == b.son and not u.dead and u.x and (not son or u.distance < son.distance) then son = u end
  end
  if son and son.distance < 30 then
    if obs.moving then how.stand() return true end
    if not (camp.press(obs, "Arcane Shot", son.guid) or camp.press(obs, "Serpent Sting", son.guid)) then wb.attack(son.guid) end
    return true
  end
  local p = b.posts[f.post]
  if flat(obs, p) < 6 then
    if obs.tick - f.since > 60 then f.post, f.since = f.post % #b.posts + 1, obs.tick end      -- none here: the other place
    how.stand()
    return true
  end
  how.go(p)
  return true
end

return M
