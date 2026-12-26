-- A hunter's rounds, counted against what its own matches take. Says in the log
-- what each match took, and once a match when what is left would not last another.
--
--   local quiver = include("quiver")
--   quiver.tick(obs, own)   while a match is played
--   quiver.over(obs, own)   when it is decided
--   quiver.away(own)        when in no match
--
-- `own` is the match module's own table in `memory`; the count is kept in it.
--
-- No figure is written down here: one match's worth is the most this hunter has
-- used in a match, and until one is over, what it has used in this one. (Measured
-- from outside in Eye of the Storm, 26 Dec 2026, eight matches: 30 to 110.)
local M = {}

local HUNTER, RANGED_SLOT, AMMUNITION, GUN, BULLET = 3, 17, 6, 3, 3
local EVERY = 240   -- Ticks between counts, a minute: how often we look, not a limit.

-- Rounds in the bags that fit the weapon worn; nil without a bow or gun we know.
local function count(obs)
  local gun
  for _, item in ipairs(obs.items or {}) do
    if item.worn and item.slot == RANGED_SLOT then
      local facts = wb.item(item.entry)
      if facts then gun = facts.subclass == GUN end
    end
  end
  if gun == nil then return nil end
  local n = 0
  for _, item in ipairs(obs.items) do
    local facts = not item.worn and wb.item(item.entry)
    if facts and facts.class == AMMUNITION and (facts.subclass == BULLET) == gun and (facts.required_level or 0) <= obs.level then
      n = n + (item.count or 1)
    end
  end
  return n
end

local function state(own)
  if type(own.quiver) ~= "table" then own.quiver = {} end
  return own.quiver
end

-- Counts, adds what is gone since the last count to what this match took (rounds
-- brought in between take nothing away from it), and says when too few are left.
local function look(obs, own)
  local q, left = state(own), count(obs)
  if not left then return nil end
  if q.left and left < q.left then q.used = (q.used or 0) + q.left - left end
  q.left, q.at = left, obs.tick
  local worth = math.max(q.most or 0, q.used or 0)
  if (left == 0 or left < worth) and not q.told then
    q.told = true
    wb.log(string.format("rounds low: %d left, one match takes %s", left, worth > 0 and tostring(worth) or "an unknown number"))
  elseif q.told and left > 0 and left >= worth then
    q.told = nil   -- Somebody brought more.
  end
  return left
end

function M.tick(obs, own)
  if obs.class ~= HUNTER then return end
  local q = state(own)
  if q.at and obs.tick >= q.at and obs.tick - q.at < EVERY then return end
  look(obs, own)
end

function M.over(obs, own)
  if obs.class ~= HUNTER then return end
  local left, q = look(obs, own), state(own)
  if left then
    q.most = math.max(q.most or 0, q.used or 0)
    wb.log(string.format("rounds: this match took %d, %d left", q.used or 0, left))
  end
  q.used, q.left, q.at, q.told = nil, nil, nil, nil
end

function M.away(own)
  local q = own.quiver
  if type(q) == "table" and q.at then q.used, q.left, q.at, q.told = nil, nil, nil, nil end
end

return M
