-- Fighting shared by the battleground policies. It plays whatever is on the
-- character's bar (`bar = <spell ids>` in the config, or `wb ctl <name> bar`),
-- so one file serves every class: the tables below only say what kind of
-- spell each id is. Anything not listed is treated as a plain attack.
--
--   local combat = include("combat")
--   combat.upkeep(obs)        -- out of a fight: wear better gear, keep buffs up
--   combat.fight(obs, enemy)  -- close in and press buttons

local DOT = { [970] = true, [980] = true, [1094] = true, [1715] = true, [2944] = true, [2974] = true, [6222] = true, [6547] = true, [8052] = true, [8925] = true, [9835] = true, [10894] = true, [11574] = true, [11713] = true, [19280] = true, [25309] = true, [25311] = true, [29228] = true }
local HEAL = { [647] = true, [2061] = true, [5188] = true, [8004] = true, [10468] = true, [10917] = true, [25292] = true, [25297] = true }
local BUFF = { [325] = true, [643] = true, [706] = true, [782] = true, [5242] = true, [7128] = true, [7301] = true, [9910] = true, [10220] = true, [10293] = true, [10432] = true, [10952] = true, [11735] = true, [13163] = true, [21084] = true, [25289] = true }

local CASTER = { [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }
local GCD_TICKS = 6      -- 1.5 s at four ticks a second
local SULK_TICKS = 16    -- leave a spell the server just refused alone for 4 s

local M = {}

function M.busy(obs)
  local last = obs.presses[1]
  return obs.casting_spell ~= nil or (last and (last.stage == "sent" or last.stage == "started")) or false
end

local function has(auras, spell)
  for _, a in ipairs(auras or {}) do
    if a.spell == spell then return true end
  end
  return false
end

local function usable(obs, s)
  if not s.known or s.cooldown > 0 or s.cost > obs.power then return false end
  local refused = memory.refused and memory.refused[s.spell]
  return not (refused and obs.tick >= refused and obs.tick - refused < SULK_TICKS)
end

-- Sends one press and remembers when, so the next waits out the global cooldown.
local function press(obs, s, guid)
  memory.pressed, memory.pressed_spell = obs.tick, s.spell
  if guid then wb.cast(s.spell, guid) else wb.cast(s.spell) end
  return true
end

-- True when a press may go out now. Notes a refusal of the previous one.
local function may_press(obs)
  if M.busy(obs) then return false end
  local last = obs.presses[1]
  if last and last.stage == "failed" and last.spell == memory.pressed_spell then
    memory.refused = memory.refused or {}
    memory.refused[last.spell] = memory.pressed
    memory.pressed_spell = nil
    return true                      -- a refused press costs no global cooldown
  end
  return not memory.pressed or obs.tick - memory.pressed >= GCD_TICKS or obs.tick < memory.pressed
end

local function stand_still(obs, s)
  if s.cast_time > 0 and obs.moving then
    wb.stop()
    return false
  end
  return true
end

-- Puts on anything in the bags that is green or better and can be worn. One
-- piece a call; each piece is tried again only after a minute.
local function gear_up(obs)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  memory.tried = memory.tried or {}
  for _, item in ipairs(obs.items) do
    if not item.worn and item.inventory_type ~= 0 and item.quality >= 2 then
      local at = memory.tried[item.guid]
      if not at or obs.tick - at > 240 or obs.tick < at then
        memory.tried[item.guid] = obs.tick
        wb.equip(item.guid)
        return true
      end
    end
  end
  return false
end

local function buff_up(obs)
  for _, s in ipairs(obs.bar) do
    if BUFF[s.spell] and usable(obs, s) and not has(obs.auras, s.spell) then
      if stand_still(obs, s) then press(obs, s) end
      return true
    end
  end
  return false
end

local function heal_self(obs)
  if obs.health * 2 > obs.max_health then return false end
  for _, s in ipairs(obs.bar) do
    if HEAL[s.spell] and usable(obs, s) then
      if stand_still(obs, s) then press(obs, s) end
      return true
    end
  end
  return false
end

-- A unit shows only its first few auras, so a well-buffed enemy can hide our
-- own: also remember what we put on whom, for twelve seconds.
local function dotted(obs, enemy, spell)
  if has(enemy.auras, spell) then return true end
  local mine = memory.dots and memory.dots[spell]
  return mine ~= nil and mine.guid == enemy.guid and obs.tick >= mine.tick and obs.tick - mine.tick < 48
end

-- Healers: mends the worst-hurt teammate in reach who is under 60% health.
-- Returns true when it did something this tick.
function M.support(obs)
  local heal
  for _, s in ipairs(obs.bar) do
    if HEAL[s.spell] and usable(obs, s) then heal = s break end
  end
  if not heal or not may_press(obs) then return false end
  local worst, least
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.hostile == false and not unit.dead and unit.health > 1 and unit.max_health > 0 and
       unit.distance < math.min(heal.range_friend > 0 and heal.range_friend or heal.range, 38) then
      local part = unit.health / unit.max_health
      if part < 0.6 and (not least or part < least) then worst, least = unit, part end
    end
  end
  if not worst then return false end
  if stand_still(obs, heal) then press(obs, heal, worst.guid) end
  return true
end

-- Out of a fight. Returns true when it did something this tick.
function M.upkeep(obs)
  if obs.dead or obs.ghost then return false end
  if gear_up(obs) then return true end
  if not may_press(obs) then return false end
  return heal_self(obs) or buff_up(obs)
end

function M.fight(obs, enemy)
  memory.goal = nil
  local caster = CASTER[obs.class]
  local reach = 4
  if caster then
    reach = 26
    for _, s in ipairs(obs.bar) do
      if s.known and not HEAL[s.spell] and not BUFF[s.spell] and s.range > 5 and s.range - 4 < reach then
        reach = s.range - 4
      end
    end
  elseif obs.attack_target ~= enemy.guid then
    wb.attack(enemy.guid)
  end
  local closing = enemy.distance > reach
  if closing and not obs.moving then wb.approach(enemy.guid, caster and reach - 4 or 2.5) end
  if not closing then wb.face_unit(enemy.guid) end
  if not may_press(obs) then return end
  if heal_self(obs) or (not obs.in_combat and buff_up(obs)) then return end
  if obs.tick % 3 == 0 and M.support(obs) then return end
  for _, s in ipairs(obs.bar) do
    local attack = not HEAL[s.spell] and not BUFF[s.spell]
    local in_range = enemy.distance <= math.max(s.range, 5) - 0.5
    if attack and in_range and usable(obs, s) and not (DOT[s.spell] and dotted(obs, enemy, s.spell)) then
      if s.cast_time > 0 and closing then return end   -- keep running; cast on arrival
      if stand_still(obs, s) then
        press(obs, s, enemy.guid)
        if DOT[s.spell] then
          memory.dots = memory.dots or {}
          memory.dots[s.spell] = { guid = enemy.guid, tick = obs.tick }
        end
      end
      return
    end
  end
end

return M
