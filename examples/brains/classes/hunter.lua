-- Hunter. Shoots from range when it has a bow or gun and ammunition; what
-- reaches it is slowed, trapped or stung, and then walked away from.
--
-- Disengage is left out on purpose: the leap is not checked against walls,
-- and one taken in a flag room left the hunter inside the wall, unable to
-- move or see anybody, for the rest of the match.
local M = {}

local NOW = { off_gcd = true }
local NEXT_SWING = { off_gcd = true, repeating = true }
local STILL = { still = true }     -- refused on the move although the client data gives it no cast time
local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }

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

-- Raptor Strike goes with the next swing; asking again before then cancels it.
local function raptor(c, e)
  local tick = c.obs.tick
  if memory.swung and tick >= memory.swung and tick - memory.swung < 14 then return false end
  -- Queued even at a target on the move: an interrupted Raptor Strike costs
  -- nothing, and holding it back halved those that landed (lab2, 22 Dec).
  if not c.cast("Raptor Strike", e, NEXT_SWING) then return false end
  memory.swung = tick
  return true
end

local function has_ranged(c)
  for _, item in ipairs(c.obs.items) do
    if item.worn and item.slot == 17 and (item.inventory_type == 15 or item.inventory_type == 26) then return true end
  end
  return false
end

M.ranged = has_ranged
M.nuke = "Arcane Shot"

-- Chooses what we shoot: the hardest-hitting ammunition in the bags that fits
-- the weapon (arrows for bows and crossbows, bullets for guns), looked for
-- every ten seconds, so that what is brought is shot at once; loaded when it is
-- another than before, or after none, and again every five minutes.
local GUN, BULLET = 3, 3
-- Vendor ammunition by the level it asks for, to name in the log when there is
-- none (somebody supplies it); each is checked with wb.item before it is named.
local VENDOR = { arrow = { { 55, 28053 }, { 40, 11285 }, { 25, 3030 }, { 10, 2515 }, { 1, 2512 } },
                 bullet = { { 55, 28060 }, { 40, 11284 }, { 25, 3033 }, { 10, 2519 }, { 1, 2516 } } }
local function wanted(gun, level)
  for _, v in ipairs(VENDOR[gun and "bullet" or "arrow"]) do
    local f = v[1] <= level and wb.item(v[2])
    if f and f.class == 6 and (f.subclass == BULLET) == gun and (f.required_level or 0) <= level then return v[2] end
  end
  return nil
end
-- A bow or gun with nothing to shoot is no ranged weapon: we fight in melee
-- (dgh Gnomeregan 2026-12-24 17:12-17:16: Ragsyn, out of arrows, stood at
-- range through four fights and pressed nothing that landed). Counted every
-- five seconds; a weapon the item table does not know shoots as before.
local function loaded(o)
  local seen = memory.ammo_seen
  if type(seen) == "table" and type(seen.tick) == "number" and o.tick >= seen.tick and o.tick - seen.tick < 20 then return seen.any ~= false end
  local gun
  for _, item in ipairs(o.items) do
    if item.worn and item.slot == 17 then
      local facts = wb.item(item.entry)
      if facts then gun = facts.subclass == GUN end
    end
  end
  local any = gun == nil
  if not any then
    for _, item in ipairs(o.items) do
      local facts = not item.worn and wb.item(item.entry)
      if facts and facts.class == 6 and (facts.subclass == BULLET) == gun and (facts.required_level or 0) <= o.level then any = true break end
    end
  end
  memory.ammo_seen = { tick = o.tick, any = any }
  return any
end
M.ranged = function(c) return has_ranged(c) and loaded(c.obs) end

