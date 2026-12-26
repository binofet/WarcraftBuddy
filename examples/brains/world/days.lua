-- How a resident spends its days: a temperament of its own, drawn once from
-- its guid so that each is different and stays the same, and stretches of
-- one activity at a time, each chosen when the last ends. resident.lua asks
-- it every tick; life.lua does the questing, arathi_play.lua and
-- warsong_play.lua the matches.
--
--   local days = include("days")
--   days.step(obs, fields, fit)  -- true when the tick went to a battleground
--     fields: list of { name =, map =, play = module with queue and play }
--   days.temperament(guid)       -- { name, bg, quest = {min, max} minutes, matches = {min, max} }
--   days.say(obs)                -- the plan, in the log
--   days.wind_down(on)           -- no new battleground stretch; a match under way plays out
--
-- Stretches:
--   quest    life.lua's day: quests, errands, enemies met on the way.
--   bg       queue for one battleground (Arathi Basin or Warsong Gulch, by
--            draw), questing while the queue waits; play one match or a
--            few; then back. No match within fifteen minutes:
--            leave the queue and go back to questing.
-- `fit` false (dead, broken gear, full bags) holds the queue: no joining and
-- no entering until life.lua has seen to it.
--
-- State is in memory.resident.days.

local M = {}

local MINUTE = 240              -- Ticks.
local WAIT = 15 * MINUTE        -- A match must start within this of asking, or the stretch ends.
local LONGEST = 60 * MINUTE     -- No battleground stretch lasts longer, matches or not.

-- Shares of the hundred, and what each likes.
local TEMPERAMENTS = {
  { name = "homebody", share = 0.20, bg = 0.10, quest = { 30, 60 }, matches = { 1, 1 } },
  { name = "quester",  share = 0.40, bg = 0.25, quest = { 20, 45 }, matches = { 1, 2 } },
  { name = "soldier",  share = 0.25, bg = 0.50, quest = { 15, 30 }, matches = { 1, 3 } },
  { name = "duelist",  share = 0.15, bg = 0.70, quest = { 10, 20 }, matches = { 2, 4 } },
}
M.TEMPERAMENTS = TEMPERAMENTS

local function seed(guid) return tonumber(string.sub(guid or "0", -6), 16) or 0 end

-- The n-th draw of a character's own sequence, in [0, 1): the same guid gives
-- the same life plan every time it is asked. Products stay below 2^53.
local function draw(s, n)
  local x = (s % 2147483647 * 16807 + n * 48271 + 1) % 2147483647
  for _ = 1, 3 do x = x * 16807 % 2147483647 end
  return x / 2147483647
end
M.draw = draw

