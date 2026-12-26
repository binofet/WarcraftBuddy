-- A journey over the sea and back, for work that lies on the other side: the
-- Alliance's fives go to Ratchet for the Wailing Caverns (the owner, 26 Dec:
-- both sides do both dungeons).
--
--   abroad.step(obs, hubs)  -- the towns to live by this tick, or nil: the policy's own (alliance.lua). Every tick
--                              out of a dungeon; takes no tick, it sets life.lua's ride, `landed` and towns.
--   abroad.sign(obs)        -- "a five of ours is abroad", for the others. Every tick, in a dungeon too.
--   abroad.wanted(obs), abroad.taken(obs), abroad.begin(obs, key), abroad.back(key, last)     -- company.lua's
--
-- 1. Out. A row of company.lua with `journey` calls five together at the pier
--    (a tank with a shield, a priest, three more), so nobody waits over there
--    for a five that never comes. All ride; then each walks by M.TO's points,
--    at its own pace: the call over there counts only who has arrived.
-- 2. There. Ratchet is its town: its quests, and the ground about it, till
--    company.lua's row for the dungeon calls the five. Home is moved there by
--    the rules there are: life.moved after a ride, or the five's own binding.
--    One of the five back on our side before the run (a stone, a death) is lost to
--    it: the others wait there for one of the next five, which may then set out,
--    and it may go again with them. Nobody abroad is sent home for being driven off.
-- 3. Home, the same way back, once the run is done, or once we are over the
--    dungeon's levels. life.moved makes the first inn there home again. One for
--    whom a town over there fits stays.
-- Once in a life. Kept over a restart (wb.keep, `abroad`). Only under a policy that calls
-- step (M.allow, set by alliance.lua): the residents have company.lua too, and not this.
local M = { allow = false }

M.TO = {
  wc = {
    name = "Ratchet", row = 962, map = 1, proven = false,
    from = { map = 0, x = -8650.2, y = 1331.0, z = 5.6 },          -- the Stormwind pier (ride.lua)
    -- Between the two traders with quests for the Caverns, 67 yd from each (Mebok Mizzyrix,
    -- Bigglefuzz: published spawns), as a town is looked round from within 60 yd of its place.
    town = { x = -935, y = -3722, z = 10 },
    -- From the Auberdine pier through the south of Darkshore and Ashenvale into Stonetalon, down
    -- to the Barrens and round them by the west: 13,480 yd by the client's map, nothing above
    -- level 23 within 75 yd (levels.bin, the Alliance's enemies; both ways, 26 Dec). The first
    -- six points and the town were walked by the first five, 26 Dec 06:46 to 07:24; the four
    -- between are NOT WALKED YET. The five went by the door of the Caverns (-740 -2214), where the
    -- Horde's fives stand before a run: five began there within five minutes, and players there drove
    -- two of ours off till they went home. This way keeps 320 yd from that door and 570 from the
    -- Crossroads' inn, and is 380 yd shorter. The shortest, 10,257 yd, goes through the gate of the
    -- Mor'shan Rampart, eight guards of 40, one of them 36 yd from it. The point at -200 -1250 leads
    -- round Honor's Stand (seven guards of 40 on top of the pass; 14 yd off the straight way, 212
    -- off this one), the one at -1455 -2404 round two guards of 40 at -1137 -2507.
    way = {
      { x = 4033, y = -2, z = 17 }, { x = 2720, y = -400, z = 108 }, { x = 1250, y = -100, z = -7.3 }, { x = -109, y = -550, z = -20 },
      { x = -200, y = -1250, z = 83.5 }, { x = -296, y = -2086, z = 96.7 }, { x = -700, y = -1800, z = 93.2 }, { x = -1200, y = -2001, z = 91.8 },
      { x = -1455, y = -2404, z = 108.7 }, { x = -1400, y = -2850, z = 94.3 },
    },
  },
}

local SPAN = 3000           -- ride.lua's: the longest route the harness plans, a side
local NEAR = 120            -- life.lua's: this near a town, a walk off a ride is over
local REFUSED = 2400        -- travel.lua's: a way refused stays so for ten minutes
local FRESH = 300           -- company.lua's: seconds a post counts

local function me() return string.lower(wb.name or "") end
local function kept() local k = wb.kept and wb.kept() return type(k) == "table" and k or {} end
local function box(a, b) return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y)) end

