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
--   genes.mix(a, b, guid, steps)      -- the heir's genes from its parents' (either may lack some), and what they gave before its own step
--   genes.child(lives, child)         -- a child's first kept file and a line to read, or nil and why
--   genes.play(own)                   -- the same genes as the modules read them: whole where they count things
--   genes.place(guid)                 -- its own place in its generation's range of ages, 0 to 1
--
-- Every draw comes from the heir's guid, so a choice can be made again from it.
--
-- No gene has a range (the owner's rule on numbers, AGENTS.md): none was ever
-- measured. A step is a factor, so a distance or a count stays above nothing, and a
-- share moves by its odds, so it stays between none and all. Nothing else is refused.
local M = {}

-- name, today's number, what kind it is, whole when played. Today's numbers are where
-- we begin, not what is best: most were set by hand in the modules named.
local GENES = {
  { "reach", 3, "size", true },        -- quest.lua: levels over its own it pulls while unbeaten
  { "nerve", 0.90, "size" },           -- quest.lua: the least nerve it begins a level with
  { "wary", 0.88, "share" },           -- quest.lua: nerve kept after a lost fight
  { "danger", 90, "size" },            -- quest.lua: yards of ground left alone where it died twice
  { "keep_off", 60, "size" },          -- travel.lua: yards a route bends round such ground
  { "rest_hp", 0.80, "share" },        -- errands.lua: health below which it rests
  { "rest_mana", 0.60, "share" },      -- errands.lua: mana below which it rests
  { "courage", 1.4, "size" },          -- pvp.lua: how much the odds may be against it
  { "bg", nil, "share" },              -- days.lua: share of stretches in battlegrounds
  { "stretch", nil, "size" },          -- days.lua: the longest questing stretch, minutes
  { "matches", nil, "size", true },    -- days.lua: the most matches in one stretch
}
M.GENES = GENES

-- How far a child stands from its parents. The size of its steps is a gene of its own
-- ("step"), handed down and itself varied, so that it is learned. Only what the first
-- children begin with is chosen, and that is a guess, not measured: "small" is about what
-- was used on 26 Dec (5% of ranges that were guesses too), "strong" ten times that. Strong
-- unless told otherwise: the owner wants the first children to play differently (26 Dec).
local STEPS = { small = 0.05, strong = 0.5 }
M.STEPS = STEPS
-- How fast the step itself varies: one over the root of the number of genes, the usual
-- rule of evolution strategies (Schwefel). Derived for simple problems, not measured here.
local LEARN = 1 / math.sqrt(#GENES)

-- The n-th draw of a guid's own sequence, in [0, 1). Cubing modulo this prime gives every
-- number another one, and is no straight line: with days.lua's way, any two draws of
-- one guid stood the same distance apart for every guid, so all genes of a child moved
-- as one and nobody could have told their effects apart (found 26 Dec, before the second child).
local PRIME = 67108859                 -- the largest below 2^26, so that every product here is exact
local function draw(guid, n)
  local x = tonumber(string.sub(guid or "0", -6), 16) or 0
  for round = 1, 4 do
    x = (x + n * 48271 + round * 16807) % PRIME
    x = x * x % PRIME * x % PRIME
  end
  return x / PRIME
end

-- A number a gene can stand for, else nil: a share is more than none and less than all.
local function held(gene, v)
  if type(v) ~= "number" or v ~= v or v <= 0 or v == math.huge or (gene[3] == "share" and v >= 1) then return nil end
  return v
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

-- As the modules read them. The genes themselves are not rounded: small steps on a
-- whole number would be lost before they could add up. A stretch has one match at least.
function M.play(own)
  local out = {}
  for k, v in pairs(own) do out[k] = v end
  for _, g in ipairs(GENES) do
    if g[4] and type(out[g[1]]) == "number" then out[g[1]] = math.floor(out[g[1]] + 0.5) end
  end
  if out.matches then out.matches = math.max(1, out.matches) end
  return out
end

-- One number a guid, as it was before draw() was mended: ends foretold until now stay.
function M.place(guid)
  local s = tonumber(string.sub(guid or "0", -6), 16) or 0
  local x = (s % 2147483647 * 16807 + 5000 * 48271 + 1) % 2147483647
  for _ = 1, 3 do x = x * 16807 % 2147483647 end
  return x / 2147483647
end

local function hours(life) return (tonumber(life.record.played) or 0) / 3600 end

-- Hours out in the world: without those in battlegrounds, where nobody quests and few
-- gain levels. Matches from before their time was counted: 20.7 minutes each, the
-- mean of 10,589 of the residents' (26 Dec).
local MATCH = 20.7
local function world_hours(life)
  local r, h = life.record, hours(life)
  local before = tonumber(r.field_before) or type(r.matches) == "table" and tonumber(r.matches.played) or 0
  return h - ((tonumber(r.field_minutes) or 0) + before * MATCH) / 60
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

-- What `dev/lives.sh worst` looks at, per hour out in the world, and whether more is better.
-- To find our own faults by, and nothing else: among 998 newcomers of about 60 hours each
-- (26 Dec), how one of a race and class did in its first hours said nothing about
-- how it did after (rank correlation -0.36 to 0.02). So no life is chosen or ended by it.
local MEASURES = {
  { "levels", true, function(r, h) return (r.xp_levels or 0) / h end },
  { "quests", true, function(r, h) return (r.quests or 0) / h end },
  { "money", true, function(r, h) return (r.money or 0) / h end },
  { "deaths", false, function(r, h) return world_deaths(r) / h end },
  { "idle", false, function(r, h) return (r.idle or 0) / (h * 3600) end },
}

-- For each life by measure its place among those of its own level now, 0 the worst and
-- 1 the best, and the mean of them. A life alone at its level, or with no hour in the
-- world on record, has none.
function M.places(lives)
  local levels, mean, parts = {}, {}, {}
  for i, life in ipairs(lives) do
    local l = tonumber(life.record.level) or 1
    levels[l] = levels[l] or {}
    if world_hours(life) > 0 then table.insert(levels[l], i) end
    parts[i] = {}
  end
  for _, members in pairs(levels) do
    if #members > 1 then
      for _, m in ipairs(MEASURES) do
        local got = {}
        for _, i in ipairs(members) do got[i] = m[3](lives[i].record, world_hours(lives[i])) end
        for _, i in ipairs(members) do
          local below, same = 0, 0
          for _, o in ipairs(members) do
            if got[o] < got[i] then below = below + 1 elseif got[o] == got[i] then same = same + 1 end
          end
          local at = (below + (same - 1) / 2) / (#members - 1)
          parts[i][m[1]] = m[2] and at or 1 - at
          mean[i] = (mean[i] or 0) + parts[i][m[1]] / #MEASURES
        end
      end
    end
  end
  return mean, parts
end

local function sound(life)
  return type(life) == "table" and life.population == "lifecycle" and type(life.life) == "table" and type(life.record) == "table" and
         type(life.life.guid) == "string"
end

M.sound, M.hours, M.world_hours = sound, hours, world_hours

-- Two parents of the heir's own side (what killed them are places, and an heir
-- of the other side would not go there), drawn by chance alone: nothing we count
-- foretells yet who does well (MEASURES). One stopped by hand (life.operator) is no parent.
function M.parents(lives, heir)
  local pool = {}
  for _, life in ipairs(lives) do
    if sound(life) and life.life.faction == heir.faction and life.life.guid ~= heir.guid and not life.life.operator then pool[#pool + 1] = life end
  end
  if #pool < 2 then return nil, "only " .. #pool .. " to be born to" end
  table.sort(pool, function(a, b) return a.life.guid > b.life.guid end)      -- the same order for all
  local a = 1 + math.floor(draw(heir.guid, 101) * #pool)
  local b = 1 + math.floor(draw(heir.guid, 102) * (#pool - 1))
  if b >= a then b = b + 1 end
  return { pool[a], pool[b] }
end

-- How far two numbers of one gene are apart, in the measure its steps are taken in.
function M.distance(gene, v, w)
  if gene[3] == "share" then return math.abs(math.log(v / (1 - v)) - math.log(w / (1 - w))) end
  return math.abs(math.log(v / w))
end

-- One step from v, as long as `by`: a size by a factor, a share by a factor on its odds.
local function moved(gene, v, by)
  if gene[3] ~= "share" then return held(gene, v * math.exp(by)) or v end
  local odds = v / (1 - v) * math.exp(by)
  return held(gene, odds / (1 + odds)) or v
end

-- steps: "small" or "strong", for parents that have no step of their own to hand on.
function M.mix(a, b, guid, steps)
  a, b = type(a) == "table" and a or {}, type(b) == "table" and b or {}
  local function normal(n) return math.sqrt(-2 * math.log(1 - draw(guid, n))) * math.cos(2 * math.pi * draw(guid, n + 1)) end
  local function either(gene, n)
    local one, other = held(gene, a[gene[1]]), held(gene, b[gene[1]])
    if draw(guid, n) < 0.5 then return one or other end
    return other or one
  end
  local own = { "step", nil, "size" }
  local step = either(own, 900)
  step = step and moved(own, step, LEARN * normal(901)) or STEPS[steps or "strong"]
  local out, from, first = { step = step }, {}, nil
  for i, g in ipairs(GENES) do
    local n = 1000 + i * 10
    local v = either(g, n)
    if not v then
      first = first or M.first(guid)
      v = first[g[1]]
    end
    from[g[1]] = v
    out[g[1]] = moved(g, v, step * normal(n + 1))
  end
  return out, from
end

local function who(life) return life.life.name or life.life.guid end

-- A child of two of these lives, most of them still alive. child = { guid =, name =,
-- faction =, at = unix seconds, steps = "small" or "strong" }. Returns what its kept file holds before its first
-- login, and one line for people. Without two parents: nil and why, and no child.
-- Its genes are in it, so its brain needs no other life's file.
function M.child(lives, child)
  if type(child.guid) ~= "string" or not child.faction then return nil, "a child needs its guid and its side" end
  if not STEPS[child.steps or "strong"] then return nil, "steps are small or strong, not " .. tostring(child.steps) end
  local two, why = M.parents(lives, child)
  if not two then return nil, why end
  local a, b = two[1], two[2]
  local born = {
    guid = child.guid, at = child.at,
    generation = math.max(tonumber(a.life.generation) or 0, tonumber(b.life.generation) or 0) + 1,
    lineage = a.life.lineage or a.life.guid,
    parents = { { guid = a.life.guid, name = a.life.name }, { guid = b.life.guid, name = b.life.name } },
  }
  born.genes, born.from = M.mix(a.genes, b.genes, child.guid, child.steps)      -- from: what it falls back on (kin.lua)
  return { born = born }, string.format("%s, generation %d, born to %s and %s", child.name or child.guid, born.generation, who(a), who(b))
end

return M
