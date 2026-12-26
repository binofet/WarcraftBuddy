-- Enemies that mend their fellows, learned by seeing them cast it: a spell
-- whose own data give health back, at once (effect 10) or over time (aura 8).
-- They die first, and what stops a cast is kept for theirs. (The Horde 36s in
-- the Cathedral, 2026-12-26, from the recording: 15:25:22 to 15:26:43 about
-- 14,600 damage done and 12,300 of it mended, 15:33:51 to 15:35:31 21,000 and
-- 15,000; two Scarlet Abbots began a Heal of 750 every few seconds, 25 in the
-- two fights, and four were stopped: Kick and Counterspell had just gone on
-- whatever we were hitting. Nobody turned on the Abbots; both were wipes.)
-- Kept over a restart, by the creature's entry.
local M = {}

local MENDS = {}   -- by spell
function M.mends(spell)
  if type(spell) ~= "number" or spell <= 0 then return false end
  if MENDS[spell] == nil then
    local ok, f = pcall(wb.spell, spell)
    if not ok or type(f) ~= "table" then return false end
    local yes = false
    for i = 1, 3 do
      local e, a = type(f.effects) == "table" and f.effects[i], type(f.auras) == "table" and f.auras[i]
      if e == 10 or e == 6 and a == 8 then yes = true end
    end
    MENDS[spell] = yes
  end
  return MENDS[spell]
end

local cache
local function kept()
  if not cache then
    local k = wb.kept and wb.kept()
    cache = type(k) == "table" and type(k.menders) == "table" and k.menders or {}
  end
  return cache
end
function M.known(entry) return entry ~= nil and kept()[tostring(entry)] ~= nil end

local function enemy(u) return u.hostile and not u.is_player and not u.dead and (u.entry or 0) > 0 end

-- One casting it now.
function M.casting(u) return enemy(u) and (u.cast_remaining or 0) > 0 and M.mends(u.casting_spell) end

-- Looks at one; the first of its kind is kept and said.
function M.see(u)
  if not M.casting(u) or M.known(u.entry) then return end
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.menders) ~= "table" then k.menders = {} end
  k.menders[tostring(u.entry)] = u.name or tostring(u.entry)
  if wb.keep then wb.keep(k) end
  cache = k.menders
  wb.log(string.format("learned: %s (entry %d) mends its own, seen casting %s", u.name or "?", u.entry, (wb.spell(u.casting_spell) or {}).name or "?"))
end

-- A known one in the fight and in the reach of a Counterspell (30 yards).
function M.about(obs)
  for _, u in ipairs(obs.units or {}) do
    if enemy(u) and (u.distance or 99) <= 30 and M.known(u.entry) and math.floor((u.unit_flags or 0) / 0x80000) % 2 == 1 then return u end
  end
end

return M
