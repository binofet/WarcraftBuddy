-- Spends talent points. First what an order says (ORDER, or one given by
-- word), where the class has one. Then, and for everyone else, one tree is
-- filled five points a row, so the deep talents are reached as early as the
-- level allows; whatever is left over goes into the next tree. A talent for a
-- kind of weapon or shield we do not wear is never taken. The harness only sends
-- the request and reports ranks: which talent to take is decided here.
--
--   local talents = include("talents")
--   talents.spend(obs)     -- out of a fight; true when it asked for a point
--   talents.role = "tank"  -- the tree for that part: for one who holds or heals in a dungeon
--   talents.arm(obs)       -- puts the abilities the talents taught on the bar
--   talents.input(text)    -- "talents sap" | "talents 201:2 221:3 ..." | "talents shape" | "talents usual" | "talents"
--
-- The server says nothing when it refuses a talent, so a request that
-- changes nothing three times running is left alone from then on.

-- Which tree first, by class id, in the order the game shows them.
local TREE = {
  [1] = { 1, 2, 3 },   -- warrior: Arms
  [2] = { 3, 2, 1 },   -- paladin: Retribution
  [3] = { 3, 2, 1 },   -- hunter: Survival
  [4] = { 2, 1, 3 },   -- rogue: Combat
  [5] = { 1, 2, 3 },   -- priest: Discipline
  [6] = { 3, 2, 1 },   -- death knight: Unholy
  [7] = { 1, 3, 2 },   -- shaman: Elemental
  [8] = { 3, 1, 2 },   -- mage: Frost
  [9] = { 1, 3, 2 },   -- warlock: Affliction
  [11] = { 1, 3, 2 },  -- druid: Balance
}
-- The same for one whose part is not damage; `talents.role` says so.
local PART = {
  tank = { [1] = { 3, 1, 2 }, [2] = { 2, 1, 3 }, [6] = { 1, 2, 3 }, [11] = { 2, 3, 1 } },
  healer = { [2] = { 1, 2, 3 }, [5] = { 2, 1, 3 }, [7] = { 3, 1, 2 }, [11] = { 3, 1, 2 } },
}
local WAIT_TICKS = 8

