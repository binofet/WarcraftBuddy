-- A boss that keeps changing its place is not finished off where no way leads to
-- its body: we wait until it has moved on. (Archmage Arugal, Shadowfang Keep:
-- dead on the ledge at -103 2122, ten yards above the floor, and never looted, by
-- Degdan's five on 2026-12-27 at 11:24:20 and by the Horde's in dg4h-sfk-pk2.)
--
-- KNOWN is measured in six recordings of our own (dg4h run1, next, pk1, pk2, pk3;
-- dga-sfk-pk2): 28 changes of place, each with one of three spells, every 13.0 to
-- 13.1 seconds; with 7587 he stands on that ledge. Any other boss is learned in
-- the fight itself: from its first two changes, how long it stays.
--
-- How near death is too near: what we have taken from it at most in the time
-- between two changes, reckoned on what is left until the next. No share of its
-- health is chosen. Harm over time works on after we stop (Arugal's last 432
-- health on that ledge was nothing else), so none is laid on it once it may die
-- of it in this stay or the next.
--
-- Each of us reckons alone, from what all of us see alike. The rest of the fight
-- goes on: heals, the others in it, defence. It ends when it moves; when it did
-- not move on when due; when one of ours is dead, or has no more health left than two of
-- the heaviest blows dealt us in this fight: one falls while the heal is on its way.
local M = {}

local KNOWN = { [4275] = { gap = 13.1, spells = { [7136] = true, [7586] = true, [7587] = true } } }
local GALLOP = 14      -- yards a second: the fastest riding there is (100% over 7). Quicker is no walk
local LATE = 0.75      -- seconds: the change itself takes a quarter (its cast), and two ticks of ours to see it

local function book(obs)
  local b = memory.held_back
  if type(b) ~= "table" or type(b.on) ~= "table" or type(b.tick) ~= "number" or obs.tick < b.tick or type(b.heavy) ~= "number" then
    b = { on = {}, heavy = 0 }
    memory.held_back = b
  end
  b.tick = obs.tick
  return b
end

