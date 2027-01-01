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

-- A run's worth of drink. By its bosses, not its stops: the Sunken Temple's 40 stops asked for 420 each, 21 places in
-- the bags, and the thirstiest of its first run drank 12. (Drinks a run, by the "drinking" lines of Ragdan's, Degdan's and
-- Guxdan's logs, 218 runs of twenty pulls and more up to 1 January 2027: 86 at most, Ragsyn in Maraudon, where this is 100;
-- in Zul'Farrak 58, where it is 110.)
function M.drinks(here) return 20 + 10 * M.bosses(here) end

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
