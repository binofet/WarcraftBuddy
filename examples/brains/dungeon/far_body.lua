-- One of ours dead in here, farther off than the raise looks: the healer goes
-- there, and all of us with it, as long as the way is safe. (Ouldan's five,
-- the Slave Pens, 2026-12-26: the tank dead 69 yards from four who stood in
-- full health, 14:01:07, and 121 yards, 14:08:22; each time told to release
-- after a minute as "too far to come to", and as a ghost with no way back.)
-- How far is not asked. Safe is: a whole way on foot, and nobody in view
-- whose notice reaches it. It is asked anew each second as more comes into view.
--
--   far_body.no_way(obs, dead)            why the healer does not go there, or nil
--   far_body.step(obs, on, use)           true while on the way there
--   far_body.heard(peer, text)            the healer's word that it goes
local field = include("field")
local M = {}

local STEP = 5        -- yards between two places of the way that are asked about: less than any notice (the least is 5)
local ASK = 4         -- ticks between two askings
local WORD = 40       -- ticks between two words to the others
local HOLDS = 15      -- seconds the word holds: as long as any word of ours

-- Where the body lies: the frames have no height for one out of sight, its own last word has.
local function place(obs, m)
  local h = type(memory.heard) == "table" and type(m.name) == "string" and memory.heard[string.lower(m.name)]
  local z = type(m.z) == "number" and m.z or type(h) == "table" and h.map == obs.map and h.z
  if type(m.x) ~= "number" or type(m.y) ~= "number" or type(z) ~= "number" then return nil end
  return { x = m.x, y = m.y, z = z }
end

local function look(obs, m)
  local at = place(obs, m)
  if not at then return "where it lies is not known" end
  if not rawget(wb, "path") then return "no way known" end
  local way = wb.path(at.x, at.y, at.z)
  if type(way) ~= "table" or way.partial or type(way.points) ~= "table" then return "no way there on foot" end
  local others, p = field.others(obs, {}), { obs.x, obs.y, obs.z }
  for _, q in ipairs(way.points) do
    if type(q) ~= "table" or type(q[3]) ~= "number" then return "no way known" end
    local n = math.max(1, math.ceil(math.sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2) / STEP))
    for i = 1, n do
      local spot = { x = p[1] + (q[1] - p[1]) * i / n, y = p[2] + (q[2] - p[2]) * i / n, z = p[3] + (q[3] - p[3]) * i / n }
      if field.to_spare(obs, others, spot) <= 0 then
        local who
        for _, u in ipairs(others) do if not who and field.to_spare(obs, { u }, spot) <= 0 then who = u end end
        return string.format("%s stands by the way, %.0f yards from us", who and (who.name or tostring(who.entry)) or "somebody", who and who.distance or 0)
      end
    end
    p = q
  end
  return nil
end

function M.no_way(obs, m)
  local k = memory.far_body
  if type(k) ~= "table" or k.guid ~= m.guid or type(k.tick) ~= "number" or obs.tick < k.tick or obs.tick - k.tick >= ASK then
    k = { guid = m.guid, tick = obs.tick, why = look(obs, m) or false, said = type(k) == "table" and k.guid == m.guid and k.said or nil,
          told = type(k) == "table" and k.told or nil, going = type(k) == "table" and k.guid == m.guid and k.going or nil }
    memory.far_body = k
  end
  return k.why or nil
end

function M.heard(peer, text)
  if text ~= "tobody" then return false end
  memory.to_far_body = { peer = peer, time = memory.now or 0 }
  return true
end

-- `on`: we are the one who raises. `use`: reach (yards the raise looks), go, stop, say, tell, drink, busy.
function M.step(obs, on, use)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  if on then
    local best
    for _, m in ipairs(obs.party or {}) do
      local name = type(m.name) == "string" and string.lower(m.name)
      local h = name and type(memory.heard) == "table" and memory.heard[name]
      local a = name and type(memory.apart) == "table" and memory.apart[name]
      if m.dead and type(h) == "table" and h.dead and h.map == obs.map and not (type(a) == "table" and a.told) and type(m.distance) == "number" and
         m.distance > use.reach and (not best or m.distance < best.distance) then best = m end
    end
    if not best then return false end
    local no = M.no_way(obs, best)
    if no then
      -- It showed itself while we walked: not a step farther.
      if memory.far_body.going then
        memory.far_body.going = nil
        use.say(obs, string.format("not on to %s's body, %.0f yards off: %s", best.name, best.distance, no))
        use.stop(obs)
      end
      return false
    end
    if (obs.max_power or 0) > 0 and use.dry(obs) and use.drink(obs) then return true end
    local k = memory.far_body
    if not k.said then
      k.said = true
      use.say(obs, string.format("to %s's body, %.0f yards off: the way is safe as far as we see", best.name, best.distance))
    end
    if type(k.told) ~= "number" or obs.tick < k.told or obs.tick - k.told >= WORD then
      k.told = obs.tick
      use.tell("tobody")
    end
    k.going = true
    use.go(place(obs, best), "to a far body")
    return true
  end
  -- The others: with it.
  local w = memory.to_far_body
  if type(w) ~= "table" or type(w.time) ~= "number" or obs.time < w.time or obs.time - w.time > HOLDS then memory.to_far_body = nil return false end
  if use.busy(obs) then return false end
  for _, m in ipairs(obs.party or {}) do
    if type(m.name) == "string" and string.lower(m.name) == w.peer and not m.dead and m.in_view and (m.distance or 0) > 8 then
      if not obs.moving then wb.approach(m.guid, 5) end
      return true
    end
  end
  return false
end

return M
