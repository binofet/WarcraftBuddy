-- Flight paths (wb.taxi_ask, wb.taxi, wb.taxi_board; the client from 9c9e116a).
-- A character knows only the nodes it has asked at, so:
--   M.learn(obs)    a flight master of our side within 60 yd, not asked yet: walk up
--                   and ask. Asking learns his node. True while it takes the tick.
--   M.to(obs, goal) goal = { map, x, y [, name] }. With a flight master of ours in
--                   sight and a node we know within 1,500 yd of the goal, and the
--                   goal 3,000 yd or more off: ask him, pay, fly. "going" while
--                   walking up and asking, "flying" in the air, nil when there is
--                   no flight (the caller walks). A refusal or no node: not tried
--                   again from here for an hour.
--   M.flying(obs)   true from the take-off to the landing: the server carries us,
--                   the policy does nothing else.
--   M.reaches(goal) whether the last board shown had a node within 1,500 yd of it.
-- Nothing here walks farther than to a flight master in sight.
local M = {}
local MASTER = 0x2000
M.ASK_WITHIN = 60
M.NODE_NEAR = 1500
M.WORTH = 3000
local AGAIN = 14400      -- ticks: an hour before a master that failed us is tried again
local ANSWER = 40        -- ticks: ten seconds for the server's answer
local WALK = 240         -- ticks: a minute to reach him

local function store()
  if type(memory.flights) ~= "table" then memory.flights = {} end
  local s = memory.flights
  if type(s.asked) ~= "table" then s.asked = {} end
  return s
end

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function has() return rawget(wb, "taxi_ask") and rawget(wb, "taxi_board") and rawget(wb, "taxi") and true or false end
local function free(obs) return not (obs.dead or obs.ghost or obs.in_combat) end

-- The nearest flight master of our side in sight; `fresh`: only one not asked yet.
local function master(obs, fresh, within)
  local s, best = store(), nil
  for _, u in ipairs(obs.units or {}) do
    if not u.is_player and not u.dead and not u.hostile and math.floor((u.npc_flags or 0) / MASTER) % 2 == 1 and
       u.distance <= within and (not best or u.distance < best.distance) and
       not (rawget(wb, "friendly") and u.faction and not wb.friendly(u.faction)) then
      local a = s.asked[u.entry]
      if not fresh or a == nil or (type(a) == "number" and obs.tick >= a) or (type(a) == "number" and obs.tick < a - AGAIN) then best = u end
    end
  end
  return best
end

-- One step of walking up to `job.guid` and asking. "going", "asked" (the board is
-- fresh) or "failed" (job.why says how).
local function ask(obs, job)
  if job.asked then
    for _, e in ipairs(obs.errands or {}) do
      if e.kind == "taxi_ask" and e.guid == job.guid and (e.stage == "done" or e.stage == "failed") and e.age <= (obs.tick - job.asked) / 4 + 2 then
        if e.stage == "done" then return "asked" end
        job.why = "refused, code " .. tostring(e.code)
        return "failed"
      end
    end
    if obs.tick - job.asked < ANSWER then return "going" end
    job.why = "no answer"
    return "failed"
  end
  local m
  for _, u in ipairs(obs.units or {}) do if u.guid == job.guid then m = u end end
  if not m or m.dead or obs.tick - job.at > WALK then
    job.why = m and "no way to him in a minute" or "out of sight"
    return "failed"
  end
  if m.distance > 4 then
    if not obs.moving then wb.approach(m.guid, 3) end
    return "going"
  end
  if obs.moving then wb.stop() return "going" end
  if wb.mounted and wb.mounted() then wb.dismount() return "going" end
  local ok, why = wb.taxi_ask(m.guid)
  if not ok then
    job.why = "refused: " .. tostring(why)
    return "failed"
  end
  job.asked = obs.tick
  return "going"
end

