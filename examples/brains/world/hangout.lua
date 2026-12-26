-- Time off, for the teams between their raids, runs and matches: not in the
-- starting places, which belong to the newborn, and not all on one point.
--
--   local hangout = include("world/hangout")
--   hangout.step(obs)          -- every tick there is nothing better to do; true when it used the tick
--   hangout.leave()            -- optional: drops what it was at (a match, a pull)
--
-- As a policy of its own: world/offduty.lua.
--
-- Where: about the place we stand in when the time off begins. What is there
-- to be had is looked up each time we move on: chairs, fires, the innkeeper's
-- bar, a tree put up for the season, a circle in the open, an edge with a view
-- and the water's edge. Nothing is listed here; hangout_places.lua holds the
-- numbers, the words and any spot added by hand. An inn near by is visited
-- now and then. Four to thirteen minutes in one place, then another.
--
-- Circles: everybody works out the same middle and the same six places about
-- it, takes one that is free, and faces the middle. Nothing is said for it.
--
-- In a starting place: off to a town of our side (the nearest with a bank, else the
-- nearest inn), and that is where we hang out from then on.
--
-- It never starts a fight and touches nothing that is anybody's: no creature, chest or
-- node. Whoever attacks us is answered, for as long as they do.
--
-- Cost: nearly every tick ends after a few comparisons. It looks round twice a second under way,
-- once in two seconds in place, and for a new place once in some minutes.
local P = include("world/hangout_places")
local M = {}

local SLOTS = 6                  -- places about a middle
local LOOK, THINK = 2, 8         -- ticks between two looks: under way, in place
local WAY = 480                  -- ticks: no way to a place takes longer, but for a stroll
local GONE = 40                  -- ticks not asked: something else had us, begin afresh
local CELL = 15                  -- yards between two middles in the open
local TOWN = 25                  -- yards from an inn: there

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- 0 .. 1 from a text: the same everywhere for the same text.
local function chance(text)
  local h = 7
  for i = 1, #text do h = (h * 31 + string.byte(text, i)) % 1000003 end
  for _ = 1, 2 do h = (h * (h % 9973 + 7) + 104729) % 1000003 end
  return h % 10000 / 10000
end

local function state(obs)
  local s = memory.hangout
  if type(s) ~= "table" or type(s.tick) ~= "number" or s.tick > obs.tick then
    s = { tick = obs.tick, n = 0, phase = math.floor(chance(tostring(obs.guid)) * THINK) }
    memory.hangout = s
  end
  return s
end

-- Our own dice: another number each time, and not our neighbour's.
local function roll(obs, s)
  s.n = (s.n or 0) + 1
  return chance(tostring(obs.guid) .. ":" .. s.n .. ":" .. obs.tick)
