-- Enemies that mend their fellows, learned by seeing them cast it: a spell
-- whose own data give health back, at once (effect 10) or over time (aura 8).
-- They die first, and what stops a cast is kept for theirs. (The Horde 36s in
-- the Cathedral, 2026-12-26, from the recording: 15:25:22 to 15:26:43 about
-- 14,600 damage done and 12,300 of it mended, 15:33:51 to 15:35:31 21,000 and
-- 15,000; two Scarlet Abbots began a Heal of 750 every few seconds, 25 in the
-- two fights, and four were stopped: Kick and Counterspell had just gone on
-- whatever we were hitting. Nobody turned on the Abbots; both were wipes.)
-- And those that burn our mana, learned and stopped the same way, second to a mend.
-- (The Mana-Tombs, both fives, 2026-12-26, recordings dg5h- and dg5a-tombs-pk1: Ethereal
-- Darkcasters, a cast of two seconds, 1,500 mana each, 22 hits for 28,000, none ever
-- stopped; Ourdan's healer from full to 3% in ten seconds, 23:17:49, tank and healer dead.)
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

-- Takes mana away: burnt (effect 62), drained at once (8) or over time (aura 64).
local BURNS = {}
function M.burns(spell)
  if type(spell) ~= "number" or spell <= 0 then return false end
  if BURNS[spell] == nil then
    local ok, f = pcall(wb.spell, spell)
    if not ok or type(f) ~= "table" then return false end
    local yes = false
    for i = 1, 3 do
      local e, a = type(f.effects) == "table" and f.effects[i], type(f.auras) == "table" and f.auras[i]
      if e == 62 or e == 8 or e == 6 and a == 64 then yes = true end
    end
    BURNS[spell] = yes
  end
  return BURNS[spell]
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

-- Which dies first: 2 one that mends, 1 one that burns mana, 0 any other.
function M.rank(entry)
  local k = entry ~= nil and kept()[tostring(entry)]
  return not k and 0 or type(k) == "table" and k.burns and 1 or 2
end

local function enemy(u) return u.hostile and not u.is_player and not u.dead and (u.entry or 0) > 0 end

-- One casting it now: 2 a mend, 1 what burns mana, else false.
function M.casting(u)
  if not enemy(u) or (u.cast_remaining or 0) <= 0 then return false end
  return M.mends(u.casting_spell) and 2 or M.burns(u.casting_spell) and 1 or false
end

-- Looks at one; the first of its kind is kept and said.
function M.see(u)
  local what = M.casting(u)
  if not what or M.rank(u.entry) >= what then return end
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.menders) ~= "table" then k.menders = {} end
  k.menders[tostring(u.entry)] = { name = u.name, spell = u.casting_spell, burns = what == 1 or nil }
  if wb.keep then wb.keep(k) end
  cache = k.menders
  wb.log(string.format("learned: %s (entry %d) %s, seen casting %s", u.name or "?", u.entry, what == 2 and "mends its own" or "burns our mana", (wb.spell(u.casting_spell) or {}).name or "?"))
end

-- Mana for the cast it was seen casting. Its share of base mana is taken of
-- the creature's whole mana: the client is not told a creature's base.
local function can_pay(u)
  local k = kept()[tostring(u.entry)]
  local spell = type(k) == "table" and k.spell
  if (u.max_power or 0) <= 0 or (u.power_type or 0) ~= 0 or type(spell) ~= "number" then return true end
  local ok, f = pcall(wb.spell, spell)
  if not ok or type(f) ~= "table" then return true end
  return (u.power or 0) >= (f.cost or 0) + (f.cost_percent or 0) * u.max_power / 100
end

-- A known one in the fight within `reach` yards that may mend yet: awake
-- (`held`: class.held) and with the mana for it.
function M.about(obs, reach, held)
  for _, u in ipairs(obs.units or {}) do
    if enemy(u) and (u.distance or 99) <= reach and M.known(u.entry) and math.floor((u.unit_flags or 0) / 0x80000) % 2 == 1 and not held(u.guid) and can_pay(u) then return u end
  end
end

return M
