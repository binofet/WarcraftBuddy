-- Priest, Discipline. A healer first: looks after whoever is in most danger
-- (hurt, set upon, carrying a flag), shields before the damage lands, and
-- spreads damage only with mana to spare.
local engine = include("class")
local M = {}

M.ranged = true
M.nuke = "Smite"
M.HEALS = 0.65   -- the share of health under which a friend gets a heal (dungeon/hold.lua reads it too)

local FLAGS = { "Warsong Flag", "Silverwing Flag", "Netherstorm Flag" }

local function carrier(c, unit)
  for _, name in ipairs(FLAGS) do
    if c.aura(unit, name) then return true end
  end
  return false
end

-- The friend in most danger: who (a unit or "self"), its share of health, how
-- many enemies are on it, and its danger, which is health less what is coming.
local function triage(c)
  local o, on = c.obs, {}
  for _, u in ipairs(o.units) do
    if u.hostile and not u.dead and u.target then on[u.target] = (on[u.target] or 0) + 1 end
  end
  local who, part, foes = "self", c.hp, on[o.guid] or 0
  local danger = part - 0.06 * math.min(foes, 3)
  local rank = danger      -- who goes first: danger, with near ties going to a human
  for _, u in ipairs(o.units) do
    if u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.max_health > 0 and
       u.distance <= 38 then
      local p, n = u.health / u.max_health, on[u.guid] or 0
      local d = p - 0.06 * math.min(n, 3)
      if (p < 1 or n > 0) and carrier(c, u) then d = d - 0.15 end
      local r = p < 1 and d - c.favour(u) or d
      if r < rank then who, part, foes, danger, rank = u, p, n, d, r end
    end
  end
  return who, part, foes, danger
end

local function shield(c, who)
  if c.aura(who, "Weakened Soul") or c.aura(who, "Power Word: Shield") then return false end
  return c.cast("Power Word: Shield", who)
end

-- Greater Heal takes the time and the mana of Heal (3 s, 32% of base mana, by
-- the spell data), for 1,966 at rank 5 against 712 at Heal's last rank.
local MENDS = { "Greater Heal", "Heal", "Flash Heal" }

local function renew(c, who)
  return not c.aura(who, "Renew", true) and c.cast("Renew", who)
end

-- Whether creatures, and no player, are on this friend (a unit or "self").
local function creatures_only(c, who)
  local guid = who == "self" and c.obs.guid or who.guid
  local any = false
  for _, e in ipairs(c.obs.units) do
    if e.hostile and not e.dead and e.target == guid then
      if e.is_player then return false end
      any = true
    end
  end
  return any
end

-- Whether this friend's wounds may be the work of players: one is on it, or
-- nobody is and an enemy player is in view (a bolt, what still burns). Nobody
-- on it and no such player: a creature's breath or volley, no hurry.
local function by_players(c, who, foes)
  if foes > 0 then return not creatures_only(c, who) end
  for _, e in ipairs(c.obs.units) do if e.hostile and e.is_player and not e.dead then return true end end
  return false
end

-- Creatures on us with one of our party in reach to take them back (a
-- warrior, a paladin, a death knight, a bear): Fade, and they turn to
-- whoever is next on their list. Not from a player, whom it does not move,
-- nor with nobody to turn to. (Nusbel, 24, in the Stockade, 25 Dec 14:59:05:
-- three on the priest after a Renew, the warrior six yards off; a shield, a Renew
-- and a Heal that was broken, and dead in eight seconds, Fade never pressed.)
-- And not from those that only look at us and are another's (c.only_looks): 230 of 1,265 Fades in the
-- recordings of 25 to 27 Dec 2026, and after 32 of them one was ours while Fade was still cooling.
local function fade(c)
  if not c.obs.in_combat or not creatures_only(c, "self") then return false end
  local ours = false
  for _, e in ipairs(c.obs.units) do
    if e.hostile and not e.dead and e.target == c.obs.guid and not c.only_looks(e) then ours = true end
  end
  if not ours then return false end
  for _, u in ipairs(c.obs.units) do
    if u.in_party and u.is_player and u.hostile == false and not u.dead and u.health > 1 and u.distance <= 30 and
       (u.power_type == 1 or u.class == 2 or u.class == 6) then return c.cast("Fade") end
  end
  return false
end

