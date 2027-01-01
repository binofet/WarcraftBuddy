-- Reading the field: who is fighting us, which creatures stand together, who
-- is walking about, and where to fight a pack once it is pulled.
local M = {}

local UNTOUCHABLE = { 0x2, 0x100, 0x2000000 }   -- not attackable, immune to players, not selectable

local function flag(value, bit)
  return value % (bit * 2) >= bit
end

-- Whether a creature is in combat. A unit of obs.units has no `in_combat` of
-- its own (only we ourselves have, and those of wb.nearby): the flag tells.
-- (Three rules asked for the field and were dead on every live unit, their
-- checks having made it up: the last wipe of it dg5a's, the Blood Furnace,
-- 2026-12-25 21:36:38, "0 other in the fight" with five on us.)
function M.in_fight(unit)
  return type(unit.unit_flags) == "number" and flag(unit.unit_flags, 0x80000)
end

-- An anchor may carry no height; then the flat distance is the answer.
function M.gap(a, b)
  if type(a) ~= "table" or type(b) ~= "table" or not a.x or not b.x then error("field.gap without a place", 2) end   -- the line that asked, not this one
  local dx, dy, dz = a.x - b.x, a.y - b.y, a.z and b.z and a.z - b.z or 0
  return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- What our spells call to fight for us carries a creature's guid, not a pet's:
-- known by its kind. (dg5a, the Blood Furnace, 2026-12-26 03:32:46: a summoner
-- at a sixth of its health turned from the tank to the mage's Water Elemental
-- and was in no fight of ours any more: "fight over", two seconds later the
-- next pack, that summoner still calling, and all five dead.)
local CALLED = {
  [510] = true,                     -- Water Elemental
  [19668] = true,                   -- Shadowfiend
  [19833] = true, [19921] = true,   -- the snakes of a Snake Trap
  [1964] = true,                    -- Treant
  [15352] = true, [15438] = true,   -- a shaman's Earth and Fire Elemental
  [31216] = true,                   -- Mirror Image
  [24207] = true, [27829] = true,   -- a death knight's ghouls and gargoyle
}
local function beast(unit)
  return not unit.hostile and not unit.is_player and (string.sub(unit.guid, 1, 3) == "f14" or CALLED[unit.entry] == true)
end

-- The guids of our party, ourselves included.
function M.ours(obs)
  local set = { [obs.guid] = true }
  for _, m in ipairs(obs.party) do set[m.guid] = true end
  -- Those of the place who fight beside us (the row's `beside`, set by party.lua): what strikes them is our fight. In a
  -- fight only: in their cages they are nobody's.
  local with = M.beside
  if type(with) == "table" then
    for _, u in ipairs(obs.units) do
      if with[u.entry] and not u.hostile and not u.dead and (u.health or 0) > 0 and M.in_fight(u) then set[u.guid] = true end
    end
  end
  -- And our beasts and demons: what bites them fights us.
  local beasts = {}
  for _, unit in ipairs(obs.units) do
    if beast(unit) then beasts[unit.guid] = unit.dead and "dead" or true set[unit.guid] = beasts[unit.guid] end
  end
  -- obs.units holds the nearest 24 only, the dead among them: one of our
  -- beasts seen within the last thirty seconds is ours still. (dg5a, the
  -- Blood Furnace, 2026-12-25 21:36:38: the warlock's demon thirty yards
  -- behind the tank, five on it, and none of the five in the fight for him:
  -- off to a summoner, all five of us dead by 21:37:18.)
  local now = obs.time
  if type(now) == "number" then
    local kept = memory.our_beasts
    if type(kept) ~= "table" then kept = {} memory.our_beasts = kept end
    for guid, t in pairs(kept) do
      if type(t) ~= "number" or now < t or now - t > 30 then kept[guid] = nil
      elseif set[guid] == nil then set[guid] = true end
    end
    for guid, how in pairs(beasts) do
      if how == "dead" then kept[guid] = nil else kept[guid] = now end
    end
  end
  return set
end

local function living(unit)
  if unit.is_player or unit.dead or unit.health <= 1 then return false end
  -- A designer's marker, never a creature to fight or fear: twenty level 83
  -- "[DND] Valentine Boss - Vial Bunny" stood hostile in Shadowfang Keep's
  -- courtyard (dgh, 2026-12-23 13:40).
  if string.sub(unit.name or "", 1, 5) == "[DND]" then return false end
  -- Another player's beast or demon, its master not flagged for fighting
  -- (unit_flags: player-controlled 0x8, and not 0x1000): shown hostile to
  -- the other side, and nothing of ours can strike it nor it us. The
  -- Alliance level 21 five stood five minutes among a Horde company on the
  -- road to the Wailing Caverns, 2026-12-25 06:50 to 06:55: "not pulling
  -- Succubus (not reached in 25 s)", "big pull: 5", "to sleep on the pull:
  -- Greater Duskbat", round and round (the Succubus: unit_flags=0x8).
  if flag(unit.unit_flags, 0x8) and not flag(unit.unit_flags, 0x1000) then return false end
  for _, bit in ipairs(UNTOUCHABLE) do
    if flag(unit.unit_flags, bit) then return false end
  end
  return true
end

-- One test for every enemy count (Thrall, 2026-12-23): a living hostile
-- creature, never a designer's marker or one that cannot be selected or hit.
-- dgh SFK runs 2 and 3: eight "[DND] Valentine Boss - Vial Bunny" (level 83)
-- at the courtyard mouth held the walk in a six-yard box; six bosses given
-- up past them.
function M.real(unit)
  return unit.hostile and living(unit) or false
end

-- A foe spinning: it bears an aura that sets off, every second or two, a
-- strike on all within a few yards of it (the aura's spell has a periodic
-- trigger, aura 23, and the spell it sets off does damage within 3 to 15
-- yards). From the spells' own facts, no creature named. The nearest such
-- within twelve yards of its reach, and { reach, name }; nil with none.
local SPIN = {}   -- by aura spell: false, or { reach, name, takes }
-- Seconds between two strikes, where the client gives no `periods` of a spell:
-- the game's own data for those our logs have met (Fire Shields, Radiation,
-- Disease Cloud). Any other is taken to strike each second, as most do.
-- A stopgap: the next client build gives `periods`, and this list goes then.
local EVERY = { [134] = 3, [184] = 3, [2601] = 3, [2602] = 3, [11350] = 3, [18968] = 3, [32749] = 3, [32751] = 3, [9769] = 3, [9798] = 3, [12627] = 3,
                [16071] = 60 }   -- Curse of the Firebrand
-- The same for effect `i` of any spell; nil where neither tells it.
function M.every(spell, f, i)
  return type(f) == "table" and type(f.periods) == "table" and type(f.periods[i]) == "number" and f.periods[i] > 0 and f.periods[i] or EVERY[spell]
