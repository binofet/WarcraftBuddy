-- One of ours dead in here, farther off than the raise looks: the healer goes
-- there, and all of us with it, as long as the way is safe. (Ouldan's five,
-- the Slave Pens, 2026-12-26: the tank dead 69 yards from four who stood in
-- full health, 14:01:07, and 121 yards, 14:08:22; each time told to release
-- after a minute as "too far to come to", and as a ghost with no way back.)
-- How far is not asked. Safe is: a whole way on foot, and nobody in view
-- whose notice reaches it. It is asked anew each second as more comes into view.
--
--   far_body.no_way(obs, dead)            why the healer does not go there, or nil; and true when that is not known yet
--   far_body.step(obs, on, use)           true while on the way there
--   far_body.heard(peer, text)            the healer's word that it goes
local field = include("field")
local M = {}

local STEP = 5        -- yards between two places of the way that are asked about: less than any notice (the least is 5)
local ASK = 4         -- ticks between two askings
local WORD = 40       -- ticks between two words to the others
local NEAR = 24       -- yards from the body: there the healer stands and raises (raid/raise.lua)
local HOLDS = 15      -- seconds the word holds: as long as any word of ours

-- Where the body lies: the frames have no height for one out of sight, its own last word has.
local function place(obs, m)
  local h = type(memory.heard) == "table" and type(m.name) == "string" and memory.heard[string.lower(m.name)]
  local z = type(m.z) == "number" and m.z or type(h) == "table" and h.map == obs.map and h.z
  if type(m.x) ~= "number" or type(m.y) ~= "number" or type(z) ~= "number" then return nil end
  return { x = m.x, y = m.y, z = z }
end

-- And true when that is not known yet: the way is being asked.
local function look(obs, m)
  local at = place(obs, m)
  if not at then return "where it lies is not known" end
  local way, no = include("dungeon/body_way").to(obs, at)
  if not way and no == "planning" then return "the way there is being asked", true end
  if type(way) ~= "table" or way.partial or type(way.points) ~= "table" then return "no way there on foot" end
  local others, p = field.others(obs, {}), { obs.x, obs.y, obs.z }
  for _, q in ipairs(way.points) do
    if type(q) ~= "table" or type(q[3]) ~= "number" then return "no way known" end
    local n = math.max(1, math.ceil(math.sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2) / STEP))
    for i = 1, n do
      local spot = { x = p[1] + (q[1] - p[1]) * i / n, y = p[2] + (q[2] - p[2]) * i / n, z = p[3] + (q[3] - p[3]) * i / n }
      -- Near enough to raise, and in sight: no nearer is gone.
      if math.sqrt((at.x - spot.x) ^ 2 + (at.y - spot.y) ^ 2 + (at.z - spot.z) ^ 2) <= NEAR and
         not (rawget(wb, "sight") and wb.sight(spot.x, spot.y, spot.z, at.x, at.y, at.z) == false) then return nil end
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
  if type(k) ~= "table" or k.guid ~= m.guid or type(k.tick) ~= "number" or obs.tick < k.tick or obs.tick - k.tick >= ASK or k.asking and obs.tick > k.tick then
    local why, asking = look(obs, m)
    k = { guid = m.guid, tick = obs.tick, why = why or false, asking = asking, said = type(k) == "table" and k.guid == m.guid and k.said or nil,
          told = type(k) == "table" and k.told or nil, going = type(k) == "table" and k.guid == m.guid and k.going or nil }
    memory.far_body = k
  end
  return k.why or nil, k.asking
end

