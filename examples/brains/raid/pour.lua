-- One prayer for a whole group: when most of the raid is hurt at once, five are mended in the time of one.
--
--   pour.run(obs, act)   a priest whose tank needs nothing; true when it began one
--
-- act: priests = names in order, me, guid(name), known(name), press(obs, name, guid)
-- Two tries at Chromaggus were lost to what strikes all forty (Corrosive Acid, 4,650 on each in fifteen seconds, and
-- Incinerate, 2,600, each once a minute): 2% and 20% left. In 105 seconds of the second our four priests pressed
-- Greater Heal 48 times and this never (30 Dec 23:46 to 23:48).
local allies = include("raid/allies")
local M = {}
local PRAYER, GREATER = "Prayer of Healing", "Greater Heal"
local FIVE, ONE = 997, 1966      -- their least, best ranks (Spell.dbc, 25316 and 25314)
local COST = 48 / 32             -- and their price in mana, one against the other (the same)
local REACH = 30                 -- yards about the one it is laid on (the same, radius 10)

-- What a heal of so much gives to each of these.
local function gain(list, about, much)
  local sum = 0
  for _, m in ipairs(list) do
    if (m.x - about.x) ^ 2 + (m.y - about.y) ^ 2 < REACH ^ 2 then sum = sum + math.min(m.missing, much) end
  end
  return sum
end

function M.run(obs, act)
  if obs.class ~= 5 or obs.dead or obs.ghost or not act.known(PRAYER) then return false end
  local r = rawget(wb, "roster") and wb.roster()
  if not r or not r.raid then return false end
  local of = {}
  for _, m in ipairs(r.members or {}) do of[m.guid] = m.subgroup end
  of[obs.guid] = r.subgroup
  local groups, worst = {}, 0
  local function one(guid, x, y, health, max)
    local g = of[guid]
    if not g or not x or max <= 1 then return end
    groups[g] = groups[g] or { n = g, list = {} }
    local list = groups[g].list
    list[#list + 1] = { guid = guid, x = x, y = y, missing = max - health }
    worst = math.max(worst, max - health)
  end
  one(obs.guid, obs.x, obs.y, obs.health, obs.max_health)
  for _, u in ipairs(allies.list(obs, 38)) do if not u.dead then one(u.guid, u.x, u.y, u.health or 0, u.max_health or 0) end end
  local single = math.min(worst, ONE)
  local best = {}
  for _, g in pairs(groups) do
    for _, m in ipairs(g.list) do
      local much = gain(g.list, m, FIVE)
      if not g.much or much > g.much or much == g.much and m.guid < g.at then g.much, g.at = much, m.guid end
    end
    -- Nor before a whole prayer fits into them: after one tick of his fire, 330 on each, it was already worth more than a heal
    -- for one, 46 in 100 of what it mended was wanted, and all eight healers were dry after eighty seconds (2 Jan 2027, 03:02:21).
    -- `brim`: a blow on all of us is due, and everybody is to be full for it.
    local short = 0
    for _, m in ipairs(g.list) do short = short + m.missing end
    if g.much > single * COST and (act.brim or short >= FIVE * #g.list) then best[#best + 1] = g end
  end
  if #best == 0 then return false end
  table.sort(best, function(a, b) if a.much ~= b.much then return a.much > b.much end return a.n < b.n end)
  -- Each living priest another group.
  local rank = 0
  for _, name in ipairs(act.priests) do
    if name == act.me then break end
    local u = act.guid(name) and allies.find(obs, act.guid(name))
    if u and u.class == 5 and not u.dead and not u.ghost then rank = rank + 1 end
  end
  if rank >= #best and not act.brim then return false end      -- two on one group: the second mends nobody
  local g = best[rank % #best + 1]
  return act.press(obs, PRAYER, g.at) and true or false
end

-- A shaman who does damage, while his lightning is the wrong school: a heal that goes on to two more of us.
-- true when it began one.
local CHAIN, LINK, JUMP = "Chain Heal", 551, 12.5      -- its least (Spell.dbc, 10623); yards it leaps (the game's own help)
function M.chain(obs, act)
  if obs.class ~= 7 or obs.dead or obs.ghost or not act.known(CHAIN) then return false end
  local hurt = {}
  for _, u in ipairs(allies.list(obs, 38)) do
    local miss = (u.max_health or 0) - (u.health or 0)
    if not u.dead and u.x and (u.max_health or 0) > 1 and miss >= LINK then hurt[#hurt + 1] = { guid = u.guid, x = u.x, y = u.y, miss = miss } end
  end
  table.sort(hurt, function(a, b) if a.miss ~= b.miss then return a.miss > b.miss end return a.guid < b.guid end)
  for _, h in ipairs(hurt) do
    local n = 0
    for _, o in ipairs(hurt) do if (o.x - h.x) ^ 2 + (o.y - h.y) ^ 2 <= JUMP ^ 2 then n = n + 1 end end
    if n >= 3 then return act.press(obs, CHAIN, h.guid) and true or false end
  end
  return false
end

return M
