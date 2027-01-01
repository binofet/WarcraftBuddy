-- Bringing back the dead out of a fight, for a party of five or a raid.
--
--   raise.run(obs, own)     one who can raise does; `own`: a number of its own, so two take different ones
--   raise.can(class)        whether that class can raise at all
--   raise.bars              set by the raid where there is lava: (obs, body, yards) -> no going that near
--   raise.offered(obs)      a spell to raise us is waiting: taken. True when it was
local camp = include("dungeon/camp")
local allies = include("raid/allies")
local M = {}
local SPELL = { [2] = "Redemption", [5] = "Resurrection", [7] = "Ancestral Spirit", [11] = "Revive" }

function M.can(class) return SPELL[class] ~= nil end
-- And this one of us has learned it.
function M.known(class) return SPELL[class] ~= nil and camp.known(SPELL[class]) and true or false end

-- The newest press of that spell (of any, with none named) was refused for want of sight.
function M.unseen(obs, spell)
  local last
  for _, p in ipairs(obs.presses or {}) do
    if (not spell or p.spell == spell) and p.age and p.age < 2 and (not last or p.age < last.age) then last = p end
  end
  return last ~= nil and last.stage == "failed" and last.reason == 47
end

-- On another floor: far more over or under us than beside us. The way there may
-- be the whole round (Blackwing Lair: the hall lies thirty yards over the way
-- in, and the raised climbed back up to it by the ramp, 18:44).
function M.other_floor(obs, u)
  if not (u.z and obs.z and u.x and obs.x) then return false end
  local up = math.abs(u.z - obs.z)
  return up > 12 and up > 0.6 * math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
end

-- A body on another floor, and the way there is a round. A steep stair is none: a whole way on foot, no more than half
-- as long again as the straight line (far_body.lua's own measure of a round), leads up to it. (Degdan's five on the stair
-- of Zul'Farrak, 1 January 2027, 03:49:39 to 12:58: two dead 25 yards over the priest and 26 beside, 36 on foot and in
-- sight; "another floor", so never raised, and within our reach, so never told to release. Nine hours.)
-- nil: not known yet, the way is being asked (body_way.lua): then neither raised nor told to release.
function M.cut_off(obs, u)
  if not M.other_floor(obs, u) then return false end
  local way, why = include("dungeon/body_way").to(obs, u)
  if not way and why == "planning" then return nil end
  return not (type(way) == "table" and not way.partial and type(way.length) == "number" and
              way.length <= 1.5 * math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2 + (u.z - obs.z) ^ 2))
end

-- Refused three times from on top of it: nobody tries that body again.
function M.refused(guid) return memory.raise_refused ~= nil and (memory.raise_refused[guid] or 0) >= 3 end

