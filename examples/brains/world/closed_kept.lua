-- Ground closed to us for players, and the leave from our town that goes with it, kept over a restart
-- (wb.keep, k.resident.closed). They live in memory (quest.lua, life.lua), which a restart empties:
-- after the ones of 25 Dec (11:59, 17:25) all residents went back at once to ground they had been
-- driven from, and had to die there again before it closed.
--
--   closed.step(obs)     -- every tick: the first after a restart puts back what is still in force
--
-- Times are kept by the wall clock (obs.time, seconds), since ticks begin again at a restart.
local quest = include("quest")
local M = {}

local HOUR, EVERY = 3600, 1200        -- seconds a closing lasts at most; ticks between two writes for the counts alone
local MOST = 8                        -- grounds kept: the newest
local SHUT_WINDOW = 10800             -- seconds: resident.lua's count of closed minutes
local TOWN = { "name", "entry", "faction", "map", "x", "y", "z", "from", "to", "via" }      -- via: the point a town is entered by (life.lua, to_town)

local function num(v) return type(v) == "number" end

-- What is in force now, times as wall clock. Nil when there is nothing.
local function gather(obs)
  local function wall(till) return math.floor(obs.time + (till - obs.tick) / 4 + 0.5) end
  local function live(till) return num(till) and obs.tick < till and obs.tick >= till - HOUR * 4 end
  local out, any = { ground = {}, hubs = {}, left = {} }, false
  local q = type(memory.quest) == "table" and type(memory.quest.contested) == "table" and memory.quest.contested or {}
  for i = #q, 1, -1 do
    local c = q[i]
    if type(c) == "table" and live(c.till) and num(c.map) and num(c.x) and num(c.y) and num(c.r) and #out.ground < MOST then
      out.ground[#out.ground + 1] = { map = c.map, x = math.floor(c.x), y = math.floor(c.y), r = math.floor(c.r), till = wall(c.till) }
      any = true
    end
  end
  local life = type(memory.life) == "table" and memory.life or {}
  local L = life.leave
  if type(L) == "table" and live(L.till) and type(L.from) == "string" and num(L.map) then
    local to
    if type(L.to) == "table" and L.to.name then
      to = {}
      for _, f in ipairs(TOWN) do to[f] = L.to[f] end
    end
    out.leave = { from = L.from, map = L.map, level = L.level, no_way = L.no_way, till = wall(L.till), to = to,
                  there = to and L.there == true or nil, reached = L.reached, theirs = L.theirs == L.till or nil }
    any = true
  end
  for name, till in pairs(type(life.hubs) == "table" and life.hubs or {}) do
    if live(till) then out.hubs[name], any = wall(till), true end
  end
  for name, at in pairs(type(life.left_towns) == "table" and life.left_towns or {}) do
    if num(at) and obs.tick >= at and obs.tick - at < 57600 then out.left[name], any = wall(at), true end
  end
  local s = type(memory.resident) == "table" and memory.resident or {}
  if type(s.shut) == "table" and next(s.shut) then
    out.shut, any = {}, true
    for bucket, n in pairs(s.shut) do out.shut[bucket] = n end
  end
  return any and out or nil
end

-- The same closings as at the last write? The counted minutes are left out: they change each minute.
local function mark(c)
  if not c then return "" end
  local t = {}
  for _, g in ipairs(c.ground) do t[#t + 1] = string.format("g%d:%d:%d:%d", g.map, g.x, g.y, g.r) end
  local L = c.leave
  if L then t[#t + 1] = string.format("l%s:%s:%s:%s", L.from, L.to and L.to.name or "", tostring(L.there), tostring(L.theirs)) end
  for name in pairs(c.hubs) do t[#t + 1] = "h" .. name end
  for name in pairs(c.left) do t[#t + 1] = "t" .. name end
  table.sort(t)
  return table.concat(t, " ")
end

local function put_back(obs, c)
  local function ticks(till) return num(till) and till > obs.time and till - obs.time <= HOUR and math.floor((till - obs.time) * 4) or nil end
  local n = 0
  for i = #(type(c.ground) == "table" and c.ground or {}), 1, -1 do        -- the oldest first, as they were
    local g = c.ground[i]
    local left = type(g) == "table" and ticks(g.till)
    if left and num(g.map) and num(g.x) and num(g.y) and num(g.r) then
      quest.contest({ map = g.map, tick = obs.tick }, g.x, g.y, g.r, left)
      n = n + 1
    end
  end
  memory.life = type(memory.life) == "table" and memory.life or {}
  local life, L = memory.life, c.leave
  local left = type(L) == "table" and ticks(L.till)
  if left and life.leave == nil and type(L.from) == "string" and num(L.map) then
    local to = type(L.to) == "table" and L.to or nil
    if to and not (to.name and num(to.map) and num(to.x) and num(to.y) and num(to.z)) then to = nil end
    life.leave = { from = L.from, map = L.map, level = L.level, no_way = L.no_way, till = obs.tick + left, to = to,
                   there = to and L.there or nil, reached = to and L.reached or nil }
    if L.theirs then life.leave.theirs = life.leave.till end
  end
  for name, till in pairs(type(c.hubs) == "table" and c.hubs or {}) do
    local t = ticks(till)
    if t then
      life.hubs = type(life.hubs) == "table" and life.hubs or {}
      life.hubs[name] = life.hubs[name] or obs.tick + t
    end
  end
  for name, at in pairs(type(c.left) == "table" and c.left or {}) do
    -- (Ticks begin at nought, so one left before the restart has a tick below it.)
    if num(at) and at <= obs.time and obs.time - at < 14400 then
      life.left_towns = type(life.left_towns) == "table" and life.left_towns or {}
      life.left_towns[name] = life.left_towns[name] or obs.tick - math.floor((obs.time - at) * 4)
    end
  end
  memory.resident = type(memory.resident) == "table" and memory.resident or {}
  local s = memory.resident
  if s.shut == nil and type(c.shut) == "table" then
    s.shut = {}
    for bucket, m in pairs(c.shut) do
      bucket = tonumber(bucket)
      if bucket and num(m) and obs.time - bucket * 600 < SHUT_WINDOW then s.shut[bucket] = m end
    end
  end
  if n > 0 or life.leave then
    wb.log(string.format("resident: still closed after the restart: %d grounds%s", n,
                         life.leave and string.format(", away from %s for another %.0f minutes", life.leave.from, (life.leave.till - obs.tick) / 240) or ""))
  end
end

function M.step(obs)
  if not (wb.kept and wb.keep) or not num(obs.time) or obs.time <= 0 then return end
  memory.resident = type(memory.resident) == "table" and memory.resident or {}
  local s = memory.resident
  local c = s.closed
  if type(c) ~= "table" then
    c = { mark = "", at = obs.tick }
    s.closed = c
    local k = (wb.kept() or {}).resident
    k = type(k) == "table" and k.closed
    -- A reload keeps memory: with closings in it there is nothing to put back.
    if type(k) == "table" then
      c.mark = "kept"
      if not gather(obs) then put_back(obs, k) end
    end
    return
  end
  if obs.tick % 40 ~= 17 then return end
  local now = gather(obs)
  local m = mark(now)
  if obs.tick < c.at then c.at = obs.tick end
  if m == c.mark and not (now and obs.tick - c.at >= EVERY) then return end
  local k = wb.kept() or {}
  k.resident = type(k.resident) == "table" and k.resident or {}
  k.resident.closed = now
  wb.keep(k)
  c.mark, c.at = m, obs.tick
end

return M
