-- Warrior. Lives in Battle Stance and steps into Berserker Stance only to
-- Pummel a cast or Intercept something running away. Mortal Strike on
-- cooldown, Overpower and Victory Rush the moment they light up, Hamstring
-- on players, Execute under a fifth.
local M = {}

local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }
local NOW = { off_gcd = true }
local ANY_FACING = { off_gcd = true, any_facing = true }   -- Taunt: the server takes it at any facing
-- Attacks that wait for the next swing are never answered before it lands,
-- so like Auto Shot they must not hold the other buttons back.
local NEXT_SWING = { off_gcd = true, repeating = true }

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

-- Whether a passive ability has been learned (the engine's book leaves them out).
local passives, passives_of = {}, -1
local function trained(name)
  local n = wb.spell_count()
  if n ~= passives_of then
    passives, passives_of = {}, n
    for _, s in ipairs(wb.spellbook() or {}) do
      if s.passive then passives[s.name] = true end
    end
  end
  return passives[name] == true
end

local function in_reach(c, name)
  local range = c.range(name)
  return range and c.dist <= math.max(range, 5) - 0.5
end

-- Ticks since something we noted down; large if never.
local function since(c, key)
  local at = memory[key]
  return at and c.obs.tick >= at and c.obs.tick - at or 9999
end

-- Whether we know that spell to be cooling down, whatever our rage.
local function on_cooldown(name, c)
  local id = c.known(name)
  local cool = id and memory.cool and memory.cool[id]
  return id ~= nil and (wb.cooldown(id) > 0 or cool ~= nil and c.obs.tick < cool)
end

-- Presses a spell that only works in one stance, changing stance first when
-- that is needed. Changing keeps ten rage, enough for Pummel or Intercept,
-- with Stance Mastery and none at all without it: then it is not worth it.
local function from(c, stance, name, target, opts)
  if c.has(stance) or not c.known(stance) then return c.cast(name, target, opts) end
  if stance ~= "Battle Stance" and not trained("Stance Mastery") then return false end
  if not c.ready(name) or not (c.free or opts and opts.off_gcd) then return false end
  if since(c, "stance_at") < 8 then return false end
  if not c.cast(stance, nil, NOW) then return false end
  memory.stance_at = c.obs.tick
  return true
end

-- The nearest enemy in arm's reach with enough of a cast left to stop:
-- changing stance on the way takes about another half second. Not a cast
-- that no interrupt stops (stoppable.lua).
local function caster_at_hand(c)
  local enough = c.has("Berserker Stance") and 0.3 or 1.1
  for _, unit in ipairs(c.obs.units) do
    if unit.hostile and not unit.dead and unit.distance <= 4.5 and unit.casting_spell and
       (unit.cast_remaining or 0) > enough and include("stoppable").can(unit.casting_spell) then
      return unit
    end
  end
  return nil
end

-- With another player of our group in sight and alive.
local function grouped(o)
  for _, m in ipairs(o.party or {}) do
    if m.in_view and not m.dead and m.guid ~= o.guid then return true end
  end
  return false
end

-- In a group at all, in sight or not.
local function in_group(o)
  for _, m in ipairs(o.party or {}) do if m.guid ~= o.guid then return true end end
  return false
end

-- Whoever holds these is tanking: an enemy on them is where it should be.
local TANKING = { "Defensive Stance", "Bear Form", "Dire Bear Form", "Righteous Fury" }
local function tanking(guid)
  for _, a in ipairs(wb.auras(guid) or {}) do
    local f = wb.spell(a.spell)
    if f then
      for _, name in ipairs(TANKING) do if f.name == name then return true end end
    end
  end
  return false
end

-- Whether that enemy is ours by the server's own threat list, whomever it looks at: for the length of a
-- cast it turns to whom the spell is for and stays ours. (111 warrior recordings of the dungeon parties,
-- 25 to 27 Dec 2026: 613 of the 615 Taunts wasted on an enemy already on us went where the list held us, and none of
-- the 4,378 that turned one.)
local function holds_us(c, guid)
  local t = wb.threat and wb.threat(guid)
  return type(t) == "table" and type(t.holder) == "string" and string.lower(t.holder) == string.lower(c.obs.guid)
end

-- Enemies within `yards` that have somebody other than us, and other than a
-- tank, as their target, and are not ours all the same: the nearest, and how many.
local function loose(c, yards)
  local best, n = nil, 0
  for _, unit in ipairs(c.obs.units) do
    local on = unit.target
    if unit.hostile and not unit.dead and unit.health > 0 and unit.distance <= yards and on and on ~= c.obs.guid and
       (tonumber(on, 16) or 0) ~= 0 and not tanking(on) and not holds_us(c, unit.guid) then
      n = n + 1
      if not best or unit.distance < best.distance then best = unit end
    end
  end
  return best, n
end

-- Taunt's eight seconds, from any press of it the server took, ours or the
-- dungeon party's walk-taunt (camp.press goes round class.lua, so c.ready
-- never hears of it). dgh SFK, 24 Dec 00:12:45-00:13:15: Ragdan's Taunt
-- refused "not ready" (67) three times in 30 s, two landed, the walk-taunt
-- 6 s after one of them; Challenging Shout and the claps waited behind it.
-- A press still on its way holds this tick; a "not ready" holds two seconds.
local function taunt_spent(c)
  local o = c.obs
  local at = memory.taunt_at
  if type(at) ~= "number" or o.tick < at then at = nil end
  local held = false
  for _, p in ipairs(o.presses or {}) do
    local f = p.spell and wb.spell(p.spell)
    if f and f.name == "Taunt" then
      local t = o.tick - math.floor((p.age or 0) * 4)
      if p.stage == "launched" then
        if not at or t > at then at = t end
      elseif p.stage == "sent" or p.stage == "started" then
        held = true
      elseif p.stage == "failed" and p.reason == 67 and o.tick - t < 8 then
        held = true
      end
    end
  end
  memory.taunt_at = at
  return held or (at ~= nil and o.tick - at < 32)