-- On the body by the ground's measure too: one lay 2.75 yards under our feet, through the floor,
-- and by the straight line nobody was ever on it (25 Dec 14:52).
-- And one that lies against a wall is reached no nearer than the ground lets us: told to go to it,
-- we stood where we were. (Oulmir over Oulbel, the Mana-Tombs, 26 Dec 22:35 to 22:40: 2.9 yards off,
-- a way of 0 yards, refused for want of sight each time, none of it counted, and five waited.)
local function on(obs, u)
  local n = type(memory.raise_near) == "table" and memory.raise_near[u.guid]
  if type(n) == "table" and n.stuck and n.x == obs.x and n.y == obs.y then return true end
  return u.distance <= 2.5 or u.x ~= nil and obs.x ~= nil and u.distance < 12 and (u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2 <= 2.5 ^ 2
end
function M.run(obs, own)
  local spell = SPELL[obs.class]
  if not spell or obs.in_combat or not camp.known(spell) then return false end
  local dead = {}
  for _, u in ipairs(allies.list(obs, M.reach or 60)) do
    -- Up again: what was refused on that body does not count for the next.
    if not u.dead and memory.raise_refused then memory.raise_refused[u.guid] = nil end
    if not u.dead and type(memory.raise_near) == "table" then memory.raise_near[u.guid] = nil end
    -- The one whose raise is under way stays, whatever is asked about it meanwhile.
    local at = memory.raising == u.guid and type(memory.raised) == "table" and memory.raised[u.guid]
    if u.dead and (type(at) == "number" and obs.tick >= at and obs.tick - at < 48 or M.cut_off(obs, u) == false) then dead[#dead + 1] = u end
  end
  if #dead == 0 then return false end
  table.sort(dead, function(a, b) return a.guid < b.guid end)
  memory.raised, memory.hidden = memory.raised or {}, memory.hidden or {}
  -- Near, but behind a wall (Degmir, the Stockade, 23 Dec 2026 10:44: fourteen
  -- yards off, refused for want of sight again and again): step up to that one.
  local hidden, one = memory.hidden, memory.raising
  if one and M.unseen(obs, camp.known(spell)) then
    hidden[one], memory.raised[one], memory.raising = obs.tick, nil, nil
    -- Refused on the body itself, three times: said, and that one is left to release (M.refused).
    -- A priest pressed it from 4.6 yards for seventeen minutes, refused each time (25 Dec 00:23).
    for _, u in ipairs(dead) do
      if u.guid == one and on(obs, u) then
        memory.raise_refused = memory.raise_refused or {}
        local n = (memory.raise_refused[one] or 0) + 1
        memory.raise_refused[one] = n
        if n == 3 and M.told then M.told(obs, u) end
        if n == 3 then wb.log(string.format("RAISE refused three times on the body of %s: it must release", u.name or "one of us")) end
      end
    end
  end
  -- Just begun: it does not show as our cast for a tick, and "nobody to raise" in that tick let the
  -- rule for those far behind the leader walk us out of it. Every raise of four of us on one of
  -- ours was broken off after a quarter of a second, for four minutes (25 Dec 14:52 to 14:56).
  local begun = memory.raising and memory.raised[memory.raising]
  if begun and obs.tick > begun and (obs.tick - begun <= 3 or obs.tick - begun < 48 and obs.casting_spell == camp.known(spell)) then return true end
  -- Cast to the end and nobody rose: the server drops an unseen body without a word
  -- (24 Dec 13:18, seven casts by five of us from twenty-five yards). Up to it as well.
  local since = one and memory.raised[one]
  if since and not obs.casting_spell and obs.tick >= since + 52 then
    for _, u in ipairs(dead) do
      if u.guid == one and u.distance > 5 then hidden[one], memory.raised[one], memory.raising = obs.tick, nil, nil end
    end
  end
  for i = 0, #dead - 1 do
    local u = dead[((own or 0) + i) % #dead + 1]
    local at = memory.raised[u.guid]
    local step = hidden[u.guid] and obs.tick >= hidden[u.guid] and obs.tick - hidden[u.guid] < 240 and u.distance > 2 and not on(obs, u)
    local barred = M.bars and (u.distance > 28 or step) and M.bars(obs, u, u.distance > 28 and 24 or 1)      -- the way to it is lava
    if not (at and obs.tick >= at and obs.tick - at < 60) and not M.refused(u.guid) and not barred then
      if u.distance > 28 then
        if not obs.moving then wb.approach(u.guid, 24) end
        return true
      end
      -- Onto the body itself: five yards off, over an edge, is out of sight still.
      if step then
        if obs.moving then return true end
        if type(memory.raise_near) ~= "table" then memory.raise_near = {} end
        local n = memory.raise_near[u.guid]
        -- A second after the order (four ticks) we stand on the same spot.
        if type(n) == "table" and n.x == obs.x and n.y == obs.y and obs.tick >= n.tick + 4 and
           not (rawget(wb, "swimming") and wb.swimming() == true) then n.stuck = true return true end   -- in water: dungeon/to_body.lua's
        local _, why = wb.approach(u.guid, 1)
        if why ~= "planning" and not (type(n) == "table" and n.x == obs.x and n.y == obs.y and obs.tick >= n.tick) then
          memory.raise_near[u.guid] = { x = obs.x, y = obs.y, tick = obs.tick }
        end
        return true
      end
      -- Too little mana for it: drink, and come back to it.
      if obs.power < obs.max_power * 0.3 and camp.consume(obs, true) then return true end
      local moving = obs.moving
      if camp.press(obs, spell, u.guid) then
        if not moving then memory.raised[u.guid], memory.raising = obs.tick, u.guid end
        return true
      end
      return obs.casting_spell ~= nil
    end
  end
  return false
end

function M.offered(obs)
  if not wb.resurrect_offer then return false end
  local guid, who = wb.resurrect_offer()
  if not guid then return false end
  if memory.raise_offer ~= guid then wb.log("raised by " .. tostring(who)) end
  memory.raise_offer = guid
  wb.accept_resurrect()
  return true
end

return M