-- What the game's data cannot say: which of the talents that fit are worth most. An order names talents
-- and the rank each is taken to, by class and part ("damage" for whoever is neither tank nor healer).
-- Talents of a weapon stand side by side; only the one for what is worn is taken.
-- Rogue: the combat build of the leveling guide on Warcraft Tavern (warcrafttavern.com, "WotLK Classic
-- Rogue Leveling Guide", its calculator link read 27 Dec 2026): 51 points, Killing Spree at level 60.
-- The guide takes Hack and Slash for swords and axes; the other two weapon talents in its place are ours.
local COMBAT = {
  { 201, 2 }, { 221, 3 }, { 1827, 2 }, { 181, 5 }, { 221, 5 }, { 204, 1 },   -- Improved Sinister Strike, Dual Wield, Improved Slice and Dice, Precision, Endurance
  { 186, 3 }, { 1122, 2 }, { 223, 1 },                                       -- Lightning Reflexes, Aggression, Blade Flurry (level 30)
  { 242, 5 }, { 184, 5 }, { 182, 5 },                                        -- Hack and Slash, Mace Specialization, Close Quarters Combat
  { 1706, 2 }, { 1122, 4 }, { 205, 1 }, { 1705, 3 }, { 1703, 1 },            -- Blade Twisting, Adrenaline Rush (40), Vitality, Weapon Expertise
  { 1825, 5 }, { 1709, 1 }, { 2074, 2 }, { 1703, 2 }, { 2073, 1 },           -- Combat Potency, Surprise Attacks, Savage Combat, Unfair Advantage (54): 45 points
}
local DEEP = { { 2075, 5 }, { 2076, 1 }, { 2073, 2 } }                       -- Prey on the Weak, Killing Spree (60)
-- For one who saps: harder to notice, and Sap from farther off. Seven points: Killing Spree's 51 and
-- these are 58, level 67. So they come before Prey on the Weak: level 61 has both of the 45 and these.
local SAP = { { 241, 3 }, { 261, 2 }, { 262, 2 } }                           -- Master of Deception, Opportunity (opens the row), Dirty Tricks
local function chain(...)
  local out = {}
  for _, part in ipairs({ ... }) do for _, step in ipairs(part) do out[#out + 1] = step end end
  return out
end
local ORDER = {
  [4] = { damage = { usual = chain(COMBAT, DEEP), sap = chain(COMBAT, SAP, DEEP) } },
}

local M = {}
M.role = nil   -- "tank" or "healer"; anything else: damage

-- What we wear in our hands: a list of { class, subclass, slot }. nil while the server has not said what one of
-- them is, or while a fishing pole is in hand: then no point is spent yet.
local function hands(obs)
  local out = {}
  for _, item in ipairs(obs.held or rawget(wb, "items") and wb.items() or obs.items or {}) do
    if item.worn and item.slot >= 15 and item.slot <= 17 then
      local facts = wb.item(item.entry)
      if not facts or facts.class == 2 and facts.subclass == 20 then return nil end
      out[#out + 1] = { class = facts.class, subclass = facts.subclass, slot = item.slot }
    end
  end
  return out
end

-- Whether what a talent gives works with what we wear, by the game's own data: the kinds of weapon or armor its
-- spell names, as the server checks them (AzerothCore, Item::IsFitToSpellRequirements), and for one that only
-- helps the off hand (aura 122) a weapon there. With no weapon at all nothing is judged, nor for a warrior or
-- paladin who tanks and has no shield on just now: what is in hand then is not what they tank with.
local function fits(spell, worn, class)
  local s = wb.spell(spell)
  if not s or not s.item_class then return true end
  local off_only, armed, off, shield = false, false, false, false
  for i = 1, 3 do
    if s.effects[i] ~= 0 then
      if s.auras[i] ~= 122 then off_only = false break end
      off_only = true
    end
  end
  for _, h in ipairs(worn) do
    if h.class == 2 then armed = true end
    if h.class == 2 and h.slot == 16 then off = true end
    if h.class == 4 and h.subclass == 6 then shield = true end
  end
  if not armed or M.role == "tank" and (class == 1 or class == 2) and not shield then return true end
  if off_only and not off then return false end
  if s.item_class ~= 2 and s.item_class ~= 4 then return true end
  for _, h in ipairs(worn) do
    if h.class == s.item_class and math.floor(s.item_kinds / 2 ^ h.subclass) % 2 == 1 then return true end
  end
  return false
end

-- What was said by word, over a restart and a change of policy: read once from what this character keeps.
local word
local function said_order()
  if word == nil then
    local k = wb.kept and wb.kept()
    word = type(k) == "table" and k.talents or false
  end
  return word or nil
end
local function called()
  local said = said_order()
  return type(said) == "table" and #said .. " steps by word" or said or "usual"
end

-- The order in force: one given by word, else the class's own for our part.
local function order(class)
  local said = said_order()
  if type(said) == "table" then return said end
  if said == "shape" then return nil end
  local own = (ORDER[class] or {})[(M.role == "tank" or M.role == "healer") and M.role or "damage"]
  return own and (own[said or "usual"] or own.usual)
end

-- The first talent of the order that is not at its rank yet and can be taken now.
local function ordered(list, steps, banned)
  local by_id, spent = {}, {}
  for _, t in ipairs(list) do by_id[t.id] = t spent[t.tab] = (spent[t.tab] or 0) + t.rank end
  for _, step in ipairs(steps) do
    local t = by_id[step[1]]
    local need = t and by_id[t.requires]
    if t and t.rank < math.min(step[2], t.max_rank) and not banned[t.id] and t.row * 5 <= spent[t.tab] and
       (t.requires == 0 or need and need.rank >= t.requires_ranks) then return t end
  end
end

-- Sets the order and keeps it: a name of ORDER, a list of { talent, rank }, "shape" for the trees alone, or nil
-- for what stands above. Points already spent stay where they are.
function M.set(said)
  if said == "usual" then said = nil end
  if type(said) == "string" and said ~= "shape" then
    local known = false
    for _, parts in pairs(ORDER) do for _, named in pairs(parts) do known = known or named[said] ~= nil end end
    if not known then error("talents: no order is called " .. said, 0) end
  end
  word = said or false
  if wb.keep and wb.kept then
    local k = wb.kept() or {}      -- it replaces the whole table: read first, then written
    k.talents = said
    wb.keep(k)
  end
  memory.talent_told = nil
end

-- By word, while we play: the same as M.set, a list written as talent:rank. "talents" alone says which it is.
function M.input(text)
  local rest = type(text) == "string" and (text == "talents" and "" or string.match(text, "^talents%s+(.*)$"))
  if not rest then return false end
  if string.match(rest, "^%d") then
    local steps = {}
    for step in string.gmatch(rest, "%S+") do
      local id, rank = string.match(step, "^(%d+):(%d+)$")
      if not id then error("talents: " .. step .. " is not talent:rank", 0) end
      steps[#steps + 1] = { tonumber(id), tonumber(rank) }
    end
    M.set(steps)
  elseif rest ~= "" then M.set(rest) end
  wb.log("TALENTS order: " .. called())
  return true
end

local function choose(list, tab, banned)
  local spent, by_id, wanted = 0, {}, {}
  for _, t in ipairs(list) do
    by_id[t.id] = t
    if t.tab == tab then spent = spent + t.rank end
    if t.requires ~= 0 and not banned[t.id] then wanted[t.requires] = true end
  end
  local best, best_score
  for _, t in ipairs(list) do
    local need = by_id[t.requires]
    if t.tab == tab and t.rank < t.max_rank and t.row * 5 <= spent and not banned[t.id] and
       (t.requires == 0 or (need and need.rank >= t.requires_ranks)) then
      -- Deepest open row first; in a row, what unlocks another talent, then
      -- single-point talents (the tree's signature abilities), then by column.
      local score = t.row * 100 + (wanted[t.id] and 40 or 0) + (t.max_rank == 1 and 20 or 0) - t.col
      if t.rank > 0 then score = score + 10 end   -- finish what was started
      if not best or score > best_score then best, best_score = t, score end
    end
  end
  return best
end

-- With every point spent: one line in the log when the trees or the level are others than at the last line, for
-- whoever compares builds.
local function stands(obs)
  if memory.talent_told == obs.level then return false end
  local list = wb.talents and wb.talents()
  if not list or not list[1] then return false end
  local spent = { 0, 0, 0 }
  for _, t in ipairs(list) do spent[t.tab] = (spent[t.tab] or 0) + t.rank end
  memory.talent_told = obs.level
  wb.log(string.format("TALENTS level %s: %s, order %s", tostring(obs.level), table.concat(spent, "/"), called()))
  return false
end

function M.spend(obs)
  if not wb.talent_points or obs.in_combat or obs.dead or obs.ghost then return false end
  if memory.talent_at and obs.tick >= memory.talent_at and obs.tick - memory.talent_at < WAIT_TICKS then return false end
  local points = wb.talent_points()
  if points == 0 then return stands(obs) end
  local list = wb.talents()
  if not list then return false end
  -- A client that does not name the weapons a talent is for goes by the trees alone, as before: our orders
  -- name three weapon talents side by side; one written out by word is followed there too. While we do not know what we hold, no look counts as a try.
  local told, worn = list[1] and (wb.spell(list[1].spell) or {}).item_class, nil
  if told then
    worn = hands(obs)
    if not worn then memory.talent_at = obs.tick return false end
  end
  memory.talent_banned = memory.talent_banned or {}
  local last = memory.talent_last
  -- More points than a moment ago, by more than a level's: they were reset.
  if last and points > last.points + 1 then memory.talent_banned, memory.talent_last, last = {}, nil, nil end
  if last then
    if last.points == points then
      last.tries = last.tries + 1
      if last.tries >= 3 then memory.talent_banned[last.id] = true end
    end
  end
  local function take(t)
    if not last or last.id ~= t.id or last.points ~= points then
      memory.talent_last = { id = t.id, points = points, tries = 0 }
    end
    memory.talent_at, memory.talent_told = obs.tick, nil
    wb.learn_talent(t.id)
    return true
  end
  -- What we may not take: refused by the server, or of no use with what we wear.
  local banned = {}
  for id in pairs(memory.talent_banned) do banned[id] = true end
  if told then
    for _, t in ipairs(list) do
      if t.rank < t.max_rank and not fits(t.spell, worn, obs.class) then banned[t.id] = true end
    end
  end
  local steps = order(obs.class)
  local t = steps and (told or type(said_order()) == "table") and ordered(list, steps, banned)
  if t then return take(t) end
  for _, tab in ipairs((PART[M.role] or TREE)[obs.class] or TREE[obs.class] or { 1, 2, 3 }) do
    local t = choose(list, tab, banned)
    if t then return take(t) end
  end
  return false
end

-- Effects that hit, auras that only hold an enemy still, and targets that
-- need a place on the ground or a pet: read off the client's spell data.
local DAMAGE = { [2] = true, [3] = true, [17] = true, [31] = true, [58] = true, [121] = true }
local CONTROL = { [5] = true, [12] = true }     -- confuse, stun: wasted on a target everyone is hitting
local ENEMY = { [6] = true, [25] = true }
local SELF = { [0] = true, [1] = true, [15] = true, [22] = true }

-- What a talent's ability is for, or nil when this policy has no use for it
-- (passives, shapeshifts, summons, crowd control, spells for a friend).
local function classify(s)
  if s.passive then return nil end
  local enemy, self_only, damage, periodic = false, true, false, false
  for i = 1, 3 do
    local effect, aura, target = s.effects[i], s.auras[i], s.targets[i]
    if effect ~= 0 then
      if effect == 28 or aura == 36 or CONTROL[aura] then return nil end
      if ENEMY[target] then enemy = true end
      if not SELF[target] then self_only = false end
      if DAMAGE[effect] then damage = true end
      if aura == 3 then periodic = true end
    end
  end
  if enemy then
    if (periodic or not damage) and s.cooldown == 0 then return "dot" end
    return "attack"
  end
  if not self_only then return nil end
  if damage then return "nova" end
  if s.cooldown >= 20 then return "burst" end
  return nil      -- a free self buff: seals, armours and aspects are the trained kit's business
end

-- Puts every usable talent ability on the bar and tells combat.lua what it
-- is for. Cheap to repeat: the bar ignores a spell it already has.
function M.arm(obs)
  if not wb.watch or not wb.talents or obs.in_combat or obs.dead or obs.ghost then return false end
  if memory.armed_at and obs.tick >= memory.armed_at and obs.tick - memory.armed_at < 60 then return false end
  memory.armed_at = obs.tick
  local list = wb.talents()
  if not list then return false end
  memory.kinds = memory.kinds or {}
  for _, t in ipairs(list) do
    if t.current then
      local facts = wb.spell(t.current)
      local kind = facts and classify(facts)
      if kind and wb.watch(t.current) then memory.kinds[t.current] = kind end
    end
  end
  return false
end

return M
