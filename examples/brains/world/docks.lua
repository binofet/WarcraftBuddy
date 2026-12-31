-- A while with a line in the water at a town's docks, between two things to do (the owner, 31 Dec 2026: "Get some folks
-- fishing there"). Which towns, and from where: dock_places.lua. How one fishes: fishing.lua, and ten minutes of an hour
-- are its own numbers (M.SPELL, M.PAUSE).
--
--   local docks = include("world/docks")
--   if docks.step(obs, o) then return end     -- true when it used the tick; elsewhere it costs one comparison
--   docks.on()                                -- at it?
--   docks.leave(obs)                          -- something better to do
--
-- o: keep (copper not to be spent), safe(place) (false: not there), turns (true: only in one's own ten minutes of the hour,
-- by the guid, so that of a crowd that is always there a sixth fishes at any time and never all of them), sells (true: one
-- without the price of lesson and pole sells one thing to eat out of its bags for it).
--
-- Each takes the free spot nearest to it, so that they stand in a row along the rail. Taken ones are known by a board, for
-- a crowd hides our own side from obs.units.
local PLACES = include("world/dock_places")
local M = {}

local BOARD = "docks"
local LOOK = 40                 -- ticks between two looks whether to begin: as often as fishing.lua goes through its lists
local WARES, ASKS = 24, 3       -- ticks a merchant is given to answer, and how often he is asked: fishing.lua's errand

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function number(guid) return tonumber(string.sub(tostring(guid or "0"), -6), 16) or 0 end

local function town(obs)
  for _, p in ipairs(PLACES) do
    if p.map == obs.map and (obs.x - p.x) ^ 2 + (obs.y - p.y) ^ 2 < p.r ^ 2 then return p end
  end
end

-- Neighbours in a roster have neighbouring guids: steps of 2,225 seconds (the hour by the golden section) set them well apart.
local function my_turn(obs, fishing)
  local hour = fishing.SPELL + fishing.PAUSE
  return (obs.time + number(obs.guid) * 2225) % hour < fishing.SPELL
end

local function pick(obs, p, o, fishing)
  local taken = {}
  for _, name in ipairs(wb.posters and wb.posters(BOARD) or {}) do
    local note = wb.posted(BOARD, name)
    if type(note) == "table" and type(note.key) == "string" and type(note.till) == "number" and note.guid ~= obs.guid and obs.time < note.till then taken[note.key] = true end
  end
  local best, least
  for i, q in ipairs(p.spots) do
    local spot = { x = q[1], y = q[2], z = q[3], face = q[4], map = p.map, key = p.name .. " " .. i, fails = 0 }
    local d = apart(obs, spot)
    if not taken[spot.key] and (not least or d < least) and not fishing.shut(obs, spot.key) and not (o.safe and not o.safe(spot)) then
      local free = true                                  -- of whoever is no fisherman: half the way to the next spot
      for _, u in ipairs(obs.units or {}) do if u.guid ~= obs.guid and not u.dead and apart(u, spot) < 2 then free = false break end end
      if free then best, least = spot, d end
    end
  end
  return best, least
end

-- The one thing to eat or drink that brings what is lacking, the cheapest such. Never gear, potions or costumes.
local function ware(lacking)
  local best
  for _, item in ipairs(wb.items and wb.items() or {}) do
    local f = not item.worn and (item.sell_price or 0) >= lacking and wb.item(item.entry)
    if f and f.class == 0 and f.subclass == 5 and (not best or item.sell_price < best.sell_price) then best = item end
  end
  return best
end

