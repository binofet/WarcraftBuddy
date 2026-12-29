-- The leader raises too, when it is of a class that can. The members' own turn for it (raise.run in party.lua) is in the
-- part the leader never comes to, while the dead count it as a raiser and do not release.
-- (Sevdan's five, Scholomance, 29 Dec 2026, 11:39:04 to 11:51: the priest dead 15 yards off, the druid leading them well,
-- out of a fight, with Revive and full mana; "waiting: sevmir dead" for twelve minutes and not one press.)
--
--   lead_raise.step(obs, swim)   true while at it; `swim`: party.lua's way to a body the raise has no sight of
local raise = include("raid/raise")
local M = {}
local SPELL = { ["Redemption"] = true, ["Resurrection"] = true, ["Ancestral Spirit"] = true, ["Revive"] = true }

-- Another of ours has its raise under way: that one, and not two at once.
local function under_way(obs)
  for _, m in ipairs(obs.party or {}) do
    local u = m.unit and obs.units[m.unit]
    local id = u and not m.dead and u.casting_spell
    local f = type(id) == "number" and id > 0 and wb.spell(id)
    if f and SPELL[f.name] then return true end
  end
  return false
end

function M.step(obs, swim)
  if obs.in_combat or obs.dead or obs.ghost or not raise.known(obs.class) then return false end
  if not include("far_body").first(obs, raise.reach or 60) then return false end
  if under_way(obs) then return false end
  -- No bear raises: out of the form first, and only then is our mana the power we see.
  if include("raid/mend").shape(obs) then return true end
  return swim(obs) or raise.run(obs)
end

return M
