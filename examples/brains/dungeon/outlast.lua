-- The healer is dry: does the tank outlast those on us without what he keeps
-- for the worst? Reckoned from this fight alone, no number of our own: what
-- those alive deal him a second against his health, and what they have lost a
-- second against theirs. (The Mana-Tombs, 2026-12-27: Shield Wall pressed at
-- 03:16:27 on the road for one Bone Crawler, the fight over in 11 seconds with
-- him at 92%; at 03:30:50 he was dead at Pandemonius without it. In the
-- whole logs of five parties up to then it went 345 times for a dry healer; 330 of
-- those fights ended with "over", 264 with him above 70% health.)
-- Not known counts as no: then it is pressed, as before.
local M = {}

local function book()
  local b = memory.outlast
  if type(b) ~= "table" or b.fight ~= memory.fighting or type(b.on) ~= "table" or type(b.lost) ~= "number" then
    b = { fight = memory.fighting, on = {}, lost = 0 }
    memory.outlast = b
  end
  return b
end

-- The leader, every tick of a fight.
function M.watch(obs, foes)
  local b = book()
  local last = type(b.time) == "number" and b.time <= obs.time and b.time or obs.time
  b.began = type(b.began) == "number" and b.began <= obs.time and b.began or obs.time
  b.time = obs.time
  for _, u in ipairs(foes) do
    local f = b.on[u.guid]
    if type(f) ~= "table" then f = { dealt = 0, health = u.health or 0 } b.on[u.guid] = f end
    if (u.health or 0) < f.health then b.lost = b.lost + f.health - (u.health or 0) end
    f.health = u.health or 0
  end
  local list = rawget(wb, "blows") and obs.time > last and wb.blows(obs.time - last)
  for _, h in ipairs(type(list) == "table" and list or {}) do
    local f = b.on[h.by]
    -- Its first blow only starts its clock: its walk to us is no time of
    -- striking, and counted as such made a late comer seem weak (Varian).
    if f and h.to == obs.guid and h.kind ~= "heal" then
      if type(f.first) ~= "number" then f.first = obs.time else f.dealt = f.dealt + (h.amount or 0) end
    end
  end
end

-- True when they fall before he would. `aside`: who is out of the fight, by guid.
function M.yes(obs, foes, aside, say)
  local b = book()
  if type(b.began) ~= "number" or obs.time <= b.began or b.lost <= 0 then return false end
  local deal, left = 0, 0
  for _, u in ipairs(foes) do
    if not u.dead and not aside[u.guid] then
      local f = b.on[u.guid]
      -- One that has not struck him twice yet: what it deals is not known.
      if type(f) ~= "table" or type(f.first) ~= "number" or f.dealt <= 0 or obs.time <= f.first then return false end
      deal, left = deal + f.dealt / (obs.time - f.first), left + (u.health or 0)
    end
  end
  if deal <= 0 then return false end
  local his, theirs = (obs.health or 0) / deal, left / (b.lost / (obs.time - b.began))
  if his <= theirs then return false end
  if not b.said then
    b.said = true
    say(string.format("the healer is dry, and nothing pressed for it: they fall in %.0f s, I would in %.0f", theirs, his))
  end
  return true
end

return M
