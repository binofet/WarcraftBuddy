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
            b.opened = type(memory.loot_opened) == "table" and memory.loot_opened[u.guid] and true or false
            local no = type(memory.loot_no) == "table" and memory.loot_no[u.guid]
            local try = memory.loot_try   -- still asking when we left: refused so far
            if not tried and type(try) == "table" and try.guid == u.guid and try.no then tried, no = true, try.no end
            b.why = tried and "no way to it, tried once" .. (type(no) == "string" and " (" .. no .. ")" or "") or camp.closed(obs, u) or "on the way to it"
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
      -- Opened, and still marked when we left: what is rolled for stays on it
      -- until the roll is over, and goes to the winner by itself. (VanCleef,
      -- dg3h, 2026-12-26 12:34:59: opened by four, the one item on it rolled
      -- for and won 11 seconds later, and all five said "left closed".)
      local why = b.ours and (b.opened and "opened once, and not again before we left" or "left closed: " .. tostring(b.why)) or "never ours to open"
      if b.said ~= why then
        b.said = why
        wb.log(string.format("LOOT %s: %s", tostring(b.name), why))
      end
    end
  end
end

return M
