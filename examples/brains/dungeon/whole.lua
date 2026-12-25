-- Whether the party is whole enough to pull. The Horde 61s (Hellfire
-- Ramparts, 2026-12-25 13:18:23): the tank, a third of his health gone with
-- Resurrection Sickness, pulled two casters with his healer in Thrallmar, 737
-- yards off; three dead. One on another map and not by the door is on no list
-- of those waited for.
local camp = include("camp")
local M = {}

local MOST = 600   -- seconds: the sickness' own length; no wait is longer

-- Why the leader does not pull yet, or nil: the healer heard on another map
-- and no other healer here, or the sickness on the tank or on the healer. Ten
-- minutes at most in all, said; then as before, until the party is whole again.
function M.lacks(obs, party, me, say)
  local why
  local here_one, away
  for _, name in ipairs(party) do
    local h = name ~= me and type(memory.heard) == "table" and memory.heard[name]
    if type(h) == "table" and h.role == "healer" and type(h.time) == "number" and obs.time - h.time < 15 then
      if h.map == obs.map then here_one = name else away = away or name end
    end
  end
  if away and not here_one then why = away .. " elsewhere" end
  if not why and camp.aura(obs.guid, "Resurrection Sickness") then why = "tank sick" end
  if not why and here_one then
    for _, m in ipairs(obs.party or {}) do
      if string.lower(m.name or "") == here_one and m.guid and camp.aura(m.guid, "Resurrection Sickness") then why = here_one .. " sick" end
    end
  end
  local w = memory.whole
  if not why then memory.whole = nil return nil end
  if type(w) ~= "table" or type(w.since) ~= "number" or obs.time < w.since then
    w = { since = obs.time }
    memory.whole = w
    say(obs, string.format("no pull yet: %s; ten minutes at most", why))
  end
  if obs.time - w.since < MOST then return why end
  if not w.over then
    w.over = true
    say(obs, string.format("ten minutes and still %s: on as we are", why))
  end
  return nil
end

-- How far the leader is from us on foot, for a member outside: across a
-- dungeon's door the two maps' places say nothing about each other, so the
-- yards to the door. (13:17:01: the leader through the door, the healer 30
-- yards from it, "the leader 1745 yards off", home by the stone.) Nil: not known.
function M.lead_yards(obs, here, name, frame)
  local map
  local st, h = memory.orders, type(memory.heard) == "table" and memory.heard[name]
  if type(h) == "table" and type(h.time) == "number" and obs.time - h.time < 15 then map = h.map end
  if type(st) == "table" and type(st.time) == "number" and obs.time >= st.time and obs.time - st.time < 15 and type(st.map) == "number" then map = st.map end
  if map ~= nil and map ~= obs.map then
    local out = here and here.outside
    local door = out and out.map == obs.map and (out.door or out.meet)
    if here and map == here.map and door and type(door.x) == "number" and type(door.y) == "number" then
      return math.sqrt((door.x - obs.x) ^ 2 + (door.y - obs.y) ^ 2)
    end
    return nil
  end
  return frame and type(frame.distance) == "number" and frame.distance or nil
end

return M
