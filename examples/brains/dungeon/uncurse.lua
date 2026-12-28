-- A curse the fight left on one of ours is taken off as soon as the fight is over, by whoever of
-- a five knows how (mage, druid), before loot and drink. (Curse of the Firebrand, the Lower
-- Spire, 28 Dec 2026: 657 once a minute for five minutes, waited out and healed for by whole
-- parties; and one strike of 16,309 at 01:51:32 on Maltok, a mage at full health, resting, who
-- knew Remove Curse. No such press by anybody in two recordings of that place. Uther's finding.)
-- By the aura's own dispel kind, no list of spells; raid/dispel.lua is the raid's.
-- Each once: one that stays on after the press is not of a kind that comes off.
local M = {}
local CURSE = 2      -- the client's dispel kind

local function last_of(obs, spell)
  for _, p in ipairs(obs.presses or {}) do if p.spell == spell then return p end end
end

-- True when it used the tick.
function M.step(obs, camp)
  local id = (obs.class == 8 or obs.class == 11) and not obs.dead and not obs.ghost and camp.known("Remove Curse")
  if not id or obs.power_type ~= 0 or (obs.casting_spell or 0) > 0 or wb.mounted() then return false end   -- a druid stays in its shape
  local tried = type(memory.uncursed) == "table" and memory.uncursed or {}
  memory.uncursed = tried
  local ok, f = pcall(wb.spell, id)
  local reach = ok and type(f) == "table" and (f.range_friend or f.range) or 0
  local on, pick = {}, nil
  local function look(m)
    for _, a in ipairs(wb.auras(m.guid) or {}) do
      local known, s = pcall(wb.spell, a.spell)
      if a.harmful and known and type(s) == "table" and s.dispel == CURSE then
        local key = tostring(m.guid) .. " " .. a.spell
        local t = type(tried[key]) == "table" and tried[key] or nil
        local left = type(a.remaining) == "number" and a.remaining or 0
        if t and left > (tonumber(t.left) or 0) + 1 then t = nil end    -- laid anew
        if t then                                                          -- refused: not tried
          local p = last_of(obs, id)
          if p and p.id ~= t.before and p.stage == "failed" then t = nil end
        end
        on[key] = t
        if not t and not pick then pick = { m = m, key = key, name = s.name, left = left } end
      end
    end
  end
  look(obs)
  for _, m in ipairs(obs.party or {}) do
    if m.in_view and not m.dead and type(m.guid) == "string" and (m.distance or math.huge) <= reach and wb.sight(m.guid) ~= false then look(m) end
  end
  memory.uncursed = on
  if not pick then return false end
  -- Sitting at our water already: up first, the server takes no spell from one who sits.
  if camp.aura(obs.guid, "Drink") or camp.aura(obs.guid, "Food") then wb.stand() return true end
  local before = last_of(obs, id)
  if not camp.press(obs, "Remove Curse", pick.m.guid) then return false end
  on[pick.key] = { left = pick.left, before = before and before.id or 0 }
  wb.log(string.format("DG %.1f the fight is over: %s taken off %s, %.0f s of it left", obs.time, tostring(pick.name),
                       pick.m == obs and "us" or tostring(pick.m.name), pick.left))
  return true
end

return M
