-- A life's record (world/lineage.lua): what one character's life has been, kept
-- across restarts under its own key of the kept table (wb.keep), for the
-- lifecycle population (aw, hw and the residents) to pick parents from later.
--
-- A recorder only. It reads, counts and keeps; it ends nothing and changes no
-- behaviour: today's characters write their numbers down and play without genes. See tirion-rebirth-design.md.
--
-- One kept table per character is shared by all modules, and wb.keep replaces
-- all of it: this file writes only k.lineage. What killed it (falls, fatal
-- quests) is already kept by quest.lua under k.quest and is not copied here.
--
-- No ticks are kept: the tick starts over on a restart. Time is played seconds
-- from wb.played() where the binary has it, and minutes seen by this brain.
--
--   local lineage = include("lineage")
--   lineage.step(obs)               -- every tick, after life.decide
--   lineage.match(result)           -- once a match is decided (days.lua calls it)
--   lineage.deed(kind, what, more)  -- a first another module saw it do (company.lua: a march)
--   lineage.every = minutes         -- between writes (1): the newcomers, 1,500 of them, write every ten
local M = {}
M.every = 1

local KEY = "lineage"
local EVERY = 240                 -- a minute of ticks between writes
local NEAR = 20                   -- five seconds: a player who hit us this recently shares a death
local PEOPLE = 8                  -- rivals and friends kept, the most frequent
local PLACES = 30                 -- death places kept, the most frequent
local CELL = 100                  -- yards: deaths are counted in squares this wide
-- The last boss of each raid of the last level, by map: a life has finished the
-- endgame at 80 with all of these seen dead by itself. See tirion-rebirth-design.md, 6a.
local LAST = { [533] = 15990, [615] = 28860, [616] = 28859, [603] = 33288, [649] = 34564, [631] = 36597, [724] = 39863 }
local TOP = 80
local FIGHT = 240                 -- a minute: it was fought this recently when it fell
local FIELDS = { [30] = true, [489] = true, [529] = true, [566] = true, [607] = true, [628] = true }      -- battlegrounds
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }

local function level_now(obs)
  local have, need = 0, 0
  if wb.xp then have, need = wb.xp() end
  return obs.level + ((need or 0) > 0 and (have or 0) / need or 0)
end

local function played()
  if not rawget(wb, "played") then return nil end
  local total = wb.played()
  return type(total) == "number" and total or nil
end