-- A body near in a straight line and far on foot, round a wall. (Ragdan's five,
-- the Cathedral, 2026-12-26 14:58:42 to 15:01: the rogue dead 54 yards off, 83 on
-- foot. The healer set out to raise, the rule against long walks away from the
-- leader called it back, twenty times and more; and nobody told him to release,
-- for he lay within the raise's sixty yards.) Such a walk is ours when it is
-- safe, as to a far body; when it is not, it is not begun, and he is told.
local function round_about(obs, m)
  if not (type(m.distance) == "number" and m.distance > NEAR) then return false end
  local at = place(obs, m)
  if not at then return false end
  local way, no = include("dungeon/body_way").to(obs, at)
  if not way and no == "planning" then return nil end
  return type(way) == "table" and type(way.length) == "number" and way.length > math.max(3 * NEAR, 60) and way.length > 1.5 * m.distance
end

-- Not to be walked to: round about, and not safe. Nor while that is being asked, a few ticks.
function M.barred(obs, m)
  local b = memory.round_body
  if type(b) ~= "table" or b.guid ~= m.guid or type(b.tick) ~= "number" or obs.tick < b.tick or obs.tick - b.tick >= ASK or b.asking and obs.tick > b.tick then
    local round = round_about(obs, m)
    b = { guid = m.guid, tick = obs.tick, no = round == nil or round and M.no_way(obs, m) ~= nil, asking = round == nil }
    memory.round_body = b
  end
  return b.no
end

-- On our way to raise one of ours, and that way is safe.
function M.bound(obs)
  local asked = memory.asked
  if type(asked) ~= "string" or not string.find(asked, "raising the dead", 1, true) then return false end
  for _, m in ipairs(obs.party or {}) do
    if m.dead and type(m.guid) == "string" and string.find(asked, m.guid, 1, true) then
      local no, asking = M.no_way(obs, m)
      return no == nil or asking == true
    end
  end
  return false
end

function M.heard(peer, text)
  if text ~= "tobody" then return false end
  memory.to_far_body = { peer = peer, time = memory.now or 0 }
  return true
end

-- Our leader and every healer dead, and we can raise: what the healer does for a far body is ours
-- then. The dead wait for us as long as we live, and take the word to release from nobody else.
-- (Nordan's five, Scholomance, 28 Dec 2026, 21:29:19 to 21:39: tank and healer dead on the floor
-- below, the shaman alive 84 yards off, no healer by our list; ten minutes and not a word.)
function M.stand_in(obs, party)
  local raise = include("raid/raise")
  if type(party) ~= "table" or not raise.can(obs.class) or not raise.known(obs.class) then return false end
  local heard = type(memory.heard) == "table" and memory.heard or {}
  local function dead(name)
    if type(heard[name]) == "table" and heard[name].dead then return true end
    for _, m in ipairs(obs.party or {}) do
      if m.dead and type(m.name) == "string" and string.lower(m.name) == name then return true end
    end
    return false
  end
  if not party[1] or not dead(party[1]) then return false end
  if type(party.healer) == "string" and not dead(party.healer) then return false end
  for name, h in pairs(heard) do
    if type(h) == "table" and h.role == "healer" and not dead(name) then return false end
  end
  return true
end

-- One within the raise's reach that it can raise: that one first. (Ourmir, the Mana-Tombs,
-- 2026-12-26 22:42 to 22:53: two dead 122 yards apart, the healer midway. Within sixty yards
-- of one, the other was "far" and gone to, every four seconds; the raise begun and walked out of.)
function M.first(obs, reach)
  local raise = include("raid/raise")
  for _, m in ipairs(obs.party or {}) do
    if m.dead and m.guid and m.in_view ~= false and type(m.distance) == "number" and m.distance <= reach and
       not raise.refused(m.guid) and raise.cut_off(obs, m) == false and not M.barred(obs, m) then return m end
  end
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
         (m.distance > use.reach or include("raid/raise").cut_off(obs, m)) and (not best or m.distance < best.distance) then best = m end
    end
    if not best or M.first(obs, use.reach) then return false end
    local no = M.no_way(obs, best)
    if no then
      -- It showed itself while we walked: not a step farther.
      if memory.far_body.going and not memory.far_body.asking then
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