local function ammo(c)
  local o = c.obs
  if memory.ammo_at and o.tick >= memory.ammo_at and o.tick - memory.ammo_at < 40 then return false end
  memory.ammo_at = o.tick
  local gun
  for _, item in ipairs(o.items) do
    if item.worn and item.slot == 17 then
      local facts = wb.item(item.entry)
      if facts then gun = facts.subclass == GUN end
    end
  end
  if gun == nil then return false end
  local best, most
  for _, item in ipairs(o.items) do
    local facts = not item.worn and wb.item(item.entry)
    if facts and facts.class == 6 and (facts.subclass == BULLET) == gun and (facts.required_level or 0) <= o.level and
       (not best or (facts.dps or 0) > most) then
      best, most = item.entry, facts.dps or 0
    end
  end
  if not best then
    -- Auto Shot stops with the last arrow. Somebody has to bring more.
    -- Looked for every ten seconds, so that what is brought is shot at once;
    -- said every five minutes.
    memory.ammo_set = nil
    local told = memory.ammo_told
    if told and o.tick >= told and o.tick - told < 1200 then return false end
    memory.ammo_told = o.tick
    local need = wanted(gun, o.level)
    wb.log(string.format("hunter: no ammunition left for the ranged weapon: needs %s%s", gun and "bullets" or "arrows",
                         need and string.format(", item %d or any that fit", need) or ""))
    return false
  end
  local set = memory.ammo_set
  if type(set) == "table" and set.item == best and o.tick >= set.tick and o.tick - set.tick < 1200 then return false end
  memory.ammo_set = { item = best, tick = o.tick }
  wb.set_ammo(best)
  return true
end

-- The aspects cost no global cooldown (Spell.dbc, field 206), so the next shot need not wait for one: 254 of
-- them in the fights of the dungeon parties' hunters, 25 to 27 Dec 2026, held it up 1.5 s in the middle, 440 s in all.
-- Hawk to shoot with; Viper from a nearly empty mana bar until it is half full.
-- Resting, sooner and for longer: a raid waited minutes for a hunter in Hawk at a
-- third of his mana (24 Dec 13:29). Shooting again, Hawk is back on.
local function aspect(c, resting)
  if c.known("Aspect of the Viper") then
    if c.mana < (resting and 0.6 or 0.12) then memory.viper = true elseif c.mana > (resting and 0.9 or 0.5) then memory.viper = false end
    if memory.viper then return c.buff("Aspect of the Viper", NOW) end
  end
  -- A raid's word: one hunter wears what shields us all (Aspect of the Wild, raid/last_third.lua).
  if memory.aspect and c.known(memory.aspect) then return c.buff(memory.aspect, NOW) end
  return c.buff("Aspect of the Hawk", NOW)
end

-- Our pet, when it is out, alive and in view.
local function companion(c)
  local guid = wb.pet and wb.pet()
  if not guid then return nil end
  for _, unit in ipairs(c.obs.units) do
    if unit.guid == guid and not unit.dead and unit.health > 0 then return unit end
  end
  return nil
end

-- Mend Pet heals over several seconds: once it is on, let it run.
local function mend(c, below)
  local pet = companion(c)
  return pet ~= nil and pet.health < pet.max_health * below and not c.aura(pet, "Mend Pet") and c.cast("Mend Pet", pet) or false
end

function M.rest(c)
  return mend(c, 0.8) or ammo(c) or aspect(c, true)
end

-- An enemy player other than our target worth putting to sleep: one casting
-- a heal or on us first of all, and never one already held.
local function sleeper(c)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and unit.is_player and not unit.dead and unit.guid ~= c.enemy.guid and unit.distance <= 34 and
       unit.distance >= 10 and
       (unit.targeting_me or HEALER[unit.class] and unit.casting_spell) then
      local it = afflicted(unit.guid)
      if not it.stun and not it.lost and not it.root then return unit end
    end
  end
  return nil
end

-- On the way somewhere that matters: Cheetah while nobody is near enough to
-- hit us, because a hit in it dazes. Resting or fighting puts Hawk back on.
function M.travel(c)
  if c.run < 40 or not (c.carrying or c.chasing) then return false end
  if c.enemies(35) > 0 then return c.has("Aspect of the Cheetah") and aspect(c) or false end
  return c.buff("Aspect of the Cheetah", NOW)
