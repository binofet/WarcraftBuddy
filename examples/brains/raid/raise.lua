-- Bringing back the dead out of a fight, for a party of five or a raid.
--
--   raise.run(obs, own)     one who can raise does; `own`: a number of its own, so two take different ones
--   raise.can(class)        whether that class can raise at all
--   raise.offered(obs)      a spell to raise us is waiting: taken. True when it was
local camp = include("dungeon/camp")
local allies = include("raid/allies")
local M = {}
local SPELL = { [2] = "Redemption", [5] = "Resurrection", [7] = "Ancestral Spirit", [11] = "Revive" }

function M.can(class) return SPELL[class] ~= nil end

function M.run(obs, own)
  local spell = SPELL[obs.class]
  if not spell or obs.in_combat or not camp.known(spell) then return false end
  local dead = {}
  for _, u in ipairs(allies.list(obs, M.reach or 60)) do if u.dead then dead[#dead + 1] = u end end
  if #dead == 0 then return false end
  table.sort(dead, function(a, b) return a.guid < b.guid end)
  memory.raised = memory.raised or {}
  for i = 0, #dead - 1 do
    local u = dead[((own or 0) + i) % #dead + 1]
    local at = memory.raised[u.guid]
    if not (at and obs.tick >= at and obs.tick - at < 60) then
      if u.distance > 28 then
        if not obs.moving then wb.approach(u.guid, 24) end
        return true
      end
      -- Near, but behind a wall (Degmir, the Stockade, 23 Dec 2026 10:44:
      -- fourteen yards off, refused for want of sight again and again): step up.
      local last
      for _, p in ipairs(obs.presses or {}) do
        if p.guid == u.guid and p.age and p.age < 3 and (not last or p.age < last.age) then last = p end
      end
      if last and last.stage == "failed" and last.reason == 47 and u.distance > 5 then
        if not obs.moving then wb.approach(u.guid, 4) end
        return true
      end
      -- Too little mana for it: drink, and come back to it.
      if obs.power < obs.max_power * 0.3 and camp.consume(obs, true) then return true end
      local moving = obs.moving
      if camp.press(obs, spell, u.guid) then
        if not moving then memory.raised[u.guid] = obs.tick end
        return true
      end
      return obs.casting_spell ~= nil
    end
  end
  return false
end

function M.offered(obs)
  if not wb.resurrect_offer then return false end
  local guid, who = wb.resurrect_offer()
  if not guid then return false end
  if memory.raise_offer ~= guid then wb.log("raised by " .. tostring(who)) end
  memory.raise_offer = guid
  wb.accept_resurrect()
  return true
end

return M
