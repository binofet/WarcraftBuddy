-- What becomes of a boss's body, in each one's own log: it is ours to open or
-- not, opened, or left closed and why. Only a record; nothing is done here.
-- (Nozdormu, 2026-12-26: in the film of dg4h's Blackfathom no loot window by
-- any of the five for Gelihast, Kelris and Lady Sarevess, and no line said why.)
local camp = include("camp")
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
          if u.lootable then
            local tried = memory.looted and memory.looted[u.guid]
            b.why = tried and "tried once, something is still on it" or camp.closed(obs, u) or "on the way to it"
          end
          if b.ours and not u.lootable and not b.over then
            b.over = true
            wb.log(string.format("LOOT %s: opened, nothing left for us", b.name))
          end
        end
      end
    end
  end
  -- Out of sight and back again, he is the same body: a word only when it changes.
  for guid, b in pairs(kept) do
    if type(b) ~= "table" then kept[guid] = nil
    elseif not seen[guid] and not b.over then
      local why = b.ours and "left closed: " .. tostring(b.why) or "never ours to open"
      if b.said ~= why then
        b.said = why
        wb.log(string.format("LOOT %s: %s", tostring(b.name), why))
      end
    end
  end
end

return M
