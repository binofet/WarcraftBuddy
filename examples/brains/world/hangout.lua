-- Time off, for the teams between their raids, runs and matches: not in the
-- starting places, which belong to the newborn, and not all on one point.
--
--   local hangout = include("world/hangout")
--   hangout.step(obs)          -- every tick there is nothing better to do; true when it used the tick
--   hangout.leave()            -- optional: drops what it was at (a match, a pull)
--   hangout.step(obs, { inn = { x =, y =, z = } })   -- inside that inn only: its chairs, its fire, its bar; no walks (tavern.lua)
--                              (within = yards, in it: nothing further off than that from its middle; with no chair there, on the floor)
--   hangout.company(obs)       -- how many of ours sit with us, and until when the first of them stays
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
-- Slow walks are half of it: through the town at a walking pace, alone or two or three side by side, with a
-- stop to look about at the bank, the auction house, the bridge. The one who sets out asks who stands near
-- (the board "strolls"); those keep beside. Only for a client with wb.walk: at a run it would be no walk.
--
-- Circles: everybody works out the same middle and the same six places about
-- it, takes one that is free, and faces the middle. Nothing is said for it.
--
-- In a starting place: off to a town of our side (the nearest with an auction house, else the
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

-- The places ours have taken, by their own notes. In a crowd obs.units does not show them: its slots go to enemies and to
-- who offers a service first, to our own side last. (Shattrath, 26 Dec: four of the Horde took one point at one fire within
-- fifty seconds; none was among the units of the others.) Read when a place is chosen and once on arrival, not each tick.
local function claims(obs, s)
  s.others = {}
  if not (wb.posters and wb.posted) then return end
  for _, name in ipairs(wb.posters("hangouts") or {}) do
    local note = wb.posted("hangouts", name)
    if type(note) == "table" and type(note.till) == "number" and type(note.at) == "number" and type(note.x) == "number" and type(note.y) == "number" and
       type(note.z) == "number" and note.guid ~= obs.guid and note.map == obs.map and obs.time < note.till then
      s.others[#s.others + 1] = note
    end
  end
end

-- Our own note: written when a place is chosen, again when we are there, and taken away when we leave it.
local function tell(obs, s)
  local job = s.job
  if job and (job.kind == "beside" or job.stroll) then job = nil end
  local told = job and (job.here and (s.sits and "seated" or "here") or "going") or nil
  if s.told == told and (not job or job.told) then return end
  s.told = told
  if not wb.post then return end
  if not job then wb.post("hangouts", nil) return end
  job.told, job.claimed = true, job.claimed or obs.time
  local till = job.here and s.till or obs.time + math.max(WAY, flat(obs, job) * 4) / 4
  wb.post("hangouts", { guid = obs.guid, map = obs.map, x = job.x, y = job.y, z = job.z, at = job.claimed, till = till, seated = told == "seated" or nil })
end

-- Somebody (or some creature) on this point already, or one of ours on its way there; with `since`, only who chose it before then.
local function taken(obs, s, x, y, z, within, since)
  for _, u in ipairs(obs.units or {}) do
    if u.guid ~= obs.guid and not u.dead and math.abs(u.z - z) < 3 and (u.x - x) ^ 2 + (u.y - y) ^ 2 < within ^ 2 then return true end
  end
  for _, o in ipairs(s.others or {}) do
    if math.abs(o.z - z) < 3 and (o.x - x) ^ 2 + (o.y - y) ^ 2 < within ^ 2 and
       (not since or o.at < since or o.at == since and tostring(o.guid) < tostring(obs.guid)) then return true end
  end
  return false
end
local function people(obs, s, x, y, within)
  local n, seen = 0, {}
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and not u.dead and (u.x - x) ^ 2 + (u.y - y) ^ 2 < within ^ 2 then n, seen[u.guid] = n + 1, true end
  end
  for _, o in ipairs(s.others or {}) do
    if not seen[o.guid] and (o.x - x) ^ 2 + (o.y - y) ^ 2 < within ^ 2 then n = n + 1 end
  end
  return n
end

-- A walking pace, or back to a run. Asked each time, not remembered: the client goes back to a run by itself
-- on another map, and when the server moves us (onto a chair).
local function pace(slow)
  local walk, walking = rawget(wb, "walk"), rawget(wb, "walking")
  if walk and walking and walking() ~= slow then walk(slow) end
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
  local function near(p) return flat(p, base) <= (base.within or base.inn and TOWN or P.range) and math.abs(p.z - base.z) <= 25 end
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
  if base.inn then return by end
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
  if people(obs, s, mid.x, mid.y, r + 1.5) >= most then return nil end
  local first = math.floor(roll(obs, s) * SLOTS)
  for i = 0, SLOTS - 1 do
    local a = ((first + i) % SLOTS) * 2 * math.pi / SLOTS
    local x, y, z = wb.walkable(mid.x + r * math.cos(a), mid.y + r * math.sin(a), mid.z, 2)
    if x and math.abs(z - mid.z) <= 3 and not taken(obs, s, x, y, z, 1.3) and not (wb.water and wb.water(x, y, z)) and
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
  if p.kind == "chair" then return not taken(obs, s, p.x, p.y, p.z, 1) and p or nil end
  if p.kind == "view" or p.kind == "shore" or p.alone then return not taken(obs, s, p.x, p.y, p.z, 1.5) and p or nil end
  return slot(obs, s, p)
end

-- On the floor of the inn, for who waits where there is no chair: any free ground there, else where we stand.
local function on_floor(obs, s, base)
  for _ = 1, 8 do                                                    -- as often as for a place in the open
    local a, r = roll(obs, s) * 2 * math.pi, math.sqrt(roll(obs, s)) * base.within
    local x, y, z = wb.walkable(base.x + r * math.cos(a), base.y + r * math.sin(a), base.z, 2)
    if x and flat({ x = x, y = y }, base) <= base.within and math.abs(z - base.z) <= 3 and not taken(obs, s, x, y, z, 1.3) and
       not (wb.water and wb.water(x, y, z)) and wb.sight(x, y, z, base.x, base.y, math.max(base.z, z)) ~= false then
      return { kind = "floor", x = x, y = y, z = z, face = math.atan2(base.y - y, base.x - x) }
    end
  end
  return { kind = "floor", own = true, x = obs.x, y = obs.y, z = obs.z, face = math.atan2(base.y - obs.y, base.x - obs.x) }
end

local function pick(obs, s, base, by)
  claims(obs, s)
  local sum = 0
  -- At an inn, first to where ours are already, whatever kind of place it is. (26 Dec, the first 24 visits: one table
  -- shared, for 106 seconds.)
  if base.inn and #s.others > 0 then
    local best, most
    for _, kind in ipairs({ "chair", "fire", "keeper" }) do
      for _, p in ipairs(by[kind] or {}) do
        local n = 0
        for _, o in ipairs(s.others) do if math.abs(o.z - p.z) < 3 and flat(o, p) <= 7 then n = n + 1 end end
        local mine = n > 0 and (not most or n > most) and claim(obs, s, p)
        if mine then best, most = mine, n end
      end
    end
    if best then return best end
  end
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
      local n = mine and people(obs, s, p.x, p.y, 7) or 0
      if mine and (not most or n > most) then best, most = mine, n end
    end
    if best then return best end
  end
  return nil
end

-- The five who wait at an inn (company.lua: within) sit on the ground where it has no chair. The Undercity's has neither
-- chair nor fire within 60 yd: of 80 waits of the Horde's that ended between 14:04 and 14:40 on 31 Dec, 77 were passed standing.
local function choose(obs, s, base)
  local by = places(obs, s, base)
  base.bare = base.within and not by.chair or nil
  return pick(obs, s, base, by) or base.bare and on_floor(obs, s, base) or nil
end

-- ---------------------------------------------------------- out of the starting places

function M.starting_place(map, x, y)
  for _, p in ipairs(P.starts) do
    if p.map == map and (x - p.x) ^ 2 + (y - p.y) ^ 2 < p.r ^ 2 then return p end
  end
  return nil
end

-- Neither a starting place, nor the road from one to the first inn, nor the wilds: Varbel, restarted half way from
-- Deathknell to Brill, took the bare hillside there for its place (26 Dec).
local function no_place(obs)
  if M.starting_place(obs.map, obs.x, obs.y) then return true end
  local inn = (wb.services and wb.services(0x10000, 0, 1) or {})[1]
  local d = inn and flat(obs, inn) or 1e9
  if d > P.wild then return true end
  for _, p in ipairs(P.starts) do
    if p.map == obs.map and flat(obs, p) < 2 * p.r then return d > 120 end
  end
  return false
end

-- The town to leave for: the nearest inn with an auction house by it, else the nearest inn. (A bank will not do:
-- Ratchet has one, and from the Valley of Trials it is nearer than Orgrimmar, over the bay.)
local function town(obs, s)
  local houses = wb.services and wb.services(0x200000, 0, 64) or {}
  local best, least
  local travel = include("world/travel")
  for _, inn in ipairs(wb.services and wb.services(0x10000, 0, 64) or {}) do
    local d = flat(obs, inn)
    local shut = s.shut and s.shut[inn.entry]
    if d <= P.village and not (shut and obs.tick >= shut and obs.tick - shut < 4800) and
       not M.starting_place(obs.map, inn.x, inn.y) and not travel.lifted(obs.map, inn.x, inn.y) then
      if d <= P.city then
        for _, b in ipairs(houses) do if flat(b, inn) < 300 then d = d - 100000 break end end
      end
      if not least or d < least then best, least = inn, d end
    end
  end
  return best and { map = obs.map, x = best.x, y = best.y, z = best.z, entry = best.entry, city = least < 0 } or nil
end

local function walk_out(obs, s)
  if not s.road then
    if s.waits and obs.tick >= s.waits and obs.tick - s.waits < 240 then return false end
    s.road = town(obs, s)
    if not s.road then
      s.waits = obs.tick
      return false
    end
    wb.log(string.format("hangout: no place for us, off to an inn, %d yd", flat(obs, s.road)))
  end
  if not s.road.city and obs.tick % 40 == 0 then                     -- a village we come by is as good as the one ahead
    local inn = wb.services(0x10000, 0, 1)[1]
    if inn and inn.entry ~= s.road.entry and flat(obs, inn) < 100 and not M.starting_place(obs.map, inn.x, inn.y) then
      s.road = { map = obs.map, x = inn.x, y = inn.y, z = inn.z, entry = inn.entry }
    end
  end
  pace(false)
  local travel, class = include("world/travel"), include("class")
  local left = flat(obs, s.road)
  if left > 40 and class.travel and class.travel(obs, { remaining = left }) then return true end
  local how = travel.to(obs, s.road, 5)
  if how == "there" or left <= TOWN and math.abs(obs.z - s.road.z) < 8 then
    s.base = { map = obs.map, x = s.road.x, y = s.road.y, z = s.road.z, fit = true }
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
  local crowd = people(obs, s, obs.x, obs.y, 20)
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
  local list = s.base and s.base.inn and P.tavern[job.kind] or P.acts[job.kind]
  if not list then return end
  local what = one_of(obs, s, list)
  if what == s.did then what = one_of(obs, s, list) end
  if what == s.did or what == "dance" and s.sits then return end
  local near, least
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile == false and not u.dead and u.distance <= 7 and (not least or u.distance < least) then near, least = u.guid, u.distance end
  end
  if what == "joke" and s.base and s.base.inn or what == "talk" or what == "toast" or what == "flirt" or what == "agree" then
    if not near and not (s.base and s.base.inn) then return end
    if not near then what = "drink" end                               -- alone at the inn: a sip
  end
  local ok
  if near and what ~= "dance" and what ~= "drink" and what ~= "eat" and what ~= "yawn" and not (what == "joke" and s.base and s.base.inn) then ok = wb.emote(what, near) else ok = wb.emote(what) end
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
  local sight = job.kind == "sight"
  s.till = obs.time + between(obs, s, sight and P.walk.pause or P.stay)
  s.next = obs.time + between(obs, s, sight and { 3, 12 } or { 15, P.every[2] })
  s.sits, s.sit_at, s.danced, s.tries = nil, nil, nil, 0
  if job.kind == "chair" then
    wb.use_object(job.guid)
    s.sits = true
  else
    wb.face(job.face or 0)
    if roll(obs, s) < (P.sit[job.kind] or 0) or s.base and s.base.bare then s.sit_at = obs.tick + 12 end
  end
  wb.log(string.format("hangout: at a place, %s, for %d s", job.kind, s.till - obs.time))
end

local function drop(obs, s, job, why)
  s.bad = s.bad or {}
  s.bads = (s.bads or 0) + 1
  if s.bads > 60 then s.bad, s.bads = {}, 1 end
  s.bad[string.format("%d:%d", job.x, job.y)] = why
  s.job, s.tries = nil, (s.tries or 0) + 1
  if s.walk then s.rest = nil return end                             -- on to the next sight
  s.rest = obs.tick + math.min(s.tries, 10) * 16
end

-- Under way. The route is looked at before it is walked: none round half the town for a chair next door.
local function go(obs, s, job)
  if job.wait then
    if obs.tick < job.wait and job.wait - obs.tick <= 24 then return end
    job.wait = nil
  end
  if not job.asked then job.asked = obs.tick end
  local far = flat(obs, job)
  if far <= (job.kind == "chair" and 2.5 or 0.8) and math.abs(obs.z - job.z) < 4 then
    if obs.moving then return end                                    -- the last step, or the turn is undone by it
    if job.stroll then
      s.base = { map = obs.map, x = job.x, y = job.y, z = job.z, home = job.home, fit = true }
      s.job = nil
      return
    end
    claims(obs, s)
    if not job.own and taken(obs, s, job.x, job.y, job.z, job.kind == "chair" and 0.8 or 0.7, job.claimed or obs.time) then return drop(obs, s, job, "taken") end
    return settle(obs, s, job)
  end
  job.time = job.time or math.max(WAY, far * 4)                      -- a walk is two and a half yards a second
  if obs.tick - job.asked > job.time then return drop(obs, s, job, "too long") end
  if not job.off then
    local way, why = wb.path(job.x, job.y, job.z)
    if not way then
      if not string.find(tostring(why), "planning", 1, true) or obs.tick - job.asked > 60 then drop(obs, s, job, tostring(why)) end
      return
    end
    if way.partial or way.length > far * 3 + 60 then return drop(obs, s, job, "a long way round") end
    job.off = 0
  end
  pace(true)
  if not obs.moving then
    if job.off >= 4 then return drop(obs, s, job, "stopped short") end
    job.off = job.off + 1
    wb.move_to(job.x, job.y, job.z)
  end
end

-- ---------------------------------------------------------- slow walks

-- What there is to see about `base`, one of a kind within 25 yards.
local function sights(obs, base)
  local list, W = {}, P.walk
  local function add(p)
    if flat(p, base) > W.range then return end
    for _, o in ipairs(list) do if flat(o, p) < 25 then return end end
    list[#list + 1] = { x = p.x, y = p.y, z = p.z }
  end
  for _, p in ipairs(P.sights) do if p.map == obs.map then add(p) end end
  for _, flag in ipairs({ 0x20000, 0x200000, 0x10000 }) do
    for _, n in ipairs(wb.services and wb.services(flag, 0, 24) or {}) do add(n) end
  end
  for _, g in ipairs(wb.objects and wb.objects(200) or {}) do if has_word(g.name, W.words) then add(g) end end
  return list
end

local function walk_ends(s)
  if s.walk and s.walk.posted and wb.post then wb.post("strolls", nil) end
  s.walk = nil
end

-- For those who come along: who is asked, and where this leg goes, for whoever loses sight of us (below).
local function note(obs, s, to)
  local w = s.walk
  wb.post("strolls", { at = w.at, guid = obs.guid, with = w.with, to = { x = to.x, y = to.y, z = to.z } })
end

-- The way to the next sight, or nil when there is none: the walk is over.
local function leg(obs, s)
  local w, W = s.walk, P.walk
  if w.left <= 0 then return nil end
  w.left = w.left - 1
  local list = {}
  for _, p in ipairs(w.sights) do
    local d = flat(p, obs)
    if not p.seen and d >= W.leg[1] and d <= W.leg[2] then list[#list + 1] = p end
  end
  for _ = 1, math.min(#list, 4) do
    local p = one_of(obs, s, list)
    local a = roll(obs, s) * 2 * math.pi
    local x, y, z = wb.walkable(p.x + 6 * math.cos(a), p.y + 6 * math.sin(a), p.z, 4)
    if not x then x, y, z = p.x + 3 * math.cos(a), p.y + 3 * math.sin(a), p.z end      -- ground not looked at yet: the route says
    p.seen = true
    local job = { kind = "sight", x = x, y = y, z = z, face = math.atan2(p.y - y, p.x - x) }
    if w.posted then note(obs, s, job) end
    return job
  end
  return nil
end

-- Sets out, with up to two of ours who stand near and are not under way themselves.
local function set_out(obs, s, base)
  local W = P.walk
  if not rawget(wb, "walk") then return nil end
  local list = sights(obs, base)
  if #list < W.fewest then return nil end
  s.walk = { left = math.floor(between(obs, s, { W.legs[1], W.legs[2] + 0.99 })), sights = list }
  local first = leg(obs, s)
  if not first then s.walk = nil return nil end
  local dice, with = roll(obs, s), {}
  local want = dice < W.alone and 0 or dice < W.alone + W.two and 1 or 2
  if want > 0 and wb.post and wb.posted and wb.posters and wb.name then
    for _, u in ipairs(obs.units or {}) do
      if #with >= want then break end
      if u.is_player and u.hostile == false and not u.dead and not u.moving and u.distance <= 12 then
        local name = wb.player_name and wb.player_name(u.guid)
        if name and name ~= "" and wb.is_ours and wb.is_ours(name) then with[#with + 1] = u.guid end
      end
    end
    if #with > 0 then
      s.walk.posted, s.walk.at, s.walk.with = true, obs.time, with
      note(obs, s, first)
      first.wait = obs.tick + 24                                     -- six seconds for them to get up
    end
  end
  wb.log(string.format("hangout: a walk through the town, %d sights known, %d asked along", #list, #with))
  return first
end

-- Asked along? Only the notes of those who stand near are read.
local function asked(obs, s)
  if not (rawget(wb, "walk") and wb.posters and wb.posted and wb.player_name) then return nil end
  for _, name in ipairs(wb.posters("strolls")) do
    for _, u in ipairs(obs.units or {}) do
      if u.is_player and u.distance <= 15 and string.lower(wb.player_name(u.guid) or "") == name then
        local note = wb.posted("strolls", name)
        if type(note.at) == "number" and obs.time >= note.at and obs.time - note.at < 8 and note.guid == u.guid and type(note.with) == "table" then
          for i, guid in ipairs(note.with) do
            if guid == obs.guid then return { kind = "beside", lead = u.guid, name = name, note = note.at, side = i == 1 and 1 or -1, met = obs.tick } end
          end
        end
      end
    end
  end
  return nil
end

-- Beside the one who leads: level with it while it walks, and looking where it looks when it stops.
local function beside(obs, s, job)
  local lead
  for _, u in ipairs(obs.units or {}) do if u.guid == job.lead then lead = u break end end
  if obs.tick >= (job.ask or 0) then
    job.ask = obs.tick + 16
    local note = wb.posted("strolls", job.name)
    if note.at ~= job.note then s.job = nil return end               -- the walk is over
    job.to = type(note.to) == "table" and note.to or nil
  end
  -- Out of sight: a body is shown the twenty-four units nearest it, and in a full inn the one who leads is soon not among
  -- them (Valfay and Valsyn, Stormwind, 26 Dec). Then to where the leg goes, until it is seen again:
  -- at the same pace, for it is mostly a few steps off (at a run they were soon far ahead of it), and at a run after ten seconds.
  if lead then job.met = obs.tick
  elseif obs.tick - job.met > 240 then s.job = nil return
  else
    if job.to and obs.tick - job.met >= 4 and obs.tick >= (job.again or 0) and flat(job.to, obs) > 3 then
      job.again, job.faced = obs.tick + 12, nil
      pace(obs.tick - job.met < 40)
      wb.move_to(job.to.x, job.to.y, job.to.z)
    end
    return
  end
  local f = lead.facing or 0
  local on = lead.moving and 4 or 0                                  -- where it will be when we get there
  local x = lead.x + on * math.cos(f) - job.side * P.walk.apart * math.sin(f)
  local y = lead.y + on * math.sin(f) + job.side * P.walk.apart * math.cos(f)
  local off = math.sqrt((x - obs.x) ^ 2 + (y - obs.y) ^ 2)
  if lead.moving then
    -- Behind it on its own line: a few steps at a run until level (at the same pace the gap would stay).
    local behind = (lead.x - obs.x) * math.cos(f) + (lead.y - obs.y) * math.sin(f)
    if behind > 1.5 or lead.distance > 6 then job.late = true elseif behind < 0.5 then job.late = nil end
    job.faced = nil
    if obs.tick >= (job.again or 0) and off > 1 then
      job.again = obs.tick + 4
      pace(not job.late)
      local px, py, pz = wb.walkable(x, y, lead.z, 1.5)
      if not px then px, py, pz = lead.x - 2 * math.cos(f), lead.y - 2 * math.sin(f), lead.z end      -- a narrow place: behind it
      wb.move_to(px, py, pz)
    end
  elseif off > 1.2 and not job.faced then
    if not obs.moving and obs.tick >= (job.again or 0) then
      job.again = obs.tick + 8
      job.tries = (job.tries or 0) + 1
      if job.tries > 3 then job.faced = true return end
      pace(true)
      wb.move_to(x, y, lead.z)
    end
  elseif not obs.moving and not job.faced then
    job.faced, job.tries, s.next = true, nil, obs.time + between(obs, s, { 3, 20 })
    wb.face(f)
  elseif job.faced and obs.time >= (s.next or 0) then act(obs, s, { kind = "sight", x = obs.x, y = obs.y, z = obs.z }) end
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
  if type(s) ~= "table" then return end
  walk_ends(s)
  s.job, s.till = nil, nil
  if s.told and wb.post then s.told = nil wb.post("hangouts", nil) end
  pace(false)
end

local function step(obs, o)
  local s = state(obs)
  local inn = o and o.inn
  if s.base and (s.base.inn or false) ~= (inn and true or false) or inn and s.base and (flat(s.base, inn) > TOWN or s.base.within ~= inn.within) then
    M.leave()
    s.base = nil
  end
  if inn and not s.base then
    s.base = { map = obs.map, x = inn.x, y = inn.y, z = inn.z, fit = true, inn = true, within = inn.within }
    s.job, s.at, s.bad, s.rest, s.road = nil, nil, nil, nil, nil
  end
  local tick = obs.tick
  if tick - s.tick > GONE then
    walk_ends(s)
    s.job, s.rest = nil, nil
  end
  s.tick = tick
  if obs.dead or obs.ghost then
    walk_ends(s)
    s.job = nil
    return body(obs)
  end
  if obs.in_combat then
    walk_ends(s)
    pace(false)
    return defend(obs, s)
  end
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
  if not base or not base.fit or base.map ~= obs.map or flat(base, obs) > P.walk.range + 100 and not (job and job.stroll) then
    if no_place(obs) then
      if walk_out(obs, s) then return true end
      if M.starting_place(obs.map, obs.x, obs.y) then return false end
    end
    base = { map = obs.map, x = obs.x, y = obs.y, z = obs.z, fit = true }
    walk_ends(s)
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
    elseif obs.time >= (s.next or 0) then act(obs, s, job)
    elseif not (s.walk and s.walk.posted) and not s.danced then      -- one out alone who stops where we stop comes along too
      local come = not inn and asked(obs, s)
      if come then
        walk_ends(s)
        s.job, s.sit_at, s.turn = come, nil, nil
        if s.sits then s.sits = nil wb.stand() end
      end
    end
    return true
  end
  if job then
    if job.kind == "beside" then beside(obs, s, job) return true end
    -- Asked while on the way alone: along with them instead.
    local come = s.walk and not s.walk.posted and (tick + s.phase) % THINK == 0 and asked(obs, s)
    if come then
      walk_ends(s)
      s.job = come
    else go(obs, s, job) end
    return true
  end
  if s.walk then
    s.job = leg(obs, s)
    if s.job then return true end
    walk_ends(s)
    s.walked = true                                                  -- a place to rest first, then perhaps another
  end
  if s.rest and tick < s.rest and s.rest - tick <= 400 then return false end
  -- wb.walkable knows only ground some route has been over, and one who logged in here and never moved finds no place at
  -- all: ask for a route once, a few steps off. (ioc, 26 Dec: ten minutes after the load 55 of 80 had taken no place yet;
  -- three whole groups, and Shattrath's, had asked for no route and stood on their first point.)
  if s.mapped ~= base and wb.walkable and not wb.walkable(obs.x, obs.y, obs.z) then
    s.mapped = base
    wb.path(obs.x + 5, obs.y, obs.z)
    s.rest = tick + 8
    return false
  end
  local walked = s.walked
  s.walked = nil
  if inn then s.job = nil
  elseif s.at and not walked and roll(obs, s) < P.walk.share then s.job = set_out(obs, s, base)
  elseif s.at and roll(obs, s) < P.strolls then s.job = stroll(obs, s) end
  s.job = s.job or choose(obs, s, base)
  if not s.job then s.rest = tick + 80 end
  return s.job ~= nil
end

-- Who of ours sits by us while we sit: how many, and the time the first of us gets up. By their notes, as a crowd hides
-- our own side from obs.units; seven yards, as when a place with company is chosen. Third: how many of ours are at this inn,
-- at whatever place.
function M.company(obs)
  local s = state(obs)
  local job = s.job
  if not (job and job.here) then return 0, nil, 0 end
  claims(obs, s)
  local n, till, house = 0, s.till, 0
  for _, o in ipairs(s.others) do
    if s.base and flat(o, s.base) <= TOWN then house = house + 1 end
    if s.sits and o.seated and math.abs(o.z - job.z) < 3 and flat(o, job) <= 7 then n, till = n + 1, math.min(till, o.till) end
  end
  return n, till, house
end

function M.step(obs, o)
  local busy = step(obs, o)
  tell(obs, state(obs))
  return busy
end

return M
