-- The last foe of a fight, put to sleep by us. A sheep has no target, so it
-- is not among the foes, and with the others dead the fight was called over
-- with it standing whole in our midst; the party rested beside it and went on
-- past it, and it woke on us when it liked. (The Alliance five in the
-- Ramparts, 2026-12-25: a Darkcaster asleep at the end of fight 33, 14:09:53,
-- awake 14:10:04, the healer at 42%; two packs came in on that fight and the
-- tank died.) Now it is fought while it is alone, as part of the same fight.
local M = {}

local NEAR = 40      -- yards: farther off it is none of ours
local REACH = 40     -- ticks: ten seconds to get to it and wake it
local DRY = 0.2      -- the healer's mana under which it is left asleep

function M.dry(healer_mana) return healer_mana ~= nil and healer_mana < DRY end

-- The unit to fight now, or nil. `aura(guid)`: is it asleep by one of us?
function M.last(obs, aura, healer_mana, say)
  local w = memory.waking
  if type(w) ~= "table" or type(w.guid) ~= "string" or type(w.at) ~= "number" or obs.tick < w.at then w = nil end
  local guid = w and w.guid or memory.sleeper
  local unit
  for _, u in ipairs(obs.units or {}) do if u.guid == guid then unit = u break end end
  if not unit or unit.dead or not unit.hostile or (unit.health or 0) <= 1 or (unit.distance or 99) > NEAR then memory.waking = nil return nil end
  if w then
    if obs.tick - w.at <= REACH then return unit end
    memory.waking = nil
    return nil
  end
  if not aura(guid) then return nil end
  if M.dry(healer_mana) and not include("camp").aura(guid, "Seduction") then return nil end   -- that one is on us within 15 seconds (hold.lua)
  memory.waking = { guid = guid, at = obs.tick }
  memory.sleeper, memory.target, memory.changed = nil, guid, true
  say(obs, string.format("the last one is asleep: %s, %.0f yards off, fought now that it is alone", tostring(unit.name or unit.entry), unit.distance or 0))
  return unit
end

-- Where a fight comes in waves (`waves` on the stop, instances.lua) the last
-- of one, asleep, is a breather: the next comes when it dies, and nobody can
-- drink in between. The healer's mana comes back meanwhile. (The Horde 62s,
-- the Blood Furnace, 2026-12-25 23:06:39: the last orc woken at once, Broggok
-- on us eleven seconds later, the healer at 31% fourteen seconds after that;
-- all but one dead.) True while we wait. `sleep`: the aura on it, or nil.
local ENOUGH = 0.7   -- the healer's mana at which we go on
local BREATH = 160   -- ticks at most for one sleeper: forty seconds
local WAKES = 5      -- seconds of sleep left: it is struck before it wakes by itself
function M.breather(obs, stop, sleep, healer_mana, say)
  local guid = memory.sleeper
  if type(stop) ~= "table" or not stop.waves or memory.waking or not guid or not sleep or not healer_mana then return false end
  local b = memory.breather
  if type(b) ~= "table" or b.guid ~= guid or type(b.at) ~= "number" or obs.tick < b.at then b = nil end
  if healer_mana >= ENOUGH or b and obs.tick - b.at > BREATH or type(sleep.remaining) == "number" and sleep.remaining < WAKES then return false end
  local unit
  for _, u in ipairs(obs.units or {}) do if u.guid == guid then unit = u break end end
  if not unit or unit.dead or (unit.distance or 99) > NEAR then return false end
  if not b then
    memory.breather = { guid = guid, at = obs.tick }
    say(obs, string.format("the last one is asleep: %s; more come when it dies: a breather for the healer, at %.0f%%", tostring(unit.name or unit.entry), healer_mana * 100))
  end
  return true
end

-- One marked for sleep that stands off and shoots at us. It never comes to our
-- ground, so its eight seconds never began: nobody slept it, for the mage stood
-- 34 yards from it, and nobody shot it, for it was the sleeper. (The Horde
-- five in the Ramparts, 2026-12-25 14:24:36: a Darkcaster shot the healer dead
-- in 35 seconds, and the tank fell after.)
local field = include("field")
local GIVEN = 32                  -- ticks: eight seconds of standing and shooting
local FAR, CAST = 42, 26          -- yards: stepped after from no further; where the step ends
local STRAY, CLEAR = 15, 25       -- yards: from our ground at most; from any not in the fight at least
local STEPS = 20                  -- ticks: five seconds of it for one sleeper

