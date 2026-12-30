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
--   those by it stand, click it, and hold still until it closes;
--   what that leaves is a doorway for five minutes, and no summons yet: the
--   warlock, who has the stray selected, clicks the doorway, one more of ours
--   clicks the portal that comes of it, and five seconds later the stray is
--   asked. (Until 2026-12-25 we stopped at the doorway: dg5a, 17:04:35, three
--   hands to the portal, the doorway open at 17:04:41, nobody summoned.)
-- One who died on the way to a dungeon's door with the party inside asks too.
-- Every part has an end: the stray waits only while it is answered, three
-- minutes at most; a hold lasts thirty seconds; a fight ends all of it.
local field, camp = include("field"), include("camp")
local M = {}
local RITUAL, SHARD = "Ritual of Summoning", 6265
local DOORWAY, LAST = 194097, 179944   -- what the ritual leaves; the portal a click on it makes, two users
local PORTAL = { [36727] = true, [194108] = true, [LAST] = true }   -- the ritual's portal; three users, the warlock among them

local function nearest(obs, wanted)
  local best
  for _, o in ipairs(obs.objects or {}) do
    if wanted(o.entry) and type(o.distance) == "number" and o.distance < 45 and (not best or o.distance < best.distance) then best = o end
  end
  return best
end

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
-- `patience`: the seconds without an answer after which we go on (20).
function M.ask(obs, party, me, say, patience)
  local s = table_of(memory.sum_stray, "since")
  if not s or obs.time < s.since or obs.time - s.since > 1200 then
    s = { since = obs.time }
    memory.sum_stray = s
    say(obs, "far from ours: asking the party for a summons")
  end
  if s.over then return false end
  local yes = type(s.yes) == "number" and s.yes or nil
  if obs.time - s.since > 180 or obs.time - (yes or s.since) > (yes and 20 or patience or 20) then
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

-- Outside, the party inside, and we have died out here on the way to the door
-- at `door`: a summons is asked for, a minute at most, once for each death.
-- True while we stand for it. (dg5h's hunter, the Blood Furnace, 2026-12-25
-- 20:58:00, 21:07:38 and 21:16:21: dead three times among the Shattered Hand
-- 174 yards from the door, the warlock inside with three shards.)
function M.outside(obs, party, me, say, door)
  local fell = table_of(memory.sum_fell, "time", "map")
  if not fell or fell.map ~= obs.map or obs.time < fell.time or obs.time - fell.time > 1200 then return false end
  if obs.class == 9 or fight(obs) or field.gap(obs, door) < 60 then return false end
  local s = table_of(memory.sum_stray, "since")
  if s and s.since < fell.time then memory.sum_stray = nil end
  return M.ask(obs, party, me, say, 60)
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

-- Whether the last press of all was the ritual on this one, broken off by the
-- server as it began (40). It takes whom to summon from our selection; a
-- press that names one on another map it cancels at the first look (its
-- Spell::update). But our client has selected the one named, and that stays:
-- the next press names nobody. (Oulbel in the Slave Pens for Oulsyn outside,
-- 2026-12-26 08:20:37 to 08:20:47: six presses on Oulsyn, each broken off
-- within 24 ms, no shard and no cooldown spent; Oulsyn walked, and died.)
local function selected(obs, id, who)
  local b = table_of(memory.sum_for, "time")
  if not b or b.who ~= who or not b.named then return false end   -- the client does not say whom a press was on: noted at the press
  local last
  for _, p in ipairs(obs.presses or {}) do
    if type(p.id) == "number" and (not last or p.id > last.id) then last = p end
  end
  return last ~= nil and last.spell == id and last.stage == "failed" and last.reason == 40
end

-- One already with us: near, and on our floor. (It was a hundred yards until
-- 27 December 2026: two of ours lay fifty yards under the party.)
local BY, FLOOR = 40, 10   -- yards: as the ritual's own hands are counted below; more than any stair between two who stand together
function M.beside(obs, m)
  if type(m.distance) ~= "number" or m.distance > BY then return false end
  return type(m.z) ~= "number" or math.abs(m.z - obs.z) < FLOOR
end