-- The most frequent `n` of a name -> count table.
local function trim(t, n)
  local list = {}
  for k, v in pairs(t) do list[#list + 1] = { k, v } end
  if #list <= n then return t end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  local out = {}
  for i = 1, n do out[list[i][1]] = list[i][2] end
  return out
end

local function born(obs, seed)
  -- Another's birth, under a name used again, is set aside, and said: the second child
  -- lived its first minutes as nobody's, since its guid had been written in capitals (26 Dec).
  if seed and seed.guid and string.lower(tostring(seed.guid)) ~= string.lower(obs.guid) then
    wb.log(string.format("lineage: the birth in our kept file is another's (%s, we are %s): set aside, a life without parents", tostring(seed.guid), obs.guid))
    seed = nil
  end
  local p = played()
  return {
    v = 1,
    population = "lifecycle",
    life = {
      guid = obs.guid, name = wb.player_name and wb.player_name(obs.guid) or nil,
      race = obs.race, class = obs.class, faction = ALLIANCE[obs.race] and "alliance" or "horde",
      lineage = seed and seed.lineage or obs.guid,
      after = seed and seed.after or nil,
      generation = seed and tonumber(seed.generation) or 0,
      parents = seed and type(seed.parents) == "table" and seed.parents or nil,
      born_at = seed and tonumber(seed.at) or nil,
      born_played = p,
    },
    genes = seed and type(seed.genes) == "table" and seed.genes or nil,
    record = {
      level_from = level_now(obs), level = obs.level, xp_levels = 0,
      money_from = obs.money, money = 0,
      minutes = 0, played = 0, idle = 0, quests = 0,
      deaths = { creature = 0, player = 0 },
      matches = { played = 0, won = 0, killing_blows = 0 },
      rivals = {}, friends = {}, died_at = {},
    },
  }
end

local function store(obs)
  local s = memory.lineage
  if s then return s end
  s = { recent = {} }
  local k = rawget(wb, "kept") and wb.kept() or {}
  local rec = type(k[KEY]) == "table" and k[KEY] or nil
  -- A file under this name from another life (a name used again) is not ours.
  if rec and type(rec.life) == "table" and rec.life.guid ~= obs.guid then
    wb.log("lineage: the kept record is another life's (" .. tostring(rec.life.guid) .. "): starting a new one")
    rec = nil
  end
  if rec and (type(rec.life) ~= "table" or type(rec.record) ~= "table") then rec = nil end      -- half a record is none
  if not rec then
    rec = born(obs, type(k.born) == "table" and k.born or nil)
    wb.log(string.format("lineage: a record begins, level %.2f, money %d", rec.record.level_from, obs.money))
    local two = rec.life.parents
    if two and two[1] and two[2] then
      wb.log(string.format("lineage: born to %s and %s, generation %d", tostring(two[1].name or two[1].guid), tostring(two[2].name or two[2].guid), rec.life.generation))
    end
  end
  -- Generation 0 writes today's numbers down for its heirs (genes.lua) and plays
  -- without any; only an heir plays by its own.
  if type(rec.life) == "table" and (rec.life.generation or 0) == 0 then
    if type(rec.genes) ~= "table" then rec.genes = include("genes").first(obs.guid) end
  elseif type(rec.genes) == "table" then
    memory.genes = include("genes").play(rec.genes)
  end
  s.rec = rec
  memory.lineage = s
  return s
end

-- A minute's counts from life.lua's own (memory.stats, memory.quest.done),
-- which start over on a restart: a count lower than before is a new start.
local function since(s, name, now)
  local before = s.last and s.last[name]
  if now == nil then return 0 end
  if before == nil or now < before then return before == nil and 0 or now end
  return now - before
end

local function minute(obs, s)
  local r, life = s.rec.record, s.rec.life
  local stats = memory.stats or {}
  local done = memory.quest and memory.quest.done
  r.idle = r.idle + since(s, "idle", stats.idle) / 4
  r.quests = r.quests + since(s, "quests", done)
  -- Fights won and lost, whoever began them, and creatures an heir passed over by its nerve:
  -- as it was born, or after lost fights (quest.lua). Quests without a fight show here too.
  local q = memory.quest or {}
  local no = q.no or {}
  local counts = { won = q.won or 0, lost = q.lost or 0, gene = no.gene or 0, losses = no.losses or 0 }
  r.fights = type(r.fights) == "table" and r.fights or { won = 0, lost = 0 }
  for _, k in ipairs({ "won", "lost" }) do r.fights[k] = r.fights[k] + since(s, k, counts[k]) end
  if memory.genes then
    r.passed_over = type(r.passed_over) == "table" and r.passed_over or { gene = 0, losses = 0 }
    for _, k in ipairs({ "gene", "losses" }) do r.passed_over[k] = r.passed_over[k] + since(s, k, counts[k]) end
    r.passed_over.nerve, r.passed_over.born = q.nerve, memory.genes.nerve
  end
  -- Seconds lost to ways planned again and again, and how often (travel.lua): our fault,
  -- to be taken off before a life is laid beside others.
  local way = memory.travel or {}
  counts.lost_s, counts.lost_n = way.lost or 0, way.losses or 0
  r.held_up = type(r.held_up) == "table" and r.held_up or { seconds = 0, times = 0 }
  r.held_up.seconds, r.held_up.times = r.held_up.seconds + since(s, "lost_s", counts.lost_s), r.held_up.times + since(s, "lost_n", counts.lost_n)
  s.last = { lost_s = counts.lost_s, lost_n = counts.lost_n, idle = stats.idle, quests = done, won = counts.won, lost = counts.lost, gene = counts.gene, losses = counts.losses }
  r.minutes = r.minutes + 1
  -- Time in battlegrounds apart, so that what is done out in the world is measured over
  -- the hours spent there (genes.lua). Matches from before this was counted: field_before.
  if type(r.field_minutes) ~= "number" then r.field_minutes, r.field_before = 0, type(r.matches) == "table" and r.matches.played or 0 end
  if FIELDS[obs.map] then r.field_minutes = r.field_minutes + 1 end
  local p = played()
  if p then
    life.born_played = life.born_played or p
    r.played = p - life.born_played            -- as long as this record has run: what the counts are over
    r.age = p                                  -- the whole life, before the record began too
  end
  -- When it reached each level: seconds of life out in the world. So that lives of one race
  -- and class can be set side by side at the same level, whenever each began (genes.lua).
  if p and r.level and obs.level > r.level then
    r.reached = type(r.reached) == "table" and r.reached or {}
    r.reached[obs.level] = r.reached[obs.level] or p - r.field_minutes * 60
  end
  -- How long, out in the world, since it last gained any experience, and how often it died
  -- meanwhile. No limit is set: dev/lives.sh stuck lists the longest first. A newcomer was
  -- killed over a hundred times in 43 hours of this and nobody saw it (24 to 26 Dec).
  local now = level_now(obs)
  if p then
    local out = p - r.field_minutes * 60
    if type(r.dry) ~= "table" or not r.dry.level or now > r.dry.level or out < r.dry.from then
      r.dry = { level = now, from = out, deaths = 0, most = type(r.dry) == "table" and math.max(r.dry.most or 0, r.dry.deaths or 0) or 0 }
    end
    r.dry.now = out
  end
  r.level = obs.level
  r.xp_levels = now - r.level_from
  r.money = obs.money - (r.money_from or obs.money)
  for _, m in ipairs(obs.party or {}) do
    if m.name then r.friends[m.name] = (r.friends[m.name] or 0) + 1 end
  end
  r.friends = trim(r.friends, PEOPLE)
  local home = memory.resident and memory.resident.inn
  if home and home.name then r.home = home.name end
  if not (rawget(wb, "keep") and rawget(wb, "kept")) then return end    -- An older binary: counted, not kept.
  -- The first at once, then each on a minute of its own.
  local turn = tonumber(string.sub(obs.guid or "0", -4), 16) or 0
  if s.wrote and not s.urgent and (r.minutes + turn) % M.every ~= 0 then return end
  s.wrote, s.urgent = true, nil
  local k = wb.kept()
  k[KEY] = s.rec
  wb.keep(k)
end

-- Who is hurting us now (players only), remembered for a few seconds, so a
-- death can be laid at their door even once they have turned away. A name
-- is asked for at once: the first ask sends the query, the answer comes later.
local function witness(obs, s)
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and u.targeting_me and not u.dead then
      local seen = s.recent[u.guid] or {}
      seen.t = obs.tick
      if not seen.name and wb.player_name then seen.name = wb.player_name(u.guid) end
      s.recent[u.guid] = seen
    end
  end
end

local function died(obs, s)
  local r = s.rec.record
  -- On a way meant to be died on (dungeon/enemy_ground.lua: undressed over enemy ground, from body to body) a death
  -- is a step, not a defeat: counted apart, and no word on the place, a rival or a stretch without gain. (Peshil, 26 Dec:
  -- four in ten minutes on the march to the Deadmines, "and nothing gained since".)
  if type(memory.enemy_ground) == "table" then
    r.deaths.meant = (r.deaths.meant or 0) + 1
    wb.log(string.format("lineage: death %d on a way meant to be died on", r.deaths.meant))
    return
  end
  local by = {}
  for guid, seen in pairs(s.recent) do
    if obs.tick - seen.t <= NEAR then
      local name = seen.name or (wb.player_name and wb.player_name(guid))
      by[#by + 1] = name or "?"
      if name then r.rivals[name] = (r.rivals[name] or 0) + 1 end
    end
  end
  r.rivals = trim(r.rivals, PEOPLE)
  if #by > 0 then r.deaths.player = r.deaths.player + 1 else r.deaths.creature = r.deaths.creature + 1 end
  local cell = string.format("%d:%d:%d", obs.map, math.floor(obs.x / CELL), math.floor(obs.y / CELL))
  r.died_at[cell] = (r.died_at[cell] or 0) + 1
  r.died_at = trim(r.died_at, PLACES)
  wb.log(string.format("lineage: death %d by %s at %s", r.deaths.player + r.deaths.creature,
    #by > 0 and table.concat(by, ", ") or "creatures", cell))
  -- More deaths without any gain between them than ever in this life: said each time.
  if type(r.dry) == "table" and obs.level < TOP and not FIELDS[obs.map] then
    r.dry.deaths = r.dry.deaths + 1
    if r.dry.deaths > math.max(r.dry.most, 1) then
      wb.log(string.format("lineage: %d deaths and nothing gained since, %.1f h at level %d", r.dry.deaths, (r.dry.now - r.dry.from) / 3600, obs.level))
    end
  end
end

-- The age of this life in seconds: all it ever played, or nil while that is not
-- known. Not from where its record begins: today's lives were older by then.
local function age() return played() end

-- What a life did for the first time, for those who tell of it later (the stats page,
-- a farewell): { kind =, what =, age = seconds of life, id =, n =, with = names }. Only what
-- it saw or did itself. Forty at most: the least goes first, a raid or the finish never.
local DEEDS = 40
local WORTH = { craft = 1, level = 2, match = 3, boss = 4, dungeon = 5, march = 5, raid = 9, finish = 9 }
local function deed(s, kind, what, more)
  local r = s.rec.record
  r.deeds = type(r.deeds) == "table" and r.deeds or {}
  for n, d in ipairs(r.deeds) do
    if d.kind == kind and d.what == what then
      -- A march lost is told until it is won; then that is the one.
      if kind ~= "march" or d.won or not (more and (more.won or (more.level or 0) > (d.level or 0))) then return end
      table.remove(r.deeds, n)
      break
    end
  end
  local d = { kind = kind, what = what, age = age() }
  for k, v in pairs(more or {}) do d[k] = v end
  r.deeds[#r.deeds + 1] = d
  if #r.deeds > DEEDS then
    local at
    for n, one in ipairs(r.deeds) do
      local w = WORTH[one.kind] or 0
      if w < 9 and (not at or w < (WORTH[r.deeds[at].kind] or 0)) then at = n end
    end
    if at then table.remove(r.deeds, at) end
  end
  wb.log(string.format("lineage: a first: %s %s%s", kind, tostring(what), d.with and " with " .. table.concat(d.with, ", ") or ""))
end

-- The bosses of a map, by entry: { name =, last = the one it ends with, dungeon = its name }.
-- Dungeons from our own list of them; in a raid, whatever the game itself ranks a boss.
local here, bosses, kind_here
local function bosses_of(map)
  if here == map then return bosses, kind_here end
  here, bosses, kind_here = map, nil, wb.map_kind and wb.map_kind(map)
  if kind_here == "dungeon" then
    bosses = {}
    for _, i in pairs(include("dungeon/instances").instances or {}) do
      if i.map == map then
        local last
        for _, stop in ipairs(i.stops or {}) do
          if stop.boss then bosses[stop.boss] = bosses[stop.boss] or { name = stop.name } last = stop.boss end
        end
        if last then bosses[last].last, bosses[last].dungeon = true, i.name end
      end
    end
  elseif kind_here == "raid" then bosses = {} end
  return bosses, kind_here
end

local function names(obs)
  local out = {}
  for _, m in ipairs(obs.party or {}) do if m.name and #out < 4 then out[#out + 1] = m.name end end
  return #out > 0 and out or nil
end

-- A boss fought, then dead before our eyes. Found dead, or hurt while we stood out of
-- it, it is not ours. Of the last level's raids the last boss is kept with our age,
-- and with the last of them the age at which we finished.
local function witness_boss(obs, s)
  local known, kind = bosses_of(obs.map)
  if not known then return end
  for _, u in ipairs(obs.units or {}) do
    local b = u.entry and known[u.entry]
    if b == nil and kind == "raid" and u.entry then
      local facts = wb.creature and wb.creature(u.entry)
      if facts then b = (facts.rank == 3 or LAST[obs.map] == u.entry) and { name = facts.name } or false known[u.entry] = b end
      if not facts and LAST[obs.map] == u.entry then b = { name = u.name } end
    end
    if b then
      s.bosses = type(s.bosses) == "table" and s.bosses or {}
      if not u.dead and (u.health or 0) > 0 then
        if obs.in_combat and (u.health or 0) < (u.max_health or 0) then s.bosses[u.entry] = obs.tick end
      elseif s.bosses[u.entry] and obs.tick >= s.bosses[u.entry] and obs.tick - s.bosses[u.entry] <= FIGHT then
        s.bosses[u.entry] = nil
        local r = s.rec.record
        local name = b.name or u.name or "boss " .. u.entry
        deed(s, kind == "raid" and "raid" or "boss", name, { id = u.entry, with = names(obs) })
        if b.last then deed(s, "dungeon", b.dungeon, { id = obs.map, with = names(obs) }) end
        s.urgent = true
        if obs.level >= TOP and LAST[obs.map] == u.entry then
          r.endgame = type(r.endgame) == "table" and r.endgame or {}
          if not r.endgame[u.entry] then
            r.endgame[u.entry] = age() or 0
            local all = true
            for _, entry in pairs(LAST) do all = all and r.endgame[entry] ~= nil end
            if all and not r.finished then r.finished = age() or 0 deed(s, "finish", "the endgame") end
            wb.log(string.format("lineage: %s seen dead at %.1f hours of this life%s", name, (age() or 0) / 3600, r.finished and ": the endgame is finished" or ""))
          end
        end
      end
    end
  end
end

-- Every tenth level reached, and each trade at every rank it completes.
local CRAFT = { [9] = true, [11] = true }              -- skill categories: secondary trades, professions
local RIDING = 762                                     -- stands among them, and is no craft
local function grown(obs, s)
  local r = s.rec.record
  local ten = math.floor(obs.level / 10) * 10
  if ten >= 10 and (s.level or obs.level) < ten then deed(s, "level", "level " .. ten) end
  s.level = obs.level
  for _, k in ipairs(rawget(wb, "skills") and wb.skills() or {}) do
    if CRAFT[k.category] and k.id ~= RIDING and k.name and k.name ~= "" and (k.value or 0) > 0 then
      r.craft = type(r.craft) == "table" and r.craft or {}
      local before, now = r.craft[k.name], k.value
      local rank = math.floor(now / 75) * 75
      if before and rank >= 75 and before < rank then deed(s, "craft", k.name .. " " .. rank, { id = k.id }) end
      if not before or now > before then r.craft[k.name] = now end
    end
  end
end

-- It only counts, so an error in it must not stop a character: said once, tried again a minute later.
local broken, told
function M.step(obs)
  if broken and obs.tick >= broken and obs.tick - broken < EVERY then return end
  local ok, err = pcall(M.count, obs)
  broken = not ok and obs.tick or nil
  if not ok and not told then
    told = true
    wb.log("lineage: cannot count: " .. tostring(err))
  end
end

function M.count(obs)
  local s = store(obs)
  if s.recent_v ~= 2 then s.recent, s.recent_v = {}, 2 end    -- Kept over a reload from when it held bare ticks.
  local down = obs.dead or obs.ghost
  -- Dead already when the brain starts (logged in dead, or a restart): not a new death.
  if s.down == nil then s.down = down end
  -- One the server held dead while we thought it alive (unreleased.lua): that death was counted when it fell.
  if down and not s.down and type(memory.unreleased) == "table" then s.down = down end
  if down and not s.down then died(obs, s) end
  s.down = down
  if not down then witness(obs, s) end
  witness_boss(obs, s)
  for guid, seen in pairs(s.recent) do
    if obs.tick - seen.t > NEAR or obs.tick < seen.t then s.recent[guid] = nil end
  end
  if not s.at or obs.tick - s.at >= EVERY or obs.tick < s.at then
    s.at = obs.tick
    grown(obs, s)
    minute(obs, s)
    include("ending").step(obs, s.rec)        -- A dry run: says when this life would end, and ends nothing.
  end
end

-- result: { won = bool, killing_blows = n }
function M.match(result)
  local s = memory.lineage
  if not s then return end
  local m = s.rec.record.matches
  m.played = m.played + 1
  if result.won then m.won = m.won + 1 end
  if result.won and result.field then deed(s, "match", result.field) end
  m.killing_blows = m.killing_blows + (tonumber(result.killing_blows) or 0)
end

-- What another module saw it do (company.lua: the march to the Deadmines, `won` or lost, and at
-- what level). Only what it did itself. Nothing while there is no record.
function M.deed(kind, what, more)
  local s = memory.lineage
  if type(s) ~= "table" or type(s.rec) ~= "table" or type(s.rec.record) ~= "table" then return end
  deed(s, kind, what, more)
  s.urgent = true
end

function M.record()
  return memory.lineage and memory.lineage.rec
end

return M
