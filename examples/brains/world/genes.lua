-- What one life hands to the next (world/genes.lua): the learned numbers, who
-- the parents are, and how their numbers mix. Pure functions: nothing here
-- reads the world, writes a file or changes what anybody does.
--
-- A gene stands for one number a module already uses. That module reads it as
--   (memory.genes and memory.genes.reach) or 3
-- so that a character without genes plays exactly as before. Today's
-- characters are generation 0: their genes are today's numbers, written down
-- for their heirs, and memory.genes stays empty for them.
--
--   local genes = include("genes")
--   genes.first(guid)                 -- generation 0: today's numbers
--   genes.parents(lives, heir)        -- two records, or nil and why; heir = { guid =, faction = }
--   genes.mix(a, b, guid)             -- the heir's genes from its parents' (either may lack some)
--   genes.place(guid)                 -- its own place in its generation's range of ages, 0 to 1
--
-- Every draw comes from the heir's guid, so a choice can be made again from it.
local M = {}

-- name, today's number, the range mixing never leaves, whole numbers only.
local GENES = {
  { "reach", 3, 1, 4, true },          -- quest.lua: levels over its own it pulls while unbeaten
  { "nerve", 0.90, 0.70, 1.10 },       -- quest.lua: the least nerve it begins a level with
  { "wary", 0.88, 0.80, 0.95 },        -- quest.lua: nerve kept after a lost fight
  { "danger", 90, 60, 140 },           -- quest.lua: yards of ground left alone where it died twice
  { "keep_off", 60, 40, 100 },         -- travel.lua: yards a route bends round such ground
  { "rest_hp", 0.80, 0.60, 0.90 },     -- errands.lua: health below which it rests
  { "rest_mana", 0.60, 0.40, 0.85 },   -- errands.lua: mana below which it rests
  { "courage", 1.4, 0.9, 2.0 },        -- pvp.lua: how much the odds may be against it
  { "bg", nil, 0.05, 0.80 },           -- days.lua: share of stretches in battlegrounds
  { "stretch", nil, 10, 60 },          -- days.lua: the longest questing stretch, minutes
  { "matches", nil, 1, 4, true },      -- days.lua: the most matches in one stretch
}
M.GENES = GENES

local LEAST_HOURS = 5                  -- played, before a life can be a parent
local POOL = 200                       -- the most recent lives considered
local LEAST_POOL = 6                   -- fewer than this: no parents yet
local ENTRANTS = 3
local NOISE, LEAP, LEAP_CHANCE = 0.05, 0.20, 0.05      -- of a gene's range

-- The n-th draw of a guid's own sequence, in [0, 1). days.lua's way, from
-- another beginning, so that a life's genes do not follow its temperament.
local function draw(guid, n)
  local s = tonumber(string.sub(guid or "0", -6), 16) or 0
  local x = (s % 2147483647 * 16807 + (n + 5000) * 48271 + 1) % 2147483647
  for _ = 1, 3 do x = x * 16807 % 2147483647 end
  return x / 2147483647
end

local function held(gene, v)
  if type(v) ~= "number" or v ~= v then return nil end
  v = math.max(gene[3], math.min(gene[4], v))
  return gene[5] and math.floor(v + 0.5) or v
end

-- Generation 0. Its days are its temperament's (days.lua), the rest is the same for all.
function M.first(guid)
  local days = include("days")
  local t = days.temperament and days.temperament(guid) or {}
  local own = { bg = t.bg, stretch = t.quest and t.quest[2], matches = t.matches and t.matches[2] }
  local out = {}
  for _, g in ipairs(GENES) do out[g[1]] = held(g, own[g[1]] or g[2]) end
  return out
end

function M.place(guid) return draw(guid, 0) end

local function hours(life) return (tonumber(life.record.played) or 0) / 3600 end

local function band(life)
  local r = life.record
  local level = ((tonumber(r.level_from) or 1) + (tonumber(r.level) or 1)) / 2
  return level < 20 and 1 or level < 40 and 2 or level < 60 and 3 or 4