end
-- One without an end lasts as long as the fight: 95 of 100 of our 18,744
-- fights to 2026-12-26 were over in this many seconds.
local FIGHT = 60
local function spin_of(spell)
  if SPIN[spell] ~= nil then return SPIN[spell] end
  local found = false
  local ok, f = pcall(wb.spell, spell)
  if ok and type(f) == "table" and type(f.auras) == "table" and type(f.triggers) == "table" then
    for i = 1, 3 do
      if f.auras[i] == 23 and type(f.triggers[i]) == "number" and f.triggers[i] > 0 then
        local ok2, t = pcall(wb.spell, f.triggers[i])
        if ok2 and type(t) == "table" and type(t.radius) == "number" and t.radius >= 3 and t.radius <= 15 and type(t.effects) == "table" then
          for j = 1, 3 do
            local e = t.effects[j]
            if e == 2 or e == 9 or e == 17 or e == 31 or e == 58 or e == 121 then   -- 9: it drinks what it takes (Foul Spores, 31697)
              -- All it takes from one who stands in it to its end; a weapon's
              -- strike is not in the spell's data: more than anybody has.
              local every = type(f.periods) == "table" and type(f.periods[i]) == "number" and f.periods[i] > 0 and f.periods[i] or EVERY[spell] or 1
              local span = type(f.duration) == "number" and f.duration > 0 and math.min(f.duration, FIGHT) or FIGHT
              local one = (e == 2 or e == 9) and type(t.points) == "table" and type(t.points[j]) == "number" and t.points[j] > 0 and t.points[j] or math.huge
              found = { reach = t.radius, name = f.name or t.name, takes = one * span / every, lasts = type(f.duration) == "number" and f.duration > 0,
                        mutes = type(t.auras) == "table" and (t.auras[1] == 27 or t.auras[2] == 27 or t.auras[3] == 27),   -- 27: a silence
                        holds = f.auras[1] == 26 or f.auras[2] == 26 or f.auras[3] == 26 } end   -- damage, by spell or by weapon
          end
        end
      end
    end
  end
  SPIN[spell] = found
  return found
end
-- All of a unit's auras: a unit in the frame shows only its first four, and
-- on a boss those are our own curses and sunders (Herod, 2026-12-25
-- 07:45:19: his Whirlwind in slot 8, behind Curse of Agony, Shadow Word:
-- Pain, two Shadow Embraces and Sunder Armor; nobody stepped out, a fourth
-- wipe). wb.auras gives them all.
local function auras_of(unit)
  local ok, list = pcall(wb.auras, unit.guid)
  if ok and type(list) == "table" then return list end
  return type(unit.auras) == "table" and unit.auras or {}
end
-- Only one that would take all the health we have left, if we stood in it to
-- its end. (The Cathedral, 2026-12-26 15:17: healer and casters out of two
-- Wizards' Fire Shields again and again, 27 health every three seconds, while
-- seven were on the tank: a wipe. More than 400 such steps in our logs were
-- out of Fire Shields and Radiation, which take 5 to 50 a strike.)
function M.spinning(obs, foes)
  local from, fact
  for _, u in ipairs(foes or {}) do
    if type(u.x) == "number" and type(u.y) == "number" then
      for _, a in ipairs(auras_of(u)) do
        local s = type(a) == "table" and type(a.spell) == "number" and spin_of(a.spell)
        if s and s.takes >= (obs.health or 0) and M.gap(obs, u) < s.reach + 12 and (not from or M.gap(obs, u) < M.gap(obs, from)) then from, fact = u, s end
      end
    end
  end
  return from, fact
end

-- One that such an aura of its own holds in its place (aura 26, a root) for the
-- aura's own time; and the fact.
function M.held(obs, foes)
  for _, u in ipairs(foes or {}) do
    for _, a in ipairs(auras_of(u)) do
      local s = type(a) == "table" and type(a.spell) == "number" and spin_of(a.spell)
      if s and s.lasts and s.holds then return u, s end
    end
  end
end

