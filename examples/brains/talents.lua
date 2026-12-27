-- Spends talent points. First what the build says (BUILD, or one given by
-- word), where there is one. Then, and for everyone else, one tree is
-- filled five points a row, so the deep talents are reached as early as the
-- level allows; whatever is left over goes into the next tree. A talent for a
-- kind of weapon or shield we do not wear is never taken. The harness only sends
-- the request and reports ranks: which talent to take is decided here.
--
--   local talents = include("talents")
--   talents.spend(obs)     -- out of a fight; true when it asked for a point
--   talents.role = "tank"  -- the tree for that part: for one who holds or heals in a dungeon
--   talents.arm(obs)       -- puts the abilities the talents taught on the bar
--   talents.input(text)    -- "talents five" | "talents 201:2 221:3 ..." | "talents shape" | "talents usual" | "talents"
--   talents.set(build, why, cost)  -- the same from a policy; kept over a restart
--   talents.build(class), talents.names(class), talents.line(obs)  -- which it is, which there are, what stands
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

-- What the game's data cannot say: which of the talents that fit are worth most. A build says it: talents in
-- the order they are taken, each with the rank it is taken to (Talent.dbc's id:rank). It is the first value of
-- something to be tried and measured, not the last word. By class and part ("damage" for whoever is neither
-- tank nor healer); `first` is the one taken when nothing was said. What a build does not name, or cannot take
-- yet, is passed over, so its order need not count rows; points left over go by the trees above.
-- Talents of a weapon stand side by side: only the one for what is worn is taken (fits).
--
-- The guides are Warcraft Tavern's for WotLK Classic (warcrafttavern.com), read 27 Dec 2026 out of the calculator
-- links on them; every one spends its points without breaking a rule of Talent.dbc.
local DAGGERS = "201:2 221:3 1827:2 181:5 221:5 " ..      -- Improved Sinister Strike, Dual Wield, Improved Slice and Dice, Precision
  "182:1 186:3 1122:2 223:1 182:5 242:5 184:5 " ..        -- Lightning Reflexes, Aggression, Blade Flurry; Close Quarters Combat, Hack and Slash, Mace Specialization
  "1706:2 1122:5 205:1 1705:3 1703:1 " ..                 -- Blade Twisting, Adrenaline Rush, Vitality, Weapon Expertise
  "1825:5 1709:1 2074:2 1703:2 "                          -- Combat Potency, Surprise Attacks, Savage Combat
local TOP = "2075:5 2076:1 2073:2 204:1 "                 -- Prey on the Weak, Killing Spree; Unfair Advantage, Endurance for the points that open rows
local BUILD = {
  [4] = { damage = { first = "raid",
    -- The combat order of the rogue leveling guide, its one point of Endurance in Aggression instead: Killing
    -- Spree with the 51st point, level 60. The guide's weapon talent is Hack and Slash; the other two are ours.
    raid = DAGGERS .. TOP,
    -- For one who saps: Master of Deception, Opportunity (opens the row), Dirty Tricks. Seven points, ours: with
    -- 51 for Killing Spree that is level 67. At 60 and 61 they cost all of Prey on the Weak and Killing Spree.
    five = DAGGERS .. "2073:1 241:3 261:2 262:2 " .. TOP,
  } },
  [1] = { tank = { first = "guide",
    -- "Raid" in the comments of the protection warrior talent guide (Agarash).
    guide = "141:3 1601:5 144:3 147:2 1654:2 153:1 140:5 152:1 149:2 150:2 702:5 148:1 1652:2 138:1 1653:3 138:3 1666:1 2236:1 1893:3 1871:3 2246:2 1872:1 " ..
      "130:5 126:2 124:3 662:2 121:3 2250:3 138:5",
    -- The same without what lands no blow softer: Improved Thunder Clap, Gag Order and Damage Shield give way to
    -- Anticipation and Improved Spell Reflection. Ours.
    hard = "1601:5 138:5 153:1 1654:2 140:5 147:2 152:1 150:2 144:2 702:5 148:1 1652:2 1653:3 1666:1 2236:1 1893:3 2247:2 1871:3 1872:1 144:3 141:3 130:5",
  } },
  [2] = { tank = { first = "guide",
    -- "Raid" in the comments of the protection paladin talent guide (Agarash).
    guide = "2185:5 1629:5 1423:5 1501:3 2280:1 2281:2 1422:3 1431:1 1750:2 1429:3 1430:1 1751:3 2282:1 1753:3 1421:2 1754:1 2195:3 2194:2 2204:3 1421:3 2196:1 " ..
      "1403:5 1631:2 1464:3 1481:1 1633:2 1634:2 1755:3",
  } },
  [11] = { tank = { first = "bear",
    -- Ours. The guides' feral builds serve cat and bear at once and take Thick Hide at the very end or not at all.
    -- First what a bear lives by (Thick Hide, Survival of the Fittest, Natural Reaction, Protector of the Pack),
    -- then what it strikes with.
    bear = "796:5 794:3 799:3 1162:1 798:3 803:3 801:2 805:2 807:2 804:1 1794:3 2242:3 808:5 809:1 1798:2 2241:3 1796:1 1920:3 1793:1 1921:3 1927:1 1793:3 1918:5",
  } },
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

-- A build written out, "201:2 221:3", as a list of { talent, rank }; and what in it was not to be read.
local function read(text)
  local steps, odd = {}, {}
  for word in string.gmatch(text, "%S+") do
    local id, rank = string.match(word, "^(%d+):(%d+)$")
    if id then steps[#steps + 1] = { tonumber(id), tonumber(rank) } else odd[#odd + 1] = word end
  end
  return steps, odd
end

local function part() return (M.role == "tank" or M.role == "healer") and M.role or "damage" end

-- What this character was given, over a restart and a change of policy: { build, why, cost }, read once from
-- what it keeps. `build`: a name, one written out, "shape" for the trees alone, or nil for the first of its kind.
local given
local function mine()
  if given == nil then
    local k = wb.kept and wb.kept()
    given = type(k) == "table" and type(k.talents) == "table" and k.talents or {}
  end
  return given
end

-- The build in force: its name, and its steps (nil: the trees alone).
local read_for, read_steps
function M.build(class)
  local own, said = (BUILD[class] or {})[part()], mine().build
  if type(said) ~= "string" then said = nil end
  local name, text = said, said
  if not said or not string.match(said, "^%d+:%d") then
    if said ~= "shape" and not (own and own[said or ""] and said ~= "first") then name = own and own.first or "shape" end
    text = own and own[name]
  else name = "written" end
  if not text or name == "shape" then return "shape" end
  if read_for ~= text then read_for, read_steps = text, (read(text)) end
  return name, read_steps
end

-- The names a class and part has to choose from, "shape" with them, for whoever hands builds out.
function M.names(class)
  local out = { "shape" }
  for name in pairs((BUILD[class] or {})[part()] or {}) do if name ~= "first" then out[#out + 1] = name end end
  table.sort(out)
  return out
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

-- Gives this character a build and keeps it: a name, one written out ("201:2 221:3"), "shape", or nil for the first of
-- its kind. `why` and `cost` (copper) go into the log and are kept beside it. Points already spent stay.
-- Nothing is refused: a name its class does not have leaves it with the first until it does.
function M.set(build, why, cost)
  given = { build = build, why = why, cost = cost }
  if wb.keep and wb.kept then
    local k = wb.kept() or {}      -- it replaces the whole table: read first, then written
    k.talents = given
    wb.keep(k)
  end
  memory.talent_told = nil
end

-- What stands, in one line for the log: "level 61: 0/45/7, build five, given: by word; holds 201:2 221:5 ...".
-- `short` without what is held.
function M.line(obs, short)
  local list = wb.talents and wb.talents()
  if not list or not list[1] then return nil end
  local spent, holds = { 0, 0, 0 }, {}
  for _, t in ipairs(list) do
    spent[t.tab] = (spent[t.tab] or 0) + t.rank
    if t.rank > 0 then holds[#holds + 1] = t.id .. ":" .. t.rank end
  end
  local g = mine()
  return string.format("level %s: %s, build %s, given: %s", tostring(obs.level), table.concat(spent, "/"), (M.build(obs.class)), g.why or "nothing said") ..
    (g.cost and string.format(", cost %d copper", g.cost) or "") .. (short and "" or "; holds " .. table.concat(holds, " "))
end

-- By word, while we play: "talents five", "talents 201:2 221:3 ...", "talents shape", "talents usual" (the first of its
-- kind). "talents" alone says what stands.
function M.input(text)
  local rest = type(text) == "string" and (text == "talents" and "" or string.match(text, "^talents%s+(.*)$"))
  if not rest then return false end
  if rest ~= "" then
    if string.match(rest, "^%d") then
      local _, odd = read(rest)
      if odd[1] then wb.log("TALENTS not read: " .. table.concat(odd, " ")) end
    end
    M.set(rest ~= "usual" and rest or nil, "by word")
  end
  wb.log("TALENTS given: " .. (mine().build or "nothing, so the first of its kind"))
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

-- With every point spent: one line in the log at each change of the trees, the level or the build, for whoever
-- lays figures beside builds.
local function stands(obs)
  if memory.talent_told == obs.level then return false end
  local line = M.line(obs)
  if line then memory.talent_told = obs.level wb.log("TALENTS " .. line) end
  return false
end

function M.spend(obs)
  if not wb.talent_points or obs.in_combat or obs.dead or obs.ghost then return false end
  local points = wb.talent_points()
  -- Fewer points than when we asked: the last one was taken, and the next is asked for at once. Fifty after an
  -- unlearning are then spent as fast as the server answers, not one in two seconds.
  local asked = memory.talent_last
  if memory.talent_at and obs.tick >= memory.talent_at and obs.tick - memory.talent_at < WAIT_TICKS and
     not (asked and points < asked.points and memory.talent_idle ~= points) then return false end
  if points == 0 then return stands(obs) end
  local list = wb.talents()
  if not list then return false end
  -- A client that does not name the weapons a talent is for goes by the trees alone where a build
  -- names weapon talents side by side (the rogue's); one written out by word is followed there too. While we do not know what we hold, no look counts as a try.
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
    memory.talent_at, memory.talent_told, memory.talent_idle = obs.tick, nil, nil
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
  local name, steps = M.build(obs.class)
  local t = steps and (told or name == "written" or obs.class ~= 4) and ordered(list, steps, banned)
  if t then return take(t) end
  for _, tab in ipairs((PART[M.role] or TREE)[obs.class] or TREE[obs.class] or { 1, 2, 3 }) do
    local t = choose(list, tab, banned)
    if t then return take(t) end
  end
  memory.talent_at, memory.talent_idle = obs.tick, points      -- nothing to be had for these: not looked through again every tick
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
