-- As many free places in the bags as the dungeon has bosses, before we go in: each
-- one's body has something on it (Thrall, 2026-12-28; that night all five of Gardan's
-- stood by Overlord Wyrmthalak with one or two places, and he stayed shut). Whoever has
-- too few sells first where a smith can make the room (camp.start_lacks, "r"); short
-- all the same, a line, and in: nobody stands outside for it.
local M = {}

-- The bosses this run is for, each once, whatever number of stops he has.
function M.bosses(here)
  local n, seen = 0, {}
  for _, s in ipairs(type(here) == "table" and here.stops or {}) do
    if s.boss and not seen[s.boss] then n = n + 1 seen[s.boss] = true end
  end
  return n
end

-- Each tick, of each of us. How many places to have, while outside; and the line when
-- we come in with fewer. A ghost coming back to its body comes in for another reason.
function M.step(obs, here)
  local was = memory.places_map
  if type(obs.map) ~= "number" then return nil end
  memory.places_map = obs.map
  local n = M.bosses(here)
  if obs.map ~= here.map then return n end
  if was ~= nil and was ~= obs.map and not obs.dead and not obs.ghost and type(obs.free_slots) == "number" and obs.free_slots < n then
    wb.log(string.format("bags: %d free places for %d bosses, too few: in all the same", obs.free_slots, n))
  end
  return nil
end

return M
