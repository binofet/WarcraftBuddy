-- Fighting shared by the battleground policies. The pressing is done by the
-- class library (class.lua and classes/<name>.lua); this file chooses the
-- target, keeps gear and talents in order, and says where to stand. A class
-- with no file falls back to playing whatever is on the character's bar.
--
--   local combat = include("combat")
--   combat.upkeep(obs)        -- out of a fight: wear better gear, keep buffs and water up
--   combat.pick(obs, is_enemy, range)  -- whom to fight: the team's target
--   combat.fight(obs, enemy)  -- close in and press buttons
--   combat.spot(obs, place, r)  -- this character's own place to stand near `place`

-- Everything held: wb.items() has no limit; obs.items stops at 64. Once a tick.
local holdings_obs, holdings_list
local function holdings(obs)
  if not wb.items then return obs.items or {} end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  return holdings_list
end

local DOT = { [970] = true, [980] = true, [1094] = true, [1715] = true, [2944] = true, [2974] = true, [6222] = true, [6547] = true, [8052] = true, [8925] = true, [9835] = true, [10894] = true, [11574] = true, [11713] = true, [19280] = true, [25309] = true, [25311] = true, [29228] = true }
local HEAL = { [647] = true, [2061] = true, [5188] = true, [8004] = true, [10468] = true, [10917] = true, [25292] = true, [25297] = true }
local BUFF = { [325] = true, [643] = true, [706] = true, [782] = true, [5242] = true, [7128] = true, [7301] = true, [9910] = true, [10220] = true, [10293] = true, [10432] = true, [10952] = true, [11735] = true, [13163] = true, [21084] = true, [25289] = true }

