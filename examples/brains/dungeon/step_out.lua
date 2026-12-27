-- Something of the fight is on one of ours round a corner, where our taunt
-- cannot go: the tank goes to where he sees it, and the fight is there. (Vendan's
-- five, Stratholme, 2026-12-27 08:27:23 to 08:27:32: he taunted five times from
-- behind the corner, four refused for sight, the rogue eight seconds with three on
-- it and dead; Thrall: on any pull that goes wrong round a corner. In the tank
-- stories to that morning 75 taunts refused so.)
-- Only for want of sight: what he does see of them is taunted from where he
-- stands. Only as far as the taunt reaches, and not towards others not in the
-- fight. The place we fight at comes with him, so nothing draws him back.
local field = include("field")
local taunts = include("taunts")
local M = {}

-- The creature to go to, or nil. `ready`: our taunt could be pressed now.
-- Second value: true on the tick he comes to see one of them.
function M.to(obs, foes, sleeper, ready, say)
  local s = memory.step_out
  if type(s) ~= "table" then s = nil end
  local function over(seen)
    memory.step_out = nil
    return nil, seen and s ~= nil or nil
  end
  local _, _, reach = taunts.ours()
  if not reach or obs.rooted or not (ready or s) then return over() end
  local ours = {}
  for _, m in ipairs(obs.party or {}) do if m.guid and not m.dead then ours[string.lower(m.guid)] = m.name or "?" end end
  local best, on
  for _, u in ipairs(foes) do
    local who = u.target and ours[string.lower(u.target)]
    if who and not u.dead and u.guid ~= sleeper and type(u.x) == "number" and (u.distance or 99) <= reach then
      if taunts.seen(u) then return over(true) end
      if not best or u.distance < best.distance then best, on = u, who end
    end
  end
  if not best or not field.aside(obs, field.others(obs, foes), obs, best) then return over() end
  if not s then
    memory.step_out = { tick = obs.tick }
    say(obs, string.format("%s on %s, %.0f yards off and out of our sight: to where we see it", best.name or best.entry or "?", on, best.distance))
  end
  return best
end

return M
