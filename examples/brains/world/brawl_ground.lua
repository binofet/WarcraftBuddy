-- A brawl on a named ground (world/brawl_ground.lua): residents of both sides who feel like it walk there, fight the
-- players of the other side on sight, run back as ghosts, and go on with their lives when it ends. The owner, 27 Dec 2026:
-- "a brawl ... non-stop ... near the church". Nobody is moved or given anything, and no names are written here.
--
--   resident.lua: if brawl_ground.input(text) then return end          -- on_input
--                 if brawl_ground.step(obs, busy) then return "brawl" end   -- busy(): why this one cannot come now, or nil
--
--   "brawl <map> <x> <y> <z> <radius> <until, unix seconds> <share, 0 to 1> <levels, 29-34,41-48>"
--   "brawl share 0.5"   more of them, while it runs     "brawl off"   over now, for whoever hears it     "brawl why"
--
-- Who comes: each has a place in the line, the same for the whole brawl, and comes when the share reaches it. Soldiers and
-- duelists (days.lua) stand before the others; an heir's place moves with its own courage (genes.lua) against today's 1.4.
-- While one is here this file has the whole tick, so life.lua counts no death here against the town (Tirion, 27 Dec).
-- Given back alive and out of the fight only: life.lua takes a ghost it finds for a death of its own.
--
-- State is in memory.brawl_ground. It outlasts a reload, not a restart: after one they simply go on with their lives.
local M = {}

local class = include("class")
local combat = include("combat")
local pvp = include("world/pvp")
local travel = include("world/travel")
local days = include("world/days")

local COURAGE = 1.4        -- today's number: genes.lua, pvp.lua
local REACH = 28           -- yards from the body: the server gives it back within 39 (life.lua walks to 28 of it too)
local IN_VAIN = 160        -- ticks at one enemy without hurting it before another is taken: pvp.lua's own
local KEEN = { soldier = true, duelist = true }

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function state()
  local m = memory.brawl_ground
  return type(m) == "table" and type(m.till) == "number" and type(m.x) == "number" and type(m.levels) == "table" and m or nil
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
    map, x, y, z, r, till, share = tonumber(map), tonumber(x), tonumber(y), tonumber(z), tonumber(r), tonumber(till), tonumber(share)
    local bands = {}
    for lo, hi in string.gmatch(levels or "", "(%d+)%-(%d+)") do bands[#bands + 1] = { tonumber(lo), tonumber(hi) } end
    if not (map and x and y and z and r and till and share and #bands > 0) then
      error("brawl <map> <x> <y> <z> <radius> <until> <share> <levels a-b,c-d>")
    end
    -- Told again while here (another end, another share): we stay.
    local was = m and m.joined and m or {}
    memory.brawl_ground = { map = map, x = x, y = y, z = z, r = r, till = till, share = share, levels = bands,
                            joined = was.joined, deaths = was.deaths, arrived = was.arrived, shown = was.shown }
  end
  return true
end

-- Our own spot on the ground, so that they do not all stand on one point.
local function spot(obs, m)
  local g = obs.guid or ""
  local turn, out = draw(g .. " turn") * 2 * math.pi, math.sqrt(draw(g .. " out")) * m.r / 2
  return { map = m.map, x = m.x + out * math.cos(turn), y = m.y + out * math.sin(turn), z = m.z }
end

-- The camera is told while there is a fight to see, again each minute.
local function show(obs, m)
  if m.shown and obs.tick >= m.shown and obs.tick - m.shown < 240 then return end
  m.shown = obs.tick
  local f = rawget(wb, "show")
  if f then f("brawl", 120) end
end

local function rise(obs, m)
  if not obs.ghost then
    if not m.down then
      m.down, m.deaths = true, (m.deaths or 0) + 1
      wb.log(string.format("brawl: down, death %d here", m.deaths))
    end
    if obs.tick % 12 == 0 then wb.release() end
    return
  end
  local body = obs.corpse
  if not (body and body.same_map) then return end
  if body.distance > REACH then
    if travel.to(obs, { map = obs.map, x = body.x, y = body.y, z = body.z }, REACH) == "stuck" and not obs.moving then
      wb.move_to(body.x, body.y, body.z)
    end
  elseif (body.wait or 0) <= 0 and obs.tick % 4 == 0 then
    wb.reclaim()
  end
end

-- Whom to fight: a player of the other side on the ground, near our level both ways (pvp.lua's own OVER: a 45 leaves the
-- 30s alone, not only they it), the nearest first. Not begun while we are low. One that is on us is always answered,
-- wherever it stands and whatever its level, and so is a beast.
local function foe(obs, m)
  local on, best, vain
  local low = pvp.low(obs)
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and (u.health or 0) > (u.is_player and 1 or 0) and u.x and not class.avoided(obs, u.guid) then
      if u.targeting_me and obs.in_combat then
        if m.vain == u.guid then vain = u
        elseif not on or (u.is_player and not on.is_player) or (u.is_player == on.is_player and u.distance < on.distance) then on = u end
      elseif u.is_player and not low and m.arrived and flat(u, m) <= m.r and math.abs(u.level - obs.level) < pvp.OVER then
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
  if u.is_player then show(obs, m) end
  return class.fight(obs, u)
end

local function finish(obs, m, why)
  wb.log(string.format("brawl: home, %s, %d deaths here in %.0f min", why, m.deaths or 0, (obs.time - m.joined) / 60))
  if m.shown and rawget(wb, "show") then wb.show() end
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
            #(obs.party or {}) > 0 and "in a group" or busy and busy() or nil
    if not m.why then
      for _, f in ipairs(obs.battlefields or {}) do
        if f.status == "queued" or f.status == "invited" or f.status == "active" then m.why = "in a battleground's queue" end
      end
    end
    if m.why then return false end
    m.joined = obs.time
    wb.log(string.format("brawl: off to %.0f %.0f, %.0f yd, place %.2f of share %.2f", m.x, m.y, flat(obs, m), m.place, m.share))
  end
  if obs.dead or obs.ghost then rise(obs, m) return true end
  m.down = nil
  if obs.map ~= m.map then return finish(obs, m, "on another map") end
  local u = not (over and not obs.in_combat) and foe(obs, m) or nil
  if u then
    fight(obs, m, u)
    return true
  end
  if over and not obs.in_combat then return finish(obs, m, over) end
  if not (wb.mounted and wb.mounted()) and (combat.upkeep(obs) or combat.support(obs)) then return true end
  local at = spot(obs, m)
  if flat(obs, m) <= m.r and not m.arrived then
    m.arrived = true
    wb.log(string.format("brawl: here, after %.0f s", obs.time - m.joined))
  end
  local how = travel.to(obs, at, 5)
  if how == "stuck" and not m.arrived then return finish(obs, m, "no way there") end
  return true
end

return M
