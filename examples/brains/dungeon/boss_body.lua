-- What becomes of a boss's body, in each one's own log: it is ours to open or
-- not, opened, or left closed and why. Only a record; nothing is done here.
-- (Nozdormu, 2026-12-26: in the film of dg4h's Blackfathom no loot window by
-- any of the five for Gelihast, Kelris and Lady Sarevess, and no line said why.)
local camp = include("dungeon/camp")
local M = {}

function M.look(obs, here)
  local kept = type(memory.boss_body) == "table" and memory.boss_body or {}
  memory.boss_body = kept
  local seen = {}
  for _, u in ipairs(obs.units or {}) do
    if u.dead and not u.is_player and u.guid then
      for _, stop in ipairs(here.stops or {}) do
        if stop.boss == u.entry then
          seen[u.guid] = true
          local b = kept[u.guid]
          if type(b) ~= "table" then b = { name = stop.name or tostring(u.entry), ours = false } kept[u.guid] = b end
          if u.lootable and not b.ours then
            b.ours = true
            wb.log(string.format("LOOT %s: the body is ours to open, %.0f yards off, %d places free", b.name, u.distance or 0, obs.free_slots or 0))
          end
          if u.lootable then b.why = camp.closed(obs, u) or "on the way to it" end
          if b.ours and not u.lootable and not b.over then
            b.over = true
            wb.log(string.format("LOOT %s: opened, nothing left for us", b.name))
          end
        end
      end
    end
  end
  for guid, b in pairs(kept) do
    if not seen[guid] then
      if type(b) == "table" and b.ours and not b.over then wb.log(string.format("LOOT %s: left closed: %s", tostring(b.name), tostring(b.why))) end
      if type(b) == "table" and not b.ours then wb.log(string.format("LOOT %s: never ours to open", tostring(b.name))) end
      kept[guid] = nil
    end
  end
end

return M
