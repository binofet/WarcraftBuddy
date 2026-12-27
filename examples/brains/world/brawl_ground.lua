-- A Sunday service and the brawl after it, on a named ground (world/brawl_ground.lua): residents of both sides who feel
-- like it walk there and keep the peace as one congregation; a priest of each side speaks, some confess; with the last amen
-- the truce ends and they fight, run back as ghosts, and go on with their lives when it is over. The owner's idea, 27 Dec
-- 2026. Nobody is moved or given anything, and no names are written here.
--
--   resident.lua: if brawl_ground.input(text) then return end          -- on_input
--                 if brawl_ground.step(obs, busy) then return "brawl" end   -- busy(): why this one cannot come now, or nil
--
--   "brawl <map> <x> <y> <z> <radius> <until> <share, 0 to 1> <levels, 40-49>
--          [<service from> <last amen>]"            without the last two: a brawl from the start, no truce
--   All times are the policy's own clock, obs.time: unix seconds less the number in ~/.local/state/wb/clock. In the first
--   trial (27 Dec) they came as unix seconds: seven sat down, and neither the service nor the end ever came. Refused now.
--   "brawl share 0.5"   more of them, while it runs     "brawl off"   over now, for whoever hears it     "brawl why"
--
-- Who comes: each has a place in the line, the same for the whole brawl, and comes when the share reaches it. Soldiers and
-- duelists (days.lua) stand before the others; an heir's place moves with its own courage (genes.lua) against today's 1.4.
-- While one is here this file has the whole tick, so life.lua counts no death here against the town (Tirion, 27 Dec).
-- Given back alive and out of the fight only: life.lua takes a ghost it finds for a death of its own.
--
-- The words. A policy has no voice, so the log says who speaks and a program outside says the words with `wb ctl <name> say`:
--   "service: sermon <part> of <parts>, <side>"         this one is its side's priest and speaks now
--   "service: steps up to confess <k>, <side>"          walks to the front; the words can be written meanwhile
--   "service: confesses <k>, <side>"                    stands there: now they are said
--   "service: amen, <side>"                             both priests, the last words before the truce ends
-- The same stands on the board "service", one small file for each who comes (wb.post): side, here, priest, and
-- says = { what = "sermon" | "steps up" | "confesses" | "amen", n, at = obs.time }.
-- The other side does not understand what is said (each speaks its own tongue, as the game has it), so there are two priests,
-- who take turns, and each side has its own words. Emotes are read by both.
--
-- State is in memory.brawl_ground. It outlasts a reload, not a restart: after one they simply go on with their lives.
local M = {}

local class = include("class")
local combat = include("combat")
-- By the plain names, as resident.lua and life.lua have them: the client keeps a file by the name it was asked for, so another
-- name is another copy (Tirion, 27 Dec).
local pvp = include("pvp")
local travel = include("travel")
local days = include("days")

local COURAGE = 1.4        -- today's number: genes.lua, pvp.lua
local REACH = 28           -- yards from the body: the server gives it back within 39 (life.lua walks to 28 of it too)
local IN_VAIN = 160        -- ticks at one enemy without hurting it before another is taken: pvp.lua's own
local ROW, GAP = 5, 3      -- seats in a row on each side of the aisle, and yards between them: how it is to look, nothing measured
local PRIEST = 5           -- the class
local BOARD = "service"
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
-- The order of service. Each part has the same time, the service's length divided by their number: the sermon in turns, a
-- prayer between, those who confess one from each side in turn, the last amen.
local ORDER = { "sermon", "sermon", "prayer", "sermon", "sermon", "confession", "confession", "prayer", "confession", "confession",
                "sermon", "sermon", "amen" }
local SERMONS = 6
local KEEN = { soldier = true, duelist = true }

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local NUMBERS = { "map", "x", "y", "z", "r", "till", "share" }
local function state()
  local m = memory.brawl_ground
  if type(m) ~= "table" or type(m.levels) ~= "table" or (m.amen ~= nil) ~= (m.from ~= nil) then return nil end
  for _, k in ipairs(NUMBERS) do if type(m[k]) ~= "number" then return nil end end
  if m.amen ~= nil and not (type(m.amen) == "number" and type(m.from) == "number") then return nil end
  return m
