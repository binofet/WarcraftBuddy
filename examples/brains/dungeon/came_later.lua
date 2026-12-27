-- One that comes into a fight under way and is weaker than the one we are on:
-- first. (The Alliance 65s, the Mana-Tombs, 2026-12-26, their recording: 11 of
-- 13 Ethereal Spellbinders each called one Ethereal Wraith, by a spell with no
-- cast time, 8.6 to 41.5 seconds into the fight. A Wraith has 4,228 to 4,348
-- health, they 13,720 to 14,187; the eleven lived 7.6 to 22.9 seconds and dealt
-- 76,786 in all to the five, who stayed on what they were on. A wipe at 23:39.)
--
-- How it is reckoned (as in last_blow.lua): we do the same damage whomever we
-- strike, and what each of them deals is not known, so it is taken as equal.
-- Then the one with the least health left first costs us the least.
local M = {}

-- The leader, for each that joins a fight under way.
function M.joined(guid)
  local j = memory.came_later
  if type(j) ~= "table" or j.fight ~= memory.fighting or type(j.who) ~= "table" then
    j = { fight = memory.fighting, who = {} }
    memory.came_later = j
  end
  j.who[guid] = true
end

-- Is `unit` to be struck before `now`? Weaker in kind too, or two alike would take turns.
function M.first(unit, now)
  local j = memory.came_later
  return type(j) == "table" and j.fight ~= nil and j.fight == memory.fighting and type(j.who) == "table" and j.who[unit.guid] == true and not unit.dead and
         (unit.max_health or 0) < (now.max_health or 0) and (unit.health or 0) < (now.health or 0)
end

return M