end

-- Freezing Trap and Frost Trap share one cooldown of half a minute.
local function ice(c, name)
  local tick = c.obs.tick
  if memory.iced and tick >= memory.iced and tick - memory.iced < 122 then return false end
  if not c.cast(name) then return false end
  if memory.pressed_at == tick then memory.iced = tick end
  return true
end

function M.can_control(c, unit)
  if not c.known("Freezing Trap") then return false end
  local job = memory.trapping
  if job and job.guid == unit.guid and c.obs.tick >= job.tick and c.obs.tick - job.tick < 72 then return true end
  if not c.ready("Freezing Trap") or memory.iced and c.obs.tick >= memory.iced and c.obs.tick - memory.iced < 122 then return false end
  if unit.is_player then return true end
  local kind = wb.creature and wb.creature(unit.entry)
  return kind ~= nil and (kind.rank or 0) < 3
end

-- One chosen enemy into the ice: lay the trap at our feet, step back so that
-- it lies between us, and once it is armed make that one come for us. Nothing
-- is shot at it after that, because a hit breaks the ice.
function M.control(c, unit)
  local o = c.obs
  local job = memory.trapping
  if not job or job.guid ~= unit.guid or o.tick < job.tick or o.tick - job.tick >= 72 then
    if unit.distance > 30 then
      if not o.moving then wb.approach(unit.guid, 26) end
      return true
    end
    if not ice(c, "Freezing Trap") then return false end
    memory.trapping = { guid = unit.guid, tick = o.tick, x = o.x, y = o.y, z = o.z }
    return true
  end
  wb.stop_attack()
  memory.shot = nil
  if wb.pet_follow and wb.pet and wb.pet() then wb.pet_follow() memory.pet_on = nil end
  if not job.stepped then
    local dx, dy = job.x - unit.x, job.y - unit.y
    local d = math.max(math.sqrt(dx * dx + dy * dy), 0.1)
    wb.move_to(job.x + dx / d * 6, job.y + dy / d * 6, job.z)
    job.stepped = true
    return true
  end
  if o.tick - job.tick < 10 or o.moving or unit.targeting_me or job.called then return true end
  if math.abs(unit.bearing or 0) > 0.8 then wb.face_unit(unit.guid) return true end
  if c.cast("Distracting Shot", unit) or c.cast("Concussive Shot", unit) or c.cast("Arcane Shot", unit) then job.called = true end
  return true
end

-- The first two seconds of a flight: escape calls ten seconds apart are
-- separate flights.
local function flight_start(c)
  local tick, f = c.obs.tick, memory.hunter_flight
  if type(f) ~= "table" or type(f.at) ~= "number" or type(f.seen) ~= "number"
      or tick < f.seen or tick - f.seen > 40 then
    f = { at = tick, seen = tick }
    memory.hunter_flight = f
  end
  f.seen = tick
  return tick - f.at <= 8
end