-- A member who sees the leader above or below and has no way there: a summons
-- is asked for. Two looks five seconds apart have to say so. True while we
-- stand for it. (Stratholme, 2026-12-27 10:43 to 10:49: two under the floor
-- walked to and fro below the party, a warlock with three shards above.)
local LOOK = 20   -- ticks
function M.cut_off(obs, party, me, say)
  local lead = party[1] ~= me and member_named(obs, party[1])
  if not lead or lead.dead or not lead.in_view or type(lead.z) ~= "number" or type(lead.x) ~= "number" or math.abs(lead.z - obs.z) < FLOOR or
     obs.class == 9 or fight(obs) or obs.dead or obs.ghost then
    memory.sum_cut = nil
    return false
  end
  -- A portal wants three hands: two more have to be up there with the leader.
  -- Till then it may be a leap that each of us still has to make.
  local with = 0
  for _, m in ipairs(obs.party) do
    if m ~= lead and not m.dead and type(m.z) == "number" and type(m.x) == "number" and math.abs(m.z - lead.z) < FLOOR and field.gap(m, lead) <= BY then with = with + 1 end
  end
  if with < 2 then memory.sum_cut = nil return false end
  local c = table_of(memory.sum_cut, "tick", "n")
  if not c or obs.tick < c.tick or obs.tick - c.tick > 3 * LOOK then c = { tick = obs.tick, n = 0 } memory.sum_cut = c end
  if c.n < 2 then
    if obs.tick - c.tick < LOOK then return false end
    local way, why = wb.path(lead.x, lead.y, lead.z)
    if not way and why == "planning" then return false end
    -- Cut short beside the leader it is a way all the same: the map has holes.
    -- (A way's points are { x, y, z } by number. Read as .x they were nothing, and the rule failed each time it was
    -- needed: Rexhil, 29 Dec 2026, 17:41:19, and Puxhil, Zul'Farrak, 30 Dec, 01:13:33, thrown out of the party for it.)
    local last = way and way.partial and type(way.points) == "table" and way.points[#way.points]
    if way and (not way.partial or type(last) == "table" and type(last[1]) == "number" and field.gap({ x = last[1], y = last[2], z = last[3] }, lead) <= FLOOR) then memory.sum_cut = nil return false end
    c.tick, c.n = obs.tick, c.n + 1
    if c.n < 2 then return false end
    say(obs, string.format("no way to the leader, %.0f yards %s us", math.abs(lead.z - obs.z), lead.z > obs.z and "above" or "below"))
  end
  c.tick = obs.tick
  return M.ask(obs, party, me, say)
end

-- The warlock's part.
local function open(obs, party, me, say)
  local ask = table_of(memory.sum_ask, "time")
  if not ask or type(ask.who) ~= "string" or obs.class ~= 9 or obs.time < ask.time or obs.time - ask.time > 12 then return false end
  local id = camp.known(RITUAL)
  local m = member_named(obs, ask.who)
  if not id or not m or not m.guid or m.dead or m.online == false or M.beside(obs, m) then return false end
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
  local by = 0
  for _, o in ipairs(obs.party) do
    if o.guid ~= m.guid and not o.dead and type(o.distance) == "number" and o.distance <= 40 then by = by + 1 end
  end
  -- The doorway of a ritual begun for this one: clicked, and again after ten
  -- seconds. Only for the one it was begun for, who is still selected.
  local begun = table_of(memory.sum_for, "time")
  local door = begun and begun.who == ask.who and obs.time >= begun.time and obs.time - begun.time < 290 and
               nearest(obs, function(e) return e == DOORWAY end)
  if door and by >= 1 and not fight(obs) then
    yes()
    if wb.channeling and wb.channeling() then return true end
    if door.distance > 4 then
      if not obs.moving then wb.move_to(door.x, door.y, door.z) end
      return true
    end
    if wb.mounted and wb.mounted() then wb.dismount() return true end
    if obs.moving then wb.stop() return true end
    if type(begun.clicked) ~= "number" or obs.time - begun.clicked >= 10 then
      if not begun.clicked then say(obs, "the doorway stands open: calling " .. tostring(m.name)) end
      begun.clicked = obs.time
      tell_all(party, me, "sumhold")
      wb.use_object(door.guid)
    end
    return true
  end
  local shard = false
  for _, item in ipairs(include("camp").holdings(obs)) do if item.entry == SHARD then shard = true end end
  if not shard or by < 2 or fight(obs) then return false end
  if (wb.cooldown(id) or 0) > 0 then return false end
  yes()
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if obs.moving then wb.stop() return true end
  local known = selected(obs, id, ask.who)
  if camp.press(obs, RITUAL, not known and m.guid or nil) then
    memory.sum_cast = obs.time
    memory.sum_for = { who = ask.who, time = obs.time, named = not known }
    tell_all(party, me, "sumhold")
    say(obs, string.format("a portal for %s, %s%s", m.name, type(m.distance) == "number" and string.format("%.0f yards off", m.distance) or "out of sight",
                           known and ", pressed without the name: on another map" or ""))
  end
  return true
end

-- The part of those who stand by.
local function hold(obs, say)
  local h = table_of(memory.sum_hold, "time")
  if not h then return false end
  if obs.time < h.time or obs.time - h.time > 30 or fight(obs) then memory.sum_hold = nil return false end
  local portal = nearest(obs, function(e) return PORTAL[e] end)
  if portal and portal.entry == LAST then h.last = true end
  -- The doorway, and the last portal not seen yet: we stand by for it.
  if not portal and not h.last and nearest(obs, function(e) return e == DOORWAY end) then
    h.seen = true
    if obs.moving and not (wb.channeling and wb.channeling()) then wb.stop() end
    return true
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
  if h.at ~= portal.guid then h.at, h.clicked = portal.guid, nil end
  if type(h.clicked) ~= "number" or obs.time - h.clicked >= 4 then
    if not h.clicked then say(obs, "the portal: a hand to it") end
    h.clicked = obs.time
    wb.use_object(portal.guid)
  end
  return true
end

-- Every tick, for all of the party. True when the tick is ours.
function M.step(obs, party, me, say)
  if obs.dead or obs.ghost then
    memory.sum_fell = { time = obs.time, map = obs.map }
    return false
  end
  if answer(obs, say) then return true end
  return open(obs, party, me, say) or hold(obs, say)
end

return M