end

-- What counts, how much, and how it is read from a record: per played hour.
local MEASURES = {
  { 1.0, function(r, h) return (r.xp_levels or 0) / h end },
  { 0.5, function(r, h) return (r.quests or 0) / h end },
  { 0.5, function(r, h) return (r.money or 0) / h end },
  { -1.0, function(r, h) local d = r.deaths or {} return ((d.creature or 0) + (d.player or 0)) / h end },
  { -0.5, function(r, h) return (r.idle or 0) / (h * 3600) end },
  { 0.25, function(r) local m = r.matches or {} return (m.played or 0) >= 3 and (m.won or 0) / m.played or nil end },
}

-- Each life's fitness: its place, 0 to 1, among those of its own levels in each
-- measure, weighed. Among its own levels, since a quick life at 5 gains levels
-- faster than any at 35.
function M.fitness(lives)
  local bands, fit = {}, {}
  for i, life in ipairs(lives) do
    local b = band(life)
    bands[b] = bands[b] or {}
    table.insert(bands[b], i)
    fit[i] = 0
  end
  for _, members in pairs(bands) do
    for _, m in ipairs(MEASURES) do
      local got = {}
      for _, i in ipairs(members) do
        local v = m[2](lives[i].record, hours(lives[i]))
        if v then got[#got + 1] = { i, v } end
      end
      for _, one in ipairs(got) do
        local below, same = 0, 0
        for _, other in ipairs(got) do
          if other[2] < one[2] then below = below + 1 elseif other[2] == one[2] then same = same + 1 end
        end
        fit[one[1]] = fit[one[1]] + m[1] * (#got > 1 and (below + (same - 1) / 2) / (#got - 1) or 0.5)
      end
    end
  end
  return fit
end

local function sound(life)
  return type(life) == "table" and life.population == "lifecycle" and type(life.life) == "table" and type(life.record) == "table" and
         type(life.life.guid) == "string"
end

-- Two parents of the heir's own side (what killed them are places, and an heir
-- of the other side would not go there): each the best of three drawn. One
-- stopped by hand (life.operator) is no parent.
function M.parents(lives, heir)
  local pool = {}
  for _, life in ipairs(lives) do
    if sound(life) and life.life.faction == heir.faction and life.life.guid ~= heir.guid and hours(life) >= LEAST_HOURS and not life.life.operator then
      pool[#pool + 1] = life
    end
  end
  table.sort(pool, function(a, b) return a.life.guid > b.life.guid end)      -- the latest born first, and the same order for all
  while #pool > POOL do table.remove(pool) end
  if #pool < LEAST_POOL then return nil, "only " .. #pool .. " lives to choose from" end
  local fit, n = M.fitness(pool), 0
  local function pick(without)
    local best
    local seen = {}
    for _ = 1, ENTRANTS do
      local i
      repeat
        n = n + 1
        i = 1 + math.floor(draw(heir.guid, 100 + n) * #pool)
      until i ~= without and not seen[i]
      seen[i] = true
      if not best or fit[i] > fit[best] then best = i end
    end
    return best
  end
  local a = pick(nil)
  local b = pick(a)
  return { pool[a], pool[b] }
end

function M.mix(a, b, guid)
  a, b = type(a) == "table" and a or {}, type(b) == "table" and b or {}
  local out = {}
  local first
  for i, g in ipairs(GENES) do
    local n = 1000 + i * 10
    local one, other = held(g, a[g[1]]), held(g, b[g[1]])
    local v
    if draw(guid, n) < 0.5 then v = one or other else v = other or one end
    if not v then
      first = first or M.first(guid)
      v = first[g[1]]
    end
    local size = draw(guid, n + 1) < LEAP_CHANCE and LEAP or NOISE
    local step = math.sqrt(-2 * math.log(1 - draw(guid, n + 2))) * math.cos(2 * math.pi * draw(guid, n + 3))
    out[g[1]] = held(g, v + step * size * (g[4] - g[3]))
  end
  return out
end

return M