-- To the seller of poles, who buys as well. True while at it, nil when sold, false when it cannot be.
local function sale(obs, d, p, fishing)
  if obs.money >= d.need then return nil end
  local seller
  for _, n in ipairs(wb.sellers and wb.sellers(fishing.POLE, 30) or {}) do
    if apart(n, p) < p.r then seller = n break end       -- nearest first
  end
  if not seller then return false end
  local unit
  for _, u in ipairs(obs.units or {}) do if u.entry == seller.entry and not u.dead then unit = u break end end
  if not unit or unit.distance > 4.5 then                -- fishing.lua's yards at a trader
    local how = include("world/travel").to(obs, unit or seller, unit and 4 or 6)
    if how == "there" and unit then wb.approach(unit.guid, 3) return true end
    return how ~= "stuck" and how ~= "there"
  end
  if obs.moving then wb.stop() return true end
  if d.asked and obs.tick - d.asked < WARES then
    local list = wb.vendor_items()
    if not d.sold and list and list.npc == unit.guid then
      local item = ware(d.need - obs.money)
      if not item then return false end
      wb.log(string.format("docks: one %s sold for %d c, for the lesson and the pole", item.name or item.entry, item.sell_price))
      wb.sell(item.guid, 1)
      d.sold = true
    end
    return true
  end
  d.asks, d.asked, d.sold = (d.asks or 0) + 1, obs.tick, nil
  if d.asks > ASKS then return false end
  wb.vendor(unit.guid)
  return true
end

local function stat() return type(memory.fishing) == "table" and type(memory.fishing.stat) == "table" and memory.fishing.stat or {} end

function M.on() return type(memory.docks) == "table" end

function M.leave(obs)
  local d = memory.docks
  if type(d) ~= "table" then return end
  memory.docks = nil
  if wb.post then wb.post(BOARD, nil) end
  include("fishing").stop(obs)
  local s = stat()
  wb.log(string.format("docks: left %s after %.0f s, %d casts, %d bites", tostring(d.town), (obs.tick - (d.since or obs.tick)) / 4,
                       (s.casts or 0) - (d.casts or 0), (s.bites or 0) - (d.bites or 0)))
end

local function claim(obs, d, fishing)
  if wb.post then wb.post(BOARD, { guid = obs.guid, key = d.spot.key, till = obs.time + fishing.SPELL }) end
end

local function begin(obs, p, o)
  if obs.tick % LOOK ~= number(obs.guid) % LOOK or not obs.time then return false end
  local fishing = include("fishing")
  if fishing.on() or fishing.pausing(obs) or o.turns and not my_turn(obs, fishing) or obs.free_slots < 2 then return false end
  local cost = fishing.cost(obs)
  local need = cost > 0 and cost + (o.keep or 0) or 0
  local poor = need > (obs.money or 0)
  if poor and not (o.sells and ware(need - obs.money)) then return false end
  local spot, far = pick(obs, p, o, fishing)
  if not spot then return false end
  local s = stat()
  memory.docks = { town = p.name, spot = spot, since = obs.tick, sell = poor or nil, need = need, casts = s.casts, bites = s.bites }
  claim(obs, memory.docks, fishing)
  wb.log(string.format("docks: some fishing at %s, spot %s, %.0f yd%s", p.name, spot.key, far, cost > 0 and ", the lesson or the pole first" or ""))
  return true
end

function M.step(obs, o)
  local p = town(obs)
  local d = memory.docks
  if not p or obs.dead or obs.ghost or obs.in_combat then
    if d then M.leave(obs) end
    return false
  end
  o = o or {}
  if type(d) ~= "table" or type(d.spot) ~= "table" or type(d.since) ~= "number" or obs.tick < d.since then
    memory.docks = nil
    return begin(obs, p, o)
  end
  local fishing = include("fishing")
  if d.sell then
    local how = sale(obs, d, p, fishing)
    if how then return true end
    if how == false then
      wb.log("docks: nothing sold, so no lesson and no pole")
      fishing.pause(obs)
      M.leave(obs)
      return false
    end
    d.sell = nil
    claim(obs, d, fishing)                               -- the ten minutes begin now
  end
  local q = { near = 2 * p.r, keep = o.keep, safe = o.safe, calm = true, spot = d.spot }
  if fishing.may(obs, q) and fishing.hobby(obs, q) then return true end
  if obs.in_combat then return false end
  fishing.pause(obs)
  M.leave(obs)
  return false
end

return M