-- { to, phase = "out" | "there" | "home", leg, over (we have been across) } or { done = "home" }; false: none.
local function journey()
  local j = memory.abroad
  if j == nil then
    j = kept().abroad
    if type(j) ~= "table" or not (j.done or M.TO[j.to] and (j.phase == "out" or j.phase == "there" or j.phase == "home")) then j = false end
    memory.abroad = j
    if j and not j.done then wb.log("abroad: " .. j.phase .. " after a restart, " .. M.TO[j.to].name) end
  end
  -- `done = true` is from when one carried back before the run (Bixdan, the first
  -- five's tank, 26 Dec 07:25) was held to have been there: nobody had, so it may go.
  if j and j.done == true then j = false memory.abroad = j end
  return j
end
local function keep(j)
  memory.abroad = j
  if not (wb.keep and wb.kept) then return end
  local k = kept()
  k.abroad = j.done and { done = j.done } or { to = j.to, phase = j.phase, leg = j.leg, over = j.over, five = j.five }
  wb.keep(k)
end
local function finish(j, why, lost)
  wb.log("abroad: over, " .. why)
  if wb.post then wb.post("abroad" .. j.to, lost and { lost = true } or nil) end
  if lost then                                           -- it may go again
    memory.abroad = false
    if wb.keep and wb.kept then local k = kept() k.abroad = nil wb.keep(k) end
    return
  end
  keep({ done = "home" })
end

local function on(j) return j and not j.done and M.TO[j.to] or nil end
M.on = function() return on(journey()) ~= nil end

function M.wanted(obs)
  if not M.allow or journey() then return false end
  local company = include("company")
  for _, q in ipairs(obs.quests or {}) do        -- a dungeon's quest of this side of the sea first
    if not q.complete and not q.failed then
      for id, w in pairs(company.OPEN) do
        if w.dungeon and not w.journey and (id == q.id or w.also and w.also[q.id]) then return false end
      end
    end
  end
  return true
end

-- Until a five has been there and back, one at a time; one that has lost somebody
-- needs the next. `but`: names that do not count.
function M.taken(obs, key, but)
  if M.TO[key].proven or not (wb.posters and wb.posted) then return false end
  local function whole(name, five)
    if type(five) ~= "table" then return false end       -- the first five's, which has lost its tank
    for _, n in ipairs(five) do
      local e = wb.posted("abroad" .. key, n)
      if type(e) == "table" and e.lost then return false end
      -- Lost, and out again with another five: still not with this one.
      if type(e) == "table" and type(e.five) == "table" then
        local ours = false
        for _, o in ipairs(e.five) do ours = ours or o == name end
        if not ours then return false end
      end
    end
    return true
  end
  for _, name in ipairs(wb.posters("abroad" .. key) or {}) do
    local e = name ~= me() and not (but and but[name]) and wb.posted("abroad" .. key, name)
    if type(e) == "table" and type(e.time) == "number" and obs.time - e.time < FRESH and obs.time - e.time > -5 and whole(name, e.five) then return true end
  end
  return false
end

function M.sign(obs)
  local j = journey()
  if not on(j) or not wb.post or type(obs.time) ~= "number" then return end
  if j.signed and obs.time >= j.signed and obs.time - j.signed < FRESH / 5 then return end
  j.signed = obs.time
  wb.post("abroad" .. j.to, { time = obs.time, phase = j.phase, five = j.five })
end

-- All five are at the pier (company.lua). True, or false and why not.
function M.begin(obs, key, names)
  local five = {}
  for _, n in ipairs(names) do five[n] = true end
  if journey() then return false, "been abroad" end
  if M.taken(obs, key, five) then return false, "another five is out" end
  keep({ to = key, phase = "out", leg = 1, five = names })
  M.sign(obs)
  return true
end

-- A dungeon run of ours is over (company.lua): `last` is chance.last().
function M.back(key, last)
  local j = journey()
  if not on(j) or j.to ~= key or j.phase ~= "there" then return end
  if last and last.done then
    j.phase, j.leg = "home", 1
    keep(j)
    wb.log("abroad: the run is done, home by the way we came")
  end
end

local function points(t, home)
  local l = {}
  for _, p in ipairs(t.way) do l[#l + 1] = p end
  if home then
    local r = {}
    for i = #l, 1, -1 do r[#r + 1] = l[i] end
    return r
  end
  l[#l + 1] = t.town
  return l
end

local function town(t, p, name) return { name = name, map = t.map, x = p.x, y = p.y, z = p.z, from = 1, to = 80 } end

-- The ride there or back, given to life.lua (ride_away steers it, dead or alive again).
-- `from`: the pier's side, for one who is aboard already and was restarted.
local function ride_to(obs, life, from, place)
  local ride = include("ride")
  if life.ride or obs.in_combat or not ride.allowed() or ride.resting(obs) then return end
  local route = ride.route(from, place)
  if route then
    life.ride = route
    wb.log("abroad: to the " .. route.name)
  end
end

function M.step(obs, hubs)
  local j = journey()
  local t = on(j)
  if not t then return nil end
  M.sign(obs)
  memory.life = memory.life or {}
  local life = memory.life
  local there = { map = t.map, x = t.town.x, y = t.town.y, z = t.town.z }
  if wb.riding and wb.riding() then                      -- aboard: life.lua's ride sees us off again
    local pier = t.way[1]
    if j.phase == "home" then ride_to(obs, life, { map = t.map, x = pier.x, y = pier.y }, t.from) else ride_to(obs, life, t.from, there) end
    return nil
  end
  if obs.map == t.from.map then
    if j.over then
      local lost = j.phase ~= "home"
      finish(j, lost and "back on our side before the run" or "home again", lost)
      return nil
    end
    if j.phase == "out" then ride_to(obs, life, obs, there) end
    return nil
  end
  if obs.map ~= t.map then return nil end                -- a battleground, a dungeon, aboard
  if not j.over then j.over = true keep(j) end
  -- Driven off a dozen times by players, life.lua leaves a place for the hour, and with no
  -- other town of ours by, takes the stone. The first five lost three so: Bixdan and Fonbel on
  -- the road, Nexnus out of Ratchet (26 Dec, 07:25 to 07:30). Four others wait for each: stay.
  if type(life.leave) == "table" and life.leave.driven then
    life.leave = nil
    j.driven = (j.driven or 0) + 1
    wb.log(string.format("abroad: driven off by players at %.0f %.0f, %d times so far: we stay on the journey", obs.x, obs.y, j.driven))
  end
  if j.phase == "there" and obs.level > include("company").OPEN[t.row].high then
    wb.log("abroad: level " .. obs.level .. ", over the dungeon's: home")
    j.phase, j.leg = "home", 1
    keep(j)
  end
  if j.phase == "there" then return { town(t, t.town, t.name) } end
  if j.phase == "home" then
    for _, hub in ipairs(hubs or {}) do
      if hub.map == obs.map and obs.level >= hub.from and obs.level <= hub.to then finish(j, "we stay on this side, for " .. hub.name) return nil end
    end
  end

  -- On foot, point by point. life.lua walks to the nearest town of ours before
  -- all else but fights while `landed` is set: the next point is that town.
  local way = points(t, j.phase == "home")
  local was = j.leg
  if box(obs, way[j.leg] or way[#way]) > SPAN then       -- carried off (a stone, a spirit healer): from the nearest
    local least
    for i, p in ipairs(way) do
      local d = box(obs, p)
      if not least or d < least then j.leg, least = i, d end
    end
  end
  while way[j.leg] and box(obs, way[j.leg]) < NEAR do j.leg = j.leg + 1 end
  if j.leg ~= was then
    j.walking = nil
    wb.log(string.format("abroad: %s, %d of %d points behind us, at %.0f %.0f", j.phase, j.leg - 1, #way, obs.x, obs.y))
    keep(j)
  end
  if not way[j.leg] then
    if j.phase == "out" then
      j.phase, j.leg, life.landed = "there", 1, nil
      keep(j)
      wb.log("abroad: at " .. t.name)
      return { town(t, t.town, t.name) }
    end
    ride_to(obs, life, obs, t.from)
    return nil
  end
  if life.ride then return nil end
  local e = memory.errands or {}
  if e.broken or e.ragged then                           -- the mender first
    j.walking, life.landed = nil, nil
  elseif j.walking and not life.landed then              -- life.lua gave the walk up
    j.walking, j.refused, j.held = nil, (j.refused or 0) + 1, obs.tick + REFUSED
    wb.log(string.format("abroad: no way on to point %d from %.0f %.0f, %d times so far", j.leg, obs.x, obs.y, j.refused))
  elseif not (j.held and obs.tick < j.held and j.held - obs.tick <= REFUSED) then
    j.held, j.walking, life.landed = nil, true, obs.tick
  end
  return { town(t, way[j.leg], "point " .. j.leg .. " on the way " .. (j.phase == "home" and "home" or "to " .. t.name)) }
end

return M
