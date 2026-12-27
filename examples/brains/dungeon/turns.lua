-- One that becomes something bigger if it lives (the row's `turns`, by its entry):
-- before all others, wherever it stands within our reach, and no longer asleep than
-- another such is awake.
-- (Nexus-Prince Shaffar, the Mana-Tombs, 2026-12-27 04:31:12 to 04:32:07, recording
-- dg5a-tombs-pk4. Three Ethereal Beacons, 3,549 health each, stand by him. One was
-- killed at 19 seconds. The other two, with 663 and 2,433 left, were gone at 21 and two
-- Ethereal Apprentices stood there, 7,097 each; one of the two had been asleep. From
-- the tenth second to the twentieth 9,810 of our damage had gone to him, 88,056
-- health: the Beacon we were on stood 17 yards from our ground and "hung back".
-- Another, come at 11 seconds and put to sleep, turned at 38. All five died, he at 65%.)
local M = {}
M.GROUND = 20   -- yards from where we fight: as far as the others go from it (party.lua, the leash)

function M.is(here, u)
  return type(here) == "table" and type(here.turns) == "table" and type(u) == "table" and here.turns[u.entry or 0] == true
end

-- Those of this kind in the fight, from all in view: one asleep has no target and is
-- in no list of foes.
local function such(here, obs, field)
  local list = {}
  if type(here) ~= "table" or type(here.turns) ~= "table" then return list end
  for _, u in ipairs(obs.units or {}) do
    if M.is(here, u) and u.hostile and not u.dead and (u.health or 0) > 0 and field.in_fight(u) and type(u.x) == "number" then list[#list + 1] = u end
  end
  return list
end

-- `list`: those we may strike. With those of this kind that stand off within reach,
-- but not the sleeper.
function M.with(here, obs, list, anchor, sleeper, field)
  if not anchor then return list end
  local have, more = {}, nil
  for _, u in ipairs(list) do have[u.guid] = true end
  for _, u in ipairs(such(here, obs, field)) do
    if not have[u.guid] and u.guid ~= sleeper and field.gap(u, anchor) <= M.GROUND then
      if not more then more = {} for _, c in ipairs(list) do more[#more + 1] = c end end
      more[#more + 1] = u
    end
  end
  return more or list
end

-- Whom to strike: the one we are on if it is such, else the one with the least left.
function M.first(here, foes, now, avoided)
  if type(here) ~= "table" or type(here.turns) ~= "table" then return nil end
  if now and M.is(here, now) and not now.dead then return now end
  local best
  for _, u in ipairs(foes) do
    if M.is(here, u) and not u.dead and not avoided(u) and (not best or (u.health or 0) < (best.health or 0)) then best = u end
  end
  return best, best and "it becomes something bigger if it lives" or nil
end

-- The sleeper is such a one and no other of its kind is awake: its turn.
function M.wake(here, obs, sleeper, field)
  local it
  for _, u in ipairs(such(here, obs, field)) do
    if u.guid == sleeper then it = u else return nil end
  end
  return it
end

return M