-- A cloud left on the ground: a creature nobody can select, no player and
-- none of ours, bearing an aura of that kind. The client calls it hostile to
-- nobody, so it is in no list of foes. (Broggok's poison cloud, the Blood
-- Furnace, 2026-12-26 01:35:11 to 01:35:26: laid under him every twenty
-- seconds, a minute each, 1 yard wide at first and 8 at the end; 350 to 580 a
-- second on the tank that stood in it, 5,851 of the 13,300 that killed it.)
-- As with one spinning, only one that would take all the health we have left;
-- and for who lives by mana one that silences. (Uldaman, 2026-12-26 18:23:15 to
-- 18:24:22, from the recording: the Stone Keeper's Sand Storms, 15 to 20 a
-- second, thirty seconds each, wandering. The rogue, 1,890 health, gave way to
-- five of them, stood fifty yards from the party waiting for them to go, and
-- died there alone to a Stone Steward; the storms had taken 17 of it.)
local UNSELECTABLE = 0x2000000
function M.clouds(obs)
  local list
  for _, u in ipairs(obs.units or {}) do
    local flags = u.unit_flags
    if type(flags) == "number" and flags % (2 * UNSELECTABLE) >= UNSELECTABLE and not u.hostile and not u.is_player and not u.in_party and not u.dead and
       type(u.x) == "number" and type(u.y) == "number" and type(u.guid) == "string" then
      for _, a in ipairs(auras_of(u)) do
        local s = type(a) == "table" and not a.mine and type(a.spell) == "number" and spin_of(a.spell)
        if s and (s.takes >= (obs.health or 0) or s.mutes and obs.power_type == 0) then
          list = list or {}
          list[#list + 1] = u
          break
        end
      end
    end
  end
  return list or {}
end

-- One of ours carrying a harmful aura of the same kind (it strikes all
-- within a few yards of the carrier every second or two): the strike falls
-- on the carrier's own side. Returns the fact when we carry it ourselves,
-- then the nearest other of ours carrying one and its fact. Only auras the
-- game marks harmful: our own channels of that shape strike the enemy.
-- (Omor the Unscarred's Treacherous Aura, Hellfire Ramparts, 2026-12-25
-- 08:39:15: 360 to 440 a second on all within 15 yards of the one cursed;
-- hunter, warlock and priest dead in the same second, a wipe.)
local function bane_on(unit)
  for _, a in ipairs(auras_of(unit)) do
    local s = type(a) == "table" and a.harmful == true and type(a.spell) == "number" and spin_of(a.spell)
    if s then return s end
  end
end
function M.bane(obs)
  local mine = type(obs.guid) == "string" and bane_on({ guid = obs.guid, auras = obs.auras }) or nil
  local from, fact
  for _, m in ipairs(obs.party or {}) do
    local u = m.unit and obs.units[m.unit]
    if u and not u.dead and type(u.guid) == "string" and type(u.x) == "number" and type(u.y) == "number" then
      local s = bane_on(u)
      if s and (not from or M.gap(obs, u) < M.gap(obs, from)) then from, fact = u, s end
    end
  end
  return mine, from, fact
end

-- Creatures fighting any of us, nearest first. One that was on us within
-- the last fifteen seconds, still in combat (unit_flags 0x80000), looking
-- at nobody and spinning or casting, is fighting us yet: a creature
-- spinning or channelling about itself drops its target for as long as it
-- lasts. (Herod's
-- Whirlwind, the Armory, 2026-12-25 07:31:32 and 07:32:03: "fight 59
-- over" and "fight 60 over" with him alive at 95% and 49% of the tank's
-- health, "waiting: degmir out of mana" beside him, and the five dead in
-- eight seconds; the tank's last words "foes: none".)
-- One that calls or wakes another by a spell without a cast looks at nobody
-- too, neither casting nor spinning. (Archaedas, Uldaman, 2026-12-26
-- 19:19:22 to 19:21:33, his target read from the film: at each waking, every
-- ten seconds, nobody for 2.1 to 2.2 s. Out of the list so long, "fight over"
-- with him alone, and with others by the leader went to a Vault Warder and
-- was sent back, five times in the last fifty seconds. He had 858 of 22,860
-- left when all but one of us were dead.) With `yet` such a one counts as
-- well, unless it is stunned, confused or fleeing: those we leave be. The raid does not ask for it.
-- Not the one the leader is on: stunned, it names nobody, and it is his all the same.
-- (Ourdan, the Mana-Tombs, 2026-12-26 23:35:17, from the recording: our Succubus
-- seduced the Darkcaster he fought, for 0.3 seconds; it was off this list, and he
-- set out for a Sorcerer 37 yards away.)
local STUNNED = 0x40000
local HELPLESS = { STUNNED, 0x400000, 0x800000 }
local NOBODY = { ["0000000000000000"] = true, ["0"] = true, [""] = true }
-- A creature turned on one of ours that cannot come to them, nor they to it:
-- the server has us out of combat, nobody loses health and nor does it. That
-- is no fight, and what is ours to do is walk on. When we do, it either comes
-- where it can be fought or is left behind. (Blackfathom, Guxdan's five,
-- 2026-12-26 10:02 to 10:30: a Myrmidon four yards off on a scrap of the
-- walking map joined to nothing. "stalled: fight" twenty-eight times, ten
-- stops given up for it without a step taken; all five led a few yards aside,
-- it was struck within three seconds and dead in thirty.)
-- How long: longer than any real fight stood still. In 2,044 fights of forty
-- whole recordings (24 to 26 December) the longest stretch in which neither
-- side lost health, with blows before and after it, was 21.3 seconds (a
-- Death's Head Adept, Razorfen Kraul, 25 December 10:37). Four stood longer,
-- 28 to 172 seconds, each with one that shoots standing off where neither side
-- reached the other. The moment any of ours is struck or in combat, or it
-- loses health, it counts again.
local STOOD = 88     -- ticks: twenty-two seconds
-- Out of our sight or off us for a moment it is counted on, if we find it where it stood and
-- unhurt; elsewhere, or hurt, it is counted anew. (Gardan's five, Scholomance: an Acolyte on
-- another floor, on us at one end of a few steps and not at the other. Each time the fight was
-- over and he went back, to the anchor or to rest, and each time the count began again: 467 fights
-- of half a second, 32 to 80 s apart, 28 December 2026 22:08 to 02:53; some 180, two seconds
-- apart, on the 29th, 13:34 to 13:53. Led aside by hand and standing still, he had the line after twenty-two seconds.)
-- Our own doing is no wound: Bloodrage takes 53 health once a minute, and
-- Guxdan pressed it all those 28 minutes; Life Tap turns health into mana.
local RAGE = { [2687] = true, [29131] = true }
local function own_cost(guid, unit, before, power)
  if type(power) == "number" and type(before) == "number" and power > before and unit and unit.class == 9 then return true end
  for _, a in ipairs((rawget(wb, "auras") and wb.auras(guid)) or {}) do if type(a) == "table" and RAGE[a.spell] then return true end end
  return false
end
-- Whether one of ours was struck since the last look. Where the client tells
-- the blows (wb.blows, from 26 December 10:15 on), they say it; else a loss of
-- health that is not our own doing.
local function struck(obs, v)
  local health, power, unit = {}, {}, {}
  for _, m in ipairs(obs.party or {}) do if m.guid then health[m.guid], power[m.guid] = m.health, m.power end end
  if obs.guid then health[obs.guid], power[obs.guid] = obs.health, obs.power unit[obs.guid] = obs end
  for _, u in ipairs(obs.units or {}) do if u.is_player then unit[u.guid] = u end end
  local hit, by = false, nil
  local blows = rawget(wb, "blows") and wb.blows(1)
  if type(blows) == "table" then
    by = {}   -- who struck, where the client tells it
    for _, b in ipairs(blows) do if b.kind ~= "heal" and health[b.to] ~= nil and health[b.by] == nil then hit = true if b.by then by[b.by] = true end end end
  else
    for guid, h in pairs(health) do
      local before = type(v.health) == "table" and v.health[guid]
      if type(h) == "number" and type(before) == "number" and h < before and
         not own_cost(guid, unit[guid], type(v.power) == "table" and v.power[guid], power[guid]) then hit = true end
    end
  end
  v.power = power
  return hit, health, by
end
-- One that is on us and never comes: it stood where it stood, struck none of
-- ours, was not struck, and then we lost it from view by going farther from it
-- than we were. (Not by a full list, which leaves out the farthest.) It is not attacking us,
-- though the server has it and us in combat: what is ours to do is go on, and
-- pull it when it is its turn. It counts again the moment it stands elsewhere,
-- has lost health, or any of ours is struck. (The Deadmines, Hosdan's five,
-- 2026-12-26 20:42 to 21:57: a Defias Taskmaster 59 yards off; the tank fell back
-- round a corner, there it was farther than the client lists, "fight over"; on
-- again, and it was in view: some 360 fights of nine seconds without a blow.)
local FULL = 24   -- so many the client lists, the nearest (M.crowded, below)
local function never_came(obs, hit, ours)
  local n = memory.never_came
  if type(n) ~= "table" or type(n.on) ~= "table" or type(n.out) ~= "table" or n.map ~= obs.map or type(n.tick) ~= "number" or obs.tick < n.tick then
    n = { on = {}, out = {}, map = obs.map }
    memory.never_came = n
  end
  n.tick = obs.tick
  -- By our own steps: no farther since the last look than we run in that time and one
  -- tick more. (Guxdan's hearthstone out of Orgrimmar, 2026-12-26 22:42:46: the Grunt
  -- that had killed him stood "out of our view".)
  local at, walked = n.at, true
  if type(at) == "table" and obs.x and obs.y and type(obs.run_speed) == "number" then
    walked = M.gap(obs, at) <= obs.run_speed * (obs.time - at.time + 0.25)
  end
  n.at = obs.x and obs.y and { x = obs.x, y = obs.y, time = obs.time } or nil
  if hit then
    n.out = {}
    for _, e in pairs(n.on) do if type(e) == "table" then e.real = true end end
  end
  local seen = {}
  local function same(e, u) return type(e) == "table" and e.x == u.x and e.y == u.y and e.health == u.health end
  for _, u in ipairs(obs.units) do
    if u.guid and not u.is_player then
      seen[u.guid] = true
      if n.out[u.guid] ~= nil and (u.dead or not same(n.out[u.guid], u)) then n.out[u.guid] = nil end
      if u.dead or not (u.target and ours[u.target]) or n.out[u.guid] then n.on[u.guid] = nil
      elseif type(n.on[u.guid]) ~= "table" then n.on[u.guid] = { x = u.x, y = u.y, health = u.health, name = u.name, real = hit or nil, off = u.distance }
      elseif not same(n.on[u.guid], u) then n.on[u.guid].real = true end
    end
  end
  for guid, e in pairs(n.on) do
    if not seen[guid] then
      n.on[guid] = nil
      if type(e) == "table" and not e.real and type(e.x) == "number" and type(e.off) == "number" and #obs.units < FULL and walked and obs.x and M.gap(obs, e) > e.off then
        n.out[guid] = e
        wb.log(string.format("DG %.1f not attacking us: %s stood at %.0f %.0f with none of ours struck, and is out of our view: we go on", obs.time or 0, tostring(e.name), e.x, e.y))
      end
    end
  end
  return n.out
end
-- One that is on us and mends itself whole with nobody healing it: the server
-- has it evading, for want of a way to us, and nothing we do to it lands. We
-- let it be and go on. It counts again once a blow of ours has cost it health,
-- or it has come farther from there than a creature strikes (five yards, the
-- server's NOMINAL_MELEE_RANGE). (Shadowfang Keep, Degdan's five, 2026-12-27
-- 09:14:34 to 09:17:50: a Whitescalp in a shut cell, 508 of 1131 to whole in
-- nine seconds, every spell "evade", six fights with it one after another.)
local STRIKES = 5
local function mended_itself(obs, ours)
  local n = memory.mended_itself
  if type(n) ~= "table" or type(n.on) ~= "table" or type(n.out) ~= "table" or n.map ~= obs.map or type(n.tick) ~= "number" or obs.tick < n.tick then
    n = { on = {}, out = {}, map = obs.map }
    memory.mended_itself = n
  end
  n.tick = obs.tick
  local healed
  for _, u in ipairs(obs.units) do
    if u.guid and not u.is_player and type(u.health) == "number" and type(u.max_health) == "number" and u.max_health > 0 then
      local out, e = n.out[u.guid], n.on[u.guid]
      if out ~= nil and (type(out) ~= "table" or type(out.x) ~= "number" or type(u.x) ~= "number" or u.dead or u.health < u.max_health or M.gap(out, u) > STRIKES) then
        n.out[u.guid] = nil
      end
      if u.dead or not (u.target and ours[u.target]) then n.on[u.guid] = nil
      elseif type(e) ~= "table" or type(e.health) ~= "number" or u.health < e.health then n.on[u.guid] = { health = u.health }
      elseif u.health > e.health then
        if not healed then
          healed = {}
          local blows = rawget(wb, "blows") and wb.blows(3)   -- between two of its steps up the client tells two seconds
          for _, b in ipairs(type(blows) == "table" and blows or {}) do if b.kind == "heal" and b.to then healed[b.to] = true end end
        end
        if healed[u.guid] then e.healed = true end
        e.health = u.health
        if u.health >= u.max_health and not e.healed and rawget(wb, "blows") and type(u.x) == "number" then
          n.on[u.guid], n.out[u.guid] = nil, { x = u.x, y = u.y }
          if type(n.whole) ~= "table" then n.whole = {} end
          n.whole[u.guid] = n.whole[u.guid] or true      -- for as long as we are here: taunts.lua, vain
          wb.log(string.format("DG %.1f no fight: %s, %.0f yards off, is whole again with nobody healing it: it evades what we do, we go on",
                               obs.time or 0, u.name or tostring(u.entry), u.distance or 0))
        end
      end
    end
  end
  return n.out
end
-- Those set aside that stay so in another's fight, or while one of us is still marked in combat for them: there where
-- they were, unhurt, casting nothing, and by the client's word no blow of theirs. (Gardan's five, Scholomance,
-- 29 Dec 2026: the Acolyte set aside at 13:53:40 was a fight again with the next real one, 13:57:20 and 13:58:31.)
local function still_out(obs, v, by)
  local keep = {}
  if not by then return keep end
  for guid, f in pairs(v.foes) do if type(f) == "table" and f.out and f.x and not by[guid] then keep[guid] = f f.gone = true end end
  for _, u in ipairs(obs.units) do
    local f = keep[u.guid]
    if f then
      if u.x ~= f.x or u.y ~= f.y or u.health ~= f.health or (u.casting_spell or 0) > 0 then keep[u.guid] = nil else f.gone = nil end
    end
  end
  return keep
end
-- Our leader's word for those it has set aside: a member the creature holds in combat never comes to it by its own
-- count. (The same five: three members "fighting Scholomance Acolyte" thirty yards behind, the leader waiting for them.)
local WORD = 15       -- seconds a word holds, as any word of ours (far_body.lua)
function M.told_aside(guid, time)
  if type(memory.told_aside) ~= "table" then memory.told_aside = {} end
  memory.told_aside[guid] = time
end
local function by_word(obs, v)
  local told = memory.told_aside
  if type(told) ~= "table" then memory.told_aside = nil return end
  for _, u in ipairs(obs.units) do
    local at = told[u.guid]
    if type(at) == "number" and obs.time >= at and obs.time - at < WORD and not (type(v.foes[u.guid]) == "table" and v.foes[u.guid].out) then
      v.foes[u.guid] = { since = obs.tick, health = u.health, x = u.x, y = u.y, out = true }
    end
  end
  memory.told_aside = nil
end
-- The leader says it, every ten seconds while it has such a one in view.
function M.tell_aside(obs, tell)
  local v = memory.no_fight
  if obs.tick % 40 ~= 0 or type(v) ~= "table" or type(v.foes) ~= "table" then return end
  for guid, f in pairs(v.foes) do if type(f) == "table" and f.out and not f.gone then tell("aside " .. guid) end end
end
-- A member is marked in combat by the very creature that cannot come, so for it the mark says nothing while
-- its leader is in no fight: then it counts as the leader does. `M.led`: the leader's order of this moment,
-- set by party.lua for its members, nil for everybody else. (Gardan's five, Scholomance, 29 Dec 2026,
-- 14:19:44 to 14:31:23: the leader out of combat and never having seen that Acolyte, "ready"; three
-- members "fighting" it 31 yards behind him, and he waited for them.)
-- And the leader himself, marked in combat by it (`M.led` is "lead" for him): nobody stands above him to say so, and
-- he went to it for as long as it stood there. The twenty-two seconds were measured over whole fights, in combat and
-- out of it, so they hold for him as they are, where the client tells the blows. Not for one that casts, nor for one we
-- hold ourselves (stunned, confused, fleeing: a Banish of thirty seconds looks just so). Not in a raid: it names nobody.
local PEACE = { ready = true, walk = true, leave = true }
local function kept_still(unit)
  for _, bit in ipairs(HELPLESS) do if type(unit.unit_flags) == "number" and flag(unit.unit_flags, bit) then return true end end
  return false
end
-- Whether a creature is set aside; asked once a tick.
local function set_aside(obs, ours)
  local v = memory.no_fight
  if type(v) ~= "table" or type(v.foes) ~= "table" or type(v.tick) ~= "number" or obs.tick < v.tick or obs.tick - v.tick > 40 then
    v = { foes = {} } memory.no_fight = v
  end
  if v.map ~= obs.map then v.map, v.foes = obs.map, {} end   -- those of another map, out of sight for good
  if v.tick == obs.tick then return v.foes end
  v.tick = obs.tick
  local hit, health, by = struck(obs, v)
  by_word(obs, v)
  v.out = never_came(obs, hit, ours)
  v.evades = mended_itself(obs, ours)
  local led = PEACE[M.led or ""] == true
  local alone = M.led == "lead" and by ~= nil and obs.in_combat
  local hurt = obs.in_combat and not led and not alone or hit
  v.health = health
  if hurt then v.foes = still_out(obs, v, by) return v.foes end
  local seen = {}
  for _, unit in ipairs(obs.units) do
    if not unit.is_player and unit.target and health[unit.target] ~= nil then
      seen[unit.guid] = true
      local f = v.foes[unit.guid]
      if type(f) ~= "table" or type(f.since) ~= "number" or type(unit.health) ~= "number" or type(f.health) ~= "number" or unit.health < f.health or
         f.gone and (f.x ~= unit.x or f.y ~= unit.y) or alone and not f.out and ((unit.casting_spell or 0) > 0 or kept_still(unit)) then
        v.foes[unit.guid] = { since = obs.tick, health = unit.health, x = unit.x, y = unit.y }
      else
        f.health, f.x, f.y, f.gone = unit.health, unit.x, unit.y, nil
        if not f.out and obs.tick - f.since >= STOOD then
          f.out = true
          wb.log(string.format("DG %.1f no fight: %s, %.0f yards off, %.0f s with nobody struck and %s: it cannot come to us, we go on",
                               obs.time, unit.name or tostring(unit.entry), unit.distance or 0, STOOD / 4, alone and "nothing we do reaching it" or obs.in_combat and "our leader in no fight" or "us out of combat"))
        end
      end
    end
  end
  for guid, f in pairs(v.foes) do
    if not seen[guid] then if type(f) == "table" and f.x then f.gone = true else v.foes[guid] = nil end end
  end
  return v.foes
end

function M.engaged(obs, ours, yet)
  local list = {}
  local aside = set_aside(obs, ours)
  local away = type(memory.no_fight) == "table" and memory.no_fight.out or {}
  local evades = type(memory.no_fight) == "table" and memory.no_fight.evades or {}
  local was = memory.was_on
  if type(was) ~= "table" then was = {} memory.was_on = was end
  for _, unit in ipairs(obs.units) do
    if living(unit) and not ours[unit.guid] and (unit.hostile or flag(unit.unit_flags, 0x80000)) then
      if type(aside[unit.guid]) == "table" and aside[unit.guid].out or away[unit.guid] or evades[unit.guid] then
        was[unit.guid] = nil
      elseif unit.target and ours[unit.target] then
        was[unit.guid] = obs.time
        list[#list + 1] = unit
      elseif (unit.target == nil or NOBODY[unit.target]) and flag(unit.unit_flags, 0x80000) then
        local t = was[unit.guid]
        if type(t) == "number" and obs.time >= t and obs.time - t < 15 then
          local busy = (unit.casting_spell or 0) > 0
          for _, a in ipairs(auras_of(unit)) do
            if type(a) == "table" and type(a.spell) == "number" and spin_of(a.spell) then busy = true end
          end
          if yet and not busy then
            busy = true
            for _, bit in ipairs(HELPLESS) do
              if flag(unit.unit_flags, bit) and not (bit == STUNNED and unit.guid == memory.target) then busy = false end
            end
          end
          if busy then list[#list + 1] = unit end
        end
      end
    end
  end
  if obs.tick % 240 == 0 then   -- what is long gone is forgotten
    for guid, t in pairs(was) do
      if type(t) ~= "number" or obs.time < t or obs.time - t > 60 then was[guid] = nil end
    end
  end
  return list
end

-- Those shown are twenty-four at most, the nearest: where the dead and a
-- designer's markers fill the list, one that fights ours farther off is not
-- in it. (The Horde 22s, Shadowfang Keep, 2026-12-25 22:31:31: some twenty
-- "[DND] Valentine Boss - Vial Bunny" about the tank; "fight 5 over" with a
-- worg on the hunter thirty yards off, "foes: none", the hunter dead ten
-- seconds later, and nobody had turned.) With a full list, whoever fights one
-- of us or our beasts is put in from wb.foes. Not the others: an idle one put
-- in would be pulled. And a boss of the run (`boss(unit)`) that lies dead: the
-- dead come behind the living there. (Archaedas, dga, 2026-12-26 22:14:57, among
-- some forty stone figures: he fell, no one of ours was shown his body, and the
-- tank sought him for 85 seconds.) Whether it may be opened wb.foes does not say.
-- The idle ones go into a list of their own, obs.beyond: nobody pulls from it, and who
-- asks whether others stand by a place asks it too (M.idle). (Stratholme, 2026-12-27
-- 04:54:18: thirty Plagued Maggots filled the list, the street's packs were not in it,
-- "nobody stands by them", and Vendan went after the maggots 83 yards from the anchor
-- into sixteen more; Maldan, Sevdan and Gardan 96, 139 and 70 yards the same morning.)
function M.crowded(obs, say, boss)
  local foes = rawget(wb, "foes")
  if not foes or type(obs.units) ~= "table" then return end
  local kinds = memory.crowd_names
  if type(kinds) ~= "table" then kinds = {} memory.crowd_names = kinds end
  for _, u in ipairs(obs.units) do
    if u.entry and u.entry ~= 0 and type(u.name) == "string" then kinds[u.entry] = u.name end
  end
  if #obs.units < FULL then return end
  local seen, ours, idle = {}, M.ours(obs), {}
  for _, u in ipairs(obs.units) do seen[u.guid] = true end
  local was = type(memory.was_on) == "table" and memory.was_on or {}
  local ok, list = pcall(foes, 60)
  if not ok or type(list) ~= "table" then return end
  for _, f in ipairs(list) do
    if f.hostile and not f.dead and not f.in_combat and not f.is_player and not seen[f.guid] and not ours[f.guid] then
      idle[#idle + 1] = { guid = f.guid, entry = f.entry, name = kinds[f.entry], level = f.level, health = f.health, max_health = f.max_health,
        unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 0, hostile = true, x = f.x, y = f.y, z = f.z, distance = f.distance,
        reach = 1.5, is_player = false, moving = false, dead = false }
    end
    if f.dead and not seen[f.guid] and not f.is_player and boss and boss(f) then
      local b = math.atan2(f.y - obs.y, f.x - obs.x) - (obs.orientation or 0)
      obs.units[#obs.units + 1] = {
        guid = f.guid, target = f.target, entry = f.entry, name = kinds[f.entry], level = f.level,
        health = 0, max_health = f.max_health, power = 0, max_power = 0, power_type = 0,
        unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 0, hostile = f.hostile, cast_remaining = 0,
        x = f.x, y = f.y, z = f.z, distance = f.distance, bearing = math.atan2(math.sin(b), math.cos(b)),
        facing = 0, reach = 1.5, is_player = false, moving = false, targeting_me = false,
        in_party = false, dead = true, lootable = false, auras = {},
      }
    end
    local t = was[f.guid]
    local lately = type(t) == "number" and obs.time >= t and obs.time - t < 15
    if not seen[f.guid] and not ours[f.guid] and not f.dead and not f.is_player and f.in_combat and
       ((f.target and ours[f.target]) or lately) then
      local b = math.atan2(f.y - obs.y, f.x - obs.x) - (obs.orientation or 0)
      obs.units[#obs.units + 1] = {
        guid = f.guid, target = f.target, entry = f.entry, name = kinds[f.entry], level = f.level,
        health = f.health, max_health = f.max_health, power = 0, max_power = 0, power_type = 0,
        unit_flags = 0x80000, npc_flags = 0, dynamic_flags = 0, faction = 0, hostile = f.hostile,
        casting_spell = f.casting_spell ~= 0 and f.casting_spell or nil, cast_remaining = f.cast_remaining,
        x = f.x, y = f.y, z = f.z, distance = f.distance, bearing = math.atan2(math.sin(b), math.cos(b)),
        facing = 0, reach = 1.5, is_player = false, moving = false, targeting_me = f.target == obs.guid,
        in_party = false, dead = false, lootable = false, auras = {},
      }
      local at = memory.crowd_said
      if say and not (type(at) == "number" and obs.time >= at and obs.time - at < 60) then
        memory.crowd_said = obs.time
        say(obs, string.format("beyond the %d shown, and on one of us: %s, %.0f yards off", FULL, kinds[f.entry] or tostring(f.entry), f.distance))
      end
    end
  end
  obs.beyond = idle
end

-- Every one shown, and after them the idle ones beyond a full list (M.crowded).
function M.idle(obs)
  if type(obs.beyond) ~= "table" or #obs.beyond == 0 then return obs.units or {} end
  local all = {}
  for _, u in ipairs(obs.units or {}) do all[#all + 1] = u end
  for _, u in ipairs(obs.beyond) do all[#all + 1] = u end
  return all
end

-- Kinds that walk a beat, by entry, kept over a restart: a creature of that
-- kind has been seen to walk, and none to stand a minute long. Many a kind has
-- both (the Ramparts' Bonechewer Ravener): those are told by the creature
-- alone, as before. (The Horde 61s, 2026-12-25 13:10:40: Watchkeeper Gargolmar
-- and his two Watchers had just come into sight beside a pack of three, not
-- yet seen to move twelve yards; pulled with it, all five dead by 13:11:46.)
-- What our recordings show goes before what one party saw: a kind most of which
-- stayed where they were is not known for a walker, whatever is kept. (Seen on
-- 27 December 2026, Stratholme: 29 of 2,753 Mangled Cadavers ever got thirteen
-- yards away, and one such was enough. Three leaders kept the kind for walkers
-- and stood eight to twelve minutes a run until "they are apart".)
local WALKS, STANDS = "walks", "stands"
local stays
local function mostly_stays(entry)
  if not stays then
    stays = {}
    for e in string.gmatch(include("beats_seen"), "(%d+) %d+ %d+;") do stays[tonumber(e)] = true end
  end
  return stays[entry] == true
end
local function beats()
  if type(memory.beats) ~= "table" then
    local set = {}
    local k = wb.kept and wb.kept()
    if type(k) == "table" and type(k.beats) == "table" then
      for entry, how in pairs(k.beats) do
        if tonumber(entry) and (how == WALKS or how == STANDS) then set[tonumber(entry)] = how end
      end
    end
    memory.beats = set
  end
  return memory.beats
end

local function learn_beat(entry, how)
  local set = beats()
  if set[entry] == how or set[entry] == STANDS then return end   -- one that stands settles it
  set[entry] = how
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  if type(k.beats) ~= "table" then k.beats = {} end
  k.beats[tostring(entry)] = how
  wb.keep(k)   -- it replaces the whole table: read first, then written
end

-- One of them seen at peace (on nobody, no fight of ours): thirteen yards from
-- where it was first seen so, it walks; a minute within three, it stands.
local function beat_of(obs, unit, t)
  if type(unit.entry) ~= "number" then return end
  local calm = not obs.in_combat and (unit.target == nil or NOBODY[unit.target])
  local c = t.calm
  if not calm or type(c) ~= "table" or type(c.x) ~= "number" or type(c.time) ~= "number" or type(c.last) ~= "number" or
     obs.time < c.last or obs.time - c.last > 3 then
    t.calm = calm and { x = unit.x, y = unit.y, z = unit.z, time = obs.time, last = obs.time, far = 0 } or nil
    return
  end
  c.last = obs.time
  c.far = math.max(tonumber(c.far) or 0, M.gap(unit, c))
  if c.far > 12 then
    t.walked = true
    learn_beat(unit.entry, WALKS)
  elseif c.far < 3 and not t.walked and obs.time - c.time >= 60 then learn_beat(unit.entry, STANDS) end   -- not one that only halts on its beat
end

-- Remembers where each enemy has been, to know a patrol from a sentry.
function M.track(obs)
  local seen = memory.seen or {}
  memory.seen = seen
  for _, unit in ipairs(obs.units) do
    if M.real(unit) then
      local t = seen[unit.guid]
      if not t then
        seen[unit.guid] = { x = unit.x, y = unit.y, z = unit.z, far = 0, tick = obs.tick }
      else
        t.far = math.max(t.far, M.gap(unit, t))
        t.tick = obs.tick
        beat_of(obs, unit, t)
      end
    end
  end
  if obs.tick % 400 == 0 then
    for guid, t in pairs(seen) do if obs.tick - t.tick > 2400 or obs.tick < t.tick then seen[guid] = nil end end
  end
end

-- Walks a beat: it has been seen further from where we first saw it than
-- anything that only shuffles about its spawn, or its kind is known to.
function M.patrols(unit)
  if unit.entry and beats()[unit.entry] == WALKS and not mostly_stays(unit.entry) then return true end
  local t = memory.seen and memory.seen[unit.guid]
  return t ~= nil and t.far > 12
end

-- A foe that targets none of us and that we have no full way to stands
-- apart: behind a locked door or bars, it is no part of a pack, of what a
-- pull brings or of what is put to sleep, until it turns on one of us (Joel's
-- rule; dgh SFK 2026-12-23 22:47: the caged Sorcerer Ashcrombe counted as
-- one of four and chosen for the sheep, and the fight was three). The way
-- is asked once a minute a unit; one still being planned counts as a way.
local walled = {}
function M.walled(obs, unit, ours)
  if unit.distance <= 5 or not rawget(wb, "path") then return false end
  if unit.target and (ours or M.ours(obs))[unit.target] then return false end
  local seen = walled[unit.guid]
  if seen and obs.tick >= seen.tick and obs.tick - seen.tick < 240 then return seen.out end
  local route, why = wb.path(unit.x, unit.y, unit.z)
  local out
  if route == nil then out = why ~= nil and string.find(why, "no path", 1, true) ~= nil
  else out = route.partial == true or (route.length or 0) > 2 * unit.distance + 10 end
  walled[unit.guid] = { tick = obs.tick, out = out, len = route ~= nil and route.partial ~= true and tonumber(route.length) or nil }
  return out
end

-- Ask again at once: the answer was given from another place.
function M.reask(unit) walled[unit.guid] = nil end

-- The length of the full way to a unit, as walled() last had it; nil with
-- no full way, or none asked yet.
function M.way(unit)
  local seen = walled[unit.guid]
  return seen and seen.len or nil
end

-- How far a creature notices one of level `low`: 20 yards at its own level, one
-- more or less a level, 5 at the least and 45 at the most; some from farther
-- (notice_far.lua, the game's data). (Ouldan's five, the Underbog, 2026-12-26
-- 18:57:21 to 18:58:39, all bosses but the last down and nobody dead till then:
-- an Underbog Lord fought thirty yards from where another walks his round. They
-- notice from 35. Both at once, all five dead.)
local FAR
local function sees_from(u)
  if u.roused then return 0 end   -- neutral until struck: it notices nobody (rouse.lua)
  FAR = FAR or include("notice_far")
  return FAR[u.entry or 0] or 20
end
local function notice(u, low) return math.max(5, math.min(45, sees_from(u) + (u.level or low) - low)) end
M.notice = notice

-- The nearest enemy worth pulling and those that would come with it; with
-- `far` one that notices from farther than most, from so much farther. `skip`
-- answers whether a unit is out of the question for now.
function M.pack(obs, reach, skip, far)
  local lead
  local ours = M.ours(obs)
  for _, unit in ipairs(obs.units) do
    if living(unit) and unit.hostile and unit.distance <= reach + (far and sees_from(unit) or 20) - 20 and math.abs(unit.z - obs.z) < 12 and
       not skip(unit) and (not lead or unit.distance < lead.distance) and not M.walled(obs, unit, ours) then
      lead = unit
    end
  end
  if not lead then return nil end
  -- Each calls those within ten yards of it, and they call theirs.
  local pack, others, rest = { lead }, {}, {}
  for _, unit in ipairs(obs.units) do
    if living(unit) and unit.hostile and unit.guid ~= lead.guid and not M.walled(obs, unit, ours) then rest[#rest + 1] = unit end
  end
  local i = 1
  while pack[i] do
    others = {}
    for _, unit in ipairs(rest) do
      if M.gap(unit, pack[i]) <= 10 then pack[#pack + 1] = unit else others[#others + 1] = unit end
    end
    rest, i = others, i + 1
  end
  return pack, rest
end

-- How many a pull of `pack` may bring: the pack; every group once seen to turn
-- on us together from where its first stands (turned.lua), or where none was
-- seen, everything else within assist distance of one of them; and the most that
-- ever fought us when we pulled at this spot before. To those that stand comes what
-- their kinds have left behind or called before (risen.lua). Returns the count, those
-- three parts, and how many of it rise or are called. (3,780 fights in our recordings of 26 and 27 December 2026, those
-- who turned within five seconds beside those named: too few 276 times by the
-- fifteen yards alone, 153 with the groups of the other recordings; by two or more
-- 155 and 53; too many 1,267 and 1,054.)
M.ASSIST = 15
function M.spot(map, unit) return string.format("%d:%d:%d", map, math.floor(unit.x / 15), math.floor(unit.y / 15)) end
function M.expect(obs, pack, others)
  local near, list = 0, {}
  for _, p in ipairs(pack) do list[#list + 1] = p end
  local with = include("turned").with(obs, pack[1])
  if with then
    for _, p in ipairs(pack) do with[p.guid] = nil end
    for _, unit in ipairs(others) do if with[unit.guid] then near, list[#list + 1] = near + 1, unit end end
  else
    for _, unit in ipairs(others) do
      for _, p in ipairs(pack) do
        if M.gap(unit, p) <= M.ASSIST and math.abs(unit.z - p.z) < 10 then near, list[#list + 1] = near + 1, unit break end
      end
    end
  end
  local seen = memory.spots and memory.spots[M.spot(obs.map, pack[1])] or 0
  local rise = include("risen").more(list)
  return math.max(#pack + near + rise, seen), #pack, near, seen, rise
end

-- How many enemies stand within `yards`.
function M.crowd(obs, yards)
  local n = 0
  for _, unit in ipairs(obs.units) do if living(unit) and unit.hostile and unit.distance < yards then n = n + 1 end end
  return n
end

-- A patrol that is about to walk into the fight: on the move, not of this
-- pack, and near it or where we mean to fight; with our
-- `level`, near enough to notice us there.
function M.patrol_near(pack, others, anchor, level)
  for _, unit in ipairs(others) do
    if (unit.moving or M.patrols(unit)) and M.patrols(unit) and
       (M.gap(unit, pack[1]) < 24 or M.gap(unit, anchor) < math.max(24, level and notice(unit, level) or 0)) then
      return unit
    end
  end
end

-- The way we came, a crumb every four yards: ground known to be clear. Without
-- its loops: back beside an older crumb, what was walked since is dropped, so
-- that so many yards back is that far from here. (The Horde 36s in the
-- Cathedral, 2026-12-26 15:25:22: rested and to and fro on one spot, "25
-- yards back" was one yard from the tank, beside the next lot; eleven came.)
function M.crumb(obs)
  local trail = memory.trail
  if not trail or trail.map ~= obs.map then
    trail = { map = obs.map }
    memory.trail = trail
  end
  for i = 1, #trail - 1 do
    if M.gap(trail[i], obs) <= 4 and math.abs((trail[i].z or 0) - (obs.z or 0)) <= 4 then
      for k = #trail, i + 1, -1 do trail[k] = nil end
      break
    end
  end
  local last = trail[#trail]
  -- A hundred yards from the last crumb in one step: we were placed, and
  -- the old ground is not the way we came (a pull drawn "back along our
  -- trail" would walk us to where we stood before the placement).
  if last and M.gap(last, obs) > 100 then
    trail = { map = obs.map }
    memory.trail = trail
    last = nil
  end
  if not last or M.gap(last, obs) > 4 then
    trail[#trail + 1] = { x = obs.x, y = obs.y, z = obs.z }
    if #trail > 60 then table.remove(trail, 1) end
  end
end

-- Where to fight. "hold": where they stand, when nothing else is near them.
-- "back": where the party waits now, when something is. "corner": the crumb
-- behind the last bend in our trail, so that casters have to come and look
-- for us; a bend is where the walk is clearly longer than the straight line.
function M.plan(obs, pack, others)
  local here = { x = obs.x, y = obs.y, z = obs.z }
  local casters, crowd = 0, 0
  for _, unit in ipairs(pack) do
    if unit.power_type == 0 and unit.max_power > 0 then casters = casters + 1 end
  end
  for _, unit in ipairs(others) do
    if M.gap(unit, pack[1]) < 25 then crowd = crowd + 1 end
  end
  local trail = memory.trail or {}
  if casters > 0 and crowd > 0 then
    local walked, from = 0, here
    for i = #trail, 1, -1 do
      walked = walked + M.gap(from, trail[i])
      from = trail[i]
      if walked > 28 then break end
      if walked > 8 and walked > M.gap(here, from) * 1.12 then return "corner", from end
    end
  end
  -- Beside a crowd each one that runs or shouts brings the next lot: well away from it.
  -- First where none of them is within reach at all, as for a pull of four or
  -- more (party.lua), then only outside their notice. (The Slave Pens,
  -- 2026-12-26, 08:16:21 and 08:27:45: ground 23 yards from a Slavehandler
  -- and his three, four beyond their notice; the tank strayed seven yards in
  -- the fight with six, and the four came too, three of ours dead. In 7,724
  -- fights of our logs the tank ended 10 yards from the ground at the median,
  -- 28 or more in every tenth.)
  local far = crowd >= 3 and obs.map == memory.inside_map and (M.clear_back(obs, others, M.REACH, 25, 60) or M.back_quiet(obs, others, 25))
  if far then return "far", far end
  -- Others not in the pull within reach of where we would fight join it:
  -- back along our trail to ground with none of them in reach (dga
  -- Gnomeregan 06:03, Dark Iron Agents from 11 yards; dgh BFD 06:47,
  -- Twilight Shadowmages from 27-32 yards over half a minute; both wiped).
  local clear = obs.map == memory.inside_map and M.clear_back(obs, others, M.REACH, 15, 50)
  if clear then return "far", clear end
  if crowd == 0 and #pack <= 2 then return "hold", here end
  return "back", here
end

-- How far others not in a pull reach to join it: 39 yards, Blindlight
-- murlocs by Gelihast (dgh BFD 2026-12-24 08:48, the wipe).
M.REACH = 42

-- Whether any of `others` stands within `reach` of `at` (on its level).
local function reached(at, others, reach)
  for _, unit in ipairs(others) do
    if living(unit) and math.abs((unit.z or at.z or 0) - (at.z or unit.z or 0)) < 10 and M.gap(unit, at) < reach then return true end
  end
  return false
end
M.reached = reached

-- With others in reach of where we stand: the first place back along our
-- trail, `least` to `most` yards walked, with none of them in reach; nil when
-- none is in reach here, or no such place is found.
function M.clear_back(obs, others, reach, least, most)
  if not reached(obs, others, reach) then return nil end
  local trail, from, walked = memory.trail or {}, obs, 0
  for i = #trail, 1, -1 do
    walked = walked + M.gap(from, trail[i])
    from = trail[i]
    if walked > most then return nil end
    if walked >= least and not reached(from, others, reach) and include("bystander").room(obs, from) > 0 then return from end
  end
end

-- Of the enemies on us, those that have come to where we fight (or have got
-- at one of ours), and how many we have not woken stand around the others:
-- going after one of those wakes them.
function M.come(obs, foes, anchor, yards)
  local near, risky, on_us = {}, 0, {}
  for _, unit in ipairs(foes) do on_us[unit.guid] = true end
  local all = M.idle(obs)
  for _, foe in ipairs(foes) do
    local here = M.gap(foe, anchor) <= yards
    for _, unit in ipairs(obs.units) do
      if not here and unit.is_player and unit.guid == foe.target and M.gap(unit, foe) < 6 then here = true end
    end
    if here then near[#near + 1] = foe else
      local n = 0
      for _, unit in ipairs(all) do
        if living(unit) and unit.hostile and not on_us[unit.guid] and M.gap(unit, foe) < 24 and
           not (memory.sap and memory.sap.held and memory.sap.guid == unit.guid) then n = n + 1 end
      end
      risky = math.max(risky, n)
    end
  end
  return near, risky
end

-- One that casts at us from where it stands: waiting does not bring it.
function M.shooter(obs, foes, ours)
  for _, foe in ipairs(foes) do
    if foe.power_type == 0 and foe.max_power > 0 and not foe.moving and ours[foe.target] and foe.distance < 45 then return foe end
  end
end

-- How many yards `at` lies outside the notice of the nearest of `others`, by
-- the lowest of us, who stands there too.
-- Nor beside those who sit quiet (bystander.lua).
local function to_spare(obs, others, at)
  local low, least = obs.level or 60, include("bystander").room(obs, at)
  for _, m in ipairs(obs.party or {}) do
    if type(m.level) == "number" and m.level > 0 and m.level < low then low = m.level end
  end
  for _, u in ipairs(others) do
    if living(u) and u.x and math.abs((u.z or at.z or 0) - (at.z or u.z or 0)) < 10 then
      least = math.min(least, M.gap(u, at) - notice(u, low))
    end
  end
  return least
end

-- Those in view who are not in the fight: `foes` are.
function M.others(obs, foes)
  local ours, out = {}, {}
  for _, f in ipairs(foes) do ours[f.guid] = true end
  for _, u in ipairs(M.idle(obs)) do if u.hostile and not u.is_player and living(u) and not ours[u.guid] then out[#out + 1] = u end end
  return out
end
M.to_spare = to_spare
-- `at` is outside the notice of all of them, and no nearer to it than `from`.
function M.aside(obs, others, from, at)
  local spare = to_spare(obs, others, at)
  return spare > 0 and spare >= to_spare(obs, others, from)
end

-- A corner on the way we came: the first crumb between `from` and `to` yards
-- back that we cannot see from here by the server's own geometry (wb.sight
-- on a spot). What we pull must come round it to reach us, and close: the
-- casters among them cannot cast from where they stand. Nil when there is
-- none, or no geometry to ask.
-- With `seen_by` (a unit): out of its sight, not ours. The crumb is asked
-- first, then the unit's place: a build that knows only one place answers
-- from where we stand to the crumb, as without it (Thrall, 2026-12-24 13:35:
-- wb.sight(x, y, z, x2, y2, z2) between two places).
-- With `others`: no corner within the notice of one of them. (The Alliance 36s
-- in the Cathedral, 2026-12-26 06:17:55: "big pull: 4 … round a corner", from
-- 874 1387 to 888 1404, eighteen yards from a Centurion of the next lot; two
-- pulled, five more joined within ten seconds, all five dead.)
function M.corner(obs, from, to, seen_by, others)
  if not wb.sight then return nil end
  local trail, at, walked, asked = memory.trail or {}, obs, 0, 0
  for i = #trail, 1, -1 do
    walked = walked + M.gap(at, trail[i])
    at = trail[i]
    if walked > to or asked >= 10 then return nil end
    if walked >= from then
      asked = asked + 1
      local sees
      if type(seen_by) == "table" and type(seen_by.x) == "number" then
        sees = wb.sight(at.x, at.y, at.z, seen_by.x, seen_by.y, seen_by.z or at.z)
      else
        sees = wb.sight(at.x, at.y, at.z)
      end
      if sees == false and (not others or to_spare(obs, others, at) > 0) then return at end
    end
  end
end

-- A place about `yards` back along our trail, or nil.
function M.back(obs, yards)
  local trail, from, walked = memory.trail or {}, obs, 0
  for i = #trail, 1, -1 do
    walked = walked + M.gap(from, trail[i])
    from = trail[i]
    if walked >= yards then return from end
  end
end

-- `yards` back as M.back, but not into the notice of others: then the first
-- place farther back on our trail outside all of it; with none, whichever of
-- them has the most room. How far that was is logged once a place: no limit
-- is measured. (The Alliance 36s in the Cathedral, 2026-12-26 05:03: one
-- pulled, fought 23 yards from where a Champion of 39 stands, whose notice
-- is 23; it was on the rogue before the tank was back, six more joined, all
-- five dead. In that court nothing is 42 yards from all.)
local logged
function M.back_quiet(obs, others, yards)
  local at = M.back(obs, yards)
  if not at then return nil end
  local best, most, far = at, to_spare(obs, others, at), nil
  if most > 0 then return at end
  local trail, from, walked = memory.trail or {}, obs, 0
  for i = #trail, 1, -1 do
    walked = walked + M.gap(from, trail[i])
    from = trail[i]
    if walked >= yards then
      local spare = to_spare(obs, others, from)
      if spare > most then best, most, far = from, spare, walked end
      if spare > 0 then break end
    end
  end
  local key = string.format("%.0f:%.0f", best.x, best.y)
  if far and logged ~= key then
    logged = key
    wb.log(string.format("fought farther back: %.0f yards on our trail in place of %.0f, %.0f outside the notice of the nearest other", far, yards, most))
  end
  return best
end

-- The highest level of what stands on the ground along a planned way (the
-- planner's points, one asked about every sixty yards and the last, forty
-- at most), by the spawn map, for our side's enemies; nil where the client
-- has no such call or the way no points. A whole way on the walking map
-- says nothing of what lives along it (the Alliance 33s, 2026-12-25: a
-- whole way of 2,019 yards to a smith through the Western Plaguelands'
-- level 50s, five dead; and round the Bulwark's level 61 the same hour).
function M.way_top(obs, way)
  if not rawget(wb, "ground_levels") or type(way) ~= "table" or type(way.points) ~= "table" then return nil end
  local side = ({ [1] = true, [3] = true, [4] = true, [7] = true, [11] = true })[obs.race] and "alliance" or "horde"
  local top, last, asked = nil, nil, 0
  for i, pt in ipairs(way.points) do
    if type(pt) == "table" and type(pt[1]) == "number" and type(pt[2]) == "number" then
      if (not last or (pt[1] - last[1]) ^ 2 + (pt[2] - last[2]) ^ 2 >= 3600 or i == #way.points) and asked < 40 then
        last, asked = pt, asked + 1
        local ok, _, high = pcall(wb.ground_levels, obs.map, pt[1], pt[2], side)
        if ok and type(high) == "number" and (not top or high > top) then top = high end
      end
    end
  end
  return top
end

return M
