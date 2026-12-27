-- Paladin, Retribution. Seal and judge, strike on cooldown, Hammer of
-- Justice to stop a heal or hold a target, and the hands, bubbles and heals
-- that keep itself and nearby teammates alive.
local M = {}

local NOW = { off_gcd = true }
local MELEE = { [1] = true, [2] = true, [4] = true, [6] = true }
local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }
-- Being made immune puts a carried flag on the ground.
local FLAGS = { "Warsong Flag", "Silverwing Flag", "Netherstorm Flag" }
local SILENCED, LEECH = 9, 53   -- a spell mechanic, and the aura of Devouring Plague
local KIND = { [5] = "lost", [7] = "lost", [12] = "stun", [26] = "root", [33] = "slow" }
local facts = {}
-- What a unit is under: the kinds of control on it, and whether something
-- Cleanse ("magic") or Purify ("venom") takes off is among them.
local function afflicted(guid)
  local found = {}
  for _, a in ipairs(wb.auras(guid) or {}) do
    if a.harmful then
      local k = facts[a.spell]
      if k == nil then
        local f = wb.spell(a.spell)
        k = {}
        for i = 1, 3 do
          local kind = f and KIND[f.auras[i]]
          if kind then k[#k + 1] = kind end
        end
        -- Only what holds, slows, silences or eats health unchecked is worth a cleanse.
        local bad = #k > 0 or f and (f.mechanic == SILENCED or f.auras[1] == LEECH)
        if bad and f.dispel == 1 then k[#k + 1] = "magic" end
        if bad and (f.dispel == 3 or f.dispel == 4) then k[#k + 1] = "venom" end
        facts[a.spell] = k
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

local function carrying(c, unit)
  for _, name in ipairs(FLAGS) do
    if c.aura(unit, name) then return true end
  end
  return false
end

local function seal(c)
  if c.known("Seal of Command") then return c.buff("Seal of Command") end
  return c.buff("Seal of Righteousness")
end

-- Heals one to full (class.lua, M.tend): the quick heal when it alone does it.
function M.close(c, who, missing)
  return (c.fills("Flash of Light", missing) and c.cast("Flash of Light", who)) or c.cast("Holy Light", who) or c.cast("Flash of Light", who)
end

function M.rest(c)
  return seal(c)
      -- One aura at a time: asking for the second when the first is up swaps them for ever.
      -- A policy may name another in memory.aura (a raid's fire resistance).
      or c.buff(memory.aura and c.known(memory.aura) and memory.aura or c.known("Retribution Aura") and "Retribution Aura" or "Devotion Aura")
      -- Battle Shout or a Greater Blessing is the stronger: Might bounces off it (9, wsg, 23 Dec).
      or (not memory.blessed and not c.has("Battle Shout") and not c.has("Greater Blessing of Might") and c.buff("Blessing of Might"))
end

-- Whether an enemy melee player is on that teammate.
local function beaten(c, friend)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and unit.is_player and not unit.dead and MELEE[unit.class] and unit.target == friend.guid and
       (unit.x - friend.x) ^ 2 + (unit.y - friend.y) ^ 2 < 64 then
      return true
    end
  end
  return false
end

-- One look around at who can be helped by a hand; and one at who by a cleanse.
local function hands(c)
  if c.mana < 0.15 then return false end
  for _, unit in ipairs(c.obs.units) do
    if unit.is_player and unit.hostile == false and not unit.dead and unit.distance <= 29 then
      local it = afflicted(unit.guid)
      if (it.root or it.slow) and carrying(c, unit) and c.cast("Hand of Freedom", unit) then return true end
      if unit.health > 1 and unit.health < unit.max_health * 0.3 and not MELEE[unit.class] and
         c.ready("Hand of Protection") and beaten(c, unit) and not carrying(c, unit) and
         not c.aura(unit, "Forbearance") and c.cast("Hand of Protection", unit) then
        return true
      end
    end
  end
  return false
end

local function cleanses(c)
  local cleanse = c.known("Cleanse")
  if c.mana < 0.15 then return false end
  for _, unit in ipairs(c.obs.units) do
    if unit.is_player and unit.hostile == false and not unit.dead and unit.distance <= 29 then
      local it = afflicted(unit.guid)
      if it.magic and cleanse and c.cast("Cleanse", unit) then return true end
      if it.venom and (cleanse and c.cast("Cleanse", unit) or c.cast("Purify", unit)) then return true end
    end
  end
  return false
end

-- What each teammate has lost lately, by our own looks: guid -> { { time, health }, ... }.
local seen = {}
local function look(c)
  local now = c.obs.time or 0
  local function note(guid, health)
    local list = seen[guid]
    if not list or list[#list].at > now then list = {} seen[guid] = list end
    if list[#list] and list[#list].at == now then return end
    list[#list + 1] = { at = now, health = health }
    while list[2] and now - list[2].at > 4 do table.remove(list, 1) end      -- Holy Light's 2.5 seconds and two blows' delay, and a little over
  end
  note(c.obs.guid, c.obs.health or 0)
  for _, u in ipairs(c.obs.units) do if u.is_player and u.hostile == false and not u.dead then note(u.guid, u.health) end end
end
-- The health lost in the last `seconds`, heals in between not counted against it.
local function lost(c, guid, seconds)
  local list, sum = seen[guid] or {}, 0
  for i = 2, #list do
    if (c.obs.time or 0) - list[i].at <= seconds then sum = sum + math.max(list[i - 1].health - list[i].health, 0) end
  end
  return sum
end

-- Whether Holy Light is the heal for one who lacks this much. By the spells' own figures it gives more than Flash of
-- Light for the time and for the mana (rank 10: 2,232 at least in 2.5 seconds for 29% of base mana; rank 6 of the
-- Flash: 445 in 1.5 for 7%), and so in play: 1,176 to 1,302 healing a second of cast against 528 to 661 (Uther,
-- three runs of Stratholme, 27 Dec; mana at 90% throughout). So: whenever its least is lacking. A blow puts a
-- cast back half a second, twice at most (AzerothCore, Spell::Delayed), which leaves it ahead. Not when
-- the one falls so fast that it would come too late, by what was lost in as long as it takes; nor with a
-- player beating on us, who breaks what takes long.
local function big(c, who)
  local id = c.known("Holy Light")
  local f = id and wb.spell(id)
  if not f then return false end
  local least = 0
  for i = 1, 3 do if f.effects[i] == 10 then least = math.max(least, f.points[i] or 0) end end
  local unit = who == "self" and c.obs or who
  if least <= 0 or unit.max_health - unit.health < least then return false end
  local hit = c.pressed_by_melee(6)
  if hit and (afflicted(hit.guid).stun or afflicted(hit.guid).lost) then hit = nil end      -- a stunned one puts nothing back
  if hit and hit.is_player then return false end
  return lost(c, unit.guid, f.cast_time + (hit and 1 or 0)) < unit.health
end

-- The worst-hurt of us below that part of its health gets the heal that fits.
local function mend(c, below)
  local who = c.hurt(below, 38)
  if not who then return false end
  -- About to heal ourselves with something hitting us: stun it first, so its
  -- blows do not push the heal back, and the heal lands in the stun.
  local on_us = who == "self" and c.obs.in_combat and c.hp < 0.45 and c.pressed_by_melee(6)
  if on_us and c.ready("Holy Light") then
    local it = afflicted(on_us.guid)
    if not (it.stun or it.lost) and c.cast("Hammer of Justice", on_us) then return true end
  end
  if big(c, who) and c.cast("Holy Light", who) then return true end
  return c.cast("Flash of Light", who) or not c.known("Flash of Light") and c.cast("Holy Light", who) or false
end

function M.support(c)
  look(c)
  local me = afflicted(c.obs.guid)
  local spent = c.has("Forbearance")
  -- Divine Shield works from inside a stun or a fear, and is the best answer to both.
  if c.obs.in_combat and c.hp < 0.3 and not spent then
    if not carrying(c) and c.cast("Divine Shield") then return true end
    if c.cast("Divine Protection", nil, NOW) then return true end
  end
  if me.stun or me.lost then return c.cast("Every Man for Himself", nil, NOW) end
  local dying = c.hurt(0.15, 38)
  if dying and not c.aura(dying, "Forbearance") and c.cast("Lay on Hands", dying) then return true end
  if hands(c) then return true end
  -- Safe behind the shield is the time to mend ourselves properly.
  if c.has("Divine Shield") and c.hp < 0.8 and not c.hurt(math.min(c.hp, 0.35), 38) then return c.cast("Holy Light", "self") end
  -- The hurt before the diseased: a tank went from 42% to 17% while a new disease was cleansed off him twice and an
  -- enemy was judged at 21%, 4.8 seconds without a heal begun (Stratholme, 27 Dec 09:51:46, Uther).
  -- Healing on a par with the other healers: on wsg two paladins healed 40 to
  -- 390 a minute against the priests', druids' and shamans' 340 to 940 when
  -- they waited for 40% (22 Dec). A scratch while the mana lasts, after the cleansing.
  if mend(c, 0.6) then return true end
  if (me.venom or me.magic and c.known("Cleanse")) and c.mana > 0.15 and
     (c.cast("Cleanse", "self") or me.venom and c.cast("Purify", "self")) then
    return true
  end
  return cleanses(c) or c.mana > 0.4 and mend(c, 0.85) or false
end

-- Hammer of Justice and Repentance stop a cast too, but unlike Kick they cost
-- a global cooldown, so they are pressed like any other spell.
local function stop_cast(c)
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and not unit.dead and unit.casting_spell and (unit.cast_remaining or 0) > 0.4 and unit.distance <= 19 then
      if c.cast("Hammer of Justice", unit) or c.cast("Repentance", unit) then return true end
    end
  end
  return false
end

-- On the way somewhere that matters. Never Divine Shield with a flag: it drops it.
function M.travel(c)
  local me = afflicted(c.obs.guid)
  if me.stun or me.lost then return false end
  return ((me.root or me.slow) and c.cast("Hand of Freedom", "self"))
      or (c.carrying and c.hp < 0.4 and not c.has("Forbearance") and c.cast("Divine Protection", nil, NOW))
      or false
end

-- Running from a chaser who has us slowed, dazed or rooted (world/life.lua
-- calls this each tick of the flight). One instant press, or nothing and the
-- flight goes on. With no chaser in range (nil), only what needs no
-- target goes. Shield first under a quarter, then free the legs, then put
-- a lone chaser down.
function M.escape(c, chaser, why)
  local o = c.obs
  local me = afflicted(o.guid)
  local daze = only_dazed(o.guid)
  local it = chaser and afflicted(chaser.guid) or {}
  return (c.hp < 0.25 and not daze and not carrying(c) and not c.has("Forbearance") and c.cast("Divine Shield"))
      or ((me.root or me.slow) and c.cast("Hand of Freedom", "self"))
      or (chaser and not daze and lone(c, chaser) and not (it.stun or it.lost) and c.cast("Hammer of Justice", chaser, TURN))
      or false
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  local me = afflicted(o.guid)
  if me.stun or me.lost then return false end   -- support has the ways out
  -- Support is asked every other tick only (class.lua): no strike in between while one is low, for a healer none
  -- while anybody is hurt.
  if mend(c, include("talents").role == "healer" and 0.6 or 0.35) then return true end
  local it = afflicted(e.guid)
  local left = e.health / math.max(e.max_health, 1)
  local close = c.dist <= 5
  local free = not it.stun and not it.lost
  return c.interrupt("Arcane Torrent") or stop_cast(c)
      or ((me.root or me.slow and c.dist > 6) and c.cast("Hand of Freedom", "self"))
      or seal(c)
      -- A stronger player on us: Hammer of Justice at the first blow, and the
      -- six seconds of its stun spent on our own health.
      or (stronger(c, e) and free and c.cast("Hammer of Justice", e))
      or (stronger(c, e) and it.stun and c.hp < 0.7 and c.cast("Holy Light", "self"))
      or (e.is_player and free and (left < 0.5 or HEALER[e.class] or c.dist > 6 and e.moving or c.hp < 0.5) and
          c.cast("Hammer of Justice", e))
      or (left < 0.2 and c.cast("Hammer of Wrath", e))
      or (close and left > 0.4 and c.cast("Avenging Wrath", nil, NOW))
      -- Both strike as hard; Wisdom pays for the heals.
      or c.cast(c.known("Judgement of Wisdom") and "Judgement of Wisdom" or "Judgement of Light", e)
      or c.cast("Crusader Strike", e)
      or c.cast("Divine Storm")
      or (c.has("The Art of War") and c.cast("Exorcism", e))
      or (c.dist <= 8 and c.mana > (c.enemies(8) >= 2 and 0.4 or 0.6) and c.cast("Consecration"))
      or (close and not e.moving and c.mana > 0.3 and c.cast("Exorcism", e))
      or (c.mana < 0.3 and c.cast("Divine Plea"))
end

return M
