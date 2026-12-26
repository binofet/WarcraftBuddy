-- Dead with a soulstone laid on us (or a shaman's ankh): up by ourselves.
-- wb.self_raise() names the spell, wb.raise_self() uses it. The server takes
-- it only from a body whose spirit is not released (HandleSelfResOpcode), so
-- the dead one keeps lying and says so to the party ("stone", every ten
-- seconds, as "by" is said), and the other dead wait for one who can raise them.
--
-- When: the fight goes on, the tank stands, and they are no more than ours who
-- stand: at once, a dead healer is what that fight lacks. No tank stands,
-- they are more, or it is over: once nothing lives that would come at one
-- getting up here. (More of them: Ourmir, the Slave Pens, 2026-12-26
-- 08:35:12, up at once among nine, dead again in thirteen seconds, and all
-- five lost with nobody to raise them. Oulmir, six minutes before, lay
-- till it was over, and had all four up in half a minute.)
-- If that never comes: the minute after which one of us releases in any case
-- (party.lua), counted once nothing near fights or walks any more; then the
-- party is told "nostone", and all go as before.
local field = include("field")
local M = {}

local EVERY = 40     -- ticks between two words, as for "by"
local HEARD = 30     -- seconds a word holds, as for "by": three missed
local GIVE_UP = 240  -- ticks, party.lua's own minute

-- How near one of that level sees us: Creature::GetAggroRange, 20 yards at our
-- own level, one more for each level it is above us, never under 5.
local function sees(obs, u)
  local far = 20 + (tonumber(u.level) or obs.level or 0) - (obs.level or 0)
  return math.max(5, math.min(45, far))
end

local function watcher(obs)
  for _, u in ipairs(obs.units or {}) do
    if field.real(u) and type(u.distance) == "number" and u.distance < sees(obs, u) then return u end
  end
end

local function tell(party, me, word)
  for _, name in ipairs(party or {}) do
    if name ~= me then wb.tell(name, word) end
  end
end

-- What would raise us, or nil; a client that does not know the call has none.
function M.have()
  if not rawget(wb, "self_raise") or not rawget(wb, "raise_self") then return nil end
  local ok, spell = pcall(wb.self_raise)
  return ok and type(spell) == "number" and spell > 0 and spell or nil
end

-- `tank_stands`: it does, against no more than ours standing (party.lua).
-- Each tick while dead and not released. True: we lie still or are getting up,
-- nothing else is to be done; false: no stone, or it is no use here.
function M.step(obs, party, me, fighting, tank_stands, say)
  local d = memory.died
  if type(d) ~= "table" or obs.ghost or d.no_stone or not M.have() then return false end
  if not d.stone then
    d.stone = true
    say(obs, "dead with a soulstone: up by myself when it is safe; the others wait")
  end
  if type(d.stone_at) ~= "number" or obs.tick < d.stone_at or obs.tick - d.stone_at >= EVERY then
    d.stone_at = obs.tick
    tell(party, me, "stone")
  end
  local near = watcher(obs)
  if fighting and tank_stands or not fighting and not near then
    if not d.rising then say(obs, fighting and "up by the soulstone: the tank still stands" or "up by the soulstone: nothing near") end
    d.rising = true
    wb.raise_self()
    return true
  end
  -- Told to release while something stands over us: the word holds.
  local calm = not fighting and near and not near.moving and not field.in_fight(near)
  if not calm then d.calm = nil else d.calm = d.calm or obs.tick end
  if d.told and calm or d.calm and obs.tick - d.calm > GIVE_UP then
    d.no_stone = true
    say(obs, string.format("the soulstone is no use here: %s stands %.0f yards off", near.name or tostring(near.entry), near.distance))
    tell(party, me, "nostone")
    return false
  end
  return true
end

function M.heard(peer, text)
  if text ~= "stone" and text ~= "nostone" then return false end
  if type(memory.stones) ~= "table" then memory.stones = {} end
  memory.stones[peer] = text == "stone" and (memory.now or 0) or nil
  return true
end

-- Whether that one, dead, will get up by a stone.
function M.of(peer)
  local at = type(memory.stones) == "table" and memory.stones[peer]
  local now = memory.now or 0
  return type(at) == "number" and now >= at and now - at < HEARD
end

return M
