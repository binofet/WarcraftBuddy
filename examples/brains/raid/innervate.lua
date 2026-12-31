-- A druid's Innervate for a priest whose mana is going, a bear who waits its turn among them.
--
--   innervate.run(obs, act)   true when it used the tick
--
-- act: ready(name) known and off cooldown, press(obs, name, guid), aura(guid, name), shape(obs) out of any form,
--      held = somebody strikes me
-- Third try at Chromaggus, 6% left (31 Dec 00:00 to 00:03): the priests' prayers kept all forty alive for two minutes,
-- then for 25 seconds, with three breaths on us, they pressed only what is cheap. Four druids had this and gave none.
local allies = include("raid/allies")
local M = {}
local NAME = "Innervate"

function M.run(obs, act)
  if obs.class ~= 11 or obs.dead or obs.ghost or not obs.in_combat or act.held or obs.casting_spell and obs.casting_spell ~= 0 then return false end
  if not act.ready(NAME) then return false end
  local priests, rank = {}, 0
  for _, u in ipairs(allies.list(obs, 30)) do      -- its own range (Spell.dbc, 29166)
    if not u.dead and not u.ghost then
      if u.class == 11 and u.guid < obs.guid then rank = rank + 1 end
      -- More of it gone than left.
      if u.class == 5 and (u.max_power or 0) > 1 and u.power < u.max_power / 2 and not act.aura(u.guid, NAME) then priests[#priests + 1] = u end
    end
  end
  if #priests == 0 then return false end
  table.sort(priests, function(a, b) if a.power ~= b.power then return a.power < b.power end return a.guid < b.guid end)
  local one = priests[rank % #priests + 1]      -- each druid another
  if act.shape(obs) then return true end
  if not act.press(obs, NAME, one.guid) then return false end
  wb.log(string.format("INNERVATE for %s at %d of %d mana", one.name or one.guid, one.power, one.max_power))
  return true
end

return M
