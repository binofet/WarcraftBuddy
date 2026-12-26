-- When a life would end (world/ending.lua). A DRY RUN: it works out the hour and
-- writes in the log what would happen. It ends nothing. There is no code here
-- that says farewell, logs out, deletes or creates a character, and no switch
-- for it: that is the owner's to decide, by name.
--
-- The owner's rule (26 Dec): no fixed ages. A generation plays until a share of it has
-- finished the endgame; the played age at which it had begins the range of ages
-- at which its lives end, and each has its own place in that range, from its guid.
-- See tirion-rebirth-design.md, 6.
--
--   ending.start(lives, share, least)   -- where a generation's range begins, in seconds, or nil
--   ending.age_at(place, range)         -- the age one life ends at; range = { start =, width = }
--   ending.step(obs, record)            -- once a minute, with lineage's record of this life
local M = {}

local SHARE, LEAST = 0.25, 30         -- of a generation; lives counted at the least
-- Each generation's range, once measured and agreed: [generation] = { start = seconds, width = share of it }.
-- Empty: nobody's time has come, whatever their age.
M.ranges = {}

local HOME = 40                       -- yards round the inn's hearth
local AGAIN = 60 * 24                 -- minutes between two lines about the same life

-- lives: { { age = seconds played, finished = age at which it finished the endgame, or nil }, ... }
-- The smallest age by which `share` of those that had the chance had finished: one
-- not yet that old does not count against it.
function M.start(lives, share, least)
  local at = {}
  for _, l in ipairs(lives) do if l.finished then at[#at + 1] = l.finished end end
  table.sort(at)
  for i, t in ipairs(at) do
    if at[i + 1] ~= t then
      local had = i
      for _, l in ipairs(lives) do if not (l.finished and l.finished <= t) and l.age >= t then had = had + 1 end end
      if had >= (least or LEAST) and i / had >= (share or SHARE) then return t end
    end
  end
  return nil
end

function M.age_at(place, range) return range.start * (1 + (range.width or 0) * place) end

-- Why not at this moment, or nil: only at home, and out of everything.
local function held(obs)
  if obs.dead or obs.ghost then return "dead" end
  if obs.in_combat then return "in a fight" end
  if wb.map_kind and (wb.map_kind(obs.map) or "world") ~= "world" then return "in a " .. wb.map_kind(obs.map) end
  if #(obs.party or {}) > 0 then return "in a group" end
  for _, f in ipairs(obs.battlefields or {}) do if f.status == "queued" or f.status == "invited" or f.status == "active" then return "waiting for a battleground" end end
  local map, x, y
  if wb.home then map, x, y = wb.home() end
  if not x then return "no home known" end
  if map ~= obs.map or (x - obs.x) ^ 2 + (y - obs.y) ^ 2 > HOME ^ 2 then return "away from the inn" end
  return nil
end

-- A place in [0, 1) from the guid: genes.place, where that file is there.
local function place(guid)
  local ok, genes = pcall(include, "genes")
  if ok and type(genes) == "table" and genes.place then return genes.place(guid) end
  return (tonumber(string.sub(guid or "0", -6), 16) or 0) % 1000 / 1000
end

function M.step(obs, rec)
  if type(rec) ~= "table" or type(rec.life) ~= "table" or type(rec.record) ~= "table" then return end
  local age = tonumber(rec.record.age)       -- the whole life; `played` is only since its record began
  local range = M.ranges[rec.life.generation or 0]
  if not age or type(range) ~= "table" or type(range.start) ~= "number" then return end
  local mine = M.age_at(place(rec.life.guid), range)
  if age < mine then return end
  local s = type(memory.ending) == "table" and memory.ending or { n = 0 }
  memory.ending = s
  s.n = s.n + 1
  local why = held(obs)
  local word = why and "due" or "now"
  if s.word == word and s.n - (s.said or 0) < AGAIN then return end
  if s.word == "now" and s.n - (s.said or 0) < AGAIN then return end        -- said once that it could: not again for each time it goes out
  s.word, s.said = word, s.n
  local done = 0
  for _ in pairs(type(rec.record.endgame) == "table" and rec.record.endgame or {}) do done = done + 1 end
  wb.log(string.format("ending (dry run, nothing happens): %.1f hours old, its time was %.1f; level %d, %d last bosses of 7; %s", age / 3600, mine / 3600, obs.level, done,
                       why and "would wait: " .. why or "would say farewell at the inn and end here"))
end

return M
