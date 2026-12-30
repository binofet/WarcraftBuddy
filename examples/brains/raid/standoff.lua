-- One who must be fought alone has another of his kind near: where the raid waits, and until when.
--
--   standoff.begin(memory, obs, one)          `one` is waited for from now on
--   standoff.step(memory, obs, kin, back)     kin: the living of his kind, each with guid, x, y; back(yards) as field.back
--                                             returns "go" and a place, "stay", or nil: nobody is waited for (any more)
--
-- The wait used to be one tick long: a step back, the Guardian out of reach, a step forward again. So the
-- twenty walked to and fro in the middle of the Guardians' field for 78 and 65 seconds, until one came to
-- them with two more near, and both times all died (29 Dec 23:53:11 and 30 Dec 00:04:50).
local M = {}
M.ROOM = 100                                           -- yards: from 68 one was in the fight in fifteen seconds (25 Dec 06:20), as at a pull
local STEPS = { 0, 30, 60, 80, 110, 140, 170, 200, 230 }      -- back along our way; those of the pull (80 to 170), and between and beyond

local function nearest(kin, p, but)
  local best
  for _, u in ipairs(kin) do
    if u.guid ~= but then
      local d = math.sqrt((u.x - p.x) ^ 2 + (u.y - p.y) ^ 2)
      if not best or d < best then best = d end
    end
  end
  return best
end

-- The first place back with none of them within ROOM; with none such, the one farthest from them.
function M.place(kin, here, back)
  local best, most
  for _, s in ipairs(STEPS) do
    local p = s == 0 and here or back(s)
    local n = p and (nearest(kin, p) or math.huge)
    if n and (not most or n > most) then best, most = p, n end
    if most and most >= M.ROOM then break end
  end
  return best and { x = best.x, y = best.y, z = best.z }, most
end

function M.begin(memory, obs, one)
  local o = memory.standoff
  if not o or o.guid ~= one.guid or obs.tick < o.at then memory.standoff = { guid = one.guid, entry = one.entry, at = obs.tick } end
end

function M.step(memory, obs, kin, back)
  local o = memory.standoff
  if not o then return nil end
  if obs.tick < o.at then memory.standoff = nil return nil end      -- the client was started anew
  local one
  for _, u in ipairs(kin) do if u.guid == o.guid then one = u end end
  local there = o.p and (obs.x - o.p.x) ^ 2 + (obs.y - o.p.y) ^ 2 < 6 ^ 2
  if one and (nearest(kin, one, one.guid) or math.huge) >= M.ROOM or not one and there then memory.standoff = nil return nil end
  -- Another place only when we stand at this one, or have none: a way back begun is walked to its end.
  if not o.p or there and (nearest(kin, obs) or math.huge) < M.ROOM and obs.tick - (o.chosen or 0) >= 20 then
    o.p, o.room = M.place(kin, obs, back)
    o.chosen, o.new = obs.tick, true
    there = o.p and (obs.x - o.p.x) ^ 2 + (obs.y - o.p.y) ^ 2 < 6 ^ 2
  end
  if o.p and not there then return "go", o.p end
  return "stay"
end

return M
