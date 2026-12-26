-- A child whose numbers do not serve it takes them back, one after another
-- (world/kin.lua): from its own to those its parents gave it before the step
-- (genes.mix). So that a child born with hopeless numbers is not left to fail.
--
--   kin.step(obs, rec, hours)     -- once a minute (lineage.lua), only for a life with parents;
--                                    hours: seconds it has played out in the world. true: the record changed
--
-- When: it is behind the middle one of its race and class (kin_hours.lua, measured):
-- that one had reached the child's next level in the time the child has had. One
-- number is taken back for each level it is behind. Not only at a new level: who cannot
-- fight at all never reaches one. Above the levels in that table nobody is judged.
-- Which: the one farthest from what its parents gave.
--
-- What it was born with stays in rec.born_genes, and rec.record.returned says what was
-- taken back, when and why: from the first of these on, its life shows nothing
-- about the numbers it was born with. Its own children get what it plays by now.
local M = {}

local function table_for(obs)
  local all = include("kin_hours")
  return all[obs.race .. ":" .. obs.class] or all["0:" .. obs.class]
end

-- How many levels the middle one of its kind would be ahead by now.
local function behind(obs, hours)
  local kind, n = table_for(obs), 0
  if not kind then return 0 end
  local level = obs.level + 1
  while kind[level] and hours > kind[level] do n, level = n + 1, level + 1 end
  return n, kind[obs.level + 1]
end
M.behind = behind

-- The gene farthest from what the parents gave, of those that make a difference in play.
local function farthest(own, from)
  local genes = include("genes")
  local best, most
  local a, b = genes.play(own), genes.play(from)
  for _, g in ipairs(genes.GENES) do
    local name = g[1]
    if type(own[name]) == "number" and type(from[name]) == "number" and a[name] ~= b[name] then
      local far = genes.distance(g, own[name], from[name])
      if not best or far > most then best, most = name, far end
    end
  end
  return best
end

function M.step(obs, rec, hours)
  if type(rec) ~= "table" or type(rec.genes) ~= "table" or type(rec.from) ~= "table" or not hours then return false end
  local back = type(rec.record.returned) == "table" and rec.record.returned or {}
  local n, middle = behind(obs, hours)
  if n <= #back then return false end
  local name = farthest(rec.genes, rec.from)
  if not name then return false end                        -- It plays as its parents gave it already.
  if type(rec.born_genes) ~= "table" then
    rec.born_genes = {}
    for k, v in pairs(rec.genes) do rec.born_genes[k] = v end
  end
  local had, now = rec.genes[name], rec.from[name]
  local why = string.format("level %d after %.1f h, the middle one of its kind had level %d after %.1f h", obs.level, hours / 3600, obs.level + 1, middle / 3600)
  rec.genes[name] = now
  back[#back + 1] = { gene = name, had = had, now = now, level = obs.level, hours = hours / 3600, at = rec.record.age, why = why }
  rec.record.returned = back
  memory.genes = include("genes").play(rec.genes)
  -- Nerve is a running count that begins with the gene (quest.lua): it begins anew, since
  -- one too timid to fight would neither win any back nor reach another level.
  if name == "nerve" and type(memory.quest) == "table" then memory.quest.nerve, memory.quest.nerve_level = nil, nil end
  wb.log(string.format("kin: takes back %s, %.3g to %.3g as its parents gave it (number %d): %s", name, had, now, #back, why))
  return true
end

return M