local CASTER = { [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }
local GCD_TICKS = 6      -- 1.5 s at four ticks a second
local SULK_TICKS = 16    -- leave a spell the server just refused alone for 4 s

local M = {}
local talents = include("talents")
local class = include("class")
local water = include("water")

-- The equipment slots a piece can go in, by its inventory type.
local SLOTS = {
  [1] = { 0 }, [2] = { 1 }, [3] = { 2 }, [4] = { 3 }, [5] = { 4 }, [20] = { 4 }, [6] = { 5 }, [7] = { 6 },
  [8] = { 7 }, [9] = { 8 }, [10] = { 9 }, [16] = { 14 }, [19] = { 18 }, [11] = { 10, 11 }, [12] = { 12, 13 },
  [13] = { 15 }, [17] = { 15 }, [21] = { 15 }, [14] = { 16 }, [22] = { 16 }, [23] = { 16 },
  [15] = { 17 }, [25] = { 17 }, [26] = { 17 }, [28] = { 17 },
}

-- A cast under way, or the class stopped us a moment ago to cast (class.lua
-- memory.halted): a walk ordered now would cancel it.
function M.busy(obs)
  local last = obs.presses[1]
  local halted = memory and memory.halted
  if halted and obs.tick >= halted and obs.tick - halted < 3 then return true end
  return obs.casting_spell ~= nil or (last and (last.stage == "sent" or last.stage == "started")) or false
end

-- What a spell the talents file put on the bar is for: "attack", "dot",
-- "burst" (a cooldown pressed on ourselves in a fight) or "nova" (damage
-- around us, pressed with an enemy in arm's reach). nil for the trained kit.
local function kind(spell)
  return memory.kinds and memory.kinds[spell]
end

local function has(auras, spell)
  for _, a in ipairs(auras or {}) do
    if a.spell == spell then return true end
  end
  return false
end

local function usable(obs, s)
  if not s.known or s.cooldown > 0 or s.cost > obs.power then return false end
  local cool = memory.cool and memory.cool[s.spell]
  if cool and obs.tick < cool and cool - obs.tick < 2400 then return false end
  local refused = memory.refused and memory.refused[s.spell]
  local wait = memory.sulk and memory.sulk[s.spell] or SULK_TICKS
  return not (refused and obs.tick >= refused and obs.tick - refused < wait)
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
    -- "Not ready" from a spell with a long cooldown the server never told us
    -- about (some only start counting when their effect is used up): leave it
    -- for that long, a minute at most, instead of asking every few seconds.
    memory.sulk = memory.sulk or {}
    memory.sulk[last.spell] = nil
    memory.fails = memory.fails or {}
    if last.reason == 67 then   -- SPELL_FAILED_NOT_READY
      local facts = wb.spell and wb.spell(last.spell)
      if facts and facts.cooldown > 4 then memory.sulk[last.spell] = math.min(facts.cooldown, 60) * 4 end
    elseif last.reason == 22 then
      -- Its condition is not met (Riposte without a parry, Counterattack
      -- likewise): each refusal in a row doubles the wait, up to five minutes.
      local n = math.min((memory.fails[last.spell] or 0) + 1, 6)
      memory.fails[last.spell] = n
      memory.sulk[last.spell] = math.min(SULK_TICKS * 2 ^ n, 1200)
    end
    memory.pressed_spell = nil
    -- 105: something of ours is still going (Bladestorm): wait a beat like any
    -- press. Any other refusal costs no global cooldown.
    if last.reason == 105 then return obs.tick - memory.pressed >= GCD_TICKS or obs.tick < memory.pressed end
    return true
  end
  -- A launch starts the spell's own cooldown. The server does not always say
  -- so, so count it from the client data as well.
  if last and last.stage == "launched" and last.spell == memory.pressed_spell and memory.cooled ~= memory.pressed then
    memory.cooled = memory.pressed
    if memory.fails then memory.fails[last.spell] = nil end
    local facts = wb.spell and wb.spell(last.spell)
    if facts and facts.cooldown > 1.5 then
      memory.cool = memory.cool or {}
      memory.cool[last.spell] = memory.pressed + facts.cooldown * 4
    end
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

-- What the client's item data says of a piece; nil until the server has
-- described it. Kept, since it never changes.
local function item_level(entry)
  memory.item_levels = memory.item_levels or {}
  if not memory.item_levels[entry] then
    local facts = wb.item(entry)
    memory.item_levels[entry] = facts and facts.item_level
  end
  return memory.item_levels[entry]
end

-- What a point of each stat is worth to whom, by the item's own numbers (the
-- server's stat types), `heal`, `spell` and `ap` from the spells on it while
-- worn, `armor`, `fire` (resistance) and `dps`. A policy that knows our job sets
-- memory.job; else the class tells it, where one class does one thing.
local WORTH = {
  caster = { [45] = 1, spell = 1, [5] = 0.4, [6] = 0.1, [7] = 0.1, [43] = 0.4, [18] = 0.8, [31] = 0.8, [21] = 0.6, [32] = 0.6, [36] = 0.6, crit = 0.6 },
  healer = { [45] = 1, heal = 1, [5] = 0.6, [6] = 0.4, [7] = 0.1, [43] = 2, [21] = 0.4, [32] = 0.4, [36] = 0.6, crit = 0.4 },
  melee = { [4] = 1.6, [3] = 1.4, [38] = 1, ap = 1, [7] = 0.2, [31] = 1.5, [32] = 1.2, [37] = 1.5, [44] = 1, [36] = 1, crit = 1.2, dps = 6 },
  ranged = { [3] = 2.2, [38] = 1, ap = 1, [7] = 0.2, [5] = 0.2, [31] = 1.2, [32] = 1, [44] = 1, [36] = 1, crit = 1 },
  tank = { [7] = 1.5, [12] = 1.5, [13] = 1, [14] = 1, [15] = 0.5, [4] = 0.6, [3] = 0.6, [31] = 0.6, [37] = 0.8, ap = 0.2, armor = 0.08, fire = 0.3, dps = 3 },
}
local JOB = { [3] = "ranged", [4] = "melee", [8] = "caster", [9] = "caster" }
local function class_bit(facts, class)
  return not facts.classes or math.floor(facts.classes / 2 ^ (class - 1)) % 2 == 1
end
-- nil: we cannot tell (no job, no stats from this client, or none it names, as
-- on a green "of the Bear"). 0: made for others (spell power for a warrior).
local function worth(obs, entry)
  local job, facts = memory.job or JOB[obs.class], wb.item(entry)
  local w = job and WORTH[job]
  if not w or not facts or not facts.stats then return nil end
  if not class_bit(facts, obs.class) then return 0 end
  local sum, any, magic, body = 0, false, false, false
  local function add(kind, n)
    any = true
    sum = sum + (w[kind] or 0) * n
    if kind == 5 or kind == 6 or kind == 43 or kind == 45 or kind == "spell" or kind == "heal" then magic = true end
    if kind == 3 or kind == 4 or kind == 38 or kind == "ap" or kind == 12 or kind == 13 or kind == 14 then body = true end
  end
  for kind, n in pairs(facts.stats) do if n ~= 0 then add(kind, n) end end
  for _, id in ipairs(facts.worn_spells or {}) do
    local s = wb.spell and wb.spell(id)
    for i, aura in ipairs(s and s.auras or {}) do
      local n = s.points and s.points[i] or 0
      if aura == 13 then add("spell", n) elseif aura == 135 then add("heal", n)
      elseif aura == 85 then add(43, n) elseif aura == 99 or aura == 124 then add("ap", n)
      elseif aura == 189 then add("crit", n) end
    end
  end
  if not any then return nil end
  local caster = job == "caster" or job == "healer"
  if caster and body and not magic or not caster and magic and not body then return 0 end
  if w.armor and facts.class == 4 then sum = sum + (facts.armor or 0) * w.armor end
  if w.fire and facts.resist then sum = sum + (facts.resist[2] or 0) * w.fire end
  local shoots = facts.inventory_type == 15 or facts.inventory_type == 26
  if facts.class == 2 then sum = sum + (facts.dps or 0) * (w.dps or job == "ranged" and shoots and 6 or 0) end
  return sum
end
M.worth = worth

-- Whether a piece in the bags should be worn: its place is empty, or holds
-- something of a lower item level. Heirlooms report level 1 whatever they are
-- worth, so one is never taken off. Rings, trinkets and other pieces with two
-- places only fill an empty one: the server picks the place, and it could
-- take off the better of the two. Where both pieces' stats are known, what they
-- are worth to us decides instead of the level, and a ring or trinket goes in
-- the place of the worse one: the slot is then the second value.
-- plain: the piece is white (M.gear_up has checked the class wears its kind).
-- Then every worn piece holds its place, and one green or better is taken
-- off only where both are scored and the white is worth more by the score.
function M.upgrade(obs, item, plain)
  local slots = SLOTS[item.inventory_type or 0]
  -- Not wearable, or a bag already in its slot. The backpack (slots 23 up)
  -- also reports bag 255, so the slot has to be looked at as well.
  if not slots or (item.bag == 255 and item.slot < 23) then return false end
  local taken, two_hander = {}, false
  for _, other in ipairs(obs.items) do
    if other.worn then
      -- White and grey starting gear does not hold a slot against a green.
      if other.quality >= 2 or plain then taken[other.slot] = other end
      if other.slot == 15 and other.inventory_type == 17 then two_hander = true end
    end
  end
  local new_worth = worth(obs, item.entry)
  if new_worth == 0 then return false end
  for _, slot in ipairs(slots) do
    if not taken[slot] and not (slot == 16 and two_hander) then return true end
  end
  if #slots > 1 then
    local low, at
    for _, slot in ipairs(slots) do
      if taken[slot].entry == item.entry then return false end         -- most are worn once
      local v = worth(obs, taken[slot].entry)
      if v and (not low or v < low) then low, at = v, slot end
    end
    if new_worth and low and new_worth > low * 1.03 then return true, at end
    return false
  end
  local worn = taken[slots[1]]
  if not worn or worn.quality == 7 then return false end
  -- A two-hander would take off what the other hand holds as well.
  if item.inventory_type == 17 and taken[16] then return false end
  local old_worth = worth(obs, worn.entry)
  if new_worth and old_worth then return new_worth > old_worth * 1.03 end
  if plain and (worn.quality or 0) >= 2 then return false end
  local new, old = item_level(item.entry), item_level(worn.entry)
  return new ~= nil and old ~= nil and new > old
end

-- Puts on what M.upgrade says, green or better, one piece a call; a white
-- one too where the class wears its kind (M.fits), unless a policy asked for
-- a least quality (raid/raid.lua). A piece that
-- stays in the bags was refused: it is tried again after a minute, then four
-- minutes, then sixteen, and so on.
-- `body`: what lies between `body` and `least` in quality only if it is no weapon
-- (a staff and a mace each took the other's place, 24 Dec).
local function gear_up(obs, least, body)
  if memory.gear_kept and not least then return false end      -- a policy dresses us itself (raid/raid.lua)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  memory.tried, memory.tries = memory.tried or {}, memory.tries or {}
  for _, item in ipairs(holdings(obs)) do
    local better, slot = false, nil
    local q, kind = item.quality or 0, item.inventory_type or 0
    local weapon = kind == 13 or kind == 14 or kind == 15 or kind == 17 or kind >= 21 and kind <= 23 or kind == 25 or kind == 26 or kind == 28
    if not item.worn and (q >= (least or 2) or body and q >= body and not weapon) then better, slot = M.upgrade(obs, item)
    elseif not item.worn and not least and q == 1 and M.fits(obs, wb.item(item.entry)) then
      better, slot = M.upgrade(obs, item, true)
    end
    if better then
      local at, tries = memory.tried[item.guid], memory.tries[item.guid] or 0
      if not at or obs.tick - at > 60 * 4 ^ math.min(tries, 6) or obs.tick < at then
        memory.tried[item.guid], memory.tries[item.guid] = obs.tick, tries + 1
        if slot then wb.equip(item.guid, slot) else wb.equip(item.guid) end
        return true
      end
    end
  end
  return false
end
M.gear_up = gear_up      -- (obs, least quality, least for what is no weapon): put on what was won

-- Group loot rolls. The harness hands each offer to on_roll; the vote waits
-- for the item's facts and is cast from whatever of ours runs each tick.
-- Need: a piece our class can wear that M.upgrade would put on. Otherwise
-- greed, or disenchant from an enchanter when the group allows it. An offer
-- nobody answers is a pass for the whole party.
local ARMOR = {              -- armor subclass -> class -> level from which it is worn
  [1] = { [1] = 1, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [7] = 1, [8] = 1, [9] = 1, [11] = 1 },   -- cloth
  [2] = { [1] = 1, [2] = 1, [3] = 1, [4] = 1, [7] = 1, [11] = 1 },                              -- leather
  [3] = { [1] = 1, [2] = 1, [3] = 40, [7] = 40 },                                               -- mail
  [4] = { [1] = 40, [2] = 40 },                                                                 -- plate
  [6] = { [1] = 1, [2] = 1, [7] = 1 },                                                          -- shield
}
-- What the class wears by choice: the heaviest it can. A warrior does not need cloth.
local function heaviest(obs)
  local best = 1
  for kind = 2, 4 do
    local from = ARMOR[kind][obs.class]
    if from and obs.level >= from then best = kind end
  end
  return best
end

-- Whether the class wears a piece of this kind, by its facts (wb.item): our
-- level, the class's heaviest armour, and only a weapon of a kind we already
-- hold, so a rogue's or hunter's weapon never gives way to one it cannot use.
function M.fits(obs, facts)
  if not facts or not facts.inventory_type then return false end
  if (facts.required_level or 0) > obs.level or (facts.inventory_type or 0) == 0 then return false end
  if not class_bit(facts, obs.class) then return false end
  if facts.class == 4 then
    local from = ARMOR[facts.subclass] and ARMOR[facts.subclass][obs.class]
    if facts.subclass == 0 then from = 1 end                           -- rings, necks, trinkets, cloaks
    if not from or obs.level < from then return false end
    local body = facts.inventory_type ~= 16 and facts.subclass >= 1 and facts.subclass <= 4
    if body and facts.subclass ~= heaviest(obs) then return false end
  elseif facts.class == 2 then
    -- A weapon of a kind we already hold: that we can use it is then certain.
    local same = false
    for _, other in ipairs(obs.items) do
      if other.worn then
        local held = wb.item(other.entry)
        if held and held.class == 2 and held.subclass == facts.subclass then same = true end
      end
    end
    if not same then return false end
  else
    return false
  end
  return true
end

local function wants(obs, entry)
  local facts = wb.item(entry)
  if not facts or not facts.inventory_type then return nil end        -- not described yet
  -- An epic that names nothing we use (a trinket's own spell): not for an empty place alone.
  if (facts.quality or 0) >= 4 and facts.stats and facts.classes and facts.classes % 2048 == 2047 and
     facts.class == 4 and (memory.job or JOB[obs.class]) and not worth(obs, entry) then return false end
  if not M.fits(obs, facts) then return false end
  return M.upgrade(obs, { entry = entry, inventory_type = facts.inventory_type, quality = facts.quality })
end

function M.offered(source, slot, item, mask)
  memory.rolls = memory.rolls or {}
  table.insert(memory.rolls, { source = source, slot = slot, item = item, mask = mask })
end

local function has_bit(mask, bit) return math.floor(mask / bit) % 2 == 1 end
-- The server's vote mask, as SMSG_LOOT_START_ROLL carries it: 7 is pass, need
-- and greed; 15 adds disenchant.
local NEED, GREED, DISENCHANT = 2, 4, 8

-- Enchanting (skill 333) with some points, or failing the skill list, the Disenchant spell.
local function enchanter()
  if wb.skills then
    for _, s in ipairs(wb.skills() or {}) do
      if s.id == 333 then return (s.value or 0) > 0 end
    end
  end
  for _, s in ipairs(wb.spellbook and wb.spellbook() or {}) do
    if s.id == 13262 or s.name == "Disenchant" then return true end
  end
  return false
end

function M.rolls(obs)
  local list = memory.rolls
  if not list or #list == 0 then return end
  for i = #list, 1, -1 do
    local roll = list[i]
    roll.at = roll.at or obs.tick
    local want = wants(obs, roll.item)
    -- Forty seconds without the item's facts: greed, not a pass by silence.
    if want == nil and (obs.tick - roll.at > 160 or obs.tick < roll.at) then want = false end
    if want ~= nil then
      local vote = "pass"
      if want and has_bit(roll.mask, NEED) then vote = "need"
      elseif has_bit(roll.mask, DISENCHANT) and enchanter() then vote = "disenchant"
      elseif has_bit(roll.mask, GREED) then vote = "greed" end
      wb.roll(roll.source, roll.slot, vote)
      wb.log(string.format("roll: %s on %s", vote, wb.item_name(roll.item) or tostring(roll.item)))
      table.remove(list, i)
    end
  end
end

if not on_roll then
  function on_roll(source, slot, item, mask) M.offered(source, slot, item, mask) end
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
  M.rolls(obs)
  if class.known(obs) then return class.support(obs) end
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

-- Outside the battle: true while a hunter with no pet is getting one, so the
-- policy holds off joining until it has.
function M.pet_errand(obs)
  if obs.dead or obs.ghost or not class.known(obs) or not class.pet_errand then return false end
  return class.pet_errand(obs)
end

-- Out of a fight. Returns true when it did something this tick.
function M.upkeep(obs)
  M.rolls(obs)
  if obs.dead or obs.ghost then return false end
  if water.hand(obs) then return true end   -- a trade of water under way
  if gear_up(obs) or talents.spend(obs) or talents.arm(obs) then return true end
  if class.known(obs) then return class.rest(obs) or water.keep(obs) end
  if not may_press(obs) then return false end
  return heal_self(obs) or buff_up(obs)
end

-- A number of this character's own, and an angle from it: the golden angle
-- spreads any group of characters evenly around a point.
local function own_angle(obs)
  return (tonumber(string.sub(obs.guid, -4), 16) or 0) * 2.39996
end

-- Where this character stands when told to wait near `place`: its own spot
-- within `radius` yards, so a group does not stand on one point.
function M.spot(obs, place, radius)
  local n = tonumber(string.sub(obs.guid, -4), 16) or 0
  local r = radius * math.sqrt((n * 7 % 10 + 1) / 10)
  local a = own_angle(obs)
  return { x = place.x + r * math.cos(a), y = place.y + r * math.sin(a), z = place.z }
end

-- Focus fire. Everyone on a side scores the enemies in reach the same way,
-- so they land on the same one without talking: most teammates already on
-- it, then most hurt, then nearest. The one we are already on gets a bonus,
-- so a target is not dropped for a marginally better one.
function M.pick(obs, is_enemy, range)
  M.rolls(obs)
  local on = {}
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.target and not unit.dead and not is_enemy(unit) then
      on[unit.target] = (on[unit.target] or 0) + 1
    end
  end
  local best, best_score
  for _, unit in ipairs(obs.units) do
    if not unit.dead and unit.health > 1 and unit.distance < range and is_enemy(unit) and
       not class.avoided(obs, unit.guid) then
      local hurt = 1 - unit.health / math.max(unit.max_health, 1)
      local score = math.min(on[unit.guid] or 0, 5) * 12 + hurt * 30 - unit.distance
      if unit.targeting_me then score = score + 8 end
      if unit.guid == memory.focus then score = score + 12 end
      if not best or score > best_score then best, best_score = unit, score end
    end
  end
  memory.focus = best and best.guid or nil
  return best
end

function M.fight(obs, enemy)
  M.rolls(obs)
  memory.goal = nil
  if class.fight(obs, enemy) then return end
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
  if closing and not obs.moving then
    wb.approach(enemy.guid, caster and reach - 4 or 2.5)
    memory.ring = nil
  elseif not caster and not closing and not obs.moving and not enemy.moving and memory.ring ~= enemy.guid then
    -- In reach of something standing still: step once to our own side of it,
    -- so the melee surround it instead of standing in one pile.
    memory.ring = enemy.guid
    local a = own_angle(obs)
    local out = 2.2 + (enemy.middle and math.max(0, enemy.middle - enemy.distance) or 0)      -- a big one (raid/raid.lua): at its hide
    local x, y = enemy.x + out * math.cos(a), enemy.y + out * math.sin(a)
    if (x - obs.x) ^ 2 + (y - obs.y) ^ 2 > 2.25 then wb.move_to(x, y, enemy.z) end
  end
  -- Turn only when it has got out of the arc in front of us.
  if not closing and not obs.moving and math.abs(enemy.bearing or 1) > 0.3 then wb.face_unit(enemy.guid) end
  if not may_press(obs) then return end
  if heal_self(obs) or (not obs.in_combat and buff_up(obs)) then return end
  if obs.tick % 3 == 0 and M.support(obs) then return end
  -- Cooldowns first, once the fight is joined.
  if caster and not closing or enemy.distance <= 8 then
    for _, s in ipairs(obs.bar) do
      local k = kind(s.spell)
      if usable(obs, s) and (k == "burst" and not has(obs.auras, s.spell) or k == "nova" and enemy.distance <= 6) then
        if stand_still(obs, s) then press(obs, s) end
        return
      end
    end
  end
  -- Talent abilities before the trained kit: they are the stronger buttons
  -- and have cooldowns, so the kit fills the gaps between them.
  local order = {}
  for _, s in ipairs(obs.bar) do if kind(s.spell) then order[#order + 1] = s end end
  for _, s in ipairs(obs.bar) do if not kind(s.spell) then order[#order + 1] = s end end
  -- Rage and energy are saved for a talent strike that is ready but not yet
  -- affordable: the cheap kit would otherwise spend them first, every time.
  local saving = false
  if obs.power_type == 1 or obs.power_type == 3 then
    for _, s in ipairs(order) do
      local cool = memory.cool and memory.cool[s.spell]
      if kind(s.spell) == "attack" and s.known and s.cooldown == 0 and s.cost > obs.power and
         not (cool and obs.tick < cool) then
        saving = true
      end
    end
  end
  for _, s in ipairs(order) do
    local k = kind(s.spell)
    local attack = not HEAL[s.spell] and not BUFF[s.spell] and k ~= "burst" and k ~= "nova" and (k or not saving)
    local dot = DOT[s.spell] or k == "dot"
    local in_range = enemy.distance <= math.max(s.range, 5) - 0.5
    if attack and in_range and usable(obs, s) and not (dot and dotted(obs, enemy, s.spell)) then
      if s.cast_time > 0 and closing then return end   -- keep running; cast on arrival
      if stand_still(obs, s) then
        press(obs, s, enemy.guid)
        if dot then
          memory.dots = memory.dots or {}
          memory.dots[s.spell] = { guid = enemy.guid, tick = obs.tick }
        end
      end
      return
    end
  end
end

return M
