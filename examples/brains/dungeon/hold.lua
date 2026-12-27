-- Who among us can hold one enemy out of a fight, and of which kind.
--
-- The mage's Polymorph was the only one used. A priest's Shackle Undead was
-- never pressed: the Alliance five at the second gong of Razorfen Downs, four
-- Tomb Reavers on the tank at once (2026-12-26 13:45:12 to 13:46:16, recording
-- dga-rfd-pk1), 10,030 damage in a minute, three of them dead after 46
-- seconds, the healer dry, and the last one killed the tank. A Shackle costs
-- the healer 75 mana and holds one for thirty seconds; what one of the four
-- did in that time cost three Flash Heals and more.
--
--   hold.kinds(obs)    -- { [creature type] = true } that somebody alive among us can hold; nil: none
--   hold.free(obs)     -- a healer: nobody in reach needs a heal
--   hold.aura(guid)    -- held by one of these now: the aura, or nil
--   hold.word(obs)     -- what we say of ourselves in "hi": 0, 1 (Polymorph) or 2 (Shackle Undead)
local camp = include("camp")
local M = {}

M.SPELLS = { [5] = "Shackle Undead", [8] = "Polymorph" }   -- by class

local POLYMORPH = { [1] = true, [7] = true, [8] = true }   -- beast, humanoid, critter
local SHACKLE = 6                                          -- undead

function M.kinds(obs)
  local list
  for _, h in pairs(memory.heard or {}) do
    if type(h) == "table" and (h.control or h.shackle) and obs.time - h.time < 15 and not h.dead then
      list = list or {}
      if h.control then for k in pairs(POLYMORPH) do list[k] = true end end
      if h.shackle then list[SHACKLE] = true end
    end
  end
  return list
end

-- An undead with less health than our tank falls sooner than holding it is
-- worth: the first three shackles went on Splinterbone Skeletons of 305 health
-- (dga, Razorfen Downs, 2026-12-26 13:58:16 to 13:58:57), struck dead within
-- seconds by the next blow; a Tomb Reaver has 3,831, our tank 1,845. The
-- other kinds are judged as before (swarm.lua).
function M.worth(obs, unit, kind)
  return kind.type ~= SHACKLE or (unit.max_health or 0) >= (obs.max_health or 0)
end

-- Somebody else of theirs is in the fight: the last one is fought, not held.
function M.others(foes, guid)
  for _, u in ipairs(foes) do if u.guid ~= guid and not u.dead then return true end end
  return false
end

-- Whether a healer may hold one now: nobody it can reach is under the health at which
-- it heals, by its class file (`HEALS`; one that names none: nobody is hurt at all). That the heals had nothing to do this moment does
-- not say so: between two presses they wait too. (Ragmir, the second gong of Razorfen
-- Downs, 2026-12-26 23:13:26, recording dgh-rfd-pk1: the tank at 493 of 2,135, Inner Focus,
-- and a fifth of a second later the Shackle spent it; the heal came a second too late.)
local HEALER = { [2] = "paladin", [5] = "priest", [7] = "shaman", [11] = "druid" }
function M.free(obs)
  local ok, own = pcall(include, "classes/" .. (HEALER[obs.class] or "priest"))
  local HEALS = ok and type(own) == "table" and own.HEALS or 1
  if (obs.health or 0) < HEALS * (obs.max_health or 0) then return false end
  for _, m in ipairs(obs.party or {}) do
    if m.in_view and not m.dead and (m.max_health or 0) > 0 and (m.health or 0) > 0 and m.health < HEALS * m.max_health and (m.distance or 99) <= 40 and
       not (rawget(wb, "sight") and wb.sight(m.guid) == false) then return false end
  end
  return true
end

function M.aura(guid)
  for _, spell in pairs(M.SPELLS) do
    local a = camp.aura(guid, spell)
    if a then return a end
  end
  return nil
end

-- A raid's healers are not asked: who holds what there is the raid's own.
function M.word(obs, raid)
  local spell = M.SPELLS[obs.class]
  if not spell or not camp.known(spell) then return 0 end
  if obs.class == 5 then return raid and 0 or 2 end
  return 1
end

return M
