-- Rogue. Opens from stealth with a stun, keeps the target stunned and
-- kicked, finishes with Eviscerate, and has ways out when it goes wrong.
local M = {}

local NOW = { off_gcd = true }
local MELEE = { [1] = true, [2] = true, [4] = true, [3] = true }
-- Going into stealth, or vanishing, puts a carried flag on the ground.
local FLAGS = { "Warsong Flag", "Silverwing Flag", "Netherstorm Flag" }

-- What kinds of control a unit is under, from what its harmful auras do.
local KIND = { [5] = "lost", [7] = "lost", [12] = "stun", [26] = "root", [33] = "slow" }
local kinds = {}
local function afflicted(guid)
  local found = {}
  for _, a in ipairs(wb.auras(guid) or {}) do
    if a.harmful then
      local k = kinds[a.spell]
      if k == nil then
        local f = wb.spell(a.spell)
        k = {}
        for i = 1, 3 do
          local kind = f and KIND[f.auras[i]]
          if kind then k[#k + 1] = kind end
        end
        kinds[a.spell] = k
      end
      for _, kind in ipairs(k) do found[kind] = true end
    end
  end
  return found
end

-- In flight: what the server has slowing or holding us is the Daze of a blow
-- from behind and nothing else. A long cooldown is not spent on that.
-- A chaser is behind us, and the server refuses what we do not face: `turn`
-- asks class.lua to stop and face it for that press (until it does, nothing
-- at the chaser is pressed on the run).
local TURN = { turn = true }

-- A player three or more levels above us, with us as its target: what buys
-- time goes at the first blow, not once a slow has landed (Tirion, 23 Dec:
-- players killed some residents in a median 17 s, before any slow, so the
-- escape never fired).
local function stronger(c, u)
  return u ~= nil and u.is_player and u.hostile and not u.dead and u.targeting_me and (u.level or 0) >= c.obs.level + 3
end

local DAZED = 1604
local function only_dazed(guid)
  local dazed = false
  for _, a in ipairs(wb.auras(guid) or {}) do
    if a.harmful then
      if a.spell == DAZED then dazed = true
      else
        local f = wb.spell(a.spell)
        for i = 1, 3 do
          local kind = f and KIND[f.auras[i]]
          if kind == "slow" or kind == "root" then return false end
        end
      end
    end
  end
  return dazed
end

-- The only enemy after us: no other within 30 yards has us as its target.
local function lone(c, chaser)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and not unit.dead and unit.targeting_me and unit.guid ~= chaser.guid and unit.distance <= 30 then
      return false
    end
  end
  return true
end

local function carrying(c)
  for _, name in ipairs(FLAGS) do
    if c.has(name) then return true end
  end
  return false
end

-- A second enemy player who is on us, within `yards`: somebody to put out of the fight.
local function other(c, yards)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and unit.is_player and not unit.dead and unit.targeting_me and unit.guid ~= c.enemy.guid and
       unit.distance <= yards then
      return unit
    end
  end
  return nil
end

-- Another enemy, player or creature, hitting us within `yards`.
local function add_on_us(c, yards)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and not unit.dead and unit.health > 0 and unit.targeting_me and unit.guid ~= c.enemy.guid and unit.distance <= yards then
      return unit
    end
  end
  return nil
end

-- Stunned, Gouged, Blinded or Sapped already: leave it be.
local function out_of_it(unit)
  local a = afflicted(unit.guid)
  return a.stun or a.lost
end

-- Hidden: say nothing until we are in arm's reach, then the best opener known.
local function open(c, e)
  -- The engine has just turned auto-attack on; a white swing would give us
  -- away before the opener lands.
  wb.stop_attack()
  return c.cast("Cheap Shot", e)
      -- These two only work from behind, so they are for whoever has nothing better.
      or (not c.known("Cheap Shot") and (c.cast("Ambush", e) or c.cast("Garrote", e)))
      or (c.dist <= 4.5 and not c.ready("Cheap Shot") and c.power >= 60 and c.cast("Sinister Strike", e))
      or (c.dist > 15 and c.cast("Sprint", nil, NOW))
end

-- On the way somewhere that matters. Never Stealth or Vanish here: they drop a flag.
function M.travel(c)
  if c.run < 25 or not (c.carrying or c.chasing) then return false end
  return c.cast("Sprint", nil, NOW)
      or (c.carrying and c.hp < 0.7 and c.pressed_by_melee(8) and c.cast("Evasion", nil, NOW))
      or false
end

-- Whether a unit is fighting somebody.
local function fighting(unit) return math.floor((unit.unit_flags or 0) / 0x80000) % 2 == 1 end

-- Sap: only from stealth, and only on somebody not fighting yet. Humanoids only, until the
-- last rank adds beasts, dragonkin and demons.
function M.can_control(c, unit)
  if not c.known("Sap") or c.obs.in_combat or fighting(unit) or carrying(c) then return false end
  if unit.is_player then return true end
  local kind = wb.creature and wb.creature(unit.entry)
  return kind ~= nil and (kind.type == 7 or c.obs.level >= 71 and kind.type >= 1 and kind.type <= 3)
end

function M.control(c, unit)
  local tick = c.obs.tick
  local job = memory.sapping
  if not job or job.guid ~= unit.guid or tick < job.tick or tick - job.tick > 400 then
    job = { guid = unit.guid, tick = tick }
    memory.sapping = job
  end
  if tick - job.tick > 120 then return false end     -- half a minute and no Sap: leave it
  wb.stop_attack()
  if not (c.has("Stealth") or c.has("Vanish")) then
    if c.cast("Stealth", nil, NOW) then return true end
    -- Out of stealth and it is not ready yet: wait for it, but not under its nose.
    if c.stepping{ face = false } then return true end
    if unit.distance < 15 then c.back_off(15) end
    return true
  end
  memory.hid = tick
  -- From the edge of Sap's own reach, not its face: walked in to 2.5 yd, the
  -- rogue was seen on the way and five Saps in a row failed (dga
  -- Gnomeregan, 24 Dec 01:38-01:54, Leprous gnomes, 3-8 yd: Bolvar). A
  -- melee-range Sap still walks in close. From its whole reach, not two yards
  -- within it: the last steps are the ones that are seen (raid fives,
  -- Stratholme, 2026-12-27: neighbours 0.9 to 2.5 yards off at the press, and
  -- within 1.5 a creature sees all round). Nearer once the server has said
  -- "out of range" (97).
  local f = wb.spell(c.known("Sap"))
  local stand = math.max(f and f.range or 5, 5)
  for _, p in ipairs(c.obs.presses or {}) do
    if f and p.spell == c.known("Sap") and p.stage == "failed" and p.reason == 97 and (p.age or 99) < 5 then stand = stand - 2 break end
  end
  if unit.distance > stand then
    if not c.obs.moving or tick % 4 == 0 then wb.approach(unit.guid, math.max(stand - 1.5, 2.5)) end
    return true
  end
  if math.abs(unit.bearing or 0) > 1 then wb.face_unit(unit.guid) return true end
  c.cast("Sap", unit)
  return true
end

-- After Vanish or a Blind to get away: put distance between us and them
-- instead of opening again at a quarter of our health.
function M.evade(c)
  local o = c.obs
  local at = memory.fled
  if not at or o.tick < at or o.tick - at > 60 or c.hp > 0.6 then return false end
  local hidden = c.has("Vanish") or c.has("Stealth")
  -- Seen after all (a poison still ticking, or the aura not shown to us yet): keep running a while.
  if not hidden and o.tick - at > 32 then return false end
  wb.stop_attack()
  if hidden then memory.hid = o.tick end
  if c.enemies(25) == 0 and c.dist > 25 then return true end      -- c.dist: also what no list calls hostile, or is out of sight (class.lua, slip)
  if not hidden then c.cast("Sprint", nil, NOW) end
  if c.stepping{ face = false } then return true end
  c.back_off(25, true)
  return true
end

-- Presses something to get away with, and remembers that we did.
local function flee(c, name, target, opts)
  if not c.cast(name, target, opts) then return false end
  if memory.pressed_at == c.obs.tick then
    memory.fled = c.obs.tick
    -- Whom, and where they stood: some are gone from sight a moment later (a
    -- Kurzen Commando sneaks itself), some are never called hostile (Dalaran's).
    memory.fled_from = {}
    for _, u in ipairs(c.obs.units) do
      if u.x and not u.dead and (u.targeting_me or c.enemy and u.guid == c.enemy.guid) then
        memory.fled_from[u.guid] = { x = u.x, y = u.y, z = u.z }
      end
    end
    wb.stop_attack()                                -- a swing of our own shows us again, or wakes the one we blinded
  end
  return true
end

-- Whether some spell on us can be thrown off with Cloak of Shadows.
local function hexed(c)
  for _, a in ipairs(wb.auras(c.obs.guid) or {}) do
    local f = a.harmful and wb.spell(a.spell)
    if f and f.dispel == 1 then return true end
  end
  return false
end

-- With another player of our group in sight and alive.
local function grouped(o)
  for _, m in ipairs(o.party or {}) do
    if m.in_view and not m.dead and m.guid ~= o.guid then return true end
  end
  return false
end

-- Alone and eating: hidden for the meal. The first bite ends a Vanish or a
-- Stealth (Food lacks the mark in Spell.dbc, AttributesEx 0x20, that Sprint
-- has: may be used hidden), but Stealth may be pressed sitting (Attributes
-- 0x08000000) and does not end the meal. Of 22 rogues dead in a rest begun
-- within 20 s of a Vanish, 11 were attacked within two seconds of sitting
-- down (residents' logs up to 27 December).
-- After the meal the Stealth is dropped again: it walks slowly.
function M.rest(c)
  local o = c.obs
  if o.in_combat or grouped(o) then return false end
  -- Only while the rest is under way (world/errands.lua): the food's aura
  -- outlasts it, and nearly full they hid just to walk slowly into the next
  -- fight (Rexxar, 27 December, 02:04 to 03:14).
  local r = type(memory.errands) == "table" and memory.errands.resting
  local resting, eating = type(r) == "table", false
  for _, a in ipairs(resting and wb.auras(o.guid) or {}) do
    local f = not a.harmful and wb.spell(a.spell)
    for _, kind in ipairs(f and f.auras or {}) do
      if kind == 84 and f.name == "Food" then eating = true end
    end
  end
  if eating then
    if c.has("Stealth") or c.has("Vanish") or not c.cast("Stealth", nil, NOW) then return false end
    if not memory.meal_hid then wb.log(string.format("hidden for the meal, health %.0f%%", 100 * c.hp)) end
    memory.meal_hid = true
    return true
  end
  if memory.meal_hid and not resting then
    memory.meal_hid = nil
    local a = c.aura(nil, "Stealth")
    if a then wb.cancel_aura(a.spell) end
  end
  return false
end

-- Somebody else within reach who has not joined the fight, seen from stealth.
local function bystander(c, e)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and unit.is_player and not unit.dead and unit.guid ~= e.guid and unit.distance <= 4.5 and
       not fighting(unit) then return unit end
  end
  return nil
end

-- Running from a chaser who has us slowed, dazed or rooted (world/life.lua
-- calls this each tick of the flight). One instant press, or nothing and the
-- flight goes on. With no chaser in range (nil), only what needs no
-- target goes. A lone chaser in reach is stunned or gouged; otherwise
-- Sprint, and Vanish when hurt and Sprint is spent.
function M.escape(c, chaser, why)
  local o = c.obs
  local daze = only_dazed(o.guid)
  local it = chaser and afflicted(chaser.guid) or {}
  local alone = chaser and lone(c, chaser) and not (it.stun or it.lost)
  return (c.hp < 0.7 and c.pressed_by_melee(8) and c.cast("Evasion", nil, NOW))
      or (alone and c.combo(chaser) > 0 and c.cast("Kidney Shot", chaser, TURN))
      or (alone and c.cast("Gouge", chaser, TURN))
      or (not daze and c.cast("Sprint", nil, NOW))
      or (not daze and c.hp < 0.5 and not c.ready("Sprint") and not carrying(c) and c.cast("Vanish", nil, NOW))
      or false
end

-- It speeds us, but is aimed at the one who holds the combo points: its first effect takes an enemy (the
-- client's Spell.dbc). Pressed at ourselves it was a bad target (12) all 151 times in 35 recordings of
-- 25 to 27 Dec 2026, three rogues, and never went off.
local function slice(c, e)
  return not c.has("Slice and Dice") and c.cast("Slice and Dice", e)
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local me = afflicted(o.guid)
  if me.stun or me.lost then
    return c.cast("Every Man for Himself", nil, NOW) or c.cast("Will of the Forsaken", nil, NOW)
  end
  -- Stealth's ten seconds start when it ends, not when it was pressed.
  if c.has("Stealth") then memory.hid = o.tick end
  local shown = not memory.hid or o.tick < memory.hid or o.tick - memory.hid > 42
  if c.has("Stealth") or c.has("Vanish") then
    local spare = c.known("Sap") and not o.in_combat and bystander(c, e)
    if spare and c.cast("Sap", spare) then return true end
    return open(c, e)
  end
  local left = e.health / math.max(e.max_health, 1)
  -- In a group, a creature nobody is fighting yet is the tank's to pull: no
  -- creeping or sprinting off to open on it alone (dgh Wailing Caverns, 23 Dec:
  -- Ragbol in stealth 90 yards from his leader, on a Deviate Shambler).
  local alone = not e.is_player and not fighting(e) and grouped(o)
  -- Creeping up is slow: only on somebody fresh and far enough off to be worth it.
  if shown and not alone and not o.in_combat and c.dist > 12 and left > 0.6 and not carrying(c) and c.cast("Stealth", nil, NOW) then return true end

  local close = c.dist <= 5
  local points = c.combo(e)
  local on_us = c.pressed_by_melee(8)
  local it = afflicted(e.guid)
  local second = c.hp < 0.7 and other(c, 9.5)
  local add = add_on_us(c, 5)
  local big = stronger(c, e)
  return c.interrupt("Kick")
      -- A stronger player on us: Evasion against its blows, a stun with what
      -- points we have, Blind before half health, then Vanish (below).
      or (big and MELEE[e.class] and close and c.cast("Evasion", nil, NOW))
      or (big and points >= 1 and not it.stun and not it.lost and c.cast("Kidney Shot", e))
      or (big and c.hp < 0.6 and not it.stun and not it.lost and c.cast("Blind", e))
      or (c.known("Kick") and not c.ready("Kick") and e.casting_spell and (e.cast_remaining or 0) > 0.4 and c.cast("Gouge", e))
      -- Not later: poisons and curses go on ticking, some three per cent a second.
      or (c.hp < 0.4 and (on_us or e.targeting_me) and not carrying(c) and flee(c, "Vanish", nil, NOW))
      or (c.hp < 0.4 and on_us and not c.ready("Vanish") and flee(c, "Blind", on_us))
      or (c.hp < 0.5 and hexed(c) and c.cast("Cloak of Shadows"))
      or (c.hp < 0.6 and on_us and c.cast("Evasion", nil, NOW))
      -- Two on us: Evasion now, not at half health, and Gouge the one we are not killing.
      or (add and c.cast("Evasion", nil, NOW))
      or (second and c.cast("Blind", second))
      or (add and not out_of_it(add) and c.cast("Gouge", add))
      or (c.dist > 10 and not alone and c.cast("Sprint", nil, NOW))
      or (e.is_player and points >= 4 and left > 0.5 and not it.stun and not it.lost and c.cast("Kidney Shot", e))
      or (e.is_player and MELEE[e.class] and e.targeting_me and not it.stun and c.cast("Dismantle", e))
      or (close and left > 0.4 and
          (c.cast("Blood Fury", nil, NOW) or c.cast("Berserking", nil, NOW) or
           (c.power < 40 and c.cast("Adrenaline Rush")) or c.cast("Blade Flurry") or c.cast("Killing Spree", e)))
      -- No Riposte: only a parry lights it up, nothing we are shown says when,
      -- and asked blindly it was refused every time (issue 8, item 3).
      or ((points >= 4 or (points >= 3 and left < 0.6) or (points >= 2 and left < 0.25)) and c.cast("Eviscerate", e))
      -- A target the whole side is on is dead before Slice and Dice has paid for itself.
      or (points >= 2 and left > 0.8 and slice(c, e))
      or c.cast("Sinister Strike", e)
end

-- A burn called by the leader (class.burn): what a plain row in class.lua
-- cannot press. Slice and Dice is kept up through it, and Cold Blood waits for
-- the points of a full Eviscerate, which the fight then presses.
function M.burn(c, e)
  if c.has("Stealth") or c.has("Vanish") or c.dist > 5 then return false end
  local points = c.combo(e)
  if points >= 1 and slice(c, e) then return true end   -- the rotation's own press: no line
  if points >= 4 and not c.has("Cold Blood") and c.cast("Cold Blood", nil, NOW) then
    wb.log("BURN: Cold Blood")
    return true
  end
  return false
end

return M