end

-- A draw in [0, 1) from a text, every letter mixed in (watch.lua's way). Not days.draw: any two draws of one guid by it
-- stand the same distance apart for every guid, so who is keen and who comes would hang together.
local function draw(text)
  local h = 1
  for i = 1, #text do h = ((h + string.byte(text, i)) * 48271) % 2147483647 end
  for _ = 1, 3 do h = (h * 48271) % 2147483647 end
  return h / 2147483647
end

-- Our place in the line, 0 the first to come. Drawn anew for each brawl from its end time.
local function place(obs, m)
  local d = draw((obs.guid or "") .. " " .. m.till)
  local keen = 0
  for _, t in ipairs(days.TEMPERAMENTS) do if KEEN[t.name] then keen = keen + t.share end end
  d = KEEN[days.likes(obs.guid).name] and d * keen or keen + d * (1 - keen)
  return d * COURAGE / (memory.genes and memory.genes.courage or COURAGE)
end
M.place = place

local function of_level(m, level)
  for _, l in ipairs(m.levels) do if level >= l[1] and level <= l[2] then return true end end
  return false
end

function M.input(text)
  if not string.match(text, "^brawl ") then return false end
  local m = state()
  if text == "brawl off" then
    if m then m.off = true end
  elseif text == "brawl why" then
    wb.log("brawl: " .. (m and string.format("%s, share %.2f, place %s, %s", m.joined and "here" or "not here", m.share,
                                             m.place and string.format("%.2f", m.place) or "not asked", tostring(m.why)) or "none"))
  elseif string.match(text, "^brawl share ") then
    local share = tonumber(string.match(text, "^brawl share (%S+)$"))
    if not share then error("brawl share: a number from 0 to 1") end
    if m then m.share = share end
  else
    local map, x, y, z, r, till, share, levels = string.match(text, "^brawl (%d+) (%S+) (%S+) (%S+) (%S+) (%d+) (%S+) (%S+)$")
    local from, amen
    if not map then
      map, x, y, z, r, till, share, levels, from, amen =
        string.match(text, "^brawl (%d+) (%S+) (%S+) (%S+) (%S+) (%d+) (%S+) (%S+) (%d+) (%d+)$")
      from, amen = tonumber(from), tonumber(amen)
    end
    map, x, y, z, r, till, share = tonumber(map), tonumber(x), tonumber(y), tonumber(z), tonumber(r), tonumber(till), tonumber(share)
    local bands = {}
    for lo, hi in string.gmatch(levels or "", "(%d+)%-(%d+)") do bands[#bands + 1] = { tonumber(lo), tonumber(hi) } end
    if not (map and x and y and z and r and till and share and #bands > 0) or from and not (from < amen and amen <= till) then
      error("brawl <map> <x> <y> <z> <radius> <until> <share> <levels a-b,c-d> [<service from> <last amen>]")
    end
    -- obs.time counts from late December 2026 (the client's clock file), so a number this large can only be unix seconds.
    if till > 1e9 then error("brawl: times are obs.time, not unix seconds: take off the number in ~/.local/state/wb/clock") end
    -- Told again while here (another end, another share): we stay.
    local was = m and m.joined and m or {}
    memory.brawl_ground = { map = map, x = x, y = y, z = z, r = r, till = till, share = share, levels = bands, from = from, amen = amen,
                            joined = was.joined, deaths = was.deaths, arrived = was.arrived, shown = was.shown,
                            seat = was.seat, priest = was.priest, confessed = was.confessed }
  end
  return true
end

-- The truce: told of a service that has not ended, on its ground or in sight of it (100 yards, the game's own view of
-- others in the open world: pvp.lua's SIGHT). pvp.lua asks it for those who do not attend: they begin nothing there.
local SIGHT = 100
function M.truce(obs)
  local m = state()
  return m ~= nil and m.amen ~= nil and not m.off and obs.time ~= nil and obs.time < m.amen and obs.map == m.map and flat(obs, m) <= m.r + SIGHT
end

local function side(obs) return ALLIANCE[obs.race] and "alliance" or "horde" end

-- What the others of the service say of themselves, read once a second. A note of another day has another end time.
local seen = { tick = -1, list = {} }
local function flock(obs, m)
  if seen.till == m.till and obs.tick >= seen.tick and obs.tick - seen.tick < 4 then return seen.list end
  local list = {}
  for _, who in ipairs(wb.posters(BOARD)) do
    local n = wb.posted(BOARD, who)
    if type(n) == "table" and n.till == m.till and type(n.place) == "number" and type(n.side) == "string" and not n.gone then
      n.who = who
      list[#list + 1] = n
    end
  end
  table.sort(list, function(a, b) return a.who < b.who end)
  seen = { tick = obs.tick, till = m.till, list = list }
  return list
end
local function note(obs, m, gone)
  if not m.amen then return end
  wb.post(BOARD, { till = m.till, from = m.from, amen = m.amen, name = wb.name, side = side(obs), place = m.place or 1, class = obs.class, guid = obs.guid, here = m.arrived or false, seat = m.seat,
                   priest = m.priest or false, confessed = m.confessed or false, says = m.says, gone = gone or false })
end

-- Which way the church lies does not matter to the policy: the priests stand at the middle's far side from where we sit,
-- `ahead` yards toward positive x and y, the way the church lies from the ground by Tarren Mill.
local function front(m, across, ahead)
  local c = math.sqrt(0.5)
  return { map = m.map, x = m.x + (ahead * c) + across * c, y = m.y + (ahead * c) - across * c, z = m.z }
end
-- Seats 1, 2, 3 ... of a side: rows from the front, from the aisle outward; the Alliance on one side of it, the Horde on the other.
local function seat_at(m, who, n)
  local row, col = math.floor((n - 1) / ROW), (n - 1) % ROW
  return front(m, (who == "alliance" and -1 or 1) * (GAP + col * GAP), -row * GAP)
end
M.seat_at = seat_at

-- The first of its side by place in the line for whom `fit` is true.
local function first(list, who, fit)
  local best
  for _, n in ipairs(list) do
    if n.side == who and n.here and fit(n) and (not best or n.place < best.place or n.place == best.place and n.who < best.who) then best = n end
  end
  return best
end
-- Who speaks now, and what about: in the log, and on the board for a program that would rather read there.
local function speaks(obs, m, what, n, text)
  m.says = { what = what, n = n, at = obs.time }
  wb.log("service: " .. text)
  note(obs, m)
end
local function me(n) return n ~= nil and n.who == string.lower(wb.name or "") end

local function look(obs, at) wb.face(math.atan2(at.y - obs.y, at.x - obs.x) % (2 * math.pi)) end
-- The observation does not say who sits, so we remember what we asked for.
local function up(m) if m.sits then m.sits = nil wb.stand() end end
local function down(obs, m, at) if not m.sits then m.sits = true look(obs, at) wb.sit() end end

local function go(obs, m, at, within)
  if flat(obs, at) <= within then
    if obs.moving then wb.stop() end
    return true
  end
  up(m)
  if travel.to(obs, at, within) == "stuck" and not obs.moving then wb.move_to(at.x, at.y, at.z) end
  return false
end
local function once(m, key)
  if m.did == key then return false end
  m.did = key
  return true
end
-- The camera is told while there is a fight to see, again each minute.
local function show(obs, m, kind)
  if m.shown and obs.tick >= m.shown and obs.tick - m.shown < 240 then return end
  m.shown = obs.tick
  local f = rawget(wb, "show")
  if f then f(kind, 120) end
end

-- Gathering, the service, and the way to our own place in it. True always: the tick is ours.
local function worship(obs, m)
  local mine, list = side(obs), flock(obs, m)
  -- A seat nobody of our side has; two who took the same one: the later by name takes another.
  local taken, clash = {}, false
  for _, n in ipairs(list) do
    if n.side == mine and n.seat and not me(n) then taken[n.seat] = true clash = clash or n.seat == m.seat and n.who < string.lower(wb.name or "") end
  end
  if m.arrived and (not m.seat or clash) then
    m.seat = 1
    while taken[m.seat] do m.seat = m.seat + 1 end
    note(obs, m)
  end
  if obs.tick % 40 == 0 then note(obs, m) end
  local seat = seat_at(m, mine, m.seat)
  if obs.time < m.from then                        -- Until it begins: to our seat, and down.
    if go(obs, m, seat, 1.5) then down(obs, m, front(m, 0, 8)) end
    return true
  end
  local part = math.min(#ORDER, math.floor((obs.time - m.from) * #ORDER / (m.amen - m.from)) + 1)
  local into = (obs.time - m.from) * #ORDER / (m.amen - m.from) - (part - 1)          -- how far into this part, 0 to 1
  local kind = ORDER[part]
  local nth = 0
  for i = 1, part do if ORDER[i] == kind then nth = nth + 1 end end
  local turn = nth % 2 == 1 and "alliance" or "horde"
  show(obs, m, "service")
  -- The priest of our side: who is one stays one; else a priest if there is any here, else whoever is first in the line.
  local priest = first(list, mine, function(n) return n.priest end) or first(list, mine, function(n) return n.class == PRIEST end) or
                 first(list, mine, function() return true end)
  if me(priest) and not m.priest then m.priest = true wb.log("service: the priest of the " .. mine) note(obs, m) end
  if m.priest and me(priest) then
    if not go(obs, m, front(m, mine == "alliance" and -2 or 2, 8), 1.5) then return true end
    if once(m, "p" .. part) then
      look(obs, front(m, 0, 0))
      if kind == "sermon" and turn == mine then speaks(obs, m, "sermon", nth, string.format("sermon %d of %d, %s", nth, SERMONS, mine))
      elseif kind == "amen" then speaks(obs, m, "amen", nth, "amen, " .. mine) wb.emote("pray")
      elseif kind == "prayer" then wb.emote("pray") end
    end
    return true
  end
  -- Who confesses: the first of the side whose turn it is that has not yet and is no priest.
  if kind == "confession" and turn == mine then
    local one = false                              -- somebody steps up in this part already
    for _, n in ipairs(list) do one = one or n.side == mine and n.confessed == part end
    if not m.stepped and not one then
      local called = first(list, mine, function(n) return not n.confessed and not n.priest and not (priest and n.who == priest.who) end)
      if me(called) and not m.confessed and into < 0.5 then
        m.stepped, m.confessed = part, part
        speaks(obs, m, "steps up", nth, string.format("steps up to confess %d, %s", nth, mine))
      end
    end
    if m.stepped == part then
      if go(obs, m, front(m, 0, 5), 1.5) and once(m, "kneels" .. part) then look(obs, front(m, 0, 8)) wb.emote("kneel") end
      if into >= 0.4 and m.said ~= part then m.said = part speaks(obs, m, "confesses", nth, string.format("confesses %d, %s", nth, mine)) end
      return true
    end
  end
  m.stepped = m.stepped == part and part or nil
  if not go(obs, m, seat, 1.5) then return true end
  -- The congregation: each does one thing in a part, not all in one moment.
  local when = draw((obs.guid or "") .. part) * 0.4
  if kind == "sermon" and into >= when and once(m, "c" .. part) then
    down(obs, m, front(m, 0, 8))
  elseif (kind == "prayer" or kind == "amen") and into >= when and once(m, "c" .. part) then
    up(m)
    look(obs, front(m, 0, 8))
    m.pray = obs.tick + 4
  elseif m.pray and obs.tick >= m.pray then
    m.pray = nil
    wb.emote(kind == "prayer" and "kneel" or "pray")
  elseif kind == "confession" and into >= 0.7 + when / 2 and once(m, "c" .. part) then
    local answers = { "cheer", "applaud", "nod", "comfort", "laugh", "pray" }
    wb.emote(answers[1 + math.floor(draw((obs.guid or "") .. "a" .. part) * #answers)])
  end
  return true
end

-- Our own spot on the ground, so that they do not all stand on one point.
local function spot(obs, m)
  local g = obs.guid or ""
  local turn, out = draw(g .. " turn") * 2 * math.pi, math.sqrt(draw(g .. " out")) * m.r / 2
  return { map = m.map, x = m.x + out * math.cos(turn), y = m.y + out * math.sin(turn), z = m.z }
end

-- Down and back. True when there is no way back for us and it is over: then the ghost is life.lua's, which has the healer.
local function rise(obs, m, over)
  if not obs.ghost then
    if not m.down then
      m.down, m.deaths = true, (m.deaths or 0) + 1
      wb.log(string.format("brawl: down, death %d here", m.deaths))
    end
    if obs.tick % 12 == 0 then wb.release() end
    return
  end
  local body = obs.corpse
  if not (body and body.same_map) then return over end
  if body.distance > REACH then
    if travel.to(obs, { map = obs.map, x = body.x, y = body.y, z = body.z }, REACH) == "stuck" then
      if over then return true end
      if not obs.moving then wb.move_to(body.x, body.y, body.z) end
    end
  elseif (body.wait or 0) <= 0 and obs.tick % 4 == 0 then
    for _, e in ipairs(obs.errands or {}) do if e.kind == "reclaim" and e.stage == "sent" then return end end      -- asked, not answered yet
    if obs.moving then wb.stop() end
    wb.reclaim()
  end
end

-- Whom to fight: a player of the other side on the ground, near our level both ways (pvp.lua's own OVER: a 45 leaves the
-- 30s alone, not only they it), the nearest first. Not begun while we are low. One that is on us is always answered,
-- wherever it stands and whatever its level, and so is a beast.
-- While the truce lasts nobody is begun, and one of the congregation is not struck back at either; a stranger or a beast is.
-- To have us selected is no attack, whoever it is: it must truly have struck us (struck.lua, as pvp.lua asks it). A
-- newcomer of 24 may only have looked at us while we fought another (Rexxar and Thrall, 27 Dec).
local function strikers(obs, m)
  local k = type(m.struck) == "table" and m.struck or { on = {}, left = {}, hp = {} }
  m.struck = k
  if k.tick ~= obs.tick - 1 then k.hp = {} end            -- after a gap the health of before tells nothing
  k.tick = obs.tick
  local set = {}
  for _, u in ipairs((include("struck").list(obs, k, { [obs.guid] = true }, SIGHT))) do set[u.guid] = true end
  return set
end

local function foe(obs, m)
  local on, best, vain
  local struck = strikers(obs, m)
  local truce, flock_of = m.amen and obs.time < m.amen, {}
  if truce and obs.in_combat then for _, n in ipairs(flock(obs, m)) do if n.guid then flock_of[n.guid] = true end end end
  local low = pvp.low(obs)
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and (u.health or 0) > (u.is_player and 1 or 0) and u.x and not flock_of[u.guid] and not class.avoided(obs, u.guid) then
      if obs.in_combat and (u.is_player and struck[u.guid] or not u.is_player and u.targeting_me) then
        if m.vain == u.guid then vain = u
        elseif not on or (u.is_player and not on.is_player) or (u.is_player == on.is_player and u.distance < on.distance) then on = u end
      elseif u.is_player and not truce and not low and m.arrived and flat(u, m) <= m.r and math.abs(u.level - obs.level) < pvp.OVER then
        if m.vain == u.guid then vain = u
        elseif not best or u.distance < best.distance then best = u end
      end
    end
  end
  return on or best or vain
end

local function fight(obs, m, u)
  if m.foe ~= u.guid or not m.hurt or u.health < m.hurt then m.foe, m.hurt, m.since = u.guid, u.health, obs.tick
  elseif obs.tick - m.since > IN_VAIN then m.vain, m.foe = u.guid, nil end
  if u.is_player then show(obs, m, "brawl") end
  return class.fight(obs, u)
end

-- A chance group of two or three of ours (band.lua) is left for it. A larger one, a company called for something, or a
-- group with a person in it is not. Of 61 Horde of 40 to 49 thirty were in such small groups (Tirion's count, 27 Dec).
local function free_of(obs)
  local party = obs.party or {}
  if #party == 0 then return true end
  if #party > 2 or include("company").on() then return false end
  for _, p in ipairs(party) do if not (p.name and wb.is_ours and wb.is_ours(p.name)) then return false end end
  return true
end

local function finish(obs, m, why)
  wb.log(string.format("brawl: home, %s, %d deaths here in %.0f min", why, m.deaths or 0, (obs.time - m.joined) / 60))
  if m.shown and rawget(wb, "show") then wb.show() end
  note(obs, m, true)
  up(m)
  memory.brawl_ground = nil
  wb.stop_attack()
  return false
end

function M.step(obs, busy)
  local m = state()
  if not (m and obs.time) then return false end
  local over = m.off and "called off" or obs.time >= m.till and "it is over" or nil
  if not m.joined then
    if over then memory.brawl_ground = nil return false end
    if obs.tick % 20 ~= 0 then return false end
    m.place = place(obs, m)
    m.why = obs.map ~= m.map and "on another map" or not of_level(m, obs.level) and "not of the levels called" or
            m.place >= m.share and "not our turn" or (obs.dead or obs.ghost) and "dead" or obs.in_combat and "in a fight" or
            not free_of(obs) and "in a group" or busy and busy() or nil
    if not m.why then
      for _, f in ipairs(obs.battlefields or {}) do
        if f.status == "queued" or f.status == "invited" or f.status == "active" then m.why = "in a battleground's queue" end
      end
    end
    if m.why then return false end
    m.joined = obs.time
    note(obs, m)
    wb.log(string.format("brawl: off to %.0f %.0f, %.0f yd, place %.2f of share %.2f", m.x, m.y, flat(obs, m), m.place, m.share))
  end
  -- A fight life.lua was watching is not its any more, or it counts it as lost at the next death it sees (Rexxar, 27 Dec).
  if type(memory.life) == "table" then memory.life.fight = nil end
  -- What a way must go round, said again as resident.lua does further down, where we do not come: for a ghost nothing is,
  -- or it would be led round the very place where it died.
  if obs.tick % 8 == 0 then travel.beware(obs, nil) end
  if #(obs.party or {}) > 0 and obs.tick % 20 == 0 then wb.leave_party() end
  if obs.dead or obs.ghost then
    if rise(obs, m, over ~= nil) then return finish(obs, m, over .. ", a ghost with no way to its body") end
    return true
  end
  m.down = nil
  if obs.map ~= m.map then return finish(obs, m, "on another map") end
  local u = not (over and not obs.in_combat) and foe(obs, m) or nil
  if u then
    m.sits = nil
    fight(obs, m, u)
    return true
  end
  if over and not obs.in_combat then return finish(obs, m, over) end
  local quiet = m.amen and obs.time < m.amen
  if m.amen and not quiet and not m.risen then
    m.risen = true
    up(m)
    wb.log("service: the truce is over")
  end
  if not (quiet and m.arrived) and not (wb.mounted and wb.mounted()) and (combat.upkeep(obs) or combat.support(obs)) then return true end
  local at = spot(obs, m)
  if flat(obs, m) <= m.r and not m.arrived then
    m.arrived = true
    wb.log(string.format("brawl: here, after %.0f s", obs.time - m.joined))
    note(obs, m)
  end
  if quiet and m.arrived then
    if wb.mounted and wb.mounted() then wb.dismount() return true end
    return worship(obs, m)
  end
  local how = travel.to(obs, at, 5)
  if how == "stuck" and not m.arrived then return finish(obs, m, "no way there") end
  return true
end

return M
