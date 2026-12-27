-- The fight is over, nobody is on us any more, and the server still counts us
-- in combat: something holds us there. In an instance a creature that cannot
-- come to us does not let go by itself (the server's Creature::CanNotReachTarget
-- ends only in the open world), and in combat nobody drinks, eats or raises.
-- (Ourdan's five, the Underbog, 2026-12-26: three Underbog Frenzies, fish,
-- joined a fight from their pond at 17:11:33; "fight over" a second later, the
-- five walked on, and from 17:11:43 to 17:51 the healer did not drink once.)
-- Those of us who shoot kill it where it is; nobody walks to it.
-- A critter holds us just so, and is no enemy: it strikes nobody and names nobody.
-- To one of these we walk, whoever is in combat; the healer only when it has not
-- been done in as long again. Not where others would see us. (Ourdan's five, the
-- Mana-Tombs, 2026-12-26 23:35:34, from the recording: our hunter's trap caught a
-- Spider of level 1; from then on hunter and healer were in combat, and the tank lay
-- dead beside them for over ten minutes.)
local field = include("field")
local M = {}

local LETS_GO = 40    -- ticks: the server's ten seconds for one that has lost us
local RANGE = 30      -- yards: what our shooters' spells and shots reach (Spell.dbc)

local CRITTER = 8     -- the creature type (CreatureType.dbc)

local function critter(u)
  local kind = u.entry and u.entry ~= 0 and wb.creature and wb.creature(u.entry)
  return type(kind) == "table" and kind.type == CRITTER
end

local function holds(u, ours)
  return (u.hostile or critter(u)) and not u.dead and not u.is_player and (u.health or 0) > 0 and not ours[u.guid] and field.in_fight(u)
end

-- Would one that is not in the fight notice us at `at`?
local function seen_at(obs, at)
  for _, o in ipairs(field.others(obs, { at })) do
    if field.gap(o, at) < field.notice(o, obs.level or o.level or 0) then return true end
  end
  return false
end

-- True when this tick went to it. `shoots`: we are one of those who shoot.
function M.step(obs, foes, shoots, fight, say, healer)
  if #foes > 0 or not obs.in_combat or obs.dead or obs.ghost then memory.held_by = nil return false end
  local h = memory.held_by
  if type(h) ~= "table" or type(h.since) ~= "number" or obs.tick < h.since then h = { since = obs.tick } memory.held_by = h end
  if obs.tick - h.since < LETS_GO then return false end
  local ours, list, at, small = field.ours(obs), {}, nil, nil
  for _, u in ipairs(obs.units) do
    if holds(u, ours) then
      list[#list + 1] = string.format("%s, %.0f yards off", u.name or tostring(u.entry), u.distance or 0)
      if shoots and (u.distance or 99) <= RANGE and (not at or u.distance < at.distance) and
         not (wb.sight and wb.sight(u.guid) == false) then at = u end
      if critter(u) and (healer ~= true or obs.tick - h.since >= 2 * LETS_GO) and (not small or u.distance < small.distance) and
         not seen_at(obs, u) then small = u end
    end
  end
  if not h.said or (#list > 0 and h.said == "none") then
    h.said = #list > 0 and "some" or "none"
    say(obs, "still in combat ten seconds after the fight: " .. (#list > 0 and table.concat(list, "; ") or "nobody in view who fights"))
  end
  if not at and small then
    if (small.distance or 99) <= RANGE and (shoots or small.distance <= 5) and not (wb.sight and wb.sight(small.guid) == false) then at = small
    else
      if not obs.moving and not wb.approach(small.guid, 3) then return false end
      return true
    end
  end
  if not at then return false end
  if obs.moving then wb.stop() end
  fight(obs, at)
  return true
end

return M