local function stands_at_us(obs, unit)
  return not unit.dead and not unit.moving and type(unit.target) == "string" and field.ours(obs)[unit.target] == true
end

-- The leader's: true once it has stood and shot at us for eight seconds.
function M.shoots(obs, unit, say)
  local w = memory.sleeper_shoots
  if type(w) ~= "table" or w.guid ~= unit.guid or type(w.at) ~= "number" or obs.tick < w.at then w = nil end
  if not stands_at_us(obs, unit) then memory.sleeper_shoots = nil return false end
  if not w then memory.sleeper_shoots = { guid = unit.guid, at = obs.tick } return false end
  if obs.tick - w.at <= GIVEN then return false end
  memory.sleeper_shoots = nil
  say(obs, string.format("%s was to sleep and does not: it stands %.0f yards off and shoots; fought like the others", unit.name or tostring(unit.entry), unit.distance or 0))
  return true
end

-- The mage's: a place to put it to sleep from, or nil. Near our ground, and no
-- nearer to any who are not in the fight.
function M.nearer(obs, unit, anchor)
  if obs.rooted or type(unit.x) ~= "number" or unit.distance > FAR or not stands_at_us(obs, unit) then return nil end
  local w = memory.sleep_step
  if type(w) ~= "table" or w.guid ~= unit.guid or type(w.at) ~= "number" or obs.tick < w.at then
    w = { guid = unit.guid, at = obs.tick }
    memory.sleep_step = w
  end
  if obs.tick - w.at > STEPS then return nil end
  local dx, dy = obs.x - unit.x, obs.y - unit.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d <= CAST then return nil end
  local to = { x = unit.x + dx / d * CAST, y = unit.y + dy / d * CAST, z = obs.z }
  if type(anchor) == "table" and type(anchor.x) == "number" and field.gap(to, anchor) > STRAY then return nil end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and not u.is_player and u.guid ~= unit.guid and type(u.x) == "number" and
       math.floor((u.unit_flags or 0) / 0x80000) % 2 == 0 and math.abs((u.z or obs.z) - obs.z) < 15 then
      local after = field.gap(u, to)
      if after < CLEAR and after < field.gap(u, obs) then return nil end
    end
  end
  return to
end

-- The leader dead, and the last one of theirs is the one we keep asleep: his
-- word to sleep it stands for ever, and in a fight nobody drinks or raises.
-- (The Slave Pens, dg5h, 2026-12-26 04:56-05:00: mage and healer alone with
-- one Collaborator, put to sleep again each fifty seconds, the mage at full
-- mana.) Asleep until those of us alive have their mana back, three minutes at
-- most; then it is fought. True: no more sleep for it.
local RESTED = 0.8   -- mana, each of ours who uses it
local HOLD = 720     -- ticks
function M.over(obs, foes, guid, down, say)
  local w = memory.sleeper_over
  if not down or type(guid) ~= "string" or #foes ~= 1 or foes[1].guid ~= guid then
    if #foes > 0 then memory.sleeper_over = nil end
    return false
  end
  if type(w) ~= "table" or w.guid ~= guid or type(w.at) ~= "number" or obs.tick < w.at then
    w = { guid = guid, at = obs.tick }
    memory.sleeper_over = w
  end
  if w.over then return true end
  local low = obs.power_type == 0 and (obs.max_power or 0) > 0 and obs.power / obs.max_power or 1
  for _, m in ipairs(obs.party or {}) do
    if not m.dead and (m.health or 2) > 1 and m.in_view and m.power_type == 0 and (m.max_power or 0) > 0 then low = math.min(low, (m.power or 0) / m.max_power) end
  end
  if low < RESTED and obs.tick - w.at < HOLD then return false end
  w.over = true
  say(obs, string.format("the leader dead and %s the last of them: fought now, not put to sleep again (our lowest mana %.0f%%, after %.0f s)",
                         foes[1].name or tostring(foes[1].entry), low * 100, (obs.tick - w.at) / 4))
  return true
end

return M