function M.support(c)
  local who, part, foes, danger = triage(c)
  if part > 0.5 and foes == 0 and not c.obs.in_combat and c.mana < 0.9 and c.has("Drink") then return false end   -- a scratch can wait
  if danger < 0.35 then
    -- Pain Suppression before Inner Focus, never under it: it would take the
    -- free cast for a spell of 8% of our base mana, where a heal is 16% to
    -- 32%. (Oulmir, the Underbog, 26 Dec: at three of five Inner Focuses.)
    if foes > 0 and not c.has("Inner Focus") and c.cast("Pain Suppression", who) then return true end
    if c.ready("Inner Focus") and c.cast("Inner Focus", nil, { off_gcd = true }) then return true end
    if shield(c, who) then return true end
  end
  -- Before our own shield and heals, which only hold what is on us; not
  -- before the heal of another who is nearly dead.
  if (who == "self" or danger >= 0.35) and fade(c) then return true end
  -- One of ours held by magic, with nobody nearly dead: off with it before the
  -- next shield or heal. (Recordings: in Warsong, 21 Dec, four priests stood in
  -- reach of 348 such holds of more than 1.5 s in 680 minutes; in dungeons, 24
  -- Dec, 526 in 6,105. Dispel Magic was never pressed.)
  if danger >= 0.35 and c.free_friend("Dispel Magic") then return true end
  -- Shield what is being hit before it is hurt: it costs a heal and saves two.
  -- Not a warrior or a bear under creatures: a shield takes the rage the hits
  -- would give, the rage that holds them, for less healing per mana than Renew
  -- or Heal (dungeon parties, 23 Dec: Degmir shielded the tank 29 times in a
  -- run and went dry in thirty seconds under four).
  local pve = creatures_only(c, who)
  local rage = who ~= "self" and who.power_type == 1
  if foes > 0 and part < 0.95 and c.mana > 0.15 and not (pve and rage) and shield(c, who) then return true end
  local extra = c.favour(who)
  if part < M.HEALS + extra then
    -- Under creatures, Flash Heal for the dying only: it heals least for its
    -- mana. Under players, quick heals first, as before. (Until 26 Dec whoever
    -- no creature was on counted as under players: under Quagmirran's volleys
    -- seven of a priest's last twelve presses were Flash Heals, 07:33:28 to
    -- 07:33:52, ending at 4% mana.)
    -- Five hurt together: one heal for all where that mends more for the mana.
    -- Not with one nearly dead (three seconds are too long), nor with a player
    -- on whoever is worst (quick heals then, as below). (29 dungeon
    -- recordings, 24 and 25 Dec, heals begun with the worst hurt between 35% and
    -- 65%: it would have mended more for its mana at 234 of 464 for our priests
    -- of 61, at 46 of 219 for those in their 30s; it was pressed at none.)
    return c.cast("Penance", who, { still = true })
        or (danger >= 0.35 and (pve or foes == 0) and c.group_heal("Prayer of Healing", MENDS))
        or ((part < 0.4 or by_players(c, who, foes)) and c.cast("Flash Heal", who))
        or renew(c, who)
        or c.thrifty(MENDS, who)
        or c.cast("Lesser Heal", who)
  end
  return part < 0.9 + extra / 2 and renew(c, who) or false
end

-- Heals one to full (class.lua, M.tend): the quick heal when it alone does it.
-- One nearly dead is saved first: the shield takes the wound's ticks too.
function M.close(c, who, missing)
  return (c.hurt(0.35) and M.support(c))
      or c.cast("Penance", who, { still = true })
      or (c.fills("Flash Heal", missing) and c.cast("Flash Heal", who))
      or renew(c, who)
      or c.thrifty(MENDS, who)
      or c.cast("Lesser Heal", who)
end

function M.rest(c)
  return c.buff("Power Word: Fortitude") or c.buff("Inner Fire") or c.drink(0.5)
end

-- Our own `name` on any enemy player in reach that has not got it, the
-- team's target first.
local function spread(c, name)
  if c.dot(name, c.enemy) then return true end
  for _, u in ipairs(c.obs.units) do
    if u.hostile and u.is_player and not u.dead and u.health > 1 and u.distance < 28 and
       math.abs(u.bearing or 0) < 1.4 and not engine.avoided(c.obs, u.guid) and c.dot(name, u) then
      return true
    end
  end
  return false
end

-- Whether we, or one of our party in reach, is under `share` of its health.
local function hurt_friend(c, share)
  if c.hp < share then return true end
  for _, u in ipairs(c.obs.units) do
    if u.in_party and u.is_player and u.hostile == false and not u.dead and u.max_health > 0 and u.distance <= 40 and
       u.health / u.max_health < share then return true end
  end
  return false
end

-- Whether one of our party is alive within 40 yd: a healer's mana is theirs.
-- Not a stranger who happens to stand near (a resident questing in a town).
local function party_near(c)
  for _, u in ipairs(c.obs.units) do
    if u.in_party and u.is_player and u.hostile == false and not u.dead and u.distance <= 40 then return true end
  end
  return false
