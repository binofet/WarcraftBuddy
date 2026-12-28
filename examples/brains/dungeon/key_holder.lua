-- A shut door on our way wants a key (or Lockpicking) that the leader has not: the
-- leader names the door to the party, and whoever of us can open it goes up and does.
-- (Sevdan's and Hoxdan's fives, Scholomance, 28 Dec 2026, 02:55:44 and 02:59:24: before
-- the Viewing Room Door, whose key Rattlegore had left in Sevsyn's bag and in Hoxsyn's.
-- "no path: a shut door", two bosses behind it given up; one click by Hoxsyn, sent up
-- by hand at 03:00:12, opened it. Uther's finding.)
-- Asked only once the leader stands before it, out of a fight, and heeded only while the
-- asking goes on: nobody is sent ahead of the tank. (Ventok, rogue, Vendan's five, the same
-- door, 03:10:39 to 03:14:01: asked when the way was planned, went up alone, 68 yards from
-- the leader, into a living pack, and died there twice. Uther's finding.)
local camp = include("camp")
local M = {}
local WORD = "unlock"
local CLICK, AGAIN, CLICKS = 4, 8, 3   -- as shut_doors.lua
local CALL = 40                        -- ticks between two words, as for "by"
local BARRED = 180                     -- seconds one by the door is left to the tank: as before a full room (Thrall)
local HOLDS = 60                       -- ticks a word holds: as long as a member's own "hi" does in party.lua

-- The leader, at each walk that such a door bars.
function M.call(obs, o, wants, say)
  if obs.in_combat or type(o) ~= "table" or type(o.guid) ~= "string" then return end
  local c = memory.key_call
  if type(c) ~= "table" or c.guid ~= o.guid or type(c.at) ~= "number" or obs.tick < c.at then
    c = { guid = o.guid }
    memory.key_call = c
    say(string.format("%s wants %s, which we have not: whoever has it opens it", o.name or tostring(o.entry), tostring(wants)))
  end
  if c.at and obs.tick - c.at < CALL then return end
  c.at = obs.tick
  for _, m in ipairs(obs.party or {}) do
    if m.online ~= false and not m.dead and type(m.name) == "string" then wb.tell(string.lower(m.name), WORD .. " " .. o.guid) end
  end
end

-- True when the word was ours.
function M.heard(peer, text, leader)
  local guid = type(text) == "string" and string.match(text, "^" .. WORD .. " (%x+)$")
  if not guid then return false end
  if peer == leader then
    if not (type(memory.unlock) == "table" and memory.unlock.guid == guid) then memory.unlock = { guid = guid, n = 0 } end
    memory.unlock.word = memory.now or 0
  end
  return true
end

-- One who heard it, out of a fight. True while it takes our ticks.
function M.step(obs, say)
  local u = memory.unlock
  if u == nil then return false end
  local function over(why)
    if why then say(obs, why) end
    memory.unlock = nil
    return false
  end
  if type(u) ~= "table" or type(u.guid) ~= "string" or type(u.n) ~= "number" or type(u.word) ~= "number" then return over() end
  if obs.time < u.word or (obs.time - u.word) * 4 > HOLDS then return over(u.said and "the leader asks for the door no more: we stay with the others") end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  local o
  for _, x in ipairs(obs.objects or {}) do if x.guid == u.guid then o = x end end
  if not o or not o.ready then return over(o and u.said and (o.name or "the door") .. " is open") end
  if not u.said then
    if camp.may_use(obs, o) ~= true then return over() end   -- not we: the next word asks anew
    u.said = true
    say(obs, string.format("%s: we can open it, %.0f yards off", o.name or tostring(o.entry), o.distance or 0))
  end
  -- One that would notice us at the door, on our side of it: first the tank's.
  local field, doors, by = include("field"), include("shut_doors"), nil
  for _, x in ipairs(field.others(obs, {})) do
    if not by and field.to_spare(obs, { x }, { x = o.x, y = o.y, z = o.z }) <= 0 and not doors.beyond(o, x) then by = x end
  end
  local w = memory.unlock_wait
  if by then
    if type(w) ~= "table" or w.guid ~= o.guid or type(w.since) ~= "number" or obs.time < w.since then
      w = { guid = o.guid, since = obs.time }
      memory.unlock_wait = w
      say(obs, string.format("%s stands by %s: not up to it before that is dead, three minutes at most", by.name or tostring(by.entry), o.name or "the door"))
    end
    if obs.time - w.since < BARRED then return false end
  end
  if (obs.casting_spell or 0) > 0 then return true end   -- the lock under our hands
  if (o.distance or 0) > CLICK then
    if not obs.moving then
      local ok, why = wb.approach(o.guid, 3)
      if ok == false and not (type(why) == "string" and string.find(why, "planning", 1, true)) then return over("no way up to " .. (o.name or "the door")) end
    end
    return true
  end
  if obs.moving then wb.stop() return true end
  if type(u.at) == "number" and obs.tick >= u.at and obs.tick - u.at < AGAIN then return true end
  if u.n >= CLICKS then return over((o.name or "the door") .. " stays shut after three clicks") end
  u.n, u.at = u.n + 1, obs.tick
  wb.use_object(o.guid)
  return true
end

return M
