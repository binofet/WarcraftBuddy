-- A foe that its own strike on all about it holds where it stands (field.held:
-- a root and the strike in one aura, with an end): the tank too steps out of
-- it until it ends. It can follow nobody and strikes nobody from there, so
-- leaving it costs nothing, and staying costs all the strike takes.
-- (Hungarfen's Foul Spores, the Underbog, 2026-12-26 16:39:39 to 16:39:50, from
-- the recording: he stood rooted eleven seconds, the tank 7 to 9 yards off, where
-- no sword reaches; eleven strikes of 368 to 537, 4,894 in all, from 4,033
-- health to none, and he drank what they took.)
-- One that is not held (Herod's Whirlwind) comes after whom it likes: the tank
-- stays on that (party.lua, off_blast).
local field = include("field")
local M = {}

local function healer(obs)
  for name, h in pairs(type(memory.heard) == "table" and memory.heard or {}) do
    if type(h) == "table" and h.role == "healer" then return name end
  end
end

-- True when it used the tick; else nil and the foes left to fight, with the
-- held one out of them while we stand off from it and others are on us. Third:
-- the new fighting place, when the old one lies in the strike.
function M.step(obs, foes, go, say, off_planted)
  local from, fact = field.held(obs, foes)
  if not from or type(from.x) ~= "number" then memory.drained_by = nil return nil, foes end
  -- Only a strike that would take all we have left (as field.spinning); once
  -- out, we stay out to its end.
  if memory.drained_by ~= from.guid and fact.takes < (obs.health or 0) then return nil, foes end
  if obs.rooted then return nil, foes end
  local gap = field.gap(obs, from)
  if memory.drained_by ~= from.guid then
    memory.drained_by = from.guid
    say(obs, string.format("out of %s's %s, the tank too: it holds itself there, strikes all within %.0f yards, we are %.0f off with %d health",
                           from.name or "?", tostring(fact.name or "strike"), fact.reach, gap, obs.health or 0))
  end
  if off_planted(obs) then return true end
  -- The same yards the others keep from one that spins.
  if gap < fact.reach + 4 then
    go(obs, include("circle").place(obs, from, fact.reach + 6, healer(obs)), "out of a held one's strike")
    return true
  end
  local place
  -- The fighting place comes out with us, or the walk back to it leads in again.
  if type(memory.anchor) ~= "table" or field.gap(memory.anchor, from) < fact.reach + 4 then
    place = { x = obs.x, y = obs.y, z = obs.z }
  end
  local others = {}
  for _, u in ipairs(foes) do if u.guid ~= from.guid then others[#others + 1] = u end end
  if #others > 0 then return nil, others, place end
  if obs.moving then wb.stop() end
  return true, nil, place
end

return M