end

-- A strike laid on the next swing and not landed yet. Laying another, the same
-- or not, takes the first off again: a tank pressed Cleave each tick at 45
-- rage and more, 26 were cut and one landed (dg5a Blood Furnace, 25 Dec).
local SWING = { ["Cleave"] = true, ["Heroic Strike"] = true }
local function laid(o)
  for _, p in ipairs(o.presses or {}) do
    if (p.stage == "sent" or p.stage == "started") and (p.age or 0) < 4 then
      local f = p.spell and wb.spell(p.spell)
      if f and SWING[f.name] then return true end
    end
  end
  return false
end

-- Rage kept for Thunder Clap while three and more are in its reach: it lays its threat on every one of them, Sunder
-- Armor on one, and Demoralizing Shout a threat of 44 shared among all it reaches. (The warriors' 655 dungeon fights
-- with six and more at once, logs of 23 to 30 Dec 2026: 4.2 Sunders a minute, 2.2 shouts and 0.8 claps; at five of six
-- looks the tank had less than the clap's 20 rage. The shout went out again for each newcomer.)
-- Nothing is kept where it cannot be pressed: not known, refused or held back a moment ago, or one of its reach asleep
-- or one of ours turned against us.
-- Three: at level 48 (rank 4, 209 attack power, Ragdan) a clap's threat is near 200 on each, 1.85 times its damage, for
-- 20 rage; a Sunder's is 345 on one for 15. Not reckoned for lower levels, where the clap does less.
local CROWD = 3
local function clap_price(c, near)
  local id = near >= CROWD and c.known("Thunder Clap")
  local f = id and wb.spell(id)
  if not f then return 0 end
  local shy = type(memory.shy) == "table" and memory.shy[id]
  if type(shy) == "table" and c.obs.tick >= shy.at and c.obs.tick - shy.at < shy.wait then return 0 end
  local held = include("class").held
  for _, u in ipairs(c.obs.units) do
    if u.hostile and not u.dead and u.distance < 10 and (u.is_player and u.in_party or held(u.guid)) then return 0 end
  end
  return f.cost or 0
end

-- Whether what this one costs leaves the clap's price in hand.
local function spare(c, name, kept)
  local id = kept > 0 and c.known(name)
  local f = id and wb.spell(id)
  return not f or c.power - (f.cost or 0) >= kept
end

-- Whether fewer than half of those in reach have the shout on them (the rule of the party's retreat fight, party.lua).
local function unshouted(c)
  local all, on = 0, 0
  for _, u in ipairs(c.obs.units) do
    if u.hostile and not u.dead and u.health > 1 and u.distance <= 8 then
      all = all + 1
      if c.aura(u, "Demoralizing Shout") then on = on + 1 end
    end
  end
  return on * 2 < all
end

-- Tanking for a group (the dungeon party puts us in Defensive Stance): no
-- stance changes, and threat first. Whatever has gone for someone else is
-- taunted back from up to 30 yards; with Taunt spent, Challenging Shout for
-- two or more, and Thunder Clap and Demoralizing Shout, which reach every
-- enemy near us (dga Stockade, 23 Dec: Degdan pressed Taunt twice and
-- Demoralizing Shout never in 120 presses, a pull of five went for the healer
-- and both died).
-- `alone`: none of the group is in sight. Nothing is called off anybody then.
local function tank(c, e, alone)
  local o = c.obs
  local near = c.enemies(8)
  local away, close_astray = nil, 0
  if not alone then
    away = loose(c, 30)
    close_astray = select(2, loose(c, 10))
  end
  local demo
  if near >= CROWD then demo = unshouted(c) else demo = c.aura(e, "Demoralizing Shout") == nil and e.distance <= 10 end
  local kept = clap_price(c, near)
  return (c.hp < 0.3 and c.cast("Last Stand", nil, NOW))
      or (c.hp < 0.2 and c.cast("Shield Wall", nil, NOW))
      or (away and not taunt_spent(c) and c.cast("Taunt", away, ANY_FACING))
      or (close_astray >= 2 and c.cast("Challenging Shout"))
      or (close_astray >= 1 and near >= 2 and c.cast("Thunder Clap"))
      or (close_astray >= 1 and demo and c.cast("Demoralizing Shout"))
      or (c.power < 200 and c.hp > 0.5 and c.dist <= 8 and c.cast("Bloodrage", nil, NOW))
      or (e.targeting_me and c.dist <= 5 and c.cast("Shield Block", nil, NOW))
      or c.cast("Revenge", e)
      or (spare(c, "Shield Slam", kept) and c.cast("Shield Slam", e))
      or (near >= 2 and c.cast("Thunder Clap"))
      or ((near >= 2 or c.power >= 200) and demo and c.cast("Demoralizing Shout"))
      or (spare(c, "Devastate", kept) and c.cast("Devastate", e))
      or (spare(c, "Sunder Armor", kept) and c.cast("Sunder Armor", e))
      or (c.power >= 450 and c.dist <= 5 and not laid(o) and (near >= 2 and c.cast("Cleave", e, NEXT_SWING) or c.cast("Heroic Strike", e, NEXT_SWING)))
      or (c.power >= 200 and c.dist <= 8 and spare(c, "Battle Shout", kept) and c.buff("Battle Shout"))
      or (c.power >= 200 and e.health > e.max_health * 0.5 and spare(c, "Rend", kept) and c.dot("Rend", e))
      or false
end

-- Back to Battle Stance between fights; a group's tank keeps its stance.
function M.rest(c)
  if c.has("Defensive Stance") and grouped(c.obs) then return false end
  return (c.known("Battle Stance") and not c.has("Battle Stance") and c.cast("Battle Stance", nil, NOW)) or false
end

-- Running from a chaser who has us slowed, dazed or rooted (world/life.lua
-- calls this each tick of the flight). One instant press, or nothing and the
-- flight goes on. With no chaser in range (nil), only what needs no
-- target goes. A lone chaser in reach is hamstrung; two or more close by
-- are sent running with Intimidating Shout, or slowed with Piercing Howl.
function M.escape(c, chaser, why)
  local o = c.obs
  local daze = only_dazed(o.guid)
  local it = chaser and afflicted(chaser.guid) or {}
  local alone = chaser and lone(c, chaser)
  local free = not (it.slow or it.root or it.stun or it.lost)
  return (alone and free and c.cast("Hamstring", chaser, TURN))
      or (chaser and not alone and not daze and c.enemies(8) >= 2 and c.cast("Intimidating Shout", chaser, TURN))
      or (not alone and c.enemies(10) >= 2 and c.cast("Piercing Howl", nil))
      or false
end

function M.fight(c)
  local e, o = c.enemy, c.obs
  if c.has("Bladestorm") then return false end   -- nothing else can be pressed while it spins
  local me = afflicted(o.guid)
  if me.stun then return c.cast("Every Man for Himself", nil, NOW) end
  if me.lost then
    return c.cast("Berserker Rage") or c.cast("Every Man for Himself", nil, NOW)
        or c.cast("Will of the Forsaken", nil, NOW)
  end
  local close = c.dist <= 5
  local shielded = c.has("Defensive Stance")
  if shielded and grouped(o) then return tank(c, e) end
  -- The group's tank with nobody left in sight: the party puts it back in
  -- Defensive Stance each fight, so it fights on with what works there.
  -- Retaliation and Overpower do not: refused (94) five times in the last
  -- seconds of a tank alone in Gnomeregan, 26 Dec, and at two deaths before.
  if shielded and in_group(o) then
    return ((c.hp < 0.5 and c.enemies(8) >= 2 or c.hp < 0.3 and close) and c.cast("Intimidating Shout", e)) or tank(c, e, true)
  end
  local it = afflicted(e.guid)
  local crowd = c.enemies(8) >= 2
  local casting = c.power >= 100 and caster_at_hand(c)
  -- A full rage bar is worth more than stopping a damage spell, not more than stopping a heal.
  if casting and (c.has("Berserker Stance") or c.power <= 250 or HEALER[casting.class]) and
     from(c, "Berserker Stance", "Pummel", casting, NOW) then
    -- Whether it stopped the cast is learned from the strike, not from the stance change before it.
    local id = c.known("Pummel")
    if id and memory.pressed_spell == id and memory.pressed_at == o.tick then include("stoppable").pressed(o, casting, id) end
    return true
  end

  -- Getting to it.
  -- Both leaps want it in front of us; on a bent route it often is not yet.
  local ahead = math.abs(e.bearing or 0) < 1
  if c.dist >= 8 then
    -- A player running off is further when the server takes the press: Charge
    -- pressed at 24 yards was refused out of range at 27 (wsg, 22 Dec).
    if not o.in_combat and ahead and not (e.moving and e.is_player and c.dist > 21) then
      if from(c, "Battle Stance", "Charge", e, NOW) then return true end
    elseif o.in_combat and c.dist <= 24 and c.ready("Intercept") and trained("Stance Mastery") and c.ready("Bloodrage") and c.power < 100 and c.hp > 0.4 then
      return c.cast("Bloodrage", nil, NOW)
    elseif o.in_combat and ahead and c.dist <= 23 and c.dist >= 12 and c.power >= 100 and from(c, "Berserker Stance", "Intercept", e, NOW) then
      return true
    end
  end
  -- Back to where everything else works, but not at once: Mortal Strike,
  -- Hamstring and Execute work here too, another Pummel may be wanted, and
  -- the change costs all but ten rage.
  local battle = not shielded and not c.has("Berserker Stance")
  local dodged = c.combo(e) > 0 or c.has("Taste for Blood")
  if not battle and since(c, "stance_at") >= 16 and (shielded or c.power <= 150 or dodged and c.power < 300) and c.cast("Battle Stance", nil, NOW) then
    memory.stance_at = o.tick
    return true
  end

  -- A stronger player on us: rage, then its legs, then its blows back at it,
  -- and the shout before half health.
  local slowed = it.slow or it.root or it.stun
  if stronger(c, e) then
    if (c.power < 100 and c.dist <= 8 and c.cast("Bloodrage", nil, NOW))
        or (not slowed and in_reach(c, "Hamstring") and c.dot("Hamstring", e))
        or (battle and close and c.cast("Retaliation"))
        or (c.hp < 0.5 and c.dist <= 8 and not slowed and c.cast("Intimidating Shout", e)) then
      return true
    end
  end
  -- Staying alive.
  if (c.hp < 0.5 and c.enemies(8) >= 2 or c.hp < 0.3 and close) and c.cast("Intimidating Shout", e) then return true end
  if battle and c.hp < 0.4 and c.pressed_by_melee(8) and c.cast("Retaliation") then return true end

  if c.dist <= 8 then
    if c.power < 300 and c.hp > 0.35 and c.cast("Bloodrage", nil, NOW) then return true end
    if e.health > e.max_health * 0.4 and (c.cast("Blood Fury", nil, NOW) or c.cast("Berserking", nil, NOW)) then
      return true
    end
  end
  -- Rend, Hamstring on something standing still and the shouts wait while
  -- Mortal Strike is ready and only lacks the rage: they would spend it first, every time.
  local rich = not c.known("Mortal Strike") or c.power >= 400 or on_cooldown("Mortal Strike", c)
  local runs = e.is_player and not slowed and in_reach(c, "Hamstring")
  return (c.has("Victorious") and c.cast("Victory Rush", e))
      or (runs and e.moving and c.dot("Hamstring", e))
      or (e.health < e.max_health * 0.2 and c.cast("Execute", e))
      -- A dodge hands us a combo point on whoever dodged: that is Overpower's light.
      or (battle and dodged and c.cast("Overpower", e))
      or (battle and crowd and close and (c.cast("Sweeping Strikes", nil, NOW) or c.cast("Bladestorm")))
      or c.cast("Mortal Strike", e)
      or c.cast("Bloodthirst", e)
      or (rich and runs and c.dot("Hamstring", e))
      or (rich and battle and e.health > e.max_health * 0.3 and c.dot("Rend", e))
      or ((rich or c.power < 150) and c.dist <= 8 and c.buff("Battle Shout"))
      or (rich and battle and crowd and c.cast("Thunder Clap"))
      or M.spare(c, e, crowd)
end

-- Rage we would otherwise lose goes into the next swing, once a swing.
-- A burn called by the leader (class.burn): what a plain row in class.lua
-- cannot press. Recklessness works only in Berserker Stance, so the stance
-- comes first. A tank takes neither it nor Death Wish: both raise the damage
-- it takes by a fifth.
function M.burn(c, e)
  if c.has("Bladestorm") or c.dist > 8 then return false end
  if c.has("Defensive Stance") then return false end   -- whoever stands in it is tanking
  if not c.known("Recklessness") or on_cooldown("Recklessness", c) then return false end
  local there = c.has("Berserker Stance")
  if not from(c, "Berserker Stance", "Recklessness") then return false end
  wb.log("BURN: " .. (there and "Recklessness" or "Berserker Stance, for Recklessness"))
  return true
end

function M.spare(c, e, crowd)
  local o = c.obs
  if c.power < 600 or c.dist > 5 then return false end
  -- Queued even at a target on the move: if the swing never comes, the strike
  -- is interrupted at no cost (no rage, no global cooldown), and holding it
  -- back cost landed strikes (wsg and lab2, 22 Dec).
  if memory.swung and o.tick >= memory.swung and o.tick - memory.swung < 12 then return false end
  if (crowd and c.cast("Cleave", e, NEXT_SWING)) or c.cast("Heroic Strike", e, NEXT_SWING) then
    memory.swung = o.tick
    return true
  end
  return false
end

return M
