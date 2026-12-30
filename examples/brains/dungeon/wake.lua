-- The tank does not walk from what is on us to one that stands by others not
-- yet in the fight: his walk to it wakes them. (The Horde 62s in the Blood
-- Furnace, 2026-12-25 20:30:39: five on us, and a Shadowmoon Warlock on its
-- beat joined from nineteen yards off, some eleven from two Summoners and an
-- Adept. At 20:30:44 the tank struck it, thirteen yards from where we fought;
-- at 20:30:46 those three joined, then two Felhounds; all five dead by
-- 20:32:04.) What is at hand comes first; it is taunted from where we stand,
-- and gone to when nothing else is left, or when it strikes one of ours.
local field = include("field")
local M = {}

local BESIDE = 8      -- yards: at our side already, no walk to it
local CALL = 20       -- yards from one not in the fight: too near it
local STRIKES = 6     -- yards from the one of ours it is on: it strikes them

local function placed(u) return type(u.x) == "number" and type(u.y) == "number" end

-- Those in view who are not in the fight.
local function not_in_it(obs, foes)
  local fighting, idle = {}, {}
  for _, u in ipairs(foes) do fighting[u.guid] = true end
  local sap = type(memory.sap) == "table" and memory.sap.held and memory.sap.guid or nil
  for _, u in ipairs(field.idle(obs)) do   -- those beyond a full list as well
    if field.real(u) and placed(u) and not field.in_fight(u) and not fighting[u.guid] and u.guid ~= sap then idle[#idle + 1] = u end
  end
  return idle
end

-- `foes` without those, and the first one left out (nil with none).
function M.leave(obs, foes)
  local idle = not_in_it(obs, foes)
  if #idle == 0 then return foes end
  local function strikes(u)
    for _, m in ipairs(obs.party or {}) do
      if m.guid and u.target and string.lower(m.guid) == string.lower(u.target) and placed(m) and field.gap(m, u) < STRIKES then return true end
    end
    return false
  end
  local out, left = {}, nil
  for _, u in ipairs(foes) do
    local by = false
    if placed(u) and (u.distance or 0) > BESIDE and not strikes(u) then
      for _, i in ipairs(idle) do
        if field.gap(u, i) <= CALL and math.abs((u.z or 0) - (i.z or 0)) < 10 then by = true break end
      end
    end
    if by then left = left or u else out[#out + 1] = u end
  end
  if #out == 0 then return foes end
  return out, left
end

-- Nor does a pet go to such a one. Whoever of us shoots it from our ground has sent the pet at it, some forty yards
-- into its camp. (Zul'Farrak, a Sandfury Shadowcaster at 1660 902 with three Witch Doctors nine to eleven yards from it:
-- Ragdan's five, 28 December 2026, 13:47:10 and 16:12:51, Tuldan's, 29 December, 18:18:43 and 21:00:54: "shooting back at" it two
-- seconds in, and at 7 to 12 seconds all three had joined, on none of us, while it had 94 to 98% of its health.)
-- It goes where one of ours stands beside it already, and at one that summons while it lives: that one is gone to.
function M.wakes(obs, u)
  if not placed(u) or (u.distance or 0) <= BESIDE then return false end
  local kind = include("callers")[u.entry]
  if type(kind) == "table" and kind.how == "summons" then return false end
  for _, m in ipairs(obs.party or {}) do
    if m.in_view and not m.dead and placed(m) and field.gap(m, u) <= BESIDE then return false end
  end
  for _, i in ipairs(not_in_it(obs, { u })) do
    if i.hostile and not i.dead and field.gap(u, i) <= CALL and math.abs((u.z or 0) - (i.z or 0)) < 10 then return true, i end
  end
  return false
end
-- Our own pet, as we are about to strike `u`: kept at our side if it would wake others there.
function M.pet(obs, u, say)
  if obs.class ~= 3 and obs.class ~= 9 or not rawget(wb, "pet") or not wb.pet() then return false end
  local wakes, by = M.wakes(obs, u)
  if not wakes or not include("class").pet_stay(obs) then return false end
  if memory.pet_waits ~= u.guid then
    memory.pet_waits = u.guid
    say(obs, string.format("the pet stays with us: %s, %.0f yards off, stands by %s, who is not in the fight", u.name or "?", u.distance or 0, by.name or "another"))
  end
  return true
end

-- Nothing at hand, and what is on us is still on its way: the tank waits for
-- it where it stands, when nobody else notices us here and somebody would
-- where it is. (The Cathedral, 2026-12-26 15:25:22: a Wizard came at us, the
-- tank went eight yards to meet it, into the notice of an Abbot 23 yards off;
-- it came with four more, then five from behind them, all five dead.) One that
-- has stood still longer than the game's global cooldown, a second and a half,
-- does not come: gone to as before.
-- Moving is another place than at the last look, not the client's word for it.
-- (The Deadmines, 2026-12-26 20:06 to 20:36: a Defias Taskmaster "moving" at
-- every look and 59.8 yards off at each; the five waited for it half an hour,
-- and a second five for another one from 20:20.)
-- Another place is one it has walked to: a second's walk from the last, by the
-- game's own pace (2.5 yards a second), within that second and a half.
-- (Scholomance, 2026-12-28 13:17:47 to past 13:26: an Unstable Corpse behind a
-- corner trembled between 24.5 and 24.7 yards from the tank, a new place at
-- every look; the five waited for it.)
local COOLDOWN = 1.5
local WALK = 2.5
-- `came`: they came at us, no pull of ours. Then whoever of them still runs to us
-- is let come, others by it or not: we keep where the healer sees us. (Ragdan,
-- Razorfen Downs, 2026-12-26 23:13:16, recording dgh-rfd-pk1: the second gong,
-- four Tomb Reavers running at us; the tank went 25 yards to meet the farther
-- two, out of the healer's sight, from 1,909 health to 832 in seven seconds
-- without a heal; dead eleven seconds after the first blow, then all five.)
function M.await(obs, foes, say, came)
  local a = memory.awaited
  if type(a) ~= "table" or type(a.at) ~= "table" or a.fight ~= memory.fighting then a = { at = {}, fight = memory.fighting } memory.awaited = a end
  local ours = field.ours(obs)
  local others = not_in_it(obs, foes)
  local by = #others > 0 and field.to_spare(obs, others, obs) > 0
  if #foes == 0 or not by and not came then return nil end
  local wakes, nearing
  if came then nearing = foes[1] end
  for _, u in ipairs(foes) do
    if not placed(u) or (u.distance or 0) <= BESIDE or not (u.target and ours[u.target]) then return nil end
    for _, m in ipairs(obs.party or {}) do
      if m.guid and string.lower(m.guid) == string.lower(u.target) and placed(m) and field.gap(m, u) < STRIKES then return nil end
    end
    local since = a.at[u.guid]
    if type(a.was) ~= "table" then a.was = {} end
    local was = a.was[u.guid]
    if type(a.from) ~= "table" then a.from = {} end
    local from = a.from[u.guid]
    if type(from) ~= "table" and type(was) == "table" then from = { x = was[1], y = was[2] } end
    if type(from) == "table" then a.from[u.guid] = from end
    local moved = not (type(from) == "table" and placed(from) and field.gap(from, u) < WALK)
    if moved then a.from[u.guid] = { x = u.x, y = u.y } end
    a.was[u.guid] = { u.x, u.y, u.distance }
    if type(a.near) ~= "table" then a.near = {} end
    if type(was) ~= "table" or type(was[3]) ~= "number" or type(a.near[u.guid]) ~= "number" or a.near[u.guid] > obs.time or u.distance < was[3] then a.near[u.guid] = obs.time end
    if obs.time - a.near[u.guid] > COOLDOWN then nearing = nil end
    if u.moving and moved or type(since) ~= "number" or since > obs.time then since = obs.time a.at[u.guid] = since end
    if obs.time - since > COOLDOWN then return nil end
    if by and field.to_spare(obs, others, u) <= 0 then wakes = wakes or u end
  end
  if not wakes and nearing then
    if a.said ~= "came" then
      a.said = "came"
      say(obs, string.format("%d come to us, the first %.0f yards off: let come to where we stand", #foes, nearing.distance or 0))
    end
    return nearing
  end
  if wakes and a.said ~= wakes.guid then
    a.said = wakes.guid
    say(obs, string.format("%s comes to us, %.0f yards off, in the notice of others: waited for here", wakes.name or "?", wakes.distance or 0))
  end
  return wakes
end

return M
