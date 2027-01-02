-- A boss fight that has begun outranks every walking order.
--
--   begun.holds(obs, stop, phase, act)   true while the leader may not send the raid to the door, on the way or out: one of
--                                        the bosses is awake and strikes one of ours
--     act: is_boss(entry), ours(guid) -> is it one of us
--
-- Three times in one night a rule for the way overrode the fight (Blackwing Lair, 1 to 2 Jan 2027): the packs by Firemaw's
-- corner over the guards' places, the tank's spot at the wall over his blows, and the gathering at the door over Chromaggus,
-- which sent 39 out of his room ten seconds before he came. Each has its own mend; this is the rule above them. All the
-- leader's orders to walk pass through one place (set_phase in raid.lua), so it is asked there.
--
-- Left out on purpose: the orb between two waves (stop.orb), and a fetch called off (phase "pull"), because nobody fights him yet. Who is lost or dead is no walk, so "lost" and "ready" pass.
-- Whatever the leader believes: called "ready" with him awake, the order after that was "door" all the same, so it is the boss
-- who is asked about and not our own phase; from any other phase the word becomes "fight".
local M = {}
local WALKS = { door = true, walk = true, enter = true }

function M.holds(obs, stop, phase, act)
  if memory.phase == "pull" or not WALKS[phase] or obs.dead or obs.ghost then return false end
  if stop and stop.orb then return false end
  local seen = {}
  for _, list in ipairs({ obs.units or {}, rawget(wb, "foes") and wb.foes(200) or {} }) do
    for _, u in ipairs(list) do
      if not seen[u.guid] then
        seen[u.guid] = true
        if act.is_boss(u.entry or 0) and not u.dead and (u.health or 1) > 0 and u.in_combat ~= false and u.target and
           (u.target == obs.guid or act.ours(u.target)) then
          if not memory.kept_fight or obs.tick < memory.kept_fight or obs.tick - memory.kept_fight >= 40 then
            wb.log(string.format("KEPT: %s is awake and on us, so no order \"%s\": the fight goes on", u.name or "a boss", phase))
          end
          memory.kept_fight = obs.tick
          return true
        end
      end
    end
  end
  return false
end

return M