end

-- How many enemies are in the fight: alive, near, and on one of us.
local function in_fight(c)
  local n = 0
  for _, u in ipairs(c.obs.units) do
    if u.hostile and not u.dead and u.health > 1 and u.target and u.distance <= 40 then n = n + 1 end
  end
  return n
end

-- Whether there is anybody but ourselves to save mana for.
local function company(c)
  for _, u in ipairs(c.obs.units) do
    if u.is_player and u.hostile == false and not u.dead and u.distance <= 40 then return true end
  end
  return false
end

function M.fight(c)
  local e = c.enemy
  if M.support(c) then return true end
  if c.pressed_by_melee(8) and (shield(c, "self") or c.cast("Psychic Scream")) then return true end
  if c.buff("Inner Fire") then return true end
  local alone = not company(c)
  if c.mana < 0.15 and not alone then return c.dot("Shadow Word: Pain", e) or c.wand(e) or c.swing(e) end      -- the rest is for healing
  -- Alone, the last quarter of the mana is for our own heals: the wand, or
  -- the staff once the creature is at us, unless it is nearly dead (22 Dec,
  -- aw and hw: priests smote down to 1% mana and died under a creature with
  -- no heal left, five deaths in 30 min).
  local dying = e.health < e.max_health * 0.2
  -- A shadow priest in a burn (class.burn) casts through it: no wand to save
  -- mana, in a party or out (Thrall, 25 Dec). One that heals keeps its rules.
  local burning = c.burn and c.known("Shadowform") and true or false
  if alone and c.mana < 0.25 and not dying and not burning and (c.wand(e) or c.swing(e)) then return true end
  if c.mana < 0.25 and not burning and c.wand(e) then return true end
  -- With others to heal, against a creature: the wand, and mana for heals.
  -- (Dungeon parties, 23 Dec: 14 Shadow Word: Pain, 7 Mind Blast, 5 Smite a
  -- run, and the healer dry with the tank under four.) A spell only near full,
  -- or with no wand to shoot.
  -- No wand, no spell instead: Degmir has none, and with the wand rule alone
  -- she still pressed 12 Smite, 11 Shadow Word: Pain and 8 Mind Blast in dga
  -- run 11 (a third of her presses), emptying a bar in 40-60 s under four.
  -- Not against the one whose death ends the match (memory.decider, a guid the
  -- policy sets): mana kept past that is lost. He is fought as a player is:
  -- heals first, then spells, down to the mana kept below against players.
  -- (Alterac, 26 Dec, 11:57 to 12:21, two matches: priests stood at the
  -- general with 15 to 89% mana and nothing pressed for 3 s, 45 times.)
  local party = party_near(c) and memory.decider ~= e.guid
  if party and not burning and not e.is_player and c.mana < 0.9 then return c.wand(e) or false end
  -- A party's healer against creatures: no damage spell while a friend is
  -- under 80% or three or more are in the fight; the wand, or nothing, and
  -- the mana waits for heals (Thrall, 23 Dec; dga 17:59 and 18:19, dgh
  -- 18:00: the priest 100% to 34% in thirty seconds under four, dry, the
  -- tank dead).
  if party and not burning and not e.is_player and (hurt_friend(c, 0.8) or in_fight(c) >= 3) then return c.wand(e) or false end
  return c.cast("Power Infusion", "self")
      or c.strip("Dispel Magic", e)
      or spread(c, "Shadow Word: Pain")
      or c.dot("Devouring Plague", e)
      or c.cast("Mind Blast", e)
      or ((alone or burning or c.mana > 0.3) and (c.cast("Holy Fire", e) or c.cast("Penance", e, { still = true }) or c.cast("Smite", e)))
end


-- A player far above us, on us (c.outclassed): a shield on ourselves before
-- the hits land, Psychic Scream when it is at our feet. The heals follow from
-- support as ever.
function M.evade(c)
  local p = c.outclassed()
  if not p then return false end
  return shield(c, "self") or (p.distance <= 8 and c.cast("Psychic Scream")) or false
end

-- What the flight may press to get away, by name: M.escape's spells and the
-- run's own. Training (world/errands.lua) buys these ahead of damage ranks.
M.escapes = { "Psychic Scream", "Power Word: Shield", "Fade" }

-- On the run and caught (class.lua M.escape, from the flight): scatter what
-- is at our heels, else a shield to run under. Both need no facing.
function M.escape(c, chaser, why)
  if c.enemies(8) > 0 and c.cast("Psychic Scream") then return true end
  return shield(c, "self") or false
end

return M