end
local function between(obs, s, range) return range[1] + (range[2] - range[1]) * roll(obs, s) end
local function one_of(obs, s, list) return list[math.floor(roll(obs, s) * #list) + 1] end

local function has_word(name, words)
  for _, w in ipairs(words) do if string.find(name or "", w, 1, true) then return true end end
  return false
end

-- Somebody (or some creature) on this point already.
local function taken(obs, x, y, z, within)
  for _, u in ipairs(obs.units or {}) do
    if u.guid ~= obs.guid and not u.dead and math.abs(u.z - z) < 3 and (u.x - x) ^ 2 + (u.y - y) ^ 2 < within ^ 2 then return true end
  end
  return false
end
local function people(obs, x, y, within)
  local n = 0
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and not u.dead and (u.x - x) ^ 2 + (u.y - y) ^ 2 < within ^ 2 then n = n + 1 end
  end
  return n
end

-- ---------------------------------------------------------- the places

-- The middles in the open lie on a grid, one in four of its points, so that all see the same ones.
local function open_middles(obs, base)
  local list, reach = {}, math.min(P.range, 50)
  local steps = math.floor(reach / CELL)
  local ci, cj = math.floor(base.x / CELL), math.floor(base.y / CELL)
  for i = ci - steps, ci + steps do
    for j = cj - steps, cj + steps do
      if chance("open" .. i .. ":" .. j) < 0.25 then
        list[#list + 1] = { kind = "open", x = i * CELL, y = j * CELL, z = base.z, loose = true }
      end
    end
  end
  return list
end

-- What a point of the ground is good for: { kind = "shore" | "view", face = } or nil.
-- The water's edge: water a few yards ahead, a yard deep or more. A view: outdoors, no ground to walk on ahead
-- for eight yards, and nothing in the line of sight for twenty: a cliff, a wall's top, a railing.
local function outlook(x, y, z)
  for k = 0, 7 do
    local a = k * math.pi / 4
    local cx, cy = math.cos(a), math.sin(a)
    for _, down in ipairs({ 1, 4 }) do
      local deep, top = wb.water(x + cx * 7, y + cy * 7, z - down)
      if type(deep) == "number" and deep >= 1 and top <= z + 0.5 then return { kind = "shore", x = x, y = y, z = z, face = a } end
    end
    if not wb.walkable(x + cx * 5, y + cy * 5, z, 2.5) and not wb.walkable(x + cx * 9, y + cy * 9, z, 2.5) and
       wb.sight(x, y, z, x + cx * 20, y + cy * 20, z) == true and wb.outdoors(x, y, z) == true then
      return { kind = "view", x = x, y = y, z = z, face = a }
    end
  end
  return nil
end

-- All there is about `base`, by kind: { chair = { place, ... }, ... }.
local function places(obs, s, base)
  local by = {}
  local function add(p) by[p.kind] = by[p.kind] or {} table.insert(by[p.kind], p) end
  local function near(p) return flat(p, base) <= P.range and math.abs(p.z - base.z) <= 25 end
  for _, g in ipairs(wb.objects and wb.objects(P.range + flat(obs, base)) or {}) do
    if near(g) then
      if g.type == 7 then
        if not has_word(g.name, P.not_seats) then add({ kind = "chair", x = g.x, y = g.y, z = g.z, guid = g.guid }) end
      elseif g.type == 8 and has_word(g.name, P.fires) then add({ kind = "fire", x = g.x, y = g.y, z = g.z })
      elseif g.type == 5 and has_word(g.name, P.trees) then add({ kind = "tree", x = g.x, y = g.y, z = g.z }) end
    end
  end
  for _, n in ipairs(wb.services and wb.services(0x10000, 0, 3) or {}) do
    if near(n) then add({ kind = "keeper", x = n.x, y = n.y, z = n.z }) end
  end
  for _, p in ipairs(P.spots) do
    if p.map == obs.map and near(p) then add({ kind = "spot", x = p.x, y = p.y, z = p.z, face = p.face, alone = not p.r, r = p.r }) end
  end
  for _, p in ipairs(open_middles(obs, base)) do add(p) end
  if wb.walkable and wb.water and wb.sight and wb.outdoors then
    for _ = 1, 8 do
      local a, r = roll(obs, s) * 2 * math.pi, math.sqrt(roll(obs, s)) * math.min(P.range, 60)
      local x, y, z = wb.walkable(base.x + r * math.cos(a), base.y + r * math.sin(a), base.z, 6)
      if x and not wb.water(x, y, z) then
        local p = outlook(x, y, z)
        if p then add(p) end
      end
    end
  end
  return by
end

-- Our own place about a middle, or nil: a free one of the six, on the middle's own floor and with nothing between.
local function slot(obs, s, p)
  local mid = p
  if p.loose then
    local x, y, z = wb.walkable(p.x, p.y, p.z, 6)
    if not x then return nil end
    mid = { x = x, y = y, z = z }
  end
  local r = p.r or P.circle[p.kind]
  local most = P.company[1] + math.floor(chance("company" .. math.floor(p.x) .. ":" .. math.floor(p.y)) * (P.company[2] - P.company[1] + 1))
  if people(obs, mid.x, mid.y, r + 1.5) >= most then return nil end
  local first = math.floor(roll(obs, s) * SLOTS)
  for i = 0, SLOTS - 1 do
    local a = ((first + i) % SLOTS) * 2 * math.pi / SLOTS
    local x, y, z = wb.walkable(mid.x + r * math.cos(a), mid.y + r * math.sin(a), mid.z, 2)
    if x and math.abs(z - mid.z) <= 3 and not taken(obs, x, y, z, 1.3) and not (wb.water and wb.water(x, y, z)) and
       wb.sight(x, y, z, mid.x, mid.y, math.max(mid.z, z)) ~= false then
      return { kind = p.kind, x = x, y = y, z = z, face = math.atan2(mid.y - y, mid.x - x) }
    end
  end
  return nil
end

-- One of them as a place for us, or nil.
local function claim(obs, s, p)
  if s.at and flat(p, s.at) < 6 then return nil end                 -- where we have just been
  if s.bad and s.bad[string.format("%d:%d", p.x, p.y)] then return nil end
  if p.kind == "chair" then return not taken(obs, p.x, p.y, p.z, 1) and p or nil end
  if p.kind == "view" or p.kind == "shore" or p.alone then return not taken(obs, p.x, p.y, p.z, 1.5) and p or nil end
  return slot(obs, s, p)
end

local function choose(obs, s, base)
  local by, sum = places(obs, s, base), 0
  for kind in pairs(by) do sum = sum + (P.weights[kind] or 0) end
  for _ = 1, 6 do
    local left, kind = roll(obs, s) * sum, nil
    for _, k in ipairs({ "chair", "fire", "keeper", "tree", "open", "view", "shore", "spot" }) do      -- not pairs: the order is not the same each time
      if by[k] then
        kind, left = k, left - (P.weights[k] or 0)
        if left <= 0 then break end
      end
    end
    if not kind then return nil end
    -- Of three, the one with company: circles of one are no circles.
    local best, most
    for _ = 1, 3 do
      local p = one_of(obs, s, by[kind])
      local mine = claim(obs, s, p)
      local n = mine and people(obs, p.x, p.y, 7) or 0
      if mine and (not most or n > most) then best, most = mine, n end
    end
    if best then return best end
  end
  return nil
end

-- ---------------------------------------------------------- out of the starting places

function M.starting_place(map, x, y)
  for _, p in ipairs(P.starts) do
    if p.map == map and (x - p.x) ^ 2 + (y - p.y) ^ 2 < p.r ^ 2 then return p end
  end
  return nil
end

-- The town to leave for: the nearest inn with a bank by it, else the nearest inn.
local function town(obs, s)
  local banks = wb.services and wb.services(0x20000, 0, 64) or {}
  local best, least
  local travel = include("world/travel")
  for _, inn in ipairs(wb.services and wb.services(0x10000, 0, 64) or {}) do
    local d = flat(obs, inn)
    local shut = s.shut and s.shut[inn.entry]
    if d <= P.village and not (shut and obs.tick >= shut and obs.tick - shut < 4800) and
       not M.starting_place(obs.map, inn.x, inn.y) and not travel.lifted(obs.map, inn.x, inn.y) then
      if d <= P.city then
        for _, b in ipairs(banks) do if flat(b, inn) < 300 then d = d - 100000 break end end
      end
      if not least or d < least then best, least = inn, d end
    end
  end
  return best and { map = obs.map, x = best.x, y = best.y, z = best.z, entry = best.entry } or nil
end

local function walk_out(obs, s)
  if not s.road then
    if s.waits and obs.tick >= s.waits and obs.tick - s.waits < 240 then return false end
    s.road = town(obs, s)
    if not s.road then
      s.waits = obs.tick
      return false
    end
    wb.log(string.format("hangout: out of the starting place, %d yd to an inn", flat(obs, s.road)))
  end
  local travel, class = include("world/travel"), include("class")
  local left = flat(obs, s.road)
  if left > 40 and class.travel and class.travel(obs, { remaining = left }) then return true end
  local how = travel.to(obs, s.road, 5)
  if how == "there" or left <= TOWN and math.abs(obs.z - s.road.z) < 8 then
    s.base = { map = obs.map, x = s.road.x, y = s.road.y, z = s.road.z }
    s.road, s.job = nil, nil
    wb.log("hangout: in town; this is our place from now on")
  elseif how == "stuck" then
    s.shut = s.shut or {}
    s.shut[s.road.entry] = obs.tick
    wb.log("hangout: no way to that inn, another")
    s.road = nil
  end
  return true
end

-- ---------------------------------------------------------- trouble

-- Only who is on us: in the fight, and with us for its target.
local function on_us(u)
  return u.targeting_me and not u.dead and (u.hostile or not u.is_player and math.floor((u.unit_flags or 0) / 0x80000) % 2 == 1)
end
local function defend(obs, s)
  local combat = include("combat")
  local foe = combat.pick(obs, on_us, 40)
  if not foe then return false end
  s.job, s.fought = nil, true
  combat.fight(obs, foe)
  return true
end

local function body(obs)
  if obs.tick % 12 ~= 0 then return true end
  if not obs.ghost then wb.release()
  elseif obs.corpse and obs.corpse.same_map then
    if obs.corpse.distance > 30 then
      if not obs.moving then wb.move_to(obs.corpse.x, obs.corpse.y, obs.corpse.z) end
    elseif (obs.corpse.wait or 0) <= 0 then wb.reclaim() end
  end
  return true
end

-- ---------------------------------------------------------- there

local function act(obs, s, job)
  local crowd = people(obs, obs.x, obs.y, 20)
  s.next = obs.time + math.max(between(obs, s, P.every), crowd * P.each)
  local seen = memory.emotes                                          -- emotes.lua keeps the minute between two
  local last = type(seen) == "table" and seen.last
  if last and obs.tick >= last and obs.tick - last < 240 or obs.casting_spell then return end
  if s.danced then                                                    -- a dance goes on until one moves
    s.danced = nil
    wb.step(job.x, job.y, job.z)
    s.turn = obs.tick + 6
    return
  end
  local list = P.acts[job.kind]
  if not list then return end
  local what = one_of(obs, s, list)
  if what == s.did then what = one_of(obs, s, list) end
  if what == s.did or what == "dance" and s.sits then return end
  local near, least
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile == false and not u.dead and u.distance <= 7 and (not least or u.distance < least) then near, least = u.guid, u.distance end
  end
  if (what == "talk" or what == "toast" or what == "flirt" or what == "agree") and not near then return end
  local ok
  if near and what ~= "dance" and what ~= "drink" and what ~= "eat" and what ~= "yawn" then ok = wb.emote(what, near) else ok = wb.emote(what) end
  if not ok then return end
  s.did = what
  if type(seen) == "table" then seen.last, seen.did = obs.tick, what end
  if what == "dance" then
    -- Beside the place, so that the step back to it ends the dance.
    s.danced, s.next = true, obs.time + between(obs, s, { 25, 60 })
  end
end

local function settle(obs, s, job)
  job.here, s.at = obs.tick, { x = job.x, y = job.y }
  s.till, s.next = obs.time + between(obs, s, P.stay), obs.time + between(obs, s, { 15, P.every[2] })
  s.sits, s.danced, s.tries = nil, nil, 0
  if job.kind == "chair" then
    wb.use_object(job.guid)
    s.sits = true
  else
    wb.face(job.face or 0)
    if roll(obs, s) < (P.sit[job.kind] or 0) then s.sit_at = obs.tick + 12 end
  end
  wb.log(string.format("hangout: at a place, %s, for %d s", job.kind, s.till - obs.time))
end

local function drop(obs, s, job, why)
  s.bad = s.bad or {}
  s.bads = (s.bads or 0) + 1
  if s.bads > 60 then s.bad, s.bads = {}, 1 end
  s.bad[string.format("%d:%d", job.x, job.y)] = why
  s.job, s.tries = nil, (s.tries or 0) + 1
  s.rest = obs.tick + math.min(s.tries, 10) * 16
end

-- Under way. The route is looked at before it is walked: none round half the town for a chair next door.
local function go(obs, s, job)
  if not job.asked then job.asked = obs.tick end
  local far = flat(obs, job)
  if far <= (job.kind == "chair" and 2.5 or 0.8) and math.abs(obs.z - job.z) < 4 then
    if job.stroll then
      s.base = { map = obs.map, x = job.x, y = job.y, z = job.z, home = job.home }
      s.job = nil
      return
    end
    if taken(obs, job.x, job.y, job.z, job.kind == "chair" and 0.8 or 0.7) then return drop(obs, s, job, "taken") end
    return settle(obs, s, job)
  end
  if obs.tick - job.asked > WAY * (job.stroll and 3 or 1) then return drop(obs, s, job, "too long") end
  if not job.off then
    local way, why = wb.path(job.x, job.y, job.z)
    if not way then
      if not string.find(tostring(why), "planning", 1, true) or obs.tick - job.asked > 60 then drop(obs, s, job, tostring(why)) end
      return
    end
    if way.partial or way.length > far * 3 + 60 then return drop(obs, s, job, "a long way round") end
    job.off = 0
  end
  if not obs.moving then
    if job.off >= 4 then return drop(obs, s, job, "stopped short") end
    job.off = job.off + 1
    wb.move_to(job.x, job.y, job.z)
  end
end

-- Now and then an inn near by, or from there back to where we were.
local function stroll(obs, s)
  local home = s.base.home
  local to = home
  if not to then
    for _, n in ipairs(wb.services and wb.services(0x10000, 0, 6) or {}) do
      local d = flat(obs, n)
      if d <= P.stroll and flat(s.base, n) > P.range and roll(obs, s) < 0.6 then to = n break end
    end
  end
  if not to then return nil end
  local a = roll(obs, s) * 2 * math.pi
  local x, y, z = to.x + 4 * math.cos(a), to.y + 4 * math.sin(a), to.z
  if not home then home = { x = s.base.x, y = s.base.y, z = s.base.z } else home = nil end
  return { kind = "stroll", stroll = true, home = home, x = x, y = y, z = z }
end

function M.leave()
  local s = memory.hangout
  if type(s) == "table" then s.job, s.till = nil, nil end
end

function M.step(obs)
  local s = state(obs)
  local tick = obs.tick
  if tick - s.tick > GONE then s.job, s.rest = nil, nil end
  s.tick = tick
  if obs.dead or obs.ghost then s.job = nil return body(obs) end
  if obs.in_combat then return defend(obs, s) end
  if s.fought then                                                   -- the swing does not outlast the fight
    s.fought = nil
    wb.stop_attack()
  end
  if s.road then
    if s.road.map == obs.map then return walk_out(obs, s) end
    s.road = nil
  end
  local job = s.job
  if (tick + s.phase) % ((job and job.here or not job) and THINK or LOOK) ~= 0 then return job ~= nil end

  -- Where we hang out: here, unless here is the newborn's.
  local base = s.base
  if not base or base.map ~= obs.map or flat(base, obs) > P.range + 80 and not (job and job.stroll) then
    if M.starting_place(obs.map, obs.x, obs.y) then return walk_out(obs, s) end
    base = { map = obs.map, x = obs.x, y = obs.y, z = obs.z }
    s.base, s.job, s.at, s.bad, job = base, nil, nil, nil, nil
    s.rest = tick + math.floor(chance(tostring(obs.guid) .. "first") * P.first * 4)
  end

  if job and job.here then
    if flat(job, obs) > 6 then s.job = nil return false end            -- moved by somebody or something
    if job.kind == "chair" and not job.sat and tick - job.here >= 12 then
      if flat(job, obs) > 1.2 then drop(obs, s, job, "no seat") s.sits = nil return true end      -- somebody was quicker
      job.sat = true
    end
    if s.turn and tick >= s.turn then s.turn = nil wb.face(job.face or 0) end
    if s.sit_at and tick >= s.sit_at then s.sit_at, s.sits = nil, true wb.sit() end
    if obs.time >= (s.till or 0) then
      s.job, s.sit_at, s.turn = nil, nil, nil
      if s.sits then s.sits = nil wb.stand() end
      s.rest = tick + 2
    elseif obs.time >= (s.next or 0) then act(obs, s, job) end
    return true
  end
  if job then go(obs, s, job) return true end
  if s.rest and tick < s.rest and s.rest - tick <= 400 then return false end
  if roll(obs, s) < P.strolls and s.at then s.job = stroll(obs, s) end
  s.job = s.job or choose(obs, s, base)
  if not s.job then s.rest = tick + 80 end
  return s.job ~= nil
end

return M
