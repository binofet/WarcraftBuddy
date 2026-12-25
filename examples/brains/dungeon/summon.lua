-- A member risen far from the party is summoned back by the party's warlock.
--
-- A spirit healer puts one it raises at the graveyard nearest the BODY, not
-- the one it stood at (the server's own rule; the Alliance 33s' mage,
-- 2026-12-25 12:55:07: raised by the healer 350 yards from its four and set
-- down 2,058 yards away). No choice of healer mends that, and with the
-- sickness on us the road back alone is death. So:
--   the stray says "sum" to its party every five seconds and stands;
--   a warlock who can answers "sumyes", says "sumhold" to all and opens the
--   portal (Ritual of Summoning, a soul shard, two more to click it);
--   those by it stand, click it, and hold still until it closes.
-- Every part has an end: the stray waits only while it is answered, three
-- minutes at most; a hold lasts thirty seconds; a fight ends all of it.
local field, camp = include("field"), include("camp")
local M = {}
local RITUAL, SHARD = "Ritual of Summoning", 6265
local PORTAL = { [36727] = true, [194108] = true }   -- the ritual's portal; three users, the warlock among them

local function table_of(v, ...)   -- `v` if it is a table with numbers under these names, else nil
  if type(v) ~= "table" then return nil end
  for _, k in ipairs({ ... }) do if type(v[k]) ~= "number" then return nil end end
  return v
end

local function tell_all(party, me, text)
  for _, name in ipairs(party) do if name ~= me then wb.tell(name, text) end end
end

local function member_named(obs, name)
  for _, m in ipairs(obs.party or {}) do if string.lower(m.name or "") == name then return m end end
end

local function fight(obs)
  return obs.in_combat or #field.engaged(obs, field.ours(obs)) > 0
end

-- A word of ours from one of the party: true when it was one.
function M.heard(peer, text, party)
  if text ~= "sum" and text ~= "sumyes" and text ~= "sumhold" then return false end
  local ours = false
  for _, name in ipairs(party or {}) do if name == peer then ours = true end end
  if not ours then return true end   -- the word of a stranger: nothing done with it
  local now = memory.now or 0
  if text == "sum" then memory.sum_ask = { who = peer, time = now }
  elseif text == "sumhold" then memory.sum_hold = { who = peer, time = now }
  elseif table_of(memory.sum_stray, "since") then memory.sum_stray.yes = now end
  return true
end

-- The stray's part: true while it should stand and wait for a summons.
function M.ask(obs, party, me, say)
  local s = table_of(memory.sum_stray, "since")
  if not s or obs.time < s.since or obs.time - s.since > 1200 then
    s = { since = obs.time }
    memory.sum_stray = s
    say(obs, "far from ours: asking the party for a summons")
  end
  if s.over then return false end
  local yes = type(s.yes) == "number" and s.yes or nil
  if obs.time - s.since > 180 or obs.time - (yes or s.since) > 20 then
    s.over = true
    say(obs, yes and "no summons came: on by ourselves" or "nobody of ours can summon us: on by ourselves")
    return false
  end
  if type(s.asked) ~= "number" or obs.time < s.asked or obs.time - s.asked >= 5 then
    s.asked = obs.time
    tell_all(party, me, "sum")
  end
  return true
end

-- One of ours summons us: taken, out of a fight.
local function answer(obs, say)
  if not rawget(wb, "summon_offer") or obs.dead or obs.ghost or fight(obs) then return false end
  local from = wb.summon_offer()
  if not from then return false end
  for _, m in ipairs(obs.party or {}) do
    if m.guid == from then
      say(obs, "summoned by " .. tostring(m.name) .. ": taken")
      wb.accept_summon()
      memory.sum_stray = nil
      return true
    end
  end
  return false
end

-- The warlock's part.
local function open(obs, party, me, say)
  local ask = table_of(memory.sum_ask, "time")
  if not ask or type(ask.who) ~= "string" or obs.class ~= 9 or obs.time < ask.time or obs.time - ask.time > 12 then return false end
  local id = camp.known(RITUAL)
  local m = member_named(obs, ask.who)
  if not id or not m or not m.guid or m.dead or m.online == false or (type(m.distance) == "number" and m.distance < 100) then return false end
  local function yes()
    local t = memory.sum_told
    if type(t) ~= "number" or obs.time < t or obs.time - t >= 5 then
      memory.sum_told = obs.time
      wb.tell(ask.who, "sumyes")
    end
  end
  -- The portal open, or pressed for within two seconds: we stand.
  local pressed = memory.sum_cast
  if wb.channeling and wb.channeling() == id or type(pressed) == "number" and obs.time >= pressed and obs.time - pressed < 2 and not fight(obs) then
    yes()
    return true
  end
  local shard, by = false, 0
  for _, item in ipairs(obs.items or {}) do if item.entry == SHARD then shard = true end end
  for _, o in ipairs(obs.party) do
    if o.guid ~= m.guid and not o.dead and type(o.distance) == "number" and o.distance <= 40 then by = by + 1 end
  end
  if not shard or by < 2 or fight(obs) then return false end
  if (wb.cooldown(id) or 0) > 0 then return false end
  yes()
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if obs.moving then wb.stop() return true end
  if camp.press(obs, RITUAL, m.guid) then
    memory.sum_cast = obs.time
    tell_all(party, me, "sumhold")
    say(obs, string.format("a portal for %s, %s", m.name, type(m.distance) == "number" and string.format("%.0f yards off", m.distance) or "out of sight"))
  end
  return true
end

-- The part of those who stand by.
local function hold(obs, say)
  local h = table_of(memory.sum_hold, "time")
  if not h then return false end
  if obs.time < h.time or obs.time - h.time > 30 or fight(obs) then memory.sum_hold = nil return false end
  local portal
  for _, o in ipairs(obs.objects or {}) do
    if PORTAL[o.entry] and type(o.distance) == "number" and o.distance < 45 and (not portal or o.distance < portal.distance) then portal = o end
  end
  if not portal then
    -- Closed again, or none opened in twelve seconds: on with our own.
    if h.seen or obs.time - h.time > 12 then memory.sum_hold = nil return false end
    if obs.moving then wb.stop() end
    return true
  end
  h.seen = true
  if wb.channeling and wb.channeling() then return true end
  if portal.distance > 4 then
    if not obs.moving then wb.move_to(portal.x, portal.y, portal.z) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if type(h.clicked) ~= "number" or obs.time - h.clicked >= 4 then
    if not h.clicked then say(obs, "the portal: a hand to it") end
    h.clicked = obs.time
    wb.use_object(portal.guid)
  end
  return true
end

-- Every tick, for all of the party. True when the tick is ours.
function M.step(obs, party, me, say)
  if obs.dead or obs.ghost then return false end
  if answer(obs, say) then return true end
  return open(obs, party, me, say) or hold(obs, say)
end

return M
