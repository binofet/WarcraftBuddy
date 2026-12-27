-- One that comes into a fight under way and is weaker than the one we are on:
-- first. (The Alliance 65s, the Mana-Tombs, 2026-12-26, their recording: 11 of
-- 13 Ethereal Spellbinders each called one Ethereal Wraith, by a spell with no
-- cast time, 8.6 to 41.5 seconds into the fight. A Wraith has 4,228 to 4,348
-- health, they 13,720 to 14,187; the eleven lived 7.6 to 22.9 seconds and dealt
-- 76,786 in all to the five, who stayed on what they were on. A wipe at 23:39.)
--
-- How it is reckoned: we do the same damage whomever we strike. So the one that
-- deals the most a second for the health it has left goes first. What each deals
-- is counted from the blows of this fight. From that recording, a second: Wraith
-- 492, Mana Leech 371, Theurgist 347, Beacon 273, Darkcaster 189, Spellbinder 152,
-- Sorcerer 102; Nexus-Prince Shaffar 425, with 88,056 health to a Beacon's 3,549.
-- One that has dealt nothing yet is taken to deal what ours does; not beside a
-- boss: there it has to have dealt something. (Shaffar, the same five, 23:57:10 to
-- 23:57:47: a Beacon came every ten seconds; the second to come got 1,700 of our
-- damage, he the rest; it and the third were on the tank when he died.)
local M = {}

local function book()
  local j = memory.came_later
  if type(j) ~= "table" or j.fight ~= memory.fighting or type(j.who) ~= "table" or type(j.dealt) ~= "table" or type(j.from) ~= "table" then
    j = { fight = memory.fighting, who = {}, dealt = {}, from = {} }
    memory.came_later = j
  end
  return j
end

-- The leader, for each that joins a fight under way.
function M.joined(guid) book().who[guid] = true end

-- The leader, every tick of a fight: what each has dealt since the last look.
function M.watch(obs, foes)
  local j = book()
  local last = type(j.time) == "number" and j.time <= obs.time and j.time or obs.time
  local list = rawget(wb, "blows") and obs.time > last and wb.blows(obs.time - last)
  j.time = obs.time
  for _, u in ipairs(foes) do j.from[u.guid] = type(j.from[u.guid]) == "number" and j.from[u.guid] or obs.time end
  for _, b in ipairs(type(list) == "table" and list or {}) do
    if b.kind ~= "heal" and j.from[b.by] then j.dealt[b.by] = (type(j.dealt[b.by]) == "number" and j.dealt[b.by] or 0) + (b.amount or 0) end
  end
end

-- What it deals a second, from the blows of this fight; nil: none seen.
local function rate(j, unit)
  local n, from = j.dealt[unit.guid], j.from[unit.guid]
  if type(n) ~= "number" or n <= 0 or type(from) ~= "number" or type(j.time) ~= "number" or j.time <= from then return nil end
  return n / (j.time - from)
end

-- Whether it joined the fight under way, and what it deals a second (nil: nothing seen).
-- `over`: of the last fight; the leader's death ends it before anybody asks.
function M.deals(guid, over)
  local j = over and memory.fighting == nil and memory.came_later or book()
  if type(j) ~= "table" or type(j.who) ~= "table" or type(j.dealt) ~= "table" or type(j.from) ~= "table" then return false, nil end
  return j.who[guid] == true, rate(j, { guid = guid })
end

-- Is `unit` to be struck before `now`? Why, or nil. Weaker in kind too, or two alike
-- would take turns.
function M.first(unit, now, boss)
  if not memory.fighting then return nil end
  local j = book()
  if j.who[unit.guid] ~= true or unit.dead or (unit.max_health or 0) >= (now.max_health or 0) then return nil end
  local its, ours = rate(j, unit), rate(j, now)
  if its and ours then
    if its * (now.health or 0) > ours * (unit.health or 0) then
      return string.format("it came later and deals %.0f a second with %d health left, ours %.0f with %d", its, unit.health or 0, ours, now.health or 0)
    end
    return nil
  end
  if boss and not its then return nil end
  return (unit.health or 0) < (now.health or 0) and "it came later and falls sooner" or nil
end

return M