local function gap3(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

-- When it last changed its place by a spell we know of, or nil.
local function changed_by_spell(obs, u, known, since)
  if not known or not rawget(wb, "casts") then return nil end
  local at
  for _, c in ipairs(wb.casts(u.guid, math.max(obs.time - since, 0) + 1) or {}) do
    if c.went and known.spells[c.spell] then
      local t = obs.time - (c.ago or 0)
      if not at or t > at then at = t end
    end
  end
  return at
end

local function in_danger(obs, heavy)
  if (obs.health or 1) <= 2 * heavy then return "we ourselves" end
  for _, m in ipairs(obs.party or {}) do
    if m.dead then return tostring(m.name) .. " is dead" end
    if type(m.health) == "number" and (m.max_health or 0) > 0 and m.in_view ~= false and m.health <= 2 * heavy then return tostring(m.name) .. " is badly hurt" end
  end
end

local function end_hold(obs, f, u, why, say)
  if f.held and say then
    say(obs, string.format("%s: %s after %.0f s, health %d: finished off now", u.name or tostring(u.entry), why, obs.time - f.held, u.health or 0))
  end
  f.held = nil
end

-- Every tick, with those in the fight. `say`: only the one who speaks for us.
function M.watch(obs, foes, say)
  local b = book(obs)
  b.spare, b.lasting = nil, nil
  if #foes == 0 and not obs.in_combat then memory.held_back = nil return nil end
  if type(obs.time) ~= "number" then return nil end
  local ours = { [obs.guid or 0] = true }
  for _, m in ipairs(obs.party or {}) do if m.guid then ours[m.guid] = true end end
  local last = type(b.time) == "number" and b.time <= obs.time and b.time or obs.time
  b.time = obs.time
  local list = rawget(wb, "blows") and obs.time > last and wb.blows(obs.time - last)
  for _, h in ipairs(type(list) == "table" and list or {}) do
    if h.kind ~= "heal" and ours[h.to] and not ours[h.by] and (h.amount or 0) > b.heavy then b.heavy = h.amount end
  end
  for _, u in ipairs(foes) do
    if not u.dead and not u.is_player and (u.health or 0) > 0 and type(u.x) == "number" and type(u.y) == "number" and type(u.z) == "number" then
      local known = KNOWN[u.entry]
      local f = b.on[u.guid]
      if type(f) ~= "table" or type(f.health) ~= "number" or type(f.time) ~= "number" then
        f = { health = u.health, time = obs.time, x = u.x, y = u.y, z = u.z, taken = 0, most = 0, since = obs.time, gap = known and known.gap }
        b.on[u.guid] = f
      end
      if u.health < f.health then f.taken = f.taken + f.health - u.health end
      f.health = u.health
      -- A change of place: a spell known for it, or farther than anything rides.
      local at = changed_by_spell(obs, u, known, f.time)
      if at and at <= f.since + 1 then at = nil end      -- that one is counted
      local far = gap3(f, u)
      if not at and far > 5 and far > GALLOP * (obs.time - f.time + 0.25) and obs.time > f.since + 1 then at = obs.time end
      f.x, f.y, f.z, f.time = u.x, u.y, u.z, obs.time
      if at then
        f.most = math.max(f.most, f.taken)      -- the stretch from the pull to the first change counts too: it is all we know then
        if f.moved and not known then f.gap = math.max(f.gap or 0, at - f.since) end
        end_hold(obs, f, u, "it has moved on", say)
        f.moved, f.since, f.taken, f.no_way, f.let = (f.moved or 0) + 1, at, 0, nil, nil
      end
      if f.gap then
        local left = f.since + f.gap - obs.time
        local most = math.max(f.most, f.taken)
        -- Known, or a place without a way seen in this fight: no harm that outlasts the stay.
        if (known or f.ledge) and (most == 0 or u.health <= most * (math.max(left, 0) + f.gap) / f.gap) then b.lasting = b.lasting or {} b.lasting[u.guid] = true end
        if f.moved then
          if f.no_way == nil then
            local way = wb.path(u.x, u.y, u.z)
            if type(way) == "table" then f.no_way = way.partial and true or false f.ledge = f.ledge or f.no_way end
          end
          if f.no_way and not f.let then
            local danger = in_danger(obs, b.heavy)
            if left < -LATE then
              f.let = true
              end_hold(obs, f, u, "it has not moved on", say)
            elseif danger and (f.held or u.health <= most * left / f.gap) then
              f.let = true
              if f.held then end_hold(obs, f, u, danger, say)
              elseif say then say(obs, string.format("%s stands where no way leads, but %s: finished off all the same", u.name or tostring(u.entry), danger)) end
            elseif f.held or u.health <= most * left / f.gap then
              if not f.held then
                f.held = obs.time
                if say then
                  say(obs, string.format("%s, health %d, stands where no way leads to its body: not finished off until it moves, in %.0f s", u.name or tostring(u.entry), u.health, math.max(left, 0)))
                end
              end
              b.spare = u.guid
              memory.avoid = type(memory.avoid) == "table" and memory.avoid or {}
              memory.avoid[u.guid] = obs.tick + 2      -- passed over by all who choose (class.lua, avoided)
            end
          end
        end
      end
    end
  end
  return b.spare
end

function M.is(guid)
  local b = memory.held_back
  return type(b) == "table" and guid ~= nil and b.spare == guid
end

-- Whether a spell may go at it (class.lua, c.cast). Its casts are still broken, by what does no harm.
local HARM = { [2] = true, [9] = true, [17] = true, [31] = true, [58] = true, [121] = true }      -- effects: harm by a spell, leech, the weapon's
local LASTS = { [3] = true, [53] = true, [89] = true }      -- auras: harm over time, leech, a share of health
function M.bars(guid, f)
  local b = memory.held_back
  if type(b) ~= "table" or type(f) ~= "table" or guid == nil then return false end
  local lasting = type(b.lasting) == "table" and b.lasting[guid]
  if b.spare ~= guid and not lasting then return false end
  for i = 1, 3 do
    if LASTS[f.auras and f.auras[i] or 0] then return true end
    if b.spare == guid and HARM[f.effects and f.effects[i] or 0] then return true end
  end
  return b.spare == guid and f.name == "Shoot"
end

-- What we had begun on it: swing, shots, pet, and the cast on its way, not a healer's.
function M.quiet(obs, class, healer)
  local guid = memory.held_back.spare
  if obs.attack_target == guid and obs.attacking ~= false then wb.stop_attack() end
  class.pet_back(obs)
  local f = not healer and obs.casting_spell and wb.spell(obs.casting_spell)
  if type(f) == "table" and M.bars(guid, f) and memory.held_back.cancelled ~= obs.casting_spell and rawget(wb, "cancel") then
    memory.held_back.cancelled = obs.casting_spell
    wb.cancel(obs.casting_spell)
  end
  -- Shots repeat by themselves and end only when it is no longer before us.
  for _, u in ipairs(obs.units or {}) do
    if u.guid == guid and not healer and math.abs(u.bearing or math.pi) < math.pi / 2 and not obs.moving and rawget(wb, "face") then
      wb.face((math.atan2(u.y - obs.y, u.x - obs.x) + math.pi) % (2 * math.pi))
    end
  end
end

return M
