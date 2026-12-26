-- A way on foot over ground where we cannot win: the other side's guards, or
-- creatures far above us. The gear comes off into the bags, we walk on until
-- we are killed, run back as a ghost, stand up at the far end of the reach
-- and go on; there we dress. (The owner, 2026-12-26: both sides do the
-- Deadmines and Ragefire; "take off all your gear and just corpse walk
-- yourself up to the entrance".) A death by a creature costs each worn piece
-- a tenth of its durability, a piece in a bag nothing.
--
-- One character and a way, no party and no dungeon in it. The caller:
--   local ground = include("dungeon/enemy_ground")      -- or include("enemy_ground") beside party.lua
--   ground.start({ map =, x =, y =, z =,                -- where to
--                  bare = { x =, y =, z = },            -- undress on coming by here; nil: at once
--                  dress = { x =, y =, z = } })         -- dress on coming by here; nil: at the end of the way
--   if ground.on() and ground.step(obs) then return end -- before anything else, alive, dead and as a ghost
--   ground.stop("why")                                  -- given up by the caller; it still dresses first
--   ground.last()                                       -- { done =, why =, deaths =, dead = } of the last way
-- step() is false while the tick is the caller's: a fight before we undress,
-- or a player on us. It never heals nor strikes. Dead on such a way it
-- releases at once, for a healer near too: in a party that is the leader's
-- word, given once for the whole stretch.
--
-- memory.enemy_ground is a table while on such a way and for as long as we
-- are dead on it: no death then is one to learn a place or a creature from.
-- The way, the stage and what is in the bags are kept over a restart.
local M = {}

local NEAR = 25       -- yards: come by a named place
local THERE = 6       -- yards: at the end of the way
local REACH = 36      -- yards from the body we stand up within; the server's own is 39
local EACH = 4        -- yards between two places asked about for standing up
local PIECE = 3       -- ticks between two pieces off or on
local TRIES = 4       -- tries for one piece, then it stays where it is
local STEP = 10       -- yards nearer, or a death brought us nothing
local VAIN = 3        -- such deaths in a row, and it is given up
local WORN = 0.30     -- of its durability, on any piece: given up, the way home is still to be fought
local LONG = 3600     -- seconds undressed at most
local LOST = 240      -- ticks without a way before it is given up
local AFTER = 2400    -- ticks to stand up and dress once it is given up
local GHOST = 1200    -- ticks as a ghost and no nearer the body: handed back dead, the caller's rules know a spirit healer

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function place(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" end
local function say(s) wb.log("enemy ground: " .. s) end

local function sound(g)
  if type(g) ~= "table" or not place(g.to) or type(g.map) ~= "number" or type(g.deaths) ~= "number" or type(g.vain) ~= "number" then return nil end
  if g.stage ~= "dressed" and g.stage ~= "bare" and g.stage ~= "last" then return nil end
  if type(g.off) ~= "table" then g.off = {} end
  if g.bare ~= nil and not place(g.bare) then g.bare = nil end
  if g.dress ~= nil and not place(g.dress) then g.dress = nil end
  return g
end

-- What a restart must not lose, and nothing else.
local function keep(g)
  if not (wb.keep and wb.kept) then return end
  local k = wb.kept()
  k = type(k) == "table" and k or {}
  k.enemy_ground = g and { to = g.to, map = g.map, bare = g.bare, dress = g.dress, stage = g.stage, off = g.off, deaths = g.deaths, vain = g.vain,
                           left = g.left, spent = g.spent, why = g.why, done = g.done } or nil
  wb.keep(k)
end

local read_for   -- the memory the kept file was read for: once, not every tick
local function state()
  local g = sound(memory.enemy_ground)
  if g then return g end
  if read_for ~= memory then
    read_for = memory
    local k = wb.kept and wb.kept()
    g = sound(type(k) == "table" and k.enemy_ground or nil)
    memory.enemy_ground = g
    if g then say(string.format("taken up again after a restart: %s, %d pieces in the bags", g.stage, #g.off)) end
    return g
  end
  memory.enemy_ground = nil
  return nil
end

function M.on() return state() ~= nil end

function M.start(way)
  if type(way) ~= "table" or type(way.map) ~= "number" or not place(way) then return false, "no such way" end
  if state() then return false, "on such a way already" end
  local function at(p) return place(p) and { x = p.x, y = p.y, z = p.z } or nil end
  memory.enemy_ground = { to = at(way), map = way.map, bare = at(way.bare), dress = at(way.dress), stage = "dressed", off = {}, deaths = 0, vain = 0, spent = 0 }
  memory.enemy_ground_last = nil
  keep(memory.enemy_ground)
  return true
end

local function close(g, why, done)
  if g.why then return end
  g.why, g.done, g.stage, g.stop_at, g.try, g.points = why, done or false, "last", nil, nil, nil
  keep(g)
  say(string.format("%s (%s), %d deaths", done and "there" or "given up", why, g.deaths))
end

function M.stop(why)
  local g = state()
  if g then close(g, tostring(why or "stopped"), false) end
end

function M.last()
  local l = memory.enemy_ground_last
  return type(l) == "table" and l or nil
end

local function over(obs, g)
  memory.enemy_ground_last = { done = g.done == true, why = g.why, deaths = g.deaths, dead = (obs.dead or obs.ghost) and true or false, bare = #g.off }
  memory.enemy_ground = nil
  keep(nil)
end

local function items(obs) return wb.items and wb.items() or obs.items or {} end

-- The pieces off, one after another. True while at it.
local function undress(obs, g)
  if g.bared then return false end
  local take_off = rawget(wb, "unequip")
  if not take_off then
    g.bared = true
    say("this client cannot take gear off: on as we are")
    return false
  end
  -- In a fight only what is in the hands can be changed: the rest at the next quiet moment.
  if g.at and obs.tick >= g.at and obs.tick - g.at < PIECE then return true end
  if type(g.try) ~= "table" then g.try = {} end
  local off = {}
  for _, p in ipairs(g.off) do off[p.g] = true end
  local more, waiting = nil, false
  for _, i in ipairs(items(obs)) do
    if i.worn and (i.max_durability or 0) > 0 and (g.try[i.guid] or 0) < TRIES then
      if not obs.in_combat or i.slot == 15 or i.slot == 16 or i.slot == 17 then more = more or i else waiting = true end
    end
  end
  if more and (obs.free_slots or 0) < 1 then
    g.bared = true
    say("the bags are full: the rest stays on")
    return false
  end
  if not more then
    if not waiting then
      g.bared = true
      say(string.format("%d pieces in the bags", #g.off))
    end
    return false
  end
  -- Written down before it is off: a restart between the two loses nothing.
  if not off[more.guid] then
    g.off[#g.off + 1] = { g = more.guid, s = more.slot }
    keep(g)
  end
  g.try[more.guid], g.at = (g.try[more.guid] or 0) + 1, obs.tick
  if obs.moving and not obs.in_combat then wb.stop() end
  take_off(more.slot)
  return true
end

-- The pieces on again. True while at it; `hands`: only what a fight allows.
local function dress(obs, g, hands)
  if #g.off == 0 then return false end
  if g.at and obs.tick >= g.at and obs.tick - g.at < PIECE then return not hands end
  if type(g.back) ~= "table" then g.back = {} end
  local held = {}
  for _, i in ipairs(items(obs)) do held[i.guid] = i end
  local left, todo = {}, nil
  for _, p in ipairs(g.off) do
    local i = held[p.g]
    if i and not i.worn then
      if (g.back[p.g] or 0) < TRIES then
        left[#left + 1] = p
        if not todo and (not hands or p.s == 15 or p.s == 16 or p.s == 17) then todo = p end
      else
        say(string.format("%s does not go on again: left in the bag", i.name or "a piece"))
      end
    end
  end
  if #left ~= #g.off then
    g.off = left
    keep(g)
  end
  if not todo then return false end
  if obs.in_combat and not hands then return false end
  g.back[todo.g], g.at = (g.back[todo.g] or 0) + 1, obs.tick
  if obs.moving and not hands then wb.stop() end
  wb.equip(todo.g, todo.s)
  return true
end

-- A player on us: never left undefended.
local function player_on(obs)
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and not u.dead and (u.targeting_me or u.target == obs.guid) and (u.distance or 99) < 40 then return u end
  end
end

-- The way ahead of `from`, in places EACH yards apart, to `yards` in all; and how long the whole of it is.
local function ahead(from, points, yards)
  local out, walked, at = {}, 0, from
  for _, p in ipairs(points) do
    local b = { x = p[1], y = p[2], z = p[3] }
    local l = gap(at, b)
    local n = math.floor(l / EACH)
    if walked <= yards then
      for i = 1, n do
        local t = i * EACH / l
        out[#out + 1] = { x = at.x + (b.x - at.x) * t, y = at.y + (b.y - at.y) * t, z = at.z + (b.z - at.z) * t, on = walked + i * EACH }
      end
      out[#out + 1] = { x = b.x, y = b.y, z = b.z, on = walked + l }
    end
    walked, at = walked + l, b
  end
  return out, walked
end

-- Of the way as last planned, what lies ahead of the place on it nearest to `p`.
local function rest_of(g, p)
  local pts = g.points
  if type(pts) ~= "table" or #pts < 2 then return nil end
  local best, near, from
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and math.max(0, math.min(1, ((p.x - a[1]) * dx + (p.y - a[2]) * dy) / l2)) or 0
    local at = { x = a[1] + t * dx, y = a[2] + t * dy, z = a[3] + t * (b[3] - a[3]) }
    local d = gap(at, p) + math.abs(at.z - (p.z or at.z))
    if not near or d < near then best, near, from = i, d, at end
  end
  local out = {}
  for i = best, #pts do out[#out + 1] = pts[i] end
  return out, from
end

-- Where to stand up: far along the way within reach of the body, and clear of
-- what is about; once given up, on whichever side has the most room.
local function rise_at(obs, g, body)
  local best, score = { x = body.x, y = body.y, z = body.z }, -1
  local pts, from = rest_of(g, body)
  local places = pts and ahead(from, pts, REACH + 10) or {}
  if g.stage == "last" then
    for _, p in ipairs(places) do p.on = 0 end
    for i = 0, 7 do
      local x, y = body.x + 30 * math.cos(i * math.pi / 4), body.y + 30 * math.sin(i * math.pi / 4)
      places[#places + 1] = { x = x, y = y, z = body.z, on = 0 }
    end
  end
  for _, p in ipairs(places) do
    if math.sqrt((p.x - body.x) ^ 2 + (p.y - body.y) ^ 2 + (p.z - body.z) ^ 2) <= REACH then
      local room = 30
      for _, u in ipairs(obs.units or {}) do
        if u.hostile and not u.dead and u.x then room = math.min(room, gap(u, p)) end
      end
      local s = p.on + 1.5 * room
      if s > score then best, score = p, s end
    end
  end
  return best
end

local function walk(obs, g, to)
  if type(g.go) ~= "table" or g.go.x ~= to.x or g.go.y ~= to.y or obs.tick < g.go.at then g.go = { x = to.x, y = to.y, at = -99, none = nil } end
  local go = g.go
  if obs.moving then go.none = nil if obs.tick - go.at < 40 then return end end
  if obs.tick - go.at < 4 then return end
  go.at = obs.tick
  if not obs.moving then go.none = go.none or obs.tick end
  wb.move_to(to.x, to.y, to.z)
end

-- Dead: released, back to the body, up at the far end of the reach.
local function dead(obs, g)
  if not g.fell then
    g.fell = obs.tick
    g.deaths = g.deaths + 1
    if g.stage ~= "last" then
      local pts, from = rest_of(g, obs)
      local left
      if pts then _, left = ahead(from, pts, 0) end
      left = left or gap(obs, g.to)
      g.vain = type(g.left) == "number" and left > g.left - STEP and g.vain + 1 or 0
      g.left = math.min(left, type(g.left) == "number" and g.left or left)
      say(string.format("death %d at %.0f %.0f, %.0f yards to go%s", g.deaths, obs.x, obs.y, left, g.vain > 0 and ", no nearer than before" or ""))
      if g.vain >= VAIN then close(g, "three deaths and no nearer", false) end
    end
    keep(g)
  end
  if not obs.ghost then
    if type(g.released) ~= "number" or obs.tick - g.released >= 20 or obs.tick < g.released then
      g.released = obs.tick
      wb.release()
    end
    return
  end
  local body = obs.corpse
  local off = body and body.same_map and gap(obs, body) or 9999
  if type(g.near) ~= "table" or off < g.near.off - 5 or off <= REACH or obs.tick < g.near.at then g.near = { off = off, at = obs.tick } end
  if obs.tick - g.near.at > GHOST then
    close(g, "no way back to the body", false)
    over(obs, g)
    return
  end
  if not body or not body.same_map then
    if obs.moving then wb.stop() end
    return
  end
  -- Chosen in sight of the body: before that nobody there is shown to us.
  if gap(obs, body) > 60 then g.rise = nil return walk(obs, g, body) end
  if not g.rise or body.wait > 0 and obs.tick - g.rise_seen >= 20 and gap(obs, g.rise) > 8 then g.rise, g.rise_seen = rise_at(obs, g, body), obs.tick end
  if gap(obs, g.rise) > 3 and not (g.go and g.go.none and obs.tick - g.go.none > 40) then return walk(obs, g, g.rise) end
  if gap(obs, body) > REACH then g.rise = { x = body.x, y = body.y, z = body.z } g.rise_seen, g.go = obs.tick, nil return walk(obs, g, body) end
  if obs.moving then return wb.stop() end
  if body.wait <= 0 and (type(g.asked) ~= "number" or obs.tick - g.asked >= 8 or obs.tick < g.asked) then
    g.asked = obs.tick
    wb.reclaim()
  end
end

function M.step(obs)
  local g = state()
  if not g then return false end
  if type(g.tick) == "number" and obs.tick >= g.tick and g.stage == "bare" then g.spent = (type(g.spent) == "number" and g.spent or 0) + math.min(obs.tick - g.tick, 40) / 4 end
  g.tick = obs.tick
  if g.stage == "last" then
    if type(g.stop_at) ~= "number" or obs.tick < g.stop_at then g.stop_at = obs.tick end
    if obs.tick - g.stop_at > AFTER then
      say("ten minutes and not dressed: handed back as we are")
      over(obs, g)
      return false
    end
  elseif g.spent > LONG and not g.why then
    close(g, "an hour of it", false)
  end
  if obs.dead or obs.ghost then dead(obs, g) return true end
  if g.fell then g.fell, g.released, g.asked, g.rise, g.go, g.points, g.near = nil, nil, nil, nil, nil, nil, nil end
  if player_on(obs) then
    dress(obs, g, true)
    return false
  end
  if g.stage == "last" then
    if obs.in_combat and #g.off > 0 then   -- struck while we dress: what a fight allows, and the caller fights
      dress(obs, g, true)
      return false
    end
    if dress(obs, g) then return true end
    over(obs, g)
    return false
  end
  if obs.map ~= g.map then close(g, "on another map", false) return true end
  if gap(obs, g.to) <= THERE and math.abs(obs.z - g.to.z) < 10 then close(g, "the end of the way", true) return true end
  if g.stage == "dressed" then
    if obs.in_combat then return false end
    if not g.bare or gap(obs, g.bare) <= NEAR then
      g.stage = "bare"
      keep(g)
      say("gear off, and on without a fight")
    end
  end
  if g.stage == "bare" then
    if g.dress and gap(obs, g.dress) <= NEAR then
      close(g, "past the last of them", true)
      return true
    end
    for _, i in ipairs(items(obs)) do
      if (i.max_durability or 0) > 0 and i.durability and i.durability <= i.max_durability * WORN then
        close(g, (i.name or "a piece") .. " nearly broken", false)
        return true
      end
    end
    if undress(obs, g) then return true end
  end
  if not g.points or obs.tick - (g.planned or 0) > 2400 or obs.tick < (g.planned or 0) then
    local way = wb.path and wb.path(g.to.x, g.to.y, g.to.z)
    if type(way) == "table" and type(way.points) == "table" and not way.partial then
      local pts = { { obs.x, obs.y, obs.z } }
      for _, p in ipairs(way.points) do if type(p[3]) == "number" then pts[#pts + 1] = p end end
      g.points, g.planned = pts, obs.tick
    end
  end
  walk(obs, g, g.to)
  if g.go.none and obs.tick - g.go.none > LOST then close(g, "no way on from here", false) end
  return true
end

return M
