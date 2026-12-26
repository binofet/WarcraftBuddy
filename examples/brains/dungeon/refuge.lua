-- Tank and healer down, or on their way back in by the door, and some of us
-- still alive inside: we do not wait where the fight happened to end. (dg3h,
-- Blackfathom Deeps, 2026-12-26 03:35:44 to 03:39:25: tank and healer dead,
-- the three left stood in the shallows; a fish out of the water beside them
-- was in the fight for all three, one after another.) With nothing on us we
-- go back along our own way to ground that is dry and has nothing alive in
-- reach, and stay there until one of the two is with us again.
local field = include("field")
local M = {}

local STEP = 6         -- yards between two places kept
local KEPT = 40        -- places kept
local MOST = 160       -- yards back at most
local CLOSE = 30       -- yards: something alive this near is reason to go
local GONE = 100       -- yards: one nearer is by us
local LONG = 160       -- ticks for one walk

local function num(v) return type(v) == "number" end

local function wet(p)
  local water = rawget(wb, "water")
  local depth = water and water(p.x, p.y, p.z)
  return num(depth) and depth > 0.4
end

local function trail()
  local t = memory.dry_trail
  if type(t) ~= "table" or type(t.at) ~= "table" then t = { at = {} } memory.dry_trail = t end
  return t
end

-- Each tick, alive and inside: where we have stood dry.
local function keep(obs)
  local t = trail()
  if t.map ~= obs.map then t.map, t.at = obs.map, {} end
  local last = t.at[#t.at]
  if type(last) == "table" and num(last.x) and num(last.y) and field.gap(last, obs) < STEP or wet(obs) then return end
  t.at[#t.at + 1] = { x = obs.x, y = obs.y, z = obs.z }
  if #t.at > KEPT then table.remove(t.at, 1) end
end

-- Is that one of ours alive in here again? By us, or on this map by its own
-- word: from then on we go to it as ever (fetch.lua), and not back.
local function here_again(obs, name)
  for _, m in ipairs(obs.party or {}) do
    if string.lower(m.name or "") == name then
      if m.dead or (m.health or 2) <= 1 then return false end
      if m.in_view and (m.distance or 999) < GONE then return true end
    end
  end
  local h = type(memory.heard) == "table" and memory.heard[name]
  return type(h) == "table" and not h.dead and h.map == obs.map and num(h.time) and num(obs.time) and obs.time - h.time < 15
end

-- True while it holds the tick: on the way there. `healer`: the name of ours
-- who heals, as heard; `foes`: who is on us.
function M.step(obs, here, tank, healer, foes, go, say)
  if not here or obs.map ~= here.map or obs.dead or obs.ghost or not num(obs.x) or not num(obs.y) or not num(obs.z) then return false end
  keep(obs)
  if #foes > 0 or obs.in_combat or not healer or here_again(obs, tank) or here_again(obs, healer) then memory.refuge = nil return false end
  local r = memory.refuge
  if type(r) ~= "table" or not num(r.since) or obs.tick < r.since then r = nil end
  if r and type(r.to) == "table" and num(r.to.x) and num(r.to.y) then
    if field.gap(obs, r.to) > 3 and obs.tick - r.since < LONG then go(r.to) return true end
    r.to, r.done = nil, obs.tick
  end
  -- There, or no better place: looked at again each ten seconds.
  if r and num(r.done) and obs.tick >= r.done and obs.tick - r.done < 40 then return false end
  local others = {}
  for _, u in ipairs(obs.units or {}) do if u.hostile and not u.is_player then others[#others + 1] = u end end
  local in_water, near = wet(obs), field.reached(obs, others, CLOSE)
  if not in_water and not near then memory.refuge = { since = obs.tick, done = obs.tick } return false end
  local at, from, walked = trail().at, obs, 0
  for i = #at, 1, -1 do
    local p = at[i]
    if type(p) ~= "table" or not num(p.x) or not num(p.y) then break end
    walked = walked + field.gap(from, p)
    from = p
    if walked > MOST then break end
    if field.gap(obs, p) > 3 and not field.reached(p, others, field.REACH) then
      memory.refuge = { since = obs.tick, to = { x = p.x, y = p.y, z = p.z } }
      say(obs, string.format("tank and healer gone, %s: back %.0f yards to dry ground with nothing near, at %.0f %.0f, until they are here again",
                             in_water and "we in the water" or "others close by", walked, p.x, p.y))
      go(p)
      return true
    end
  end
  memory.refuge = { since = obs.tick, done = obs.tick }
  return false
end

return M
