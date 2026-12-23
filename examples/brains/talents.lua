-- Spends talent points. One tree per class is filled five points a row, so
-- the deep talents are reached as early as the level allows; whatever is
-- left over goes into the next tree. The harness only sends the request and
-- reports ranks: which talent to take is decided here.
--
--   local talents = include("talents")
--   talents.spend(obs)     -- out of a fight; true when it asked for a point
--   talents.role = "tank"  -- the tree for that part: for one who holds or heals in a dungeon
--   talents.arm(obs)       -- puts the abilities the talents taught on the bar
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

local M = {}
M.role = nil   -- "tank" or "healer"; anything else: damage

local function choose(list, tab, banned)
  local spent, by_id, wanted = 0, {}, {}
  for _, t in ipairs(list) do
    by_id[t.id] = t
    if t.tab == tab then spent = spent + t.rank end
    if t.requires ~= 0 then wanted[t.requires] = true end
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

function M.spend(obs)
  if not wb.talent_points or obs.in_combat or obs.dead or obs.ghost then return false end
  if memory.talent_at and obs.tick >= memory.talent_at and obs.tick - memory.talent_at < WAIT_TICKS then return false end
  local points = wb.talent_points()
  if points == 0 then return false end
  local list = wb.talents()
  if not list then return false end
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
  for _, tab in ipairs((PART[M.role] or TREE)[obs.class] or TREE[obs.class] or { 1, 2, 3 }) do
    local t = choose(list, tab, memory.talent_banned)
    if t then
      if not last or last.id ~= t.id or last.points ~= points then
        memory.talent_last = { id = t.id, points = points, tries = 0 }
      end
      memory.talent_at = obs.tick
      wb.learn_talent(t.id)
      return true
    end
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