-- What the board just shown says: kept, so reaches() can answer away from him.
local function read(obs, s)
  local b = wb.taxi_board()
  if type(b) ~= "table" or type(b.nodes) ~= "table" then return nil end
  s.known = {}
  for _, n in ipairs(b.nodes) do s.known[#s.known + 1] = { id = n.id, name = n.name, map = n.map, x = n.x, y = n.y } end
  return b
end

function M.learn(obs)
  if not has() or not free(obs) then return false end
  local s = store()
  if s.air or s.trip then return false end
  local job = s.job
  if not job then
    local m = master(obs, true, M.ASK_WITHIN)
    if not m then return false end
    job = { guid = m.guid, entry = m.entry, name = m.name or tostring(m.entry), at = obs.tick }
    s.job = job
  end
  local state = ask(obs, job)
  if state == "going" then return true end
  s.job = nil
  if state == "asked" then
    local b = read(obs, s)
    local here
    for _, n in ipairs(b and b.nodes or {}) do if n.id == b.here then here = n.name end end
    s.asked[job.entry] = true
    wb.log(string.format("flights: asked %s: %s, %d nodes known", job.name, here or "his node", b and #b.nodes or 0))
  else
    s.asked[job.entry] = obs.tick + AGAIN
    wb.log(string.format("flights: %s not asked (%s): not for an hour", job.name, tostring(job.why)))
  end
  return false
end

function M.reaches(goal)
  for _, n in ipairs(store().known or {}) do
    if n.map == goal.map and apart(n, goal) <= M.NODE_NEAR then return true end
  end
  return false
end

function M.flying(obs)
  local s = store()
  local a = s.air
  if not a then return false end
  if obs.x ~= a.px or obs.y ~= a.py then a.px, a.py, a.moved = obs.x, obs.y, obs.tick end
  local short = obs.map == a.map and apart(obs, a) or nil
  local still = obs.tick - (a.moved or a.at) >= 40           -- ten seconds on one spot
  if obs.dead or obs.ghost or (short and short < 80 and still) or (still and obs.tick - a.at > 80) or
     obs.tick - a.at > 4800 or obs.tick < a.at then
    wb.log(string.format("flights: set down %s %s after %d s", short and string.format("%.0f yd from", short) or "off the map of", a.name, (obs.tick - a.at) / 4))
    s.air, s.trip = nil, nil
    return false
  end
  return true
end

local function give_up(obs, s, goal, why)
  s.trip = nil
  s.no = { map = goal.map, x = goal.x, y = goal.y, fx = obs.x, fy = obs.y, till = obs.tick + AGAIN }
  wb.log(string.format("flights: no flight to %s: %s", goal.name or string.format("%.0f %.0f", goal.x, goal.y), why))
  return nil
end

function M.to(obs, goal)
  if not has() then return nil end
  local s = store()
  if s.air then return M.flying(obs) and "flying" or nil end
  if not free(obs) or goal.map ~= obs.map or apart(obs, goal) < M.WORTH then s.trip = nil return nil end
  local no = s.no
  if no and no.map == goal.map and no.x == goal.x and no.y == goal.y and obs.tick < no.till and obs.tick >= no.till - AGAIN and
     math.abs(obs.x - no.fx) + math.abs(obs.y - no.fy) < 500 then return nil end
  local trip = s.trip
  if trip and (trip.x ~= goal.x or trip.y ~= goal.y or trip.map ~= goal.map) then trip, s.trip = nil, nil end
  if not trip then
    local m = master(obs, false, 100)
    if not m then return nil end
    trip = { map = goal.map, x = goal.x, y = goal.y, guid = m.guid, entry = m.entry, name = m.name or tostring(m.entry), at = obs.tick }
    s.trip, s.job = trip, nil
  end
  if trip.sent then
    for _, e in ipairs(obs.errands or {}) do
      if e.kind == "taxi_go" and e.guid == trip.guid and (e.stage == "done" or e.stage == "failed") and e.age <= (obs.tick - trip.sent) / 4 + 2 then
        if e.stage == "failed" then return give_up(obs, s, goal, "refused, code " .. tostring(e.code)) end
        local n = trip.node
        s.air = { map = n.map, x = n.x, y = n.y, name = n.name, at = obs.tick, px = obs.x, py = obs.y, moved = obs.tick }
        wb.log(string.format("flights: flying to %s, %d legs, %d copper, for %s", n.name, n.legs, n.cost, goal.name or "the goal"))
        return "flying"
      end
    end
    if obs.tick - trip.sent < ANSWER then return "going" end
    return give_up(obs, s, goal, "no answer")
  end
  local state = ask(obs, trip)
  if state == "going" then return "going" end
  if state == "failed" then return give_up(obs, s, goal, trip.name .. ": " .. tostring(trip.why)) end
  local b = read(obs, s)
  s.asked[trip.entry] = true
  local gap, best, least = apart(obs, goal), nil, nil
  for _, n in ipairs(b and b.nodes or {}) do
    local d = n.map == goal.map and apart(n, goal)
    if d and n.legs and n.legs > 0 and d <= M.NODE_NEAR and d < gap - M.WORTH + M.NODE_NEAR and (not least or d < least) then best, least = n, d end
  end
  if not best then return give_up(obs, s, goal, "no node we know within " .. M.NODE_NEAR .. " yd of it") end
  if (best.cost or 0) > (obs.money or 0) then return give_up(obs, s, goal, string.format("%d copper to %s and we have %d", best.cost, best.name, obs.money or 0)) end
  local ok, why = wb.taxi(trip.guid, best.id)
  if not ok then return give_up(obs, s, goal, "refused: " .. tostring(why)) end
  trip.node = { id = best.id, name = best.name, map = best.map, x = best.x, y = best.y, legs = best.legs, cost = best.cost or 0 }
  trip.sent, trip.asked = obs.tick, nil
  return "going"
end

return M