-- Running from a chaser (world/life.lua calls this each tick of the flight
-- while we are slowed, dazed, rooted or struck by a player). One instant
-- press, or nothing and the flight goes on. With no chaser in range (nil),
-- only what needs no target goes. A lone chaser not yet slowed is shot or
-- clipped; Frost Trap at our feet holds any number once they are close.
-- Only struck, still at full speed: the turn for a shot costs the ground the
-- run is for, so it goes in the first two seconds and not after (Tirion,
-- 23 Dec: 10 of 16 hunter flights died after struck called this, against
-- 36% before; Concussive Shot 9). Cheetah while nobody is within 35 yards,
-- off again once one is: a hit in it dazes (Thrall).
function M.escape(c, chaser, why)
  local it = chaser and afflicted(chaser.guid) or {}
  local free = not (it.slow or it.root or it.stun or it.lost)
  local struck_only = why ~= nil and why.struck and not (why.slowed or why.dazed or why.rooted)
  local turn_ok = not struck_only or flight_start(c)
  local alone = chaser and free and turn_ok and lone(c, chaser)
  local close = chaser and chaser.distance <= 10 or (not chaser and c.enemies(10) > 0)
  local near = (chaser and chaser.distance <= 35) or c.enemies(35) > 0
  return (alone and c.cast("Concussive Shot", chaser, TURN))
      or (alone and c.cast("Wing Clip", chaser, TURN))
      or (free and close and ice(c, "Frost Trap"))
      or (near and c.has("Aspect of the Cheetah") and aspect(c))
      or (struck_only and not near and c.buff("Aspect of the Cheetah", NOW))
      or false
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local me = afflicted(o.guid)
  if me.stun or me.lost then
    return c.cast("Every Man for Himself", nil, NOW) or c.cast("Will of the Forsaken", nil, NOW)
  end
  -- Loaded in a fight too: a hunter who never rests carried a thousand arrows and shot none (Alterac,
  -- 25 Dec 20:33). It costs no turn.
  ammo(c)
  -- A stronger player on us: Deterrence before half health, not at 30%.
  if stronger(c, e) and c.hp < 0.5 and c.cast("Deterrence", nil, NOW) then return true end
  if c.hp >= 0.3 and c.stepping() then return true end   -- a step away runs to its end (below 30%, Deterrence first)
  local it = afflicted(e.guid)
  local held = it.stun or it.root or it.lost
  local slowed = held or it.slow
  if not c.ranged then
    return (not slowed and c.dot("Wing Clip", e)) or c.cast("Mongoose Bite", e) or raptor(c, e)
  end
  if c.dist < 6 then
    -- In its face: slow it, walk off, and swing until that is possible.
    memory.shot = nil   -- Auto Shot has to be started again from range
    if o.attack_target ~= e.guid then wb.attack(e.guid) end
    return (c.hp < 0.3 and c.cast("Deterrence", nil, NOW))
        or (not held and e.targeting_me and c.cast("Scatter Shot", e))
        or (not slowed and c.dot("Wing Clip", e))
        or (e.targeting_me and not held and ((c.enemies(10) >= 2 and ice(c, "Freezing Trap")) or
             ice(c, "Frost Trap") or ice(c, "Freezing Trap") or c.cast("Immolation Trap")))
        or (slowed and not me.root and c.back_off(16))
        or c.cast("Mongoose Bite", e)
        or raptor(c, e)
  end
  if memory.shot ~= e.guid or o.tick - (memory.shot_at or 0) > 40 or o.tick < (memory.shot_at or 0) then
    if c.cast("Auto Shot", e, NEXT_SWING) then
      memory.shot, memory.shot_at = e.guid, o.tick
      return true
    end
  end
  local left = e.health / math.max(e.max_health, 1)
  local second = c.ready("Wyvern Sting") and sleeper(c)
  return (c.hp < 0.3 and c.pressed_by_melee(8) and c.cast("Deterrence", nil, NOW))
      or (second and c.cast("Wyvern Sting", second))
      -- A creature coming at us with no pet to hold it: slow it, so it is shot on the way.
      or ((e.is_player or not companion(c)) and not slowed and (e.targeting_me or e.moving) and c.cast("Concussive Shot", e))
      or aspect(c)
      or (c.hp > 0.4 and mend(c, 0.5))
      or (companion(c) and c.cast("Kill Command", nil, NOW))
      or (left > 0.5 and (c.cast("Rapid Fire", nil, NOW) or c.cast("Blood Fury", nil, NOW)))
      or (e.is_player and left > 0.4 and c.dot("Hunter's Mark", e))
      or (left < 0.2 and c.cast("Kill Shot", e))
      or c.cast("Explosive Shot", e)
      or c.dot("Black Arrow", e)
      or (left > 0.25 and c.dot("Serpent Sting", e))
      or c.cast("Multi-Shot", e, STILL)
      or c.cast("Arcane Shot", e)
      or c.cast("Steady Shot", e)
end

return M
