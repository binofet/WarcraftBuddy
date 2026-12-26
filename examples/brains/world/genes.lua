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
--   genes.child(lives, child)         -- a child's first kept file and a line to read, or nil and why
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
  { "rest_hp", 0.80, 0.60, 0.85 },     -- errands.lua: health below which it rests (one without food ends its rest at 0.85)
  { "rest_mana", 0.60, 0.40, 0.70 },   -- errands.lua: mana below which it rests (and at 0.70)
  { "courage", 1.4, 0.9, 2.0 },        -- pvp.lua: how much the odds may be against it
  { "bg", nil, 0.05, 0.80 },           -- days.lua: share of stretches in battlegrounds
  { "stretch", nil, 10, 60 },          -- days.lua: the longest questing stretch, minutes
  { "matches", nil, 1, 4, true },      -- days.lua: the most matches in one stretch
}
M.GENES = GENES

local LEAST_HOURS = 24                 -- on record, before a life can be a parent: time to show what it is
local POOL = 2000                      -- the most recent lives considered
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

-- Hours out in the world: without those in battlegrounds, where nobody quests and few
-- gain levels. Matches from before their time was counted: 20.7 minutes each, the
-- mean of 10,589 of the residents' (26 Dec).
local MATCH = 20.7
local function world_hours(life)
  local r, h = life.record, hours(life)
  local before = tonumber(r.field_before) or type(r.matches) == "table" and tonumber(r.matches.played) or 0
  return math.max(h / 10, h - ((tonumber(r.field_minutes) or 0) + before * MATCH) / 60)
end

local function band(life)
  local r = life.record
  local level = ((tonumber(r.level_from) or 1) + (tonumber(r.level) or 1)) / 2
  return level < 20 and 1 or level < 40 and 2 or level < 60 and 3 or 4
end

-- Deaths out in the world. One in a battleground costs nothing and is part of the
-- play there: counted, it marked whoever plays there most as doing badly.
local FIELDS = { [30] = true, [489] = true, [529] = true, [566] = true, [607] = true, [628] = true }
local function world_deaths(r)
  local d, there = r.deaths or {}, 0
  for cell, n in pairs(type(r.died_at) == "table" and r.died_at or {}) do
    if FIELDS[tonumber(string.match(cell, "^(%d+):")) or 0] then there = there + n end
  end
  return math.max(0, (d.creature or 0) + (d.player or 0) - there)
end

-- What counts, how much, and how it is read from a record: per hour out in the world.
local MEASURES = {
  { 1.0, function(r, h) return (r.xp_levels or 0) / h end, "levels" },
  { 0.5, function(r, h) return (r.quests or 0) / h end, "quests" },
  { 0.5, function(r, h) return (r.money or 0) / h end, "money" },
  { -1.0, function(r, h) return world_deaths(r) / h end, "deaths" },
  { -0.5, function(r, h) return (r.idle or 0) / (h * 3600) end, "idle" },
  { 0.25, function(r) local m = r.matches or {} return (m.played or 0) >= 3 and (m.won or 0) / m.played or nil end, "matches" },
}

-- Each life's fitness: its place, 0 to 1, among those of its own levels in each
-- measure, weighed. Among its own levels, since a quick life at 5 gains levels
-- faster than any at 35. Second: for each life, by measure, that place turned so
-- that 0 is worst and 1 best. Third: its band.
function M.fitness(lives)
  local bands, fit, parts, of = {}, {}, {}, {}
  for i, life in ipairs(lives) do
    local b = band(life)
    bands[b] = bands[b] or {}
    table.insert(bands[b], i)
    fit[i], parts[i], of[i] = 0, {}, b
  end
  for _, members in pairs(bands) do
    for _, m in ipairs(MEASURES) do
      local got = {}
      for _, i in ipairs(members) do
        local v = m[2](lives[i].record, world_hours(lives[i]))
        if v then got[#got + 1] = { i, v } end
      end
      for _, one in ipairs(got) do
        local below, same = 0, 0
        for _, other in ipairs(got) do
          if other[2] < one[2] then below = below + 1 elseif other[2] == one[2] then same = same + 1 end
        end
        local at = #got > 1 and (below + (same - 1) / 2) / (#got - 1) or 0.5
        fit[one[1]] = fit[one[1]] + m[1] * at
        parts[one[1]][m[3]] = m[1] < 0 and 1 - at or at
      end
    end
  end
  return fit, parts, of
end

local function sound(life)
  return type(life) == "table" and life.population == "lifecycle" and type(life.life) == "table" and type(life.record) == "table" and
         type(life.life.guid) == "string"
end

M.sound, M.hours, M.world_hours, M.LEAST_HOURS = sound, hours, world_hours, LEAST_HOURS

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

local function who(life) return life.life.name or life.life.guid end

-- A child of two of these lives, most of them still alive. child = { guid =, name =,
-- faction =, at = unix seconds }. Returns what its kept file holds before its first
-- login, and one line for people. Without two parents: nil and why, and no child.
-- Its genes are in it, so its brain needs no other life's file.
function M.child(lives, child)
  if type(child.guid) ~= "string" or not child.faction then return nil, "a child needs its guid and its side" end
  local two, why = M.parents(lives, child)
  if not two then return nil, why end
  local a, b = two[1], two[2]
  local born = {
    guid = child.guid, at = child.at,
    generation = math.max(tonumber(a.life.generation) or 0, tonumber(b.life.generation) or 0) + 1,
    lineage = a.life.lineage or a.life.guid,
    parents = { { guid = a.life.guid, name = a.life.name }, { guid = b.life.guid, name = b.life.name } },
    genes = M.mix(a.genes, b.genes, child.guid),
  }
  return { born = born }, string.format("%s, generation %d, born to %s and %s", child.name or child.guid, born.generation, who(a), who(b))
end

return M
