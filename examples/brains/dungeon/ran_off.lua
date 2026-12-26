-- Kinds that run off when they are low, learned by seeing it. The test is the
-- one dev/tools/gen_callers.py puts to our recordings: under 30% health with
-- one of us within 8 yards, and then alive 15 yards or more from all of us.
-- (77 recordings to 2026-12-26: 77 of 7,332 low ones did. Of the kinds that a
-- published list says flee 66 of 2,574, of all others 11 of 4,753: it tells them
-- apart; the leader's older line "running", five yards further in two seconds,
-- does not, 1.1% against 1.4% of the fights.) Kept over a restart. One sight
-- is enough: known as such, a creature is only finished sooner once it is low.
local M = {}

local LOW, BY, OFF = 0.3, 8, 15

local function kept()
  local k = wb.kept and wb.kept()
  return type(k) == "table" and k or {}
end

local cache, asked   -- the kept kinds, read once and after each new one
function M.known(entry)
  if not asked then
    local r = kept().ran_off
    cache, asked = type(r) == "table" and r or {}, true
  end
  return cache[tostring(entry)] ~= nil
end

-- One in the fight, and how far the nearest of us is from it.
function M.see(obs, unit, nearest, here, say)
  if not unit.entry or unit.entry == 0 or unit.is_player or unit.dead or not ((unit.max_health or 0) > 0) or (unit.health or 0) <= 0 then return end
  if type(memory.weak_by) ~= "table" then memory.weak_by = {} end
  if unit.health >= unit.max_health * LOW then memory.weak_by[unit.guid] = nil return end
  if nearest <= BY then memory.weak_by[unit.guid] = obs.tick return end
  if nearest < OFF or not memory.weak_by[unit.guid] then return end
  memory.weak_by[unit.guid] = nil
  if M.known(unit.entry) then return end
  for _, s in ipairs(here and here.stops or {}) do if s.boss == unit.entry then return end end   -- a boss walks about as he pleases (Mr. Smite, to his chest)
  local k = kept()
  if type(k.ran_off) ~= "table" then k.ran_off = {} end
  k.ran_off[tostring(unit.entry)] = unit.name or tostring(unit.entry)
  if wb.keep then wb.keep(k) end
  cache, asked = k.ran_off, true
  say(obs, string.format("learned: %s (entry %d) runs off when low, seen at %.0f%%, %.0f yards from the nearest of us", unit.name or "?", unit.entry,
                         100 * unit.health / unit.max_health, nearest))
end

-- "forget caller N" took one out of the kept file.
function M.again() asked = nil end

return M
