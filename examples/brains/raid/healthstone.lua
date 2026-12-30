-- Healthstones for those a fight is lost with: the healers, then the tanks.
--
--   stones.run(obs, s)     out of a fight, every tick: who has none asks a warlock of ours who is near, takes
--                          the trade; a warlock hands his over and makes the next. True when it used the tick
--                          s: role, warlocks (names, in order), first (which of them we ask first), group (name -> guid),
--                          tell(name, text)
--   stones.heard(peer, w, tick)   "rj <role>" at the warlock, "rj no" at who asked
--   stones.eat(obs)        in a fight: ours, when badly hurt. True when it was pressed
--
-- Until now only the warlocks carried and ate one. A warlock can hold one at a time and each costs him a
-- Soul Shard, so he gives his away only while he has a shard left to make his own again.
local camp = include("camp")
local allies = include("raid/allies")
local M = {}
local SHARD = 6265
local HURT = 0.4         -- of our health: the warlock's own measure for his (classes/warlock.lua)
local EATEN = 480        -- ticks: a stone works every two minutes (Spell.dbc 11732)
local SAY = 80           -- ticks between two askings, and four tries, then ten minutes without: as for
local TRIES, REST = 4, 2400      -- mana potions (dungeon/share.lua)
local NEAR = 29          -- yards: as for a soulstone (raid/stone.lua)
local OPEN = 160         -- ticks a trade may stand open (dungeon/camp.lua)

local function look(obs)
  local stone, shards = nil, 0
  for _, item in ipairs(camp.holdings(obs)) do
    if item.entry == SHARD then shards = shards + (item.count or 1)
    elseif item.name and string.find(item.name, "Healthstone", 1, true) then stone = item end
  end
  return stone, shards
end

function M.eat(obs)
  if not obs.in_combat or obs.dead or obs.ghost or obs.class == 9 or obs.casting_spell or obs.health >= obs.max_health * HURT then return false end
  local at = memory.hs_eaten
  if at and obs.tick >= at and obs.tick - at < EATEN then return false end
  local stone = look(obs)
  if not stone then return false end
  memory.hs_eaten = obs.tick
  wb.use_item(stone.guid)
  wb.log(string.format("HEALTHSTONE eaten at %d of %d", obs.health, obs.max_health))
  return true
end

function M.heard(peer, w, tick)
  peer = string.lower(peer)
  if w[2] == "no" then
    memory.hs_no = memory.hs_no or {}
    memory.hs_no[peer] = tick
  elseif w[2] then
    memory.hs_asks = memory.hs_asks or {}
    memory.hs_asks[peer] = { role = w[2], tick = tick }
  end
end

-- The warlock's: healers before tanks, one trade at a time (raid/gift.lua carries it out).
local function give(obs, s)
  local asks = memory.hs_asks
  if not asks or memory.gift or obs.casting_spell or obs.tick % 4 ~= 0 then return false end
  local best
  for name, a in pairs(asks) do
    if obs.tick < a.tick or obs.tick - a.tick > 2 * SAY then asks[name] = nil
    elseif not best or a.role == "healer" and asks[best].role ~= "healer" or a.role == asks[best].role and name < best then best = name end
  end
  if not best then return false end
  local stone, shards = look(obs)
  local g = memory.hs_given or {}
  memory.hs_given = g
  if g[best] and (obs.tick < g[best].tick or obs.tick - g[best].tick >= REST) then g[best] = nil end
  if shards < 1 or g[best] and g[best].n >= TRIES then
    asks[best] = nil
    s.tell(best, "rj no")
    return false
  end
  local one = stone and s.group[best] and allies.find(obs, s.group[best])
  if not one or not one.distance or one.distance > NEAR then return false end      -- none made yet, or gone: the asking runs out
  asks[best] = nil
  g[best] = { tick = obs.tick, n = (g[best] and g[best].n or 0) + 1 }
  memory.gift = { entry = stone.entry, name = best }
  wb.log(string.format("HEALTHSTONE to %s, %d shards left", best, shards))
  return true
end

function M.run(obs, s)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  if obs.class == 9 then return give(obs, s) end
  if s.role ~= "healer" and s.role ~= "tank" then return false end
  local t, a = wb.trade and wb.trade(), memory.hs_ask
  if t and a and t.with == a.guid then
    if obs.tick < a.tick then a.tick = obs.tick end
    a.open = a.open and obs.tick >= a.open and a.open or obs.tick
    if obs.tick - a.open > OPEN then a.open = nil wb.trade_cancel() return false end
    if obs.moving then wb.stop() end
    if t.stage == "asked" then wb.trade_agree()
    elseif t.stage == "open" and t.they_accepted and not t.we_accepted and not (a.said and obs.tick >= a.said and obs.tick - a.said < 8) then a.said = obs.tick wb.trade_accept() end
    return true
  end
  if a then a.open = nil end
  if t or #s.warlocks == 0 or (obs.free_slots or 0) < 1 or a and obs.tick >= a.tick and obs.tick - a.tick < SAY or look(obs) then return false end
  local no = memory.hs_no or {}
  for i = 0, #s.warlocks - 1 do
    local name = s.warlocks[(s.first + i - 1) % #s.warlocks + 1]
    local guid = s.group[name]
    if no[name] and (obs.tick < no[name] or obs.tick - no[name] >= REST) then no[name] = nil end
    local one = guid and not no[name] and allies.find(obs, guid)
    if one and one.distance and one.distance <= NEAR and not one.dead then
      memory.hs_ask = { guid = guid, tick = obs.tick }
      s.tell(name, "rj " .. s.role)
      return false      -- said, and the tick is still ours
    end
  end
  return false
end

return M
