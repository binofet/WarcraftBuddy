-- A boss who comes to us once his waves are dead (a stop with `comes`): the
-- place is held between them, the healer and the casters drink, and nobody goes
-- to seek him. Only when nothing at all has come for a while is he sought as any
-- other. (Rend Blackhand, the upper Spire: without this "waiting: no Warchief
-- Rend Blackhand" and, 22 seconds later, "seeking: 7 places", Vendan's five,
-- 2026-12-27 23:17:39.)
local M = {}

-- The longest quiet of that fight was 60 seconds, the last wave's end to Gyth
-- upon us (23:22:42 to 23:23:42, the leader's log); twice that.
local QUIET = 480   -- ticks

function M.hold(obs, stop, run, say)
  if type(run) ~= "table" or type(run.down) == "table" and run.down[stop.boss] then return false end
  local h = run.comes
  if type(h) ~= "table" or h.boss ~= stop.boss or type(h.since) ~= "number" or type(h.last) ~= "number" or obs.tick < h.last then
    h = { boss = stop.boss, since = obs.tick, last = obs.tick }
    run.comes = h
    say(obs, string.format("%s comes to us after his waves: we hold here", stop.name or tostring(stop.boss)))
  end
  -- Not asked for two seconds: a fight, or the rest after it. The quiet begins anew.
  if obs.tick - h.last > 8 then h.since, h.over = obs.tick, nil end
  h.last = obs.tick
  if h.over then return false end
  if obs.tick - h.since < QUIET then return true end
  h.over = true
  say(obs, string.format("nothing has come for two minutes: %s is sought", stop.name or tostring(stop.boss)))
  return false
end

return M