function M.temperament(guid)
  local r, sum = draw(seed(guid), 0), 0
  for _, t in ipairs(TEMPERAMENTS) do
    sum = sum + t.share
    if r < sum then return t end
  end
  return TEMPERAMENTS[#TEMPERAMENTS]
end

-- What this one likes: its temperament, or, for an heir (genes.lua), its own
-- numbers under the name of the temperament nearest to them.
local function likes(guid)
  local g = memory.genes
  if type(g) ~= "table" or not (g.bg and g.stretch and g.matches) then return M.temperament(guid) end
  local near = TEMPERAMENTS[1]
  for _, t in ipairs(TEMPERAMENTS) do if math.abs(t.bg - g.bg) < math.abs(near.bg - g.bg) then near = t end end
  return { name = near.name, bg = g.bg, quest = { math.ceil(g.stretch / 2), math.floor(g.stretch) }, matches = { math.max(1, g.matches - 2), g.matches } }
end
M.likes = likes

local function store()
  memory.resident = memory.resident or {}
  memory.resident.days = memory.resident.days or { n = 0 }
  return memory.resident.days
end

local function between(range, r) return range[1] + math.floor((range[2] - range[1] + 1) * r) end

-- The next stretch: by the temperament's liking, or questing when there is no battleground to go to.
local function next_stretch(obs, d, fields, why)
  local t = likes(obs.guid)
  d.n = d.n + 1
  local s = seed(obs.guid)
  local kind = (#fields > 0 and not d.quiet and draw(s, d.n * 3) < t.bg) and "bg" or "quest"
  d.kind, d.since, d.matches, d.in_match, d.asked = kind, obs.tick, 0, nil, obs.tick
  d.field = kind == "bg" and fields[1 + math.floor(draw(s, d.n * 3 + 2) * 7919) % #fields].name or nil
  if kind == "quest" then
    d.till = obs.tick + between(t.quest, draw(s, d.n * 3 + 1)) * MINUTE
    d.want = nil
    wb.log(string.format("resident: %s, %s; questing for %d minutes", t.name, why, (d.till - obs.tick) / MINUTE))
  else
    d.till = obs.tick + LONGEST
    d.want = between(t.matches, draw(s, d.n * 3 + 2))
    wb.log(string.format("resident: %s, %s; to %s for %d match%s", t.name, why, d.field, d.want, d.want == 1 and "" or "es"))
  end
end

-- Out of every queue and invitation: a stretch that ends leaves nothing behind it.
local function leave_queues(obs)
  for _, field in ipairs(obs.battlefields or {}) do
    if field.status == "queued" or field.status == "invited" then wb.bg_leave(field.type) end
  end
end

local function finish(obs, d, fields, why)
  leave_queues(obs)
  next_stretch(obs, d, fields, why)
end

local function named(fields, name)
  for _, f in ipairs(fields) do if f.name == name then return f end end
end

function M.step(obs, fields, fit)
  fields = fields or {}
  local d = store()
  if d.kind == "arathi" then d.kind, d.field = "bg", "Arathi Basin" end    -- Kept from before Warsong came.
  if not d.kind then next_stretch(obs, d, fields, "the first stretch") end
  -- Inside a battleground, whatever the stretch: play it out.
  for _, f in ipairs(fields) do
    if obs.map == f.map then
      if d.in_match ~= f.name then d.in_match, d.entered, d.told = f.name, obs.tick, nil end
      if not d.told then M.tell_end(obs, f, d) end
      f.play.play(obs)                    -- Every tick, to the end: it leaves the match itself.
      return true
    end
  end
  if d.kind == "quest" then
    if obs.tick >= d.till and not obs.in_combat and not obs.dead and not obs.ghost then
      finish(obs, d, fields, "done questing")
    end
    return false
  end
  -- A battleground stretch, out in the world.
  local field = named(fields, d.field)
  if not field then finish(obs, d, fields, "no battleground to go to") return false end
  if d.in_match then                      -- Back from a match.
    wb.log(string.format("resident: back from %s, %d of %d", d.in_match, d.matches + 1, d.want))
    d.in_match, d.matches, d.asked = nil, d.matches + 1, obs.tick
  end
  if d.quiet then finish(obs, d, fields, "winding down") return false end
  if d.matches >= d.want then finish(obs, d, fields, "played enough") return false end
  if obs.tick - d.since > LONGEST then finish(obs, d, fields, "the stretch ran long") return false end
  if obs.tick - d.asked > WAIT then finish(obs, d, fields, "no match within 15 minutes") return false end
  field.play.queue(obs, not fit)
  return false                            -- The queue waits; life.lua goes on with the day meanwhile.
end

-- Once a match is decided: one line from each resident in it, for the leads
-- who play these fields (who won, by how much, how long, whether a resident
-- led the side, and its own score). Gathered across residents offline.
local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
function M.tell_end(obs, f, d)
  local winner = wb.match_ended and wb.match_ended()
  if not winner then return end
  d.told = true
  local me
  for _, p in ipairs((wb.scores and wb.scores() or {}).players or {}) do
    if p.guid == obs.guid then me = p end
  end
  local a, h = f.res and wb.world_state(f.res[1]), f.res and wb.world_state(f.res[2])
  wb.log(string.format("resident: match end %s winner=%s side=%s minutes=%.1f score=%s-%s leader=%s kb=%s hk=%s deaths=%s damage=%s healing=%s objectives=%s",
    f.name, winner, ALLIANCE_RACES[obs.race] and "alliance" or "horde", (obs.tick - (d.entered or obs.tick)) / MINUTE,
    tostring(a), tostring(h), tostring(obs.is_leader == true), me and me.killing_blows or "?", me and me.honorable_kills or "?",
    me and me.deaths or "?", me and me.damage or "?", me and me.healing or "?", me and table.concat(me.objectives or {}, "/") or "?"))
  if M.on_end then
    M.on_end({ field = f.name, won = winner == (ALLIANCE_RACES[obs.race] and "alliance" or "horde"), killing_blows = me and me.killing_blows or 0 })
  end
end

-- Before a restart: no queue is joined and none kept, so the characters can
-- leave without deserting; whoever is in a match plays it out first.
function M.wind_down(on)
  store().quiet = on or nil
  wb.log("resident: " .. (on and "winding down: no new battlegrounds" or "battlegrounds again"))
end

function M.say(obs)
  local d, t = store(), likes(obs.guid)
  wb.log(string.format("resident: %s, stretch %d %s %s, %d minutes left, matches %d of %s", t.name, d.n, tostring(d.kind), d.field or "",
                       math.floor(((d.till or obs.tick) - obs.tick) / MINUTE), d.matches or 0, tostring(d.want)))
end

return M
