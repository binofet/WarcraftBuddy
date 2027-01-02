-- Forty as one raid. The same file runs on every member; the first tank in
-- raid/data.lua leads. The rest hear from it over the peer bus what the raid
-- is doing, where, which enemy to kill and which tank holds which enemy.
--
--   wb ctl <name> brain use lua:/path/to/raid/raid.lua
--   wb ctl <name> brain input rest | go
--   wb ctl <leader> brain input start         go in with whoever is here
--   wb ctl <leader> brain input stop <n>      take up the route there
--   wb ctl <leader> brain input release       after a wipe: everyone release now
--   wb ctl <leader> brain input pull          inside: begin with whoever is here
--   wb ctl <leader> brain input guest <name>  a person who plays along, as a tank for the adds; "guest none"
--   wb ctl <name> brain input leader <tank>   another tank leads (told to each who is to follow it)
--   wb ctl <name> brain input raid <roster>   which raid of raid/data.lua we are in: forty, first, second (told to each)
--   wb ctl <leader> brain input unbuffed      no waiting for buffs, until the next "hold"
--
-- What the raid is doing (`phase`):
--   gather  outside, at the meeting place; the leader invites
--   enter   through the portal
--   ready   mending, drinking, resurrecting
--   walk    on to the next stop
--   pull    the leader fetches a pack; the raid waits at `anchor`
--   fight
--   lost    nobody left to mend or resurrect: the dead lie where they are for
--           ten minutes, since a ghost has no walkable way back in
--   wipe    the word to release and come back in
memory = memory or {}
memory.heard = memory.heard or {}
memory.run = memory.run or { n = 0 }
memory.stop = memory.stop or 1

local data = include("data")
local field = include("dungeon/field")
local camp = include("dungeon/camp")
local combat = include("combat")
local tank = include("tank")
local dispel = include("dispel")
local druid = include("raid/mend")
local raise = include("raise")
local gift = include("gift")
local allies = include("raid/allies")
local talents = include("talents")
local water = include("water")
local ruins = include("raid/ruins")
local orb = include("raid/orb")
local lava = include("raid/lava")
local spare = include("raid/spare")

local me = string.lower(wb.name)
local leading
if memory.raid and not data.take(memory.raid) then memory.raid = nil end
local function follow_leader(name)   -- the one who leads is also the first tank
  for i, t in ipairs(data.tanks) do
    if t == name then table.remove(data.tanks, i) table.insert(data.tanks, 1, name) data.leader = name break end
  end
  leading = me == data.leader
end
follow_leader(memory.leader or data.leader)
-- Not one of the forty: a person's own character run by this policy while they
-- watch. It does damage, and its gear, bags and talents are left as they are.
local visitor = data.everyone[me] == nil
local role = data.role[me] or "damage"
local here = data.instances[memory.instance or data.place] or data.instances.mc
if visitor then
  talents.spend, talents.arm = function() return false end, function() return false end
else
  talents.role = role
end
local DRINKS = 20         -- fewer than this many: two stacks from a mage
local FRESH = 10          -- seconds a word from someone holds
local APART = 25          -- yards back from where we stood: a pack with others near it is fought there
local RANGED_BACK = 14    -- yards behind the anchor where healers and casters stand

local function say(obs, text) wb.log(string.format("RAID %.1f %s", obs.time, text)) end
local function count(what, n) memory.run[what] = (memory.run[what] or 0) + (n or 1) end
local function proper(name) return (string.gsub(name, "^%l", string.upper)) end

-- This one's place in a list of names, from 1; 0 when not in it.
local function place_in(list, name)
  for i, n in ipairs(list) do if n == name then return i end end
  return 0
end
local HEALER = place_in(data.healers, me)
-- Another raid, or the same one split. What was heard in the old one is not of this one.
local function join_raid(key)
  if not data.rosters[key] then return false, "no raid called " .. key end
  local was = data.roster
  data.take(key)
  if data.everyone[me] and not data.role[me] then data.take(was) return false, me .. " is not in the raid " .. key end
  memory.raid, memory.leader, memory.orders, memory.heard, memory.instance = key, nil, nil, {}, nil
  memory.holds, memory.target, memory.begun, memory.called, memory.fighting, memory.call = nil, nil, nil, nil, nil, nil
  memory.phase, memory.stop, memory.run, memory.orb, memory.changed = nil, 1, { n = memory.run.n or 0 }, nil, true
  follow_leader(data.leader)
  role, HEALER, here = data.role[me] or "damage", place_in(data.healers, me), data.instances[data.place] or here
  return true
end
-- At a boss no taunt holds, the first five tanks are up at him, to be next in turn; the rest have the small ones.
local FIRST = 5
-- Where the raid gathers inside: the way in, or a second place nearer to this one.
local function arrival(obs)
  local a, b = here.arrive, here.arrive_too
  -- The second place is for those set down there, never one to walk to: held and let go again in the
  -- room below, the leader gathered us at the top of the ramp beside a living pack, the healers a
  -- room behind with the dead; twenty-three fell (27 Dec 02:54:34). Sixty yards: `home`, below.
  if b and obs.x and obs.map == here.map and (obs.x - b.x) ^ 2 + (obs.y - b.y) ^ 2 < 60 ^ 2 and math.abs((obs.z or b.z) - b.z) < 20 and (obs.x - b.x) ^ 2 + (obs.y - b.y) ^ 2 + (obs.z - b.z) ^ 2 < (obs.x - a.x) ^ 2 + (obs.y - a.y) ^ 2 + (obs.z - a.z) ^ 2 then return b end
  return a
end
-- `held` is the class code's (a cast kept back); ours went by that name until 18:51, and broke it.
if memory.held == true then memory.on_hold, memory.held = true, nil end
local buffs = include("raid/buffs")
include("raid/last_third").wrap()
local blood = include("raid/blood")
buffs.paladins = data.paladins
dispel.keep = data.keep
-- A body no raise reaches is told to our leader, with its place (a floor it fell through is a fault to find).
raise.told = function(obs, u)
  if data.leader and data.leader ~= me then
    wb.tell(data.leader, string.format("ru %s %.1f %.1f %.1f %s %.1f", string.lower(u.name or "one"), u.x or 0, u.y or 0, u.z or 0, tostring(obs.map), obs.z or 0))
  end
end
-- A soulstone on a healer while a boss is still ahead (raid/stone.lua).
raise.stone_ahead = function(obs, pulled)
  if not pulled and (memory.phase ~= "ready" or not memory.begun or obs.in_combat or obs.dead or obs.ghost) or obs.map ~= here.map then return end
  local stop, healers, warlocks = here.stops[memory.stop or 0], {}, {}
  local ahead = stop and stop.boss and not (memory.run and memory.run.down and memory.run.down[stop.boss])
  for _, name in ipairs(data.priests) do healers[#healers + 1] = name end
  for _, name in ipairs(data.healers) do healers[#healers + 1] = name end
  local r = ahead and rawget(wb, "roster") and wb.roster()
  local nine = {}
  for _, m in ipairs(r and r.members or {}) do if m.class == 9 and m.name then nine[string.lower(m.name)] = true end end
  for _, name in ipairs(data.members) do if nine[name] then warlocks[#warlocks + 1] = name end end
  local s = { on = ahead, healers = healers, warlocks = warlocks, tell = wb.tell, log = function(t) say(obs, t) end,
    alive = function(name)
      local h = memory.heard[name]
      return h and obs.time >= h.time and obs.time - h.time < FRESH and h.map == obs.map and not h.dead and not h.ghost and h.guid or nil
    end }
  if pulled then return include("raid/stone").pulled(obs, pulled, s) end
  include("raid/stone").lead(obs, s)
end
raise.reach = 45   -- nobody walks off alone to a body beside the next pack

local function near(obs, p, yards)
  local dx, dy = p.x - obs.x, p.y - obs.y
  return dx * dx + dy * dy <= yards * yards and math.abs((p.z or obs.z) - obs.z) < 12
end
local function find(list, guid) for _, u in ipairs(list) do if u.guid == guid then return u end end end

-- Never a place inside ground that kills (`avoid`): the nearest one outside it.
local function off_coals(obs, p)
  for _, c in ipairs(obs.map == here.map and here.avoid or {}) do
    local dx, dy = p.x - c[1], p.y - c[2]
    local d = math.sqrt(dx * dx + dy * dy)
    if d < c[3] + 1 then
      if d < 0.5 then dx, dy, d = obs.x - c[1], obs.y - c[2], math.max(1, math.sqrt((obs.x - c[1]) ^ 2 + (obs.y - c[2]) ^ 2)) end
      p = { x = c[1] + dx / d * (c[3] + 2), y = c[2] + dy / d * (c[3] + 2), z = p.z }
    end
  end
  return p
end
-- Does the way there keep off it? true, false, or nil while it is being planned.
local function way_clear(obs, p)
  if not wb.path or not here.avoid then return true end
  local way, why = wb.path(p.x, p.y, p.z)
  if not way then if why and string.find(why, "planning") then return nil end return false, why or "no way" end
  local ax, ay = obs.x, obs.y
  for _, q in ipairs(way.points) do
    local bx, by = q[1] or q.x, q[2] or q.y
    for _, c in ipairs(here.avoid) do
      local sx, sy = bx - ax, by - ay
      local l2 = sx * sx + sy * sy
      local t = l2 > 0 and math.max(0, math.min(1, ((c[1] - ax) * sx + (c[2] - ay) * sy) / l2)) or 0
      local off = math.sqrt((ax + sx * t - c[1]) ^ 2 + (ay + sy * t - c[2]) ^ 2)
      if off < c[3] - 2 then return false, string.format("it passes %.0f yards from the coals", off) end
    end
    ax, ay = bx, by
  end
  return true
end
-- A place near by with a long way to it lies on another floor: on a walkway above
-- the water two healers' places in the ring fell beside it, and they walked 130
-- yards into the crocolisks and died (Zul'Gurub, 24 Dec 11:42). Then to the
-- leader's own place, or nowhere. Never asked in a fight: there a step is at once.
-- True with the length and the distance, false when the way is fair, nil while it is planned.
local function long_way(obs, p)
  local d = math.sqrt((p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2)
  if d > 45 then return false end
  local way, why = wb.path(p.x, p.y, p.z)
  if not way then
    if why and string.find(why, "planning") then return nil end
    return false
  end
  local long = way.length or 0
  return long > 3 * d + 40, long, d
end
-- Where to go instead of `p`: `p` itself, the leader's place, or nil and whether to stand.
local function detour(obs, p)
  local o = memory.orders
  if leading or not (o and o.x and o.map == obs.map) or obs.in_combat or obs.dead or obs.ghost or not wb.path then return p end
  -- One route is planned at a time, so a place found bad is remembered while the leader's is asked for.
  local b = memory.far_off
  if not (b and obs.tick >= b.tick and obs.tick - b.tick < 40 and (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 < 9) then
    local bad, long, d = long_way(obs, p)
    if bad == nil then return nil, false end
    if not bad then return p end
    memory.far_off = { x = p.x, y = p.y, tick = obs.tick }
    if not memory.detour_told or obs.tick < memory.detour_told or obs.tick - memory.detour_told > 240 then
      memory.detour_told = obs.tick
      say(obs, string.format("not to %.0f %.0f %.0f: %.0f yards off, and %.0f to walk", p.x, p.y, p.z or 0, d, long))
    end
  end
  local bad = long_way(obs, o)
  if bad == false then return { x = o.x, y = o.y, z = o.z } end
  return nil, bad == true
end
-- A partial way to a stop is never followed: it ends wherever the map comes nearest, which may
-- be a dead end far from any way on (a half walked twice to one in the hive, 409 yards short of
-- Ayamiss, 25 Dec 04:20 and 04:28). With no whole way from here, by the stop's known place (data:
-- via) first. Nil: not yet answered, no step on a guess.
local function by_way(obs, stop)
  if not rawget(wb, "path") then return stop end
  local v = memory.via
  if not v or v.stop ~= stop.name or obs.tick < v.tick then v = { stop = stop.name, tick = obs.tick } memory.via = v end
  if not v.done and (obs.x - stop.via.x) ^ 2 + (obs.y - stop.via.y) ^ 2 < 14 ^ 2 then v.done = true end
  if v.done then return stop end
  if stop.via.always then return stop.via end      -- by that place whatever the map says: what stands there comes first
  if v.by == nil or obs.tick - v.asked > 80 then
    local way, why = wb.path(stop.x, stop.y, stop.z)
    if way or not (why and string.find(why, "planning")) then
      v.asked = obs.tick
      local by = not way or way.partial == true
      if by and v.by ~= true then wb.log(string.format("RAID no whole way to %s from here: by %s", stop.name or "the stop", stop.via.name or "its known place")) end
      v.by = by
    end
  end
  if v.by == nil then return nil end
  return v.by and stop.via or stop
end
-- The ground at a point made from an offset of our own place, with our own height: the upper one
-- where two lie closer than anyone can stand between. One was stepped about on such a patch
-- (83.3 under 85.8, fifteen yards wide in the Ruins), went in under the floor by a whole and
-- short way, and no heal and no raise reached it there (25 Dec 14:52).
local function top_ground(obs, p)
  if not rawget(wb, "walkable") then return p end
  for _, up in ipairs({ 3, 2, 1, 0 }) do
    local x, y, z = wb.walkable(p.x, p.y, obs.z + up, 1)
    if x and z then return { x = p.x, y = p.y, z = z } end
  end
  return p
end
local function go(obs, p)
  if p.z == obs.z and (p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2 > 1 then p = top_ground(obs, p) end
  if leading and p.via then
    p = by_way(obs, p)
    if not p then if obs.moving then wb.stop() end return end
  end
  p = off_coals(obs, p)
  if obs.moving and memory.going == p.x then return end
  if memory.gone and obs.tick >= memory.gone and obs.tick - memory.gone < 4 then return end
  local wait
  p, wait = detour(obs, p)
  if not p then
    if wait then
      memory.gone, memory.going = obs.tick, nil
      if obs.moving then wb.stop() end
    end
    return
  end
  memory.gone, memory.going = obs.tick, p.x
  local ok, why = wb.move_to(p.x, p.y, (p.z or obs.z))
  if not ok and why and not string.find(why, "planning") and (not memory.moaned or obs.tick - memory.moaned > 80) then
    memory.moaned = obs.tick
    say(obs, string.format("cannot go to %.0f %.0f %.0f: %s", p.x, p.y, p.z or 0, why))
  end
end
-- A door takes who steps into it: refused once (a boss was still fighting
-- inside, 11:39), eight stood in it for good. Out again and in, every five seconds.
local function through(obs, door, back)
  -- Still saved to the old copy: not a step into it, whoever says so (raid/opens.lua).
  if door == here.outside.door and not obs.dead and not obs.ghost and include("raid/opens").shut(obs, memory.instance or data.place) then
    memory.in_door = nil
    if not near(obs, back, 14) then return go(obs, back) end
    memory.going = nil
    if obs.moving then wb.stop() end
    return camp.consume(obs, true) or combat.upkeep(obs)
  end
  -- The walking map ends short of this door: a ghost stood 8.1 yards from its middle, a yard and a half before the client
  -- counts it as in, and the raid waited (Temple of Ahn'Qiraj, 31 Dec 2026, 14:59). The last of it is a plain step.
  local dx, dy = door.x - obs.x, door.y - obs.y
  local d = math.sqrt(dx * dx + dy * dy)
  local w = type(memory.at_door) == "table" and memory.at_door or {}
  if obs.ghost and d > 3 and d < 12 and w.x and math.abs(obs.x - w.x) + math.abs(obs.y - w.y) < 0.2 then w.n = w.n + 1 else w = { x = obs.x, y = obs.y, n = 0 } end
  memory.at_door = w
  if w.n >= 8 and rawget(wb, "step") then
    local ok, why = wb.step(obs.x + dx / d * 3, obs.y + dy / d * 3, obs.z)
    if w.n % 40 == 8 then wb.log(string.format("DOOR: the way ends %.1f yards from it, a plain step: %s %s", d, tostring(ok), tostring(why or ""))) end
    return true
  end
  if near(obs, door, 3) then memory.in_door = (memory.in_door or 0) + 1 else memory.in_door = 0 end
  if memory.in_door > 20 then memory.step_back = obs.tick end
  local out = memory.step_back and obs.tick >= memory.step_back and obs.tick - memory.step_back < 20
  return go(obs, out and back or door)
end
local function stand(obs) memory.going = nil if obs.moving then wb.stop() end end

-- The group as the server lists it: guids and names, ourselves not among them.
local function group() return wb.group and wb.group() or {} end
local function ours(obs)
  local set = field.ours(obs)
  for _, m in ipairs(group()) do set[m.guid] = true end
  return set
end
local function grouped()
  local set = {}
  for _, m in ipairs(group()) do set[string.lower(m.name)] = m.guid end
  return set
end

local function is_boss(entry) for _, s in ipairs(here.stops) do if s.boss == entry then return s end end end

-- The guest: a person in our raid. What it has on it counts as held by a tank
-- while it lives and is above a third of its health; then one of ours takes it.
local function guest()
  if not memory.guest then return nil end
  local r = rawget(wb, "roster") and wb.roster()
  for _, m in ipairs(r and r.members or {}) do if string.lower(m.name) == memory.guest then return m end end
end
local function guest_holds()
  local g = guest()
  return g and g.in_view and not g.dead and g.health > g.max_health * 0.35 and g or nil
end

-- ------------------------------------------------------------- the bus

-- Everyone to the leader, once a second.
local function hello(obs)
  if leading or obs.tick % 4 ~= 0 then return end
  wb.tell(data.leader, string.format("rh %d %.0f %.0f %.0f %d %d %d %d %s %.0f %d%s", obs.map, obs.x, obs.y, obs.z,
    100 * obs.health / math.max(obs.max_health, 1), obs.power_type == 0 and 100 * obs.power / math.max(obs.max_power, 1) or 100,
    obs.dead and 1 or 0, obs.ghost and 1 or 0, obs.guid, 100 * camp.wear(obs), water.need(obs) > 0 and water.stock(obs) or 999,
    obs.class == 11 and role == "healer" and " " .. include("raid/rebirth").word(obs) or ""))
end

-- Gear at nothing is no gear: from the third try to the fifth the raid grew
-- weaker each time, and the first tank had 3,259 health with every buff on
-- (12:08, 23 Dec 2026). Below this much left of what is worn nobody begins.
local WORN = 20
local SMITH = 4096
-- In a city, brought there: stay, and have all mended by a smith at hand.
-- Nothing is sold. True always: what else there is to do can wait.
local function town(obs)
  if obs.in_combat then return combat.upkeep(obs) end
  local worst = 1
  for _, item in ipairs(camp.holdings(obs)) do
    if item.worn and (item.max_durability or 0) > 0 then worst = math.min(worst, item.durability / item.max_durability) end
  end
  if worst > 0.9 then
    if memory.mending_gear then memory.mending_gear = nil say(obs, "gear mended") end
    -- Talents too: one whose points were taken back in a town stood there with 52 free (27 Dec 09:23).
    if talents.spend(obs) then return end
    return stand(obs)
  end
  if not memory.smiths or memory.smiths.map ~= obs.map or obs.tick % 40 == 0 then
    memory.smiths = { map = obs.map }
    for _, p in ipairs(wb.services and wb.services(SMITH, 0, 12) or {}) do memory.smiths[p.entry] = true end
  end
  local smith
  for _, u in ipairs(obs.units) do
    if memory.smiths[u.entry] and not u.hostile and not u.dead and u.distance < 50 and (not smith or u.distance < smith.distance) then smith = u end
  end
  if not smith then return stand(obs) end
  if smith.distance > 4 then if not obs.moving then wb.approach(smith.guid, 3) end return end
  if obs.moving then return stand(obs) end
  local at = memory.mended_at
  if at and obs.tick >= at and obs.tick - at < 20 then return end
  memory.mended_at, memory.mending_gear = obs.tick, true
  wb.repair(smith.guid)
end
local function in_town(obs)   -- far from the way in, on a map that is not on it
  if obs.map == here.map or here.bridge and obs.map == here.bridge.map then return false end
  local d = here.outside.door
  return obs.map ~= here.outside.map or (obs.x - d.x) ^ 2 + (obs.y - d.y) ^ 2 > 1500 ^ 2
end

-- One whose breath takes all before him is brought past nobody (data.lua, `aside`): the others wait
-- there, out of his breath's reach, and step to their place in the fight (`wait`) once he stands at
-- his tank's. Eight died of the first breath in one try and thirty-two in another, before him on his way in.
memory.behind_now = function(obs)
  local b = memory.behind
  if not b then return nil end
  for _, s in ipairs(here.stops or {}) do
    if s.aside and b.x == s.wait.x and b.y == s.wait.y then
      if s.guards and memory.guards_up and obs.tick >= memory.guards_up and obs.tick - memory.guards_up < 8 then return s.guards.back end
      -- Nor while he is waited for (`staging`): begun again in the midst of a whelp fight, that fight let all step in, and
      -- they stood at his front for twenty-four minutes, 0 of 39 counted in place (Firemaw, 1 Jan 2027 22:24:47 to 22:49).
      if not memory.fighting or memory.staging then memory.stepped = nil end
      if memory.fighting and not memory.staging and not memory.stepped then
        local there = memory.phase == "fight"
        for _, u in ipairs(obs.units or {}) do
          if u.entry == s.boss and not u.dead and near(obs, s.stand, 4) and u.distance < 7 then there = true end
        end
        if there then memory.stepped, memory.changed = true, true say(obs, s.name .. " stands at our place: all step in beside him") end
      end
      return memory.stepped and b or s.aside
    end
  end
  return b
end

-- The leader to everyone: to each by name, for those not grouped yet hear it too.
local function broadcast(obs)
  local behind = memory.behind_now(obs)
  if not memory.changed and obs.tick % 4 ~= 0 then return end
  memory.changed = nil
  local a, b = memory.anchor or obs, behind or memory.anchor or obs
  local held = {}
  for guid, name in pairs(memory.holds or {}) do held[#held + 1] = name .. "=" .. guid end
  local g = guest()
  -- Held and let go again deep inside, we gather where he stands: three seconds of this order sent thirty-nine from Chromaggus'
  -- room towards the entrance, and three of eight healers were back after 107 seconds of his fight (2 Jan 2027 02:28:30).
  local at = memory.phase == "door" and arrival(obs) or obs
  if at ~= obs and obs.map == here.map and not near(obs, at, 60) then at = obs end
  local text = string.format("rs %s %d %.1f %.1f %.1f %s %.1f %.1f %.1f %.1f %.1f %.1f %s %s %s %d %s", memory.phase or "gather", obs.map, at.x, at.y, at.z,
    memory.target or "none", a.x, a.y, a.z, b.x, b.y, b.z, obs.guid, #held > 0 and table.concat(held, ",") or "none", g and g.guid or "none", (obs.dead or obs.ghost) and 1 or 0, include("raid/fallen").told(here, memory.run))
  for _, name in ipairs(data.members) do if name ~= me then wb.tell(name, text) end end
  if memory.guest then wb.tell(memory.guest, text) end   -- heard only while this policy runs it
end

local function set_phase(obs, phase)
  if memory.phase ~= phase then
    if include("raid/begun").holds(obs, here.stops and here.stops[memory.stop or 0], phase,
         { is_boss = is_boss, ours = function(guid) return allies.find(obs, guid) ~= nil end }) then
      if memory.phase == "fight" then return end
      phase = "fight"
    end
    memory.phase, memory.since, memory.changed = phase, obs.tick, true
    say(obs, "phase " .. phase)
  end
end

-- Those heard from lately. Each: name, map, x, y, z, hp, mana, dead, ghost.
local function present(obs, map)
  local list = {}
  for _, name in ipairs(data.members) do
    local h = memory.heard[name]
    if h and obs.time - h.time < FRESH and obs.time >= h.time and (not map or h.map == map) then h.name = name list[#list + 1] = h end
  end
  return list
end

-- ------------------------------------------------------------- the group

-- Whether the group is a raid; nil when this build cannot say.
local function is_raid()
  local r = rawget(wb, "roster") and wb.roster()
  if not r then return nil end
  return r.raid and true or false
end

-- A boss watches one of us (data.watched): whoever angers him meanwhile is
-- charged. No blow, no new spell, no healing until he looks away; not for his
-- tank. A cast under way is called off: any threat of ours while he looks is
-- enough, and six of eight watched were killed (24 Dec 09:44). What our curses
-- and burns still do to him cannot be taken back.
local function watched(obs)
  local seen
  for _, a in ipairs(wb.auras(obs.guid) or {}) do seen = seen or data.watched[a.spell] end
  if not seen or obs.dead or obs.ghost then memory.watched = nil return false end
  for _, u in ipairs(obs.units) do if u.target == obs.guid and is_boss(u.entry) then memory.watched = nil return false end end
  if not memory.watched then memory.watched = true say(obs, "watched: nothing is done until he looks away") end
  if obs.attacking then wb.stop_attack() end
  local cast = obs.casting_spell or 0
  if cast == 0 then cast = wb.channeling and wb.channeling() or 0 end
  if cast ~= 0 and wb.cancel then wb.cancel(cast) end
  return true
end

-- Two raids were one: somebody of ours who is in the other is still in our
-- group. Out of it before anything else: the leader stood by the door, counted
-- the old raid as enough, was inside before it had left, and called each who had
-- left back into it (24 Dec 07:47). Not in a place that is not where we are
-- bound, though: there it would put us out of the door.
local function other_raid(obs)
  if obs.in_combat or obs.dead or obs.ghost then return false end
  for _, place in pairs(data.instances) do if place.map == obs.map and place ~= data.instances[data.place] then return false end end
  for name in pairs(grouped()) do
    if name ~= me and data.everyone[name] and not data.role[name] then
      if obs.tick % 20 == 0 then
        say(obs, "leaving the group: " .. name .. " is in the other raid")
        wb.leave_party()
      end
      if obs.moving then stand(obs) end
      return true
    end
  end
  return false
end

-- One invitation a second, each name again after fifteen. A raid as soon as
-- there is a second member, since a party takes no sixth.
-- The server takes an invitation only from the one who leads the group, and that need
-- not be our leader (Hoxmir, not Tibdan, 24 Dec 13:12: a tank stood outside). Who, then?
-- Nil when it is we, or nobody can say.
local function head(obs)
  local r = rawget(wb, "roster") and wb.roster() or {}
  if not r.in_group or not r.leader or r.leader == obs.guid then return nil end
  for name, guid in pairs(grouped()) do if guid == r.leader and data.role[name] then return name end end
end
local function call_in(obs, name)
  local by = head(obs)
  if by then wb.tell(by, "ri " .. name) else wb.invite(proper(name)) end
end
local function form(obs)
  if obs.tick % 4 ~= 0 then return end
  local have, n = grouped(), 0
  for _ in pairs(have) do n = n + 1 end
  local raid = is_raid()
  if n >= 1 and not raid then
    if not rawget(wb, "raid_convert") then
      if not memory.no_raid then memory.no_raid = true say(obs, "this build cannot make the group a raid: five is all there will be") end
    elseif obs.tick % 20 == 0 then wb.raid_convert() end
    if n >= 4 then return end   -- a party takes no sixth: the raid first
  end
  memory.asked = memory.asked or {}
  if memory.guest and raid and not have[memory.guest] and obs.tick % 60 == 0 then call_in(obs, memory.guest) return end
  for _, h in ipairs(present(obs)) do
    local at = memory.asked[h.name]
    if not have[h.name] and not (at and obs.tick >= at and obs.tick - at < 60) then
      memory.asked[h.name] = obs.tick
      call_in(obs, h.name)
      return
    end
  end
end


-- Where our healers are, from where I stand: read after a tank dead in the first seconds of a
-- fight, to tell a pull that outran them from blows too heavy for the gear (25 Dec 00:28).
local function healers_at(obs)
  local out = {}
  for _, h in ipairs(present(obs, obs.map)) do
    if data.role[h.name] == "healer" and h.x then
      out[#out + 1] = string.format("%s %s%.0f", h.name, (h.dead or h.ghost) and "dead " or "", math.sqrt((h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2))
    end
  end
  return table.concat(out, ", ")
end

-- ------------------------------------------------------------- the dead

-- Dead: lie still until raised. Release only when the leader says so, or
-- nobody has been heard from for five minutes.
local function dead(obs, orders)
  if not memory.died then
    memory.died = { tick = obs.tick, map = obs.map }
    say(obs, "died")
    if data.role[me] == "tank" then wb.log(string.format("TANK DEAD %s of %d health: healers %s", me, memory.whole or obs.max_health or 0, healers_at(obs))) end
    local s = memory.spent
    if s and obs.tick >= s.seen and obs.tick - s.seen < 40 then
      wb.log(string.format("SPENT seconds=%.0f casting=%.0f%% out_of_fire=%.0f%% to_place=%.0f%%", s.all / 4, s.cast / s.all * 100, s.fire / s.all * 100, s.place / s.all * 100))
    end
  end
  local d = memory.died
  if raise.offered(obs) then return end
  if not obs.ghost then
    local told = orders and orders.phase == "wipe" or leading and memory.phase == "wipe"
    if memory.release_told and obs.tick >= memory.release_told and obs.tick - memory.release_told < 240 then told = true end
    if include("raid/stone").up(obs, leading and memory.phase or orders and orders.phase, told) then return end
    if (told or (not orders and not leading and obs.tick - d.tick > 7200)) and obs.tick % 8 == 0 then wb.release() end
    return
  end
  -- A ghost: back to the door; the portal gives the body back.
  if obs.map ~= here.map and d.map == here.map then return through(obs, here.outside.door, here.outside.meet) end
  local c = obs.corpse
  if not c or not c.same_map then return end
  if c.distance > 30 then return go(obs, c) end
  if (c.wait or 0) <= 0 then stand(obs) wb.reclaim() end
end

-- ------------------------------------------------------------- fighting

local SCARES = { "Psychic Scream", "Fear", "Howl of Terror", "Intimidating Shout" }
local function calm(obs)   -- what sends enemies running brings the next pack
  memory.shy = memory.shy or {}
  for _, name in ipairs(SCARES) do
    local id = camp.known(name)
    if id then memory.shy[id] = { at = obs.tick, wait = 8 } end
  end
end

-- A boss alone: one tank has him, the one the leader named, and nobody else
-- taunts. (Magmadar, 11:34: eight taunted in turn, and he turned to each.)
-- Those held aside and let be (data.leave) do not count.
-- One of those who come back as fast as they fall (data.lua, `small`): with a
-- boss they count for nothing, or he would never be fought as one (20:00).
local function small_one(entry)
  for _, s in ipairs(here.stops) do
    local small = s.small or s.march and s.march.small
    if small and small[entry] then return true end
  end
  return false
end
-- (Nefarian counts so whatever else is up: his calls bring totems and Infernals, and the tank he looked at left him for a
-- totem in the middle of us; he came along, and one breath killed twenty-five, 31 Dec 06:58:36.)
local function alone_with(foes)
  local one
  for _, u in ipairs(foes) do local s = is_boss(u.entry) if s and s.waves and not u.dead then return u, s end end
  for _, u in ipairs(foes) do
    if not data.leave[u.entry] and not data.idle[u.entry] and not data.sons[u.entry] and not small_one(u.entry) then if one then return end one = u end
  end
  local s = one and is_boss(one.entry)
  if s then return one, s end
end
local function pile(guid)   -- how many of what a tank is relieved for (data.swap); and is it enough
  for _, a in ipairs(guid and wb.auras(guid) or {}) do
    local s = a.harmful and wb.spell(a.spell)
    local most = s and data.swap[s.name or ""]
    if most then return a.stacks or 1, (a.stacks or 1) >= most end
  end
  return 0, false
end

-- The leader: which tank holds which enemy. The biggest is the first tank's;
-- every other goes to a living tank, the least burdened first, and stays its.
local function assign(obs, foes)
  local holds, load = {}, {}
  local free = {}
  local turned = here.sheep and include("raid/prophet").turned(obs) or {}      -- one who is turned against us holds nobody
  local guids = next(turned) and grouped() or {}
  for _, name in ipairs(data.tanks) do
    local h = memory.heard[name]
    local up = name == me and not (obs.dead or obs.ghost) or h and obs.time - h.time < FRESH and not h.dead and not h.ghost and h.map == obs.map
    if up and not turned[guids[name] or 0] then free[#free + 1] = name load[name] = 0 end
  end
  if #free == 0 then memory.holds = holds return end
  local list = {}
  for _, u in ipairs(foes) do if not data.idle[u.entry] then list[#list + 1] = u end end
  table.sort(list, function(a, b) if a.max_health ~= b.max_health then return a.max_health > b.max_health end return a.guid < b.guid end)
  local queue = false                                    -- one the first five wait their turn at
  for _, u in ipairs(list) do local s = is_boss(u.entry) queue = queue or s and s.before end
  local person = guest_holds()
  for _, u in ipairs(list) do
    if person and u.target == person.guid and not is_boss(u.entry) then holds[u.guid] = "guest" end
  end
  for _, u in ipairs(list) do
    local was = not holds[u.guid] and memory.holds and memory.holds[u.guid]
    if was and load[was] then holds[u.guid] = was load[was] = load[was] + (is_boss(u.entry) and small_one(list[#list].entry) and 99 or 1) end
  end
  for _, u in ipairs(list) do
    if not holds[u.guid] then
      local best
      local function weight(name) return load[name] + (queue and small_one(u.entry) and place_in(data.tanks, name) <= FIRST and 50 or 0) end
      for _, name in ipairs(free) do if not best or weight(name) < weight(best) then best = name end end
      holds[u.guid] = best
      load[best] = load[best] + (is_boss(u.entry) and small_one(list[#list].entry) and 99 or 1)   -- his tank has him alone
      memory.changed = true
    end
  end
  memory.holds = holds
end

-- His tank carries too much of what he piles up: the tank with the least takes
-- him, one that holds nothing else.
local function relieve(obs, foes)
  local boss = alone_with(foes)
  local holder = boss and memory.holds and memory.holds[boss.guid]
  local have = grouped()
  have[me] = obs.guid
  if not holder or not have[holder] or not select(2, pile(have[holder])) then return end
  if memory.relieved and obs.tick >= memory.relieved and obs.tick - memory.relieved < 40 then return end
  local busy, best, least = {}, nil, 3
  for _, name in pairs(memory.holds) do busy[name] = true end
  for _, name in ipairs(data.tanks) do
    local u = have[name] and (name == me and obs or allies.find(obs, have[name]))
    if u and not busy[name] and not u.dead and not u.ghost and u.health > u.max_health * 0.6 then
      local n = pile(have[name])
      if n < least then best, least = name, n end
    end
  end
  if not best then return end
  say(obs, string.format("%s has %d on it, %s takes him", holder, (pile(have[holder])), best))
  memory.holds[boss.guid], memory.changed, memory.relieved = best, true, obs.tick
end

-- A boss no taunt holds who is in the fight, and whether his small ones are mine to keep down:
-- the first three living mages', by name.
local function careful_up(foes)
  for _, u in ipairs(foes) do
    local b = is_boss(u.entry)
    if b and b.careful and not u.dead and u.target then return u end
  end
end
local function small_keeper(obs)
  if obs.class ~= 8 then return false end
  local rank = 0
  for _, m in ipairs(allies.list(obs, 80)) do if m.class == 8 and not m.dead and string.lower(m.name or "") < me then rank = rank + 1 end end
  return rank < 3
end

-- One at a time: the smallest first, a boss last; the one under way until it is dead.
local function kill_order(foes)
  -- Images of him beside him: the true one, and none of them.
  local true_one = include("raid/prophet").pick(foes, is_boss)
  if true_one then return true_one end
  local master, let
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    if s and s.blood and memory.met then foes = blood.order(foes, s.blood, (blood.due(memory.now_tick or 0, memory.met, s.blood))) break end
  end
  for _, u in ipairs(foes) do
    if data.leave[u.entry] then let = true elseif is_boss(u.entry) then master = u end
  end
  if master and let then
    local rest = {}
    for _, u in ipairs(foes) do if not data.leave[u.entry] then rest[#rest + 1] = u end end
    foes = rest
  end
  local first = {}
  for _, u in ipairs(foes) do if data.first[u.entry] then first[#first + 1] = u end end
  if #first > 0 then foes = first
  else                                                   -- those who come back in half a minute: last
    local big, small, only = {}, {}, true
    for _, u in ipairs(foes) do
      if small_one(u.entry) then small[#small + 1] = u else big[#big + 1] = u only = only and is_boss(u.entry) end
    end
    -- But four and more of them before a boss: they are at the healers. Not
    -- where they never cease (Broodlord): there two thirds of all we did went
    -- into them, and an eighth of what he has into him (00:36). The mages and
    -- the spare tanks see to them.
    local master = big[1] and is_boss(big[1].entry)
    if #big > 0 and #small > 0 then foes = only and #small >= 4 and not (master and master.before) and small or big end
  end
  local now = find(foes, memory.target)
  local most
  for _, u in ipairs(foes) do
    if data.together[u.entry] and (not most or u.health > most.health or u.health == most.health and u.guid < most.guid) then most = u end
  end
  if most then
    if now and data.together[now.entry] and now.health > most.health - most.max_health * 0.08 then return now end
    return most
  end
  if now and not (is_boss(now.entry) and #foes > 1) then return now end
  local best
  for _, u in ipairs(foes) do
    if not best or (is_boss(u.entry) and 1 or 0) < (is_boss(best.entry) and 1 or 0) or
       (is_boss(u.entry) and 1 or 0) == (is_boss(best.entry) and 1 or 0) and
       (u.max_health < best.max_health or u.max_health == best.max_health and u.guid < best.guid) then best = u end
  end
  return best
end

-- A tank's part: the enemy it was given, else one that is on somebody who is no tank.
local function where(obs, guid)
  if guid == obs.guid then return obs end
  local u = guid and allies.find(obs, guid)
  return u and u.x and u or nil
end
-- The second tank: the first living one in the list that is not `holder`.
local function second(obs, holder)
  local have = grouped()
  have[me] = "me"
  for _, t in ipairs(data.tanks) do
    local h = memory.heard and memory.heard[t]
    local u = have[t] and t ~= me and allies.find(obs, have[t])
    local aside = false                                    -- one with a Core Rager has its hands full
    for guid, name in pairs(memory.asides or {}) do aside = aside or name == t end
    if t ~= holder and not aside and have[t] and not (u and u.dead) and not (h and h.dead) then return t end
  end
end
-- Of the living tanks the one nearest to him (he blinks: it takes him there).
local function nearest_tank(obs, boss)
  local with, best, least = grouped(), nil, nil
  for _, name in ipairs(data.tanks) do
    local u = name == me and obs or allies.find(obs, with[name] or "")
    if u and u.x and not u.dead and not u.ghost then
      local d = (u.x - boss.x) ^ 2 + (u.y - boss.y) ^ 2
      if not least or d < least then best, least = name, d end
    end
  end
  return best
end

-- One that is let be is held aside, out of its master's reach (Golemagg makes
-- his Core Ragers stronger) and not beside the raid: a tank to each side.
local function hold_aside(obs, foes, holds)
  memory.asides = {}
  local mine, master
  for _, u in ipairs(foes) do
    if data.leave[u.entry] then
      memory.asides[u.guid] = holds and holds[u.guid]
      if holds and holds[u.guid] == me then mine = u end
    elseif is_boss(u.entry) then master = u end
  end
  -- Two of a kind that must be fought alone, in one fight: fought as a pair. The one we kill
  -- stays at our place; the tank who holds the other leads him twenty-five yards to one side
  -- and only holds him, so that neither's clap or storm reaches both groups. Two stood nine
  -- yards apart on the Guardians' field and came as one (25 Dec 08:32).
  local pair = false
  if not master then
    local kin = {}
    for _, u in ipairs(foes) do if data.alone[u.entry] and not u.dead then kin[#kin + 1] = u end end
    if #kin >= 2 then
      local target = leading and memory.target or memory.orders and memory.orders.target
      for _, u in ipairs(kin) do if u.guid == target then master = u end end
      master = master or kin[1]
      for _, u in ipairs(kin) do
        if u.guid ~= master.guid then
          memory.asides[u.guid] = holds and holds[u.guid]
          if holds and holds[u.guid] == me then mine, pair = u, true end
        end
      end
    end
  end
  if not mine or not master then memory.aside = nil return false end
  if pair and memory.pair_said ~= mine.guid then
    memory.pair_said = mine.guid
    say(obs, string.format("PAIR: I hold the second %s aside, twenty-five yards from our place", mine.name or "one"))
  end
  local anchor = leading and memory.anchor or memory.orders and memory.orders.anchor
  local behind = leading and memory.behind or memory.orders and memory.orders.behind
  if mine.target == obs.guid and anchor and behind then
    local a = memory.aside
    if not a or a.guid ~= mine.guid or obs.tick < a.tick then
      local others = {}
      for guid in pairs(memory.asides) do others[#others + 1] = guid end
      table.sort(others)
      a = { guid = mine.guid, tick = obs.tick, side = others[1] == mine.guid and 1 or -1, tries = 0 }
      memory.aside = a
    end
    if not a.x then
      local back = math.atan2(behind.y - anchor.y, behind.x - anchor.x) + a.side * math.pi / 3
      local far = pair and 25 or data.aside
      a.x, a.y, a.z = anchor.x + far * math.cos(back), anchor.y + far * math.sin(back), anchor.z
      a.tick, a.there = obs.tick, false
    end
    if near(obs, a, 6) then a.there = true end
    if not a.there and obs.tick - a.tick > 16 and not obs.moving then    -- closed that way: the other side, then here
      a.tries = a.tries + 1
      if a.tries < 2 then a.side, a.x = -a.side, nil else a.there = true end
    end
    if not a.there and a.x then
      tank.raid(obs, mine)
      go(obs, a)
      return true
    end
  end
  if not tank.raid(obs, mine) then combat.fight(obs, mine) end
  return true
end

-- One who stands in the lava (Ragnaros): those who strike him go to the ground
-- nearest him. His body reaches there, so from there he counts as close, or
-- they would walk on into him; the server says whether a blow lands.
local function go_up(obs, u, s, second_side)
  local r = memory.rim
  if not r or r.guid ~= u.guid or obs.tick < r.seen or obs.tick - r.seen > 80 then
    r = { guid = u.guid, side = second_side and 2 or 1, i = 1, at = -9 }
    memory.rim = r
  end
  r.seen = obs.tick
  local spots = s.rim and s.rim[r.side] or { s.stand }
  local spot = spots[r.i]
  -- Refused for range from there: the next spot along the rim.
  if near(obs, spot, 7) and not obs.moving and (obs.tick - r.at >= 8 or obs.tick < r.at) then
    for _, p in ipairs(obs.presses or {}) do
      if p.stage == "failed" and p.reason == 97 and (p.age or 9) < 0.6 then
        r.i, r.at = r.i % #spots + 1, obs.tick
        say(obs, string.format("out of reach of %s from %.0f %.0f, on to %.0f %.0f", s.name, obs.x, obs.y, spots[r.i].x, spots[r.i].y))
        spot = spots[r.i]
        break
      end
    end
  end
  -- The ground ends short of the spot (3.8 yards, 14:45: both tanks walked on
  -- the whole fight and struck nothing): where it ends is as near as one gets.
  if obs.moving then r.still = nil else r.still = r.still or obs.tick end
  local ends = r.still and obs.tick - r.still > 5 and near(obs, spot, 7)
  if near(obs, spot, 1.2) or ends then
    if obs.moving then stand(obs) end
    u.distance = math.min(u.distance, 3)
    return false
  end
  go(obs, spot)
  return true
end

-- The post of a tank that does not have him: the second, the third and so on by turns.
local function flank_of(stop) return stop.flank2 and place_in(data.tanks, me) % 2 == 1 and stop.flank2 or stop.flank end
-- His Mortal Strike is more than a tank has (5,720 of 4,979, twenty seconds in,
-- 22:37), and comes again every half minute: what halves a blow is pressed
-- before it, not when it is too late. Whoever takes over presses at once.
local BRACE = { [1] = { "Shield Wall", "Last Stand" }, [2] = { "Divine Protection", "Lay on Hands" }, [11] = { "Barkskin", "Survival Instincts" } }
local function brace(obs, boss)
  local b = memory.brace
  if not b or obs.tick < b.last or obs.tick - b.last > 60 then b = { at = obs.tick, n = 0 } memory.brace = b end
  b.last = obs.tick
  -- His clock runs from when he is met, not from when he turned to us: counted
  -- so, the first came one second late, and the blow was 6,553 (03:32).
  local first = leading and memory.met and b.at - memory.met < 80
  local since = obs.tick - (first and memory.met or b.at)
  local names = BRACE[obs.class] or {}
  -- A careful one's first: he is met twenty-five yards before our place, with no healer near enough.
  -- Four blows, 7,200, killed our first tank there in six seconds with nothing raised (25 Dec 18:48:43).
  -- So the wall for the way back, and the second before his Mortal Strike.
  local met = here.stops[memory.stop or 0]
  local early = first and met and met.careful
  -- One whose breath is a tank's death (`breath`: Shadow Flame, two seconds to cast, then 1,750 a second for
  -- ten, Spell.dbc 22539 and 22682): the wall lasts twelve, so it is raised as he draws it, and one thing a
  -- breath. Raised on taking him over, it was gone before the next, and four tanks died of it (27 Dec 04:05).
  -- Which boss it is goes by himself: only the leader knows at which stop we are (two tanks raised theirs
  -- the old way, 27 Dec 04:18:48, 04:19:05).
  local his = boss and is_boss(boss.entry)
  if his and his.breath and not early then
    if boss.casting_spell ~= his.breath then b.drawn = nil return false end
    if b.drawn then return false end
    for _, name in ipairs(names) do
      if name ~= "Lay on Hands" and camp.known(name) and camp.press(obs, name) then
        b.drawn = true
        say(obs, "BRACE " .. name .. ": he draws his breath")
        return true
      end
    end
    return false
  end
  local due = early and { 1, 52 } or first and { 52, 160 } or { 4, 60 }
  local name = names[b.n + 1]
  if not name or since < due[b.n + 1] then return false end
  if since > due[b.n + 1] + (early and 90 or 40) or not camp.known(name) then b.n = b.n + 1 return false end
  if name == "Lay on Hands" then b.n = b.n + 1 return false end
  -- Kept for the run from one who is led a long way: spent on a Guardian on the road, it was not
  -- back three minutes later, and our leader died two strides from the crystal (25 Dec 14:31:33).
  local led = leading and here.stops[memory.stop or 0]
  if led and led.escort and b.n == 0 then b.n = 1 return false end
  if camp.press(obs, name) then b.n = b.n + 1 say(obs, "BRACE " .. name) return true end
  return false
end
local cloud
-- He and his officers' lots: a long fight on one filling of mana. His Thundercrash halves the
-- health one has, so it kills nobody, and filling all up again after each is mana lost: the
-- tanks are healed, the others under `thrift` only. Both priests were dry at the third of
-- seven lots, and he had the raid at 59% (24 Dec 14:43).
function ruins.lot(list)
  for _, u in ipairs(list or {}) do
    if not u.dead then
      for _, s in ipairs(here.stops) do
        if s.lots and (s.lots[u.entry] or u.entry == s.boss) and (u.in_combat or u.target and string.find(u.target, "[^0]")) then return s, u end
      end
    end
  end
end
function ruins.thrift(obs)
  local s = here.thrifty and ruins.lot(obs.units)
  return s and (obs.power or 0) < (obs.max_power or 0) * 0.6 and s.thrift or nil      -- with mana to spare all are healed (15:01: four healers at 90%, all others at a third)
end

-- What a boss of the Ruins asks of each of us (raid/ruins.lua), the leader too.
function ruins.step(obs, foes, holds)
  -- One whose fight ranges over a whole field (crystals) is ours from as far as he is seen at
  -- all: a hundred yards from Ossirian his runner had no boss among its foes, this was not
  -- reached, he turned back towards the fight, and so to and fro for forty-nine seconds on the
  -- way to the fourth crystal place (25 Dec 09:03).
  local seen = false
  for _, u in ipairs(foes) do local s = is_boss(u.entry) if s and s.ruins and not u.dead then seen = true end end
  if not seen and rawget(wb, "foes") then
    for _, u in ipairs(wb.foes(400) or {}) do
      local s = is_boss(u.entry)
      if s and s.ruins == "crystals" and not u.dead and u.in_combat and u.x then
        u.distance = u.distance or math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
        foes = { u }
      end
    end
  end
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry) or u.guid == (include("raid/prophet").fullest(foes, data.mana) or {}).guid and data.mana[u.entry]
    if s and s.ruins and not u.dead then
      if s.ruins == "crystals" then
        if obs.in_combat then memory.his_fight, memory.thrown_out = u.guid, nil
        elseif memory.his_fight == u.guid and u.in_combat and not memory.thrown_out then
          memory.thrown_out = true
          say(obs, string.format("out of his fight, he is %.0f yards off: back to him", u.distance or 0))
        end
      end
      local have = grouped()
      return ruins.run(obs, foes, u, s, { me = me, role = role, healer = HEALER, holds = u.target == obs.guid or holds and holds[u.guid] == me or false,
        go = function(p) go(obs, p) end, stand = function() stand(obs) end, say = function(t) say(obs, t) end,
        threat = rawget(wb, "threat"),
        -- On the long legs nobody but his tanks strikes: tried on the second half alone, he went 5.9
        -- and some seven yards a second, where 2.9 and 1.9 had been without (25 Dec 16:32, 16:45).
        long = true, stop = true,
        -- Every second one of the healers who live, in their order.
        van = (function()
          local n = 0
          for _, name in ipairs(HEALER and data.healers or {}) do
            local o = name ~= me and have[name] and allies.find(obs, have[name])
            if name == me or have[name] and not (o and (o.dead or o.ghost)) then n = n + 1 end
            if name == me then return n % 2 == 0 end
          end
          return false
        end)(),
        call = function(c)
          for name in pairs(have) do
            if name ~= me and data.role[name] then wb.tell(name, string.format("rk %s %.1f %.1f %.1f", c.guid, c.x, c.y, c.z or obs.z)) end
          end
        end,
        -- By a tank, or by what is none of us: a warlock's or a mage's summoned one holds him as
        -- well, and all hands were held seventeen seconds of a weakness for it (25 Dec 13:01:42).
        tanked = function(g)
          for _, n in ipairs(data.tanks) do if have[n] == g then return true end end
          for _, h in pairs(have) do if h == g then return false end end
          return true
        end,
        strike = function(t) if role ~= "tank" or not tank.raid(obs, t) then combat.fight(obs, t) end end,
        -- How well the tank he looks at is, as a part of its whole health; nil when that is no tank.
        holder = function(g)
          for _, n in ipairs(data.tanks) do
            if have[n] == g and n ~= me then local o = allies.find(obs, g) return o and not o.dead and (o.health or 1) / math.max(o.max_health or 1, 1) or nil end
          end
        end,
        alive = function(name)
          if name == me then return true end
          local o = have[name] and allies.find(obs, have[name])
          return have[name] ~= nil and not (o and (o.dead or o.ghost))
        end })
    end
  end
  return false
end

function living_tank(obs)
  local have = grouped()
  return function(name)
    if name == me then return not (obs.dead or obs.ghost) and obs.guid or nil end
    local u = have[name] and allies.find(obs, have[name])
    return u and not u.dead and not u.ghost and have[name] or nil
  end
end
-- Of a pack woken from behind a corner (data.shot_at) those who have come to our place. 30: the reach of its casters
-- (Bomb 22334 and what they cast, by the client's spell data): who stands farther off does us no harm and comes after us.
-- A tank met half of thirteen by the corner, all forty followed him there, and Firemaw turns beside it: he was on us 82
-- seconds after the fight began (2 Jan 2027 00:02:53 to 00:04:15).
function memory.come(foes, anchor)
  local pack, here_now = false, {}
  for _, u in ipairs(foes) do
    pack = pack or data.shot_at[u.entry or 0] and not data.stamps[u.entry]
    if is_boss(u.entry) then return foes end
    if not (anchor and anchor.x and u.x) or (u.x - anchor.x) ^ 2 + (u.y - anchor.y) ^ 2 <= 30 ^ 2 then here_now[#here_now + 1] = u end
  end
  return pack and here_now or foes
end
local function hold(obs, foes, holds, tanks)
  local place = leading and memory.anchor or memory.orders and memory.orders.anchor
  local come = memory.come(foes, place)
  if #come == 0 and #foes > 0 then      -- none of them yet: at our place
    if not near(obs, place, 6) then go(obs, place) elseif obs.moving then stand(obs) end
    return true
  end
  foes = come
  local three = include("raid/guards").of(here.stops, leading and memory.anchor or memory.orders and memory.orders.anchor)
  if three and include("raid/guards").tank(three, obs, foes, holds, data.tanks, { me = me, living = living_tank(obs), go = go, stand = stand, near = near, known = camp.known, press = camp.press }) then return true end
  if ruins.step(obs, foes, holds) then return true end
  if cloud(obs, foes) then return true end
  if hold_aside(obs, foes, holds) then return true end
  local mine
  local boss, stop = alone_with(foes)
  local holder = boss and holds and holds[boss.guid]
  if boss and holder ~= me and boss.target ~= obs.guid and not (stop.before and place_in(data.tanks, me) <= FIRST) then   -- others have been given small ones: those
    for guid, name in pairs(holds or {}) do
      if name == me and guid ~= boss.guid and find(foes, guid) then boss, stop, holder = nil, nil, nil break end
    end
  end
  if boss and stop.rooted and go_up(obs, boss, stop, holder ~= me) then return true end
  -- One who blinks is led home by whichever tank he is at: by blinks and taunts
  -- Shazzrah came 60 yards east, where three more joined at 20% (13:44).
  if boss and stop.wide and not stop.stays and not stop.rooted and not stop.before and boss.target == obs.guid then
    local off = (boss.x - stop.x) ^ 2 + (boss.y - stop.y) ^ 2
    if off > 20 ^ 2 then memory.home = true elseif off < 8 ^ 2 then memory.home = nil end
    if memory.home and not near(obs, stop, 4) then
      tank.raid(obs, boss)
      go(obs, stop)
      return true
    end
  else
    memory.home = nil
  end
  local by = boss and stop.breath and { me = me, tanks = data.tanks, living = living_tank(obs), aura = camp.aura, known = camp.known, press = camp.press,
    tank = function(name) return data.role[name] == "tank" end }
  -- One so big that his tank strikes him from thirteen yards: led to five it went to and fro between two places, hit him
  -- four times in ten seconds, and he took the next tank, who stood on our side of him (Nefarian, 31 Dec 06:20:26).
  if by and stop.waves then by.round = math.max(5, math.min(boss.distance or 5, 17)) end
  if by and role == "tank" then include("raid/swap").taunt(obs, boss, by) end
  -- Before the roar, not after it: once it runs he has gone after it.
  local he, his = nil, nil
  for _, u in ipairs(foes) do local s = is_boss(u.entry) if s and s.waves and not u.dead then he, his = u, s end end
  if he and include("raid/throne").calm(obs, his, he, { known = camp.known, press = camp.press }) then return true end
  if he and include("raid/throne").bones(obs, his, he, { go = go, stand = stand, near = near, tanks = data.tanks, living = living_tank(obs), known = camp.known, press = camp.press }) then return true end
  if boss and holder and data.role[holder] == "tank" then
    -- One no taunt holds has chosen his tank himself: that one goes to the place.
    -- (Nefarian: a dozen taunts in a row turned nothing, 31 Dec 06:20:41 to 06:22:20.)
    if holder == me and not (stop.waves and tanks[boss.target] and boss.target ~= obs.guid) or (stop.from or stop.before or stop.waves) and boss.target == obs.guid then
      if stop.before and boss.target == obs.guid and brace(obs, boss) then return true end
      -- He is held where he was brought: the raid goes round him, not he round
      -- the raid. After a fear (his Panic) back to that spot before anything else.
      if stop.fears and camp.known("Berserker Rage") and camp.aura(obs.guid, "Panic") and camp.press(obs, "Berserker Rage") then return true end
      local spot = leading and memory.anchor or memory.orders and memory.orders.anchor
      local phase = leading and memory.phase or memory.orders and memory.orders.phase
      -- Not one who is walked from place to place: kept within twelve yards of where he was
      -- fetched to, our first tank struck Ossirian once in a hundred seconds, lost sight of him,
      -- called the fight over at 46% and walked off; he fell to 29% (25 Dec 14:19:22 to 14:23).
      if stop.escort then memory.back = nil end
      if spot and phase == "fight" and not stop.escort and not stop.rooted and not camp.aura(obs.guid, "Panic") then
        -- Six yards were too many: he stood at the far side of it, and half of
        -- those who shoot had him out of reach or behind the wall (02:59).
        -- Before a breath it is a side that is kept, not a place: the one from which he looks away from us (raid/swap.lua).
        local side, was, will = nil, nil, nil
        -- He who comes to us by himself stands where his tank first held him, 23 yards from our place: beyond fifteen the step
        -- round him and the way back took turns each second, the tank stayed, and the four rogues he had called before
        -- him died of one breath (31 Dec 08:07:47 to 08:07:55). Thirty: that, and the reach he is struck from.
        if by and boss.target == obs.guid and near(obs, spot, stop.waves and 30 or 15) then side, was, will = include("raid/swap").side(obs, boss, by) end
        if type(side) == "table" and boss.distance < (stop.waves and 20 or 12) then
          memory.back = nil
          if stop.waves then tank.raid(obs, boss) end      -- it strikes him on the way
          if obs.tick % 8 == 0 or not memory.to_side then wb.log(string.format("SIDE: %d of us before him, to %.0f %.0f: %d", was, side.x, side.y, will)) end
          memory.to_side = true
          go(obs, side)
          return true
        elseif memory.to_side then memory.to_side = nil stand(obs) end
        if side == true and not (stop.tight and not near(obs, spot, stop.tight + 0.2)) then memory.back = nil
        elseif not near(obs, spot, stop.tight and stop.tight + 0.2 or stop.before and 3.5 or stop.from and 6 or 12) then memory.back = true end
        -- And at one who is no tank: to him, and struck. The next tank went to and fro between him and our place for ten
        -- seconds, and two breaths took fourteen of us (31 Dec 08:09:44 to 08:10:08).
        if stop.waves and boss.target ~= obs.guid then memory.back = nil end
        if memory.back and near(obs, spot, stop.tight or stop.before and 1.8 or 4) then memory.back = nil stand(obs) end
        if memory.back then go(obs, spot) if boss.distance > 5 or obs.moving then return true end end
      end
      if not tank.raid(obs, boss) then combat.fight(obs, boss) end
      return true
    end
    -- He is at one who is no tank, two seconds and more: the second takes him.
    if tanks[boss.target] then memory.stray = nil else memory.stray = memory.stray or obs.tick end
    local taker, wait = second(obs, holder), 8
    if stop.wide then taker, wait = nearest_tank(obs, boss), 2 end
    local spare = not (memory.stray and obs.tick - memory.stray >= wait and taker == me)
    if stop.from or stop.before or stop.waves then spare = true end      -- no taunt holds him
    -- Unless he is one a taunt may hold after all (`careful`: the public data gives Broodlord no
    -- such guard): at one who is no tank for half a second, the tank nearest him taunts, and a
    -- second later what he looks at is written. Two taunts that turned nothing: no more of them.
    if stop.careful and stop.taunts and (memory.taunt_void or 0) < 2 then      -- Broodlord: missed, two of two (20:48)
      local t = memory.taunted
      if t and obs.tick - t.tick >= 4 and not t.read then
        t.read = true
        local at = "nobody"
        for name, guid in pairs(grouped()) do if guid == boss.target then at = name end end
        if boss.target == obs.guid then at = me end
        if data.role[at] == "tank" then memory.taunt_void = 0 else memory.taunt_void = (memory.taunt_void or 0) + 1 end
        say(obs, string.format("taunt by %s: target now %s", me, at))
      end
      if memory.stray and obs.tick - memory.stray >= 2 and nearest_tank(obs, boss) == me then
        spare = false
        if boss.distance < 5 and (not t or obs.tick < t.tick or obs.tick - t.tick >= 32) then memory.taunted = { tick = obs.tick } end
      end
    end
    -- Who waits its turn at a drake stands so too that nobody else is before him when he turns to it: his wing beat
    -- throws the first tank off and takes its threat, he looked at one who waited on our side of him, and the breath a
    -- second later took fifteen and then all of us, he at 12% (Flamegor, 30 Dec 22:28:43 and 22:31:03).
    local post = memory.orders and memory.orders.anchor or memory.anchor
    local wide = stop.waves and 25 or 15
    local beside = by and post and boss.distance < wide and near(obs, post, wide + 10) and (boss.x - post.x) ^ 2 + (boss.y - post.y) ^ 2 < wide ^ 2
    if beside then
      local side, was, will = include("raid/swap").side(obs, boss, by)
      if type(side) == "table" then
        if not memory.to_side then wb.log(string.format("SIDE: waiting, %d of us before him if he turned to me, round to where it is %d", was, will)) end
        memory.to_side, memory.to_flank = true, nil
        go(obs, side)
        return true
      elseif memory.to_side then memory.to_side = nil stand(obs) end
    end
    if stop.flank and not beside then
      -- The tank he looks at burns and stands there: the others are not beside it when it ends.
      local flank, one = flank_of(stop), find(allies.list(obs, 60), boss.target)
      if one and one.x and (one.x - flank.x) ^ 2 + (one.y - flank.y) ^ 2 < 12.5 ^ 2 then
        for _, a in ipairs(wb.auras(one.guid) or {}) do if data.bomb[a.spell] then flank = flank == stop.flank and stop.flank2 or stop.flank end end
      end
      if near(obs, flank, 3) then
        if memory.to_flank then memory.to_flank = nil stand(obs) end
      elseif memory.to_flank or not near(obs, flank, 6) then
        memory.to_flank = true
        go(obs, flank)
        return true
      end
    end
    if stop.waves and include("raid/throne").under(obs, boss) then return true end
    if not tank.raid(obs, boss, spare, stop.from ~= nil or stop.before ~= nil or stop.waves ~= nil) then combat.fight(obs, boss) end
    return true
  end
  -- A big one before any small one; and while one is up, no small one is gone
  -- after far from where we stand: our first tank left a Hatcher for whelps
  -- ahead, one after the other, 70 yards on, and the healers died behind (23:19).
  local big = false
  for _, u in ipairs(foes) do big = big or not small_one(u.entry) end
  local post = leading and memory.anchor or memory.orders and memory.orders.anchor or obs
  -- And one that is on its way to a tank is let come: at the wasps of the Ruins two tanks
  -- went thirty yards ahead of us, two packs more joined there, and all died (24 Dec 15:32).
  -- Nor is a tank to go up to the door they come from: at Nefarian's waves three of them and two healers stood there,
  -- a hundred yards from us, held all of the bronze ones and died, and ten came at us at once (31 Dec 06:34:43 to 06:35:22).
  local seat = include("raid/throne").of(here.stops)
  local waves = seat and field.gap(post, seat.waves.stand) < 1
  local function strays(u)
    if u.distance <= 6 or field.gap(u, post) <= 18 then return false end
    if waves then return true end
    return big and small_one(u.entry) or u.moving and tanks[u.target] and field.gap(obs, post) < 25 or false
  end
  local function worth(u) return (small_one(u.entry) and 0 or 2) + (u.target ~= obs.guid and 1 or 0) end
  for guid, name in pairs(holds or {}) do
    if name == me then
      local u = find(foes, guid)
      if u and not strays(u) and (not mine or worth(u) > worth(mine)) then mine = u end
    end
  end
  if not mine then
    for _, u in ipairs(foes) do
      if not tanks[u.target] and not strays(u) and (not mine or u.distance < mine.distance) then mine = u end
    end
  end
  mine = mine or find(foes, memory.orders and memory.orders.target) or foes[1]
  if not mine then return false end
  if strays(mine) and (waves or mine.moving and tanks[mine.target]) then
    if not near(obs, post, 6) then go(obs, post) elseif obs.moving then stand(obs) end
    return true
  end
  -- Several who stamp: he who looks at me is led to his own place, away from the others' and from all of us.
  local apart = data.stamps[mine.entry or 0] and mine.target == obs.guid and include("raid/guards").of(here.stops, post)
  local spot = apart and include("raid/guards").spot(apart, foes, include("raid/guards").deal(apart.entry, foes, holds, data.tanks, living_tank(obs)), data.tanks, mine.guid)
  if spot and (not near(obs, spot, 6) or memory.to_spot and not near(obs, spot, 2.5)) then
    if not memory.to_spot then memory.to_spot = true wb.log(string.format("APART: I lead mine to %.0f %.0f", spot.x, spot.y)) end
    return go(obs, spot) or true
  elseif memory.to_spot then memory.to_spot = nil stand(obs) end
  if not tank.raid(obs, mine) then combat.fight(obs, mine) end
  return true
end

local BIG = { [2] = { "Holy Light", "Flash of Light" }, [5] = { "Greater Heal", "Flash Heal", "Heal" }, [11] = { "Healing Touch", "Regrowth" } }
local SMALL = { [2] = { "Flash of Light" }, [5] = { "Renew", "Flash Heal" }, [11] = { "Rejuvenation", "Regrowth" } }
QUICK = { [2] = { "Flash of Light" }, [5] = { "Flash Heal" }, [11] = { "Regrowth" } }
local function press_one(obs, names, guid)
  for _, n in ipairs(names or {}) do if camp.press(obs, n, guid) then memory.mending = guid return true end end
  return false
end
-- A heal refused for want of sight: go to where we see who it was for.
local function see(obs)
  local guid = memory.mending
  if guid and raise.unseen(obs) then memory.seeking, memory.mending = { guid = guid, tick = obs.tick }, nil end
  local s = memory.seeking
  if not s or obs.tick < s.tick or obs.tick - s.tick > 8 then memory.seeking = nil return false end
  local u = allies.find(obs, s.guid)
  if not u or u.dead or u.distance < 6 then memory.seeking = nil return false end
  if not obs.moving then wb.approach(s.guid, math.max(5, u.distance - 8)) end
  return true
end

local function tank_guids(obs)
  local have, set = grouped(), {}
  have[me] = obs.guid
  for _, t in ipairs(data.tanks) do if have[t] then set[have[t]] = true end end
  local g = leading and guest() or nil
  g = g and g.guid or memory.orders and memory.orders.guest
  if g then set[g] = true end
  return set
end

-- Whoever else is hurt, ourselves included, the worst first; each healer
-- starts at its own place in that list, so eight do not mend the same one.
local function anyone(obs)
  if obs.class == 5 and include("raid/pour").run(obs, { brim = include("raid/breaths").brim(obs), priests = data.healers, me = me, guid = function(n) return grouped()[n] end, known = camp.known, press = camp.press }) then return true end
  local hurt = {}
  local thrift = ruins.thrift(obs)
  if obs.health < obs.max_health * (thrift or 0.6) then hurt[1] = { guid = obs.guid, part = obs.health / obs.max_health - 0.2 } end
  for _, u in ipairs(allies.list(obs, 38)) do
    local part = u.health / math.max(u.max_health, 1)
    if not u.dead and u.max_health > 1 and part < (thrift or 0.7) then hurt[#hurt + 1] = { guid = u.guid, part = part } end
  end
  if #hurt == 0 then return false end
  table.sort(hurt, function(a, b) if a.part ~= b.part then return a.part < b.part end return a.guid < b.guid end)
  local one = hurt[(math.max(HEALER, 1) - 1) % #hurt + 1]
  -- More of us hurt than one group: others' heals are on their way to the same, and a slow big one comes too late. Of Healing
  -- Touch, Greater Heal and Holy Light 31, 19 and 25 in 100 were wanted (Chromaggus, 2 Jan 2027, 03:34:41 to 03:35:30).
  return press_one(obs, one.part < 0.5 and (#hurt <= 5 and BIG[obs.class] or QUICK[obs.class]) or SMALL[obs.class], one.guid)
end

-- A healer's part. Healers 1 to 3 look after the first tank, each other one
-- after the tank of its own number; then what can be taken off; then anyone.
local function mend(obs, orders)
  if druid.shape(obs) then return true end
  if see(obs) then return true end
  local have = grouped()
  have[me] = obs.guid
  local three = orders and orders.phase == "pull" and include("raid/guards").of(here.stops, orders.anchor)
  local one = three and have[data.tanks[(HEALER - 1) % #three.at + 1]]
  if one and include("raid/guards").renew(three, obs, allies.find(obs, one), { known = camp.known, press = camp.press, aura = camp.aura }) then return true end
  local charge = data.tanks[HEALER <= 3 and 1 or HEALER]
  local awake = false
  for _, u in ipairs(obs.units or {}) do
    local s = is_boss(u.entry)
    local first = s and s.ruins == "crystals" and not u.dead and ruins.early(obs, u)
    local low = obs.health < (obs.max_health or 1) * 0.4
    if s and s.ruins == "crystals" then
      for _, a in ipairs(allies.list(obs, 60)) do if not a.dead and (a.health or 1) < math.max(a.max_health or 1, 1) * 0.4 then low = true end end
    end
    -- From his waking until his tank is first hurt we go before them to where he is met. They had come up
    -- the ramp after the one who fetched him, nothing stopped that walk as he woke, the two passed them, and
    -- at the first blow all four were 31 to 46 yards behind: dead in seven seconds with no heal but his own
    -- potion (30 Dec 02:42:37).
    local woke = s and s.ruins == "crystals" and not u.dead and ruins.woke(obs, u) and memory.boss_woke.at
    if woke and memory.met_at ~= woke then
      local his = u.target and tank_guids(obs)[u.target] and allies.find(obs, u.target)
      if his and not his.dead and (his.health or 0) >= (his.max_health or 0) and s.stand and not low then
        if memory.before_him ~= woke then memory.before_him = woke say(obs, string.format("he comes after his tank, %.0f yards from me: I go before them to where he is met", his.distance or 0)) end
        if near(obs, s.stand, 3) then if memory.going then stand(obs) end else go(obs, s.stand) end
        return true
      elseif his then
        memory.met_at = woke
        if memory.going then stand(obs) end
        say(obs, string.format("his tank is struck: I stand and mend, %.0f yards from me", his.distance or 0))
      end
    end
    -- At that first blow the first priest who lives gives a shield, the others begin their heals: two
    -- blows of 2,122 and 4,376 killed a tank of 6,099 in 1.9 seconds, with three heals of 2.5 seconds and
    -- more under way (30 Dec 03:15:59).
    if woke and memory.met_at == woke and memory.met_shield ~= woke and (u.health or 0) < (u.max_health or 0) and u.target and tank_guids(obs)[u.target] and camp.known("Power Word: Shield") then
      local priest
      for _, name in ipairs(data.healers) do
        local o = have[name] and (name == me and obs or allies.find(obs, have[name]))
        if o and o.class == 5 and not (o.dead or o.ghost) then priest = name break end
      end
      if priest ~= me then memory.met_shield = woke
      elseif camp.press(obs, "Power Word: Shield", u.target) then
        memory.met_shield = woke
        say(obs, "a shield on his tank at the first blow")
        return true
      end
    end
    if first then
      if not low then
        if memory.first_said ~= memory.boss_woke.at then memory.first_said = memory.boss_woke.at say(obs, "he is just awake: no heal but a shield for five seconds") end
        -- The shield too only when somebody has struck him (he is no longer whole): his tank had not, two
        -- shields were all he knew, and he killed the healer who gave the first, that tank and the second
        -- healer, six, eleven and fourteen seconds after he woke (30 Dec 01:50:01).
        if u.target and u.target ~= obs.guid and (u.health or 0) < (u.max_health or 0) and camp.known("Power Word: Shield") and memory.first_shield ~= memory.boss_woke.at
           and camp.press(obs, "Power Word: Shield", u.target) then memory.first_shield = memory.boss_woke.at end
        return true
      end
    end
  end
  -- While a careful one is fetched the first three wait where both hold: farther from him than
  -- what wakes him (keep_off), and in reach of where he is met. They walked after our first tank and
  -- were 38 to 45 yards off as he was met; he died in six seconds with no heal on the way (25 Dec 18:48:43).
  if HEALER <= 3 and orders and orders.phase == "pull" then
    for _, u in ipairs(obs.units or {}) do
      local s = is_boss(u.entry)
      -- The one being fetched, not whichever is in sight: Firemaw, a floor above Vaelastrasz, drew all
      -- three past him to a place of his own, and he woke for the second healer (27 Dec 02:32:49).
      local a = orders.anchor
      if s and s.careful and not s.aside and s.wait and s.x and not u.dead and a and (a.x - (s.stand or s.before or s).x) ^ 2 + (a.y - (s.stand or s.before or s).y) ^ 2 < 20 ^ 2 then
        local dx, dy = s.wait.x - s.x, s.wait.y - s.y
        local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
        local p = { x = s.x + dx / d * 35, y = s.y + dy / d * 35, z = s.wait.z }
        local lead = have[data.leader] and allies.find(obs, have[data.leader])
        if lead and not lead.dead and (lead.distance or 99) < 40 and lead.health < lead.max_health * 0.95 then
          if obs.casting_spell and obs.casting_spell ~= 0 then return true end
          if memory.going then stand(obs) end
          if press_one(obs, lead.health < lead.max_health * 0.85 and BIG[obs.class] or SMALL[obs.class], lead.guid) then return true end
        end
        if not near(obs, p, 3) then go(obs, p) return true end
        if memory.going then stand(obs) end
        break
      end
    end
  end
  -- One with no taunt goes from tank to tank: the first five mend whoever has him.
  if HEALER <= 5 then
    for guid, name in pairs(orders and orders.holds or {}) do
      local u = find(obs.units, guid)
      local s = u and is_boss(u.entry)
      if s and s.before and name ~= "guest" and have[name] then charge, awake = name, true end
    end
  end
  -- One who takes no taunt and goes to whoever struck him most (the crystals' boss): the first
  -- three mend whoever he looks at and change with him, the fourth the rest. Their charge was
  -- the first tank, dead in the fight's first seconds, so all four mended anyone: 770 a second
  -- over twenty of us against 900 a second on the one he struck, and each tank lasted ten to
  -- twenty seconds (25 Dec 12:48).
  if HEALER <= 3 then
    for _, u in ipairs(obs.units or {}) do
      local s = is_boss(u.entry)
      if s and s.ruins == "crystals" and not u.dead and u.target then
        for name, guid in pairs(have) do
          if guid == u.target then
            charge, awake = name, true
            if memory.mends ~= name then memory.mends = name say(obs, "he looks at " .. name .. ": I mend " .. name) end
          end
        end
      end
    end
  end
  -- Mana without end (Vaelastrasz's gift): the first four keep a big heal under
  -- way for whoever has him, wounded or not. They waited for 70% and all came
  -- at once: 46,000 healed of 29,000 taken, and he died between (17:10).
  local endless = HEALER <= 4 and camp.aura(obs.guid, "Essence of the Red")
  local holder
  if endless then
    for _, name in pairs(orders and orders.holds or {}) do holder = name end
    if holder and have[holder] and (memory.mend_turn or 0) <= obs.tick then
      local h = holder == me and obs or allies.find(obs, have[holder])
      if h and not h.dead and (h.distance or 0) <= 38 then
        if obs.casting_spell and obs.casting_spell ~= 0 then return true end
        if not memory.mend_turn then memory.mend_turn = obs.tick + (HEALER - 1) * 3 return true end   -- one after another
        if press_one(obs, BIG[obs.class], h.guid) then return true end
      end
    end
  else memory.mend_turn = nil end
  local unit = allies.find(obs, have[charge] or "") or allies.find(obs, have[data.leader] or "")
  if unit and not unit.dead then
    local hp = unit.health / math.max(unit.max_health, 1)
    if unit.distance > 36 then
      if not obs.moving then wb.approach(unit.guid, 30) end
      return true
    end
    if orders and orders.phase == "pull" and hp > 0.8 and not awake then return false end   -- not for a scratch: healing brings the pack to us
    if hp > 0.5 and dispel.run(obs, HEALER, tank_guids(obs), data.deadly) then return true end
    if hp < 0.7 then return press_one(obs, BIG[obs.class], unit.guid) or true end
    local first = tank_guids(obs)
    -- The third healer looks after the guest while the first tank is well.
    local g = HEALER == 3 and memory.orders and memory.orders.guest and allies.find(obs, memory.orders.guest)
    if g and not g.dead and g.distance < 38 and g.health < g.max_health * 0.8 and press_one(obs, BIG[obs.class], g.guid) then return true end
    if dispel.run(obs, HEALER, first) then return true end
    if anyone(obs) then return true end
    if hp < ((ruins.thrift(obs) or include("raid/breaths").calm(obs, is_boss)) and 0.8 or 0.92) and not (obs.class == 11 and camp.aura(unit.guid, "Rejuvenation")) and press_one(obs, SMALL[obs.class], unit.guid) then return true end
    return false
  end
  return dispel.run(obs, HEALER) or anyone(obs)
end

-- What only one class can do about a boss: an enraged beast is calmed, the
-- first tank is kept from fear.
local function specials(obs, foes)
  local calmer = obs.class == 3 and camp.known("Tranquilizing Shot")
  local raging
  for _, u in ipairs(calmer and foes or {}) do
    for _, a in ipairs(wb.auras(u.guid) or {}) do if data.calmed[a.spell] then raging = u end end
  end
  -- And a boss beyond the twenty-four enemies shown: with her swarm about us ("17 enemies beyond
  -- the twenty-four shown") she raged from 20% to 2% and no hunter pressed the shot once (25 Dec 07:44).
  if calmer and not raging and rawget(wb, "foes") then
    for _, u in ipairs(wb.foes(40) or {}) do
      if not raging and not u.dead and is_boss(u.entry or 0) then
        for _, a in ipairs(wb.auras(u.guid) or {}) do if data.calmed[a.spell] then raging = u end end
        if raging and not raging.distance then raging.distance = math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2) end
      end
    end
  end
  -- One hunter after another, half a second apart, while it still rages: the
  -- first shot may miss, and the next rage finds the others' shots ready.
  if not raging then memory.raging = nil
  else
    memory.raging = memory.raging or obs.tick
    local turn = 0
    for i, name in ipairs(data.members) do if name == me then turn = math.floor((i - 1) / 5) end end   -- no five has two hunters
    -- Turned to her first: both hunters' shots were refused (reason 134), she at 2.0 and 2.2
    -- radians off the way they faced, and she raged from 20% to 3% (25 Dec 07:18).
    -- Not from within her reach: pressed at 3.2 yards it was refused ("not ready", 25 Dec 07:56),
    -- as it had been at 1.9. Back to twelve yards from her first.
    if raging.distance < 9 and raging.x and rawget(ruins, "beyond") then
      go(obs, ruins.beyond(raging, obs, 12 - raging.distance))
      return true
    end
    if obs.tick - memory.raging >= turn * 2 and raging.distance < 34 then
      if obs.moving then stand(obs) end      -- a step still under way would turn him off her again
      if rawget(wb, "face_unit") then wb.face_unit(raging.guid) end
      if camp.press(obs, "Tranquilizing Shot", raging.guid) then return true end
    end
  end
  if obs.class == 7 and camp.known("Tremor Totem") and not (memory.tremor and obs.tick >= memory.tremor and obs.tick - memory.tremor < 240) then
    for _, u in ipairs(foes) do
      local s = is_boss(u.entry)
      if s and s.fears and u.distance < 40 and camp.press(obs, "Tremor Totem") then memory.tremor = obs.tick return true end
    end
  end
  -- One ward for each fear, the priests in turn, a second apart.
  if obs.class == 5 and camp.known("Fear Ward") then
    local guid = grouped()[data.leader]
    for _, u in ipairs(foes) do
      local s = is_boss(u.entry)
      if s and s.fears then
        guid = grouped()[memory.orders and memory.orders.holds and memory.orders.holds[u.guid] or ""] or guid
        -- No taunt turns him: the one he looks at is his tank, whoever was given him. The ward went to Maldan and
        -- the roar drove Gardan off, twenty-five yards, he after it (31 Dec 07:12:24).
        if s.waves and u.target and tank_guids(obs)[u.target] then guid = u.target end
      end
    end
    local u = guid and allies.find(obs, guid)
    if u and not u.dead and u.distance < 28 and not camp.aura(guid, "Fear Ward") then
      memory.bare = memory.bare and obs.tick >= memory.bare and obs.tick - memory.bare < 60 and memory.bare or obs.tick
      if obs.tick - memory.bare >= math.max(HEALER - 1, 0) * 4 and camp.press(obs, "Fear Ward", guid) then return true end
    else
      memory.bare = nil
    end
  end
  return false
end


-- Where to wait: tanks and melee at the anchor, the rest behind it.
local MELEE = { [1] = true, [4] = true }
-- A boss with places laid out (stand, wait) who comes to his tank: everyone else
-- on his flank until his tank has him there.
local function staged(orders)
  local a = orders.anchor
  for _, s in ipairs(a and here.stops or {}) do
    if s.stand and s.wait and not s.rooted and (a.x - s.stand.x) ^ 2 + (a.y - s.stand.y) ^ 2 < 20 ^ 2 then return s end
  end
end
local function post(obs, orders)
  local apart = include("raid/guards").of(here.stops, orders.anchor)
  if apart then
    local n = role == "tank" and place_in(data.tanks, me) or 0
    return apart.at[n] and n > 1 and apart.at[n] or combat.spot(obs, apart.back, 7)
  end
  if staged(orders) then return combat.spot(obs, orders.behind, 7) end
  local back = role == "healer" or not (role == "tank" or MELEE[obs.class] or obs.class == 2)
  local wide = 7
  for _, s in ipairs(here.stops) do if s.march and obs.map == here.map and ruins.past(s.march, obs) then wide = 12 end end
  return combat.spot(obs, back and orders.behind or orders.anchor, back and wide or 4)
end

-- A crowd (imps come fourteen at once, and all but one tenth of what they do
-- is blows): whoever can hits all of them, where most of them stand, once
-- most are on a tank. Mana below a fifth: one at a time again.
local CROWD = 5
local MANY = 8     -- so many burn everyone near them: tanks only, the others stay back
local function refused(obs, id)   -- the last press of it: no line of sight to the spot
  local last
  for _, p in ipairs(obs.presses) do if p.spell == id and p.age < 3 and (not last or p.age < last.age) then last = p end end
  return last and last.stage == "failed" and last.reason == 47
end
local RAIN = { [3] = { "Volley" }, [8] = { "Blizzard" }, [9] = { "Rain of Fire" } }
local function crowd(obs, foes, tanks)
  local names = RAIN[obs.class]
  if not names or #foes < CROWD or not wb.cast_at then return false end
  for _, u in ipairs(foes) do if data.apart[u.entry] or data.guarded[u.entry] then return false end end
  -- One who must die first is struck by all but the mages: with everybody at
  -- the whelps two Hatchers burned for a minute and a half each, and did three
  -- quarters of the harm (22:23).
  if obs.class ~= 8 then
    local first, small = false, false
    for _, u in ipairs(foes) do
      local boss = is_boss(u.entry)       -- nor where they never cease and he is the one to strike: 20 a second into him, 100 into them (01:23)
      first = first or (data.first[u.entry] or boss and boss.before) and u.distance < 45
      small = small or small_one(u.entry)
    end
    if first and small then return false end
  end
  if obs.casting_spell or rawget(wb, "channeling") and wb.channeling() then return true end
  if obs.power < obs.max_power * 0.2 then return false end
  local held = 0
  for _, u in ipairs(foes) do if tanks[u.target] then held = held + 1 end end
  if held < #foes * 0.6 then return false end
  local proof = 0
  for _, u in ipairs(foes) do if data.fireproof[u.entry] then proof = proof + 1 end end
  if obs.class == 9 and proof > #foes / 2 then return false end   -- a warlock's rain is fire: shadow, one at a time
  local best, most
  for _, u in ipairs(foes) do
    local n = 0
    for _, v in ipairs(foes) do if (u.x - v.x) ^ 2 + (u.y - v.y) ^ 2 < 64 then n = n + 1 end end
    if not most or n > most or n == most and u.distance < best.distance then best, most = u, n end
  end
  if most < 3 then return false end
  if best.distance > 28 then
    if not obs.moving then wb.approach(best.guid, 25) end
    return true
  end
  for _, name in ipairs(names) do
    local id = camp.known(name)
    if id and refused(obs, id) and best.distance > 14 then
      if not obs.moving then wb.approach(best.guid, math.max(12, best.distance - 6)) end
      return true
    end
    if id and (memory.rained or -9) + 6 <= obs.tick then
      if obs.moving then stand(obs) return true end
      memory.rained = obs.tick
      if wb.cast_at(id, best.x, best.y, best.z) then return true end
    end
  end
  return true
end

-- Sword and shield are put into the hands of tanks only. A warrior who is here to strike fought all of
-- Molten Core with an axe of level 51 and a shield, two better weapons in his bags; a shaman held a
-- shield of the first level before a purple piece (25 Dec).
local function shielded(obs)
  if data.role[me] and data.role[me] ~= "tank" then return false end
  return camp.shield(obs)
end

-- A hunter's bow or gun: the better one in the bags goes on, and what fits it
-- is loaded at once. (Until 13:00, 23 Dec 2026, four of five shot with a
-- weapon of the first level.) One it cannot use is tried six times.
local function arm(obs)
  if obs.class ~= 3 or not data.role[me] or obs.in_combat or obs.tick % 8 ~= 1 then return false end
  local on, best, most
  memory.armed_try = memory.armed_try or {}
  for _, item in ipairs(camp.holdings(obs)) do
    if item.worn and item.slot == 17 then on = item end
  end
  most = on and (wb.item(on.entry) or {}).dps or 0
  if memory.shooter ~= (on and on.entry) then memory.shooter, memory.ammo_at = on and on.entry, nil end
  for _, item in ipairs(camp.holdings(obs)) do
    local kind = item.inventory_type
    if not item.worn and (kind == 15 or kind == 26) and (item.required_level or 0) <= obs.level and
       ((item.max_durability or 0) == 0 or item.durability > 0) and (memory.armed_try[item.guid] or 0) < 6 then
      local facts = wb.item(item.entry)
      if facts and facts.class == 2 and facts.subclass ~= 19 and (facts.dps or 0) > most * 1.03 then best, most = item, facts.dps end   -- 19: a wand
    end
  end
  if not best then return false end
  -- Refused (39, not right now) with nothing else going on: an Auto Shot
  -- without a fitting arrow repeats for good. Ended first, two seconds before.
  if not memory.shot_ended or obs.tick < memory.shot_ended or obs.tick - memory.shot_ended > 12 then
    memory.shot_ended = obs.tick
    wb.stop_attack()
    wb.cancel(75)
    return true
  end
  memory.armed_try[best.guid] = (memory.armed_try[best.guid] or 0) + 1
  wb.equip(best.guid, 17)
  return true
end

-- A broken piece in the bags whose like is worn and whole is thrown away: each
-- regroup hands out new ones, and two of us had no slot left (13:50, 23 Dec
-- 2026). For good, so nothing else is: never a guest's, never what is not
-- broken, never the only one.
local function shed(obs)
  if not data.role[me] or not wb.destroy or obs.in_combat or obs.dead or obs.ghost or obs.tick % 8 ~= 3 then return false end
  local whole = {}
  for _, item in ipairs(camp.holdings(obs)) do
    if item.worn and (item.durability or 0) > 0 then whole[item.entry] = true end
  end
  for _, item in ipairs(camp.holdings(obs)) do
    -- Nor a hunter's second bow: it is mended and serves again (raid/second_bow.lua; ten thrown away, 31 Dec).
    local bow = obs.class == 3 and include("raid/second_bow").is(item)
    if not bow and not item.worn and whole[item.entry] and (item.max_durability or 0) > 0 and item.durability == 0 then
      wb.log(string.format("RAID %.1f throws away a broken %s, wears a whole one", obs.time, item.name or item.entry))
      wb.destroy(item.guid)
      return true
    end
  end
  return false
end

-- Fire resistance, worn and drunk (data.fire_gear, data.fire_potion).
local function dress(obs)
  -- Room for what is handed out: the starting clothes and weapons go (camp.room); never a guest's.
  if arm(obs) or shed(obs) or data.role[me] and camp.room(obs) then return true end
  if data.role[me] and include("raid/cloak").dress(obs, obs.map == here.map and here.cloak or nil) then return true end
  -- What a boss dropped and we won goes on at once, in here as well (combat.upgrade
  -- judges; for a tank only epics, whose other sets are chosen below).
  if data.role[me] and obs.map == here.map and obs.tick % 8 == 7 and combat.gear_up and
     combat.gear_up(obs, 4, data.role[me] ~= "tank" and 3 or nil) then return true end
  if obs.in_combat or obs.tick % 8 ~= 5 or obs.map ~= here.map then return false end
  if not next(here.aura or {}) then
    include("raid/fire").off()
    -- The tanks stood in Zul'Gurub in all their fire resistance, 400 health the less (24 Dec).
    if data.role[me] ~= "tank" then return false end
    memory.cool_tried = memory.cool_tried or {}
    local hot = {}
    for _, item in ipairs(camp.holdings(obs)) do
      for _, w in ipairs(data.fire_gear) do if item.worn and item.entry == w[1] then hot[item.slot] = true end end
    end
    for _, want in ipairs(data.cool_gear) do
      for _, item in ipairs(camp.holdings(obs)) do
        local n = memory.cool_tried[item.guid] or 0
        if hot[want[2]] and item.entry == want[1] and not item.worn and n < 3 then
          memory.cool_tried[item.guid] = n + 1
          wb.equip(item.guid, want[2])
          return true
        end
      end
    end
    return false
  end
  if data.role[me] and include("raid/fire").dress(obs) then return true end
  memory.fire_tried = memory.fire_tried or {}
  local epic = {}                                   -- what a boss dropped is not taken off for it
  for _, item in ipairs(camp.holdings(obs)) do
    if item.worn and (item.quality or 0) >= 4 then epic[item.slot] = true end
  end
  for _, want in ipairs(data.fire_gear) do
    for _, item in ipairs(camp.holdings(obs)) do
      local n = memory.fire_tried[item.guid] or 0
      if item.entry == want[1] and not item.worn and n < 3 and not epic[want[2]] and not (want[2] == 14 and memory.cloak_kept) then
        memory.fire_tried[item.guid] = n + 1
        memory.fire_kept = memory.fire_kept or {}
        memory.fire_kept[item.inventory_type or 0] = true      -- combat.gear_up leaves it on
        wb.equip(item.guid, want[2])
        return true
      end
    end
  end
  return false
end
local function boss_hot(foes)
  for _, u in ipairs(foes) do if (is_boss(u.entry) or {}).hot then return true end end
end
local function drink_fire(obs, foes)
  local breaths = include("raid/breaths")
  for _, u in ipairs(foes) do if breaths.potion(is_boss(u.entry)) then memory.potion_kept, memory.frost_kept = obs.tick, obs.tick end end
  if memory.drank_fire and obs.tick >= memory.drank_fire and obs.tick - memory.drank_fire < 490 then return false end
  local hot = 0
  local potion, mark = data.fire_potion, "Fire Protection"
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    if s and breaths.potion(s) then potion, mark = breaths.potion(s) end
    if s and (s.fire or s.hot) then hot = MANY elseif data.fireproof[u.entry] then hot = hot + 1 end
  end
  -- It keeps off 1,950 and more for two minutes and works again after two (Spell.dbc, 17543). Drunk at the door and
  -- while they waited, all of ours were gone with nothing kept off: at Chromaggus' fifth fight six of us had one
  -- left (31 Dec 00:25:38). So before a boss it is drunk on the word, before any blow: a second is then due as the
  -- first runs out. In the fight not by a healer, whose one potion is for mana.
  if not obs.in_combat then
    local o = memory.orders
    local word, whom = memory.phase, memory.target
    if not leading then
      local fresh = o and obs.time >= o.time and obs.time - o.time <= FRESH
      word, whom = fresh and o.phase, fresh and o.target
    end
    local s = word == "pull" and type(whom) == "string" and is_boss(tonumber(string.sub(whom, 7, 10), 16) or 0)
    if word == "pull" and not s and not leading then s = breaths.meant(here.stops, o.anchor) end
    if leading or not s or not s.hot or s.passer then return false end      -- who walks a round is waited for, for minutes: drunk in the fight
    hot = MANY
    if breaths.potion(s) then potion, mark = breaths.potion(s) end
  elseif role == "healer" and boss_hot(foes) and potion == data.fire_potion then return false end
  if role == "tank" and hot >= MANY and #foes == 1 and obs.in_combat then return false end   -- its one potion is stoneshield (raid/buffs.lua)
  if hot < MANY or obs.casting_spell or camp.aura(obs.guid, mark) then return false end
  for _, item in ipairs(camp.holdings(obs)) do
    if item.entry == potion then
      memory.drank_fire = obs.tick
      wb.use_item(item.guid)
      return true
    end
  end
  return false
end

-- Our place at a boss alone, by where he looks (at his tank): blows from
-- behind; the rest on two rings, from one flank round the back to the other,
-- each at its own angle. True while we walk there.
local function turn_of(boss, p, front)   -- the angle from his front, 0 .. pi
  local d = math.abs(math.atan2(p.y - boss.y, p.x - boss.x) - front) % (2 * math.pi)
  return d > math.pi and 2 * math.pi - d or d
end
local function front_of(obs, boss)
  local t = where(obs, boss.target)
  if t and t ~= obs then return math.atan2(t.y - boss.y, t.x - boss.x) end
end
local SETTLE = 20      -- ticks after the pull: his tank has him and has turned him
local function settle(obs, boss)      -- the blades come later to some (data.lua, `blades`)
  local s = is_boss(boss.entry)
  return SETTLE + (s and s.blades and role ~= "tank" and role ~= "healer" and MELEE[obs.class] and s.blades or 0)
end
local function place(obs, boss, orders)
  local s = memory.place
  if not s or s.guid ~= boss.guid or obs.tick < s.seen or obs.tick - s.seen > 40 then s = { guid = boss.guid, since = obs.tick } memory.place = s end
  s.seen = obs.tick
  -- Still being fetched: eight seconds from when he is there, twenty for the way at most.
  s.first = s.first or obs.tick
  local a = orders.anchor
  -- (Held still by a tank of ours for as long as settling takes, he is there, wherever that is: held
  -- fifteen yards off his place, twenty of twenty-four stood by for half a minute, 27 Dec 02:32:52.)
  local tanked = false
  for name, guid in pairs(grouped()) do tanked = tanked or guid == boss.target and data.role[name] == "tank" end
  local h = s.held
  if not tanked then s.held = nil
  elseif not h or (boss.x - h.x) ^ 2 + (boss.y - h.y) ^ 2 > 3 ^ 2 then s.held = { x = boss.x, y = boss.y, tick = obs.tick } end
  local kept = s.held and obs.tick - s.held.tick >= SETTLE
  if staged(orders) and not kept and not s.kept and obs.tick - s.first < 80 and (boss.x - a.x) ^ 2 + (boss.y - a.y) ^ 2 > 12 ^ 2 then s.since = obs.tick + 12
  elseif kept and not s.kept then s.kept, s.since = true, math.min(s.since, s.held.tick) end
  local ready = obs.tick - s.since - settle(obs, boss)
  if ready < 0 then return false end
  local apart = (is_boss(boss.entry) or {}).apart
  if apart and (role == "healer" or not (role == "tank" or MELEE[obs.class] or obs.class == 2)) then
    local ring = include("raid/ring")
    local to = ring.go(obs, boss, apart, ring.list(allies.list(obs, 150), me, obs.class, data.members, data.role, MELEE), me)
    if to then go(obs, to) return true end
    return false
  end
  local front = front_of(obs, boss)
  local holder = orders.holds and orders.holds[boss.guid]
  if not front or not holder or boss.target ~= grouped()[holder] then return false end
  local close = role ~= "healer" and (role == "tank" or MELEE[obs.class] or obs.class == 2)
  local at = turn_of(boss, obs, front)
  if s.to then
    if near(obs, s.to, close and 1.5 or 3) or obs.tick - s.at > 20 then s.to, s.rest = nil, obs.tick + 12 stand(obs) return false end
    go(obs, s.to)
    return true
  end
  local far = not close and boss.distance > 34       -- dragged off: after him at once, to a place of our own
  if s.rest and obs.tick < s.rest and not far then return false end
  local i, angle, ring = place_in(data.members, me)
  if close then
    if at > 1.75 or boss.distance > 15 then return false end
    angle, ring = front + math.pi + (i % 5 - 2) * 0.35, math.max(4, math.min((boss.reach or 0) - 1, 12))
  else
    -- A caster that walks casts nothing (12:06: a sixth of him in 104 seconds,
    -- and the tank dead after 34): they stay where they are, unless left behind.
    if not far then return false end
    angle, ring = front + math.pi + (i % 20 - 9.5) / 9.5 * 1.6, i % 2 == 0 and 22 or 29
  end
  s.placed, s.at = true, obs.tick
  s.to = { x = boss.x + ring * math.cos(angle), y = boss.y + ring * math.sin(angle), z = boss.z or obs.z }
  go(obs, s.to)
  return true
end

-- The ground burns (Magmadar's Lava Bomb: five hundred every two seconds to all
-- who stand in it, and nothing in the log): we lose health and nobody is at us.
-- Round the boss to one side, each its own way, so that the raid comes apart too.
-- Slowed by a Suppression Device (22247, a fifth of a walk: 1.2 yards a second in our recording) nobody is out of a rain of ten
-- yards before its six seconds are over: twenty crept about in two Warlocks' for up to sixteen, struck nobody and died there
-- (1 Jan 2027 23:41:30 to 23:42:08). So there is no stepping out: each strikes and mends where he stands.
local function in_rain(obs)
  if obs.map == here.map and camp.aura(obs.guid, "Suppression Aura") then return false end
  for _, a in ipairs(wb.auras(obs.guid) or {}) do
    local s = a.harmful and wb.spell(a.spell)
    if s and data.ground[s.name or ""] then return true end
  end
  return false
end
-- A cloud he leaves where he stands (data.lua, `cloud`: it burns so far about,
-- so many ticks). Whoever he is at walks him out of it, towards his own place and
-- the next time back to ours; the other blades wait beside it until he is out.
-- Six stood in one until they were dead (Venoxis, 24 Dec 08:09).
function cloud(obs, foes)
  local boss, s
  for _, u in ipairs(foes) do local b = is_boss(u.entry) if b and b.cloud and u.x then boss, s = u, b end end
  if not boss then memory.cloud = nil return false end
  local function far(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end
  local c, wide = memory.cloud, s.cloud.yards + 2
  if c and (obs.tick < c.at or obs.tick - c.at >= s.cloud.ticks) then c = nil end
  if in_rain(obs) and (not c or far(boss, c) > wide and far(obs, c) > wide) then
    local ours = leading and memory.anchor or memory.orders and memory.orders.anchor or obs
    c = { x = boss.x, y = boss.y, at = obs.tick }
    local to = far(c, ours) >= wide + 2 and ours or s
    local d = math.max(far(c, to), 1)
    local step = math.min(wide + 5, d)
    c.to = { x = c.x + (to.x - c.x) / d * step, y = c.y + (to.y - c.y) / d * step, z = obs.z }
    count("clouds")
  end
  memory.cloud = c
  if not c then return false end
  if boss.target == obs.guid then
    if not near(obs, c.to, 2) then tank.raid(obs, boss) go(obs, c.to) return true end
    stand(obs)
    if not tank.raid(obs, boss) then combat.fight(obs, boss) end
    return true
  end
  if far(boss, c) > wide then return false end
  local d = far(obs, c)
  if d >= wide - 0.5 then stand(obs) return true end
  local ux, uy = (obs.x - c.x) / math.max(d, 0.1), (obs.y - c.y) / math.max(d, 0.1)
  if d < 0.5 then local a = place_in(data.members, me) ux, uy = math.cos(a), math.sin(a) end
  go(obs, { x = c.x + ux * (wide + 0.5), y = c.y + uy * (wide + 0.5), z = obs.z })
  return true
end

local function burning(obs, foes)
  local before = memory.hp_was
  memory.hp_was = obs.health
  local boss
  local rain = role ~= "tank" and in_rain(obs)
  if obs.map == here.map and camp.aura(obs.guid, "Suppression Aura") then memory.off_fire = nil return false end
  -- How long somebody stood in it, written when it is left (Thrall, 25 Dec: read, not guessed).
  if rain then
    local f = memory.in_fire
    if not f or obs.tick < f.last or obs.tick - f.last > 8 then f = { from = obs.tick, hp = obs.health } memory.in_fire = f end
    f.last = obs.tick
  elseif memory.in_fire then
    local f = memory.in_fire
    memory.in_fire = nil
    if obs.tick >= f.last and obs.tick - f.last <= 8 then wb.log(string.format("FIRE left after %.1f s, health %.0f to %.0f", (obs.tick - f.from) / 4, f.hp, obs.health)) end
  end
  for _, u in ipairs(foes) do
    if u.target == obs.guid and not rain and not memory.off_fire then memory.off_fire = nil return false end
    local s = is_boss(u.entry)
    if s and s.fire then boss = u end
  end
  -- No boss's: out of it all the same, round whoever is nearest.
  if not boss and (rain or memory.off_fire) then
    for _, u in ipairs(foes) do if u.x and (not boss or u.distance < boss.distance) then boss = u end end
  end
  if not boss then memory.off_fire = nil return false end
  local out = memory.off_fire
  local hurt = before and before - obs.health > obs.max_health * 0.06
  local first = memory.burnt
  if hurt then memory.burnt = obs.tick end
  -- The second time within three seconds: one blow of heat is not worth a spell.
  if not out and (hurt and first and obs.tick > first and obs.tick - first <= 12 or in_rain(obs)) then
    local i = place_in(data.members, me)
    local dx, dy = obs.x - boss.x, obs.y - boss.y
    local r = math.sqrt(dx * dx + dy * dy)
    local ring = r < 10 and math.max(r, 4) or math.min(math.max(r, 20), 28)
    local turn = math.min((10 + i % 3 * 2) / ring, 2.2) * (i % 2 == 0 and 1 or -1) * (memory.other_way and -1 or 1)
    local angle = math.atan2(dy, dx) + turn
    local front = front_of(obs, boss)
    if front and math.cos(angle - front) > 0 then angle = angle - 2 * turn end   -- never before his mouth
    out = { x = boss.x + ring * math.cos(angle), y = boss.y + ring * math.sin(angle), z = obs.z, at = obs.tick }
    memory.off_fire = out
    count("burned")
  end
  if not out then return false end
  local late = obs.tick < out.at or obs.tick - out.at > 14
  if late or near(obs, out, 3) then
    if late then memory.other_way = not memory.other_way end   -- a wall that way: the other side next
    memory.off_fire = nil
    stand(obs)
    return false
  end
  go(obs, out)
  return true
end

-- A boss that looks at nobody for a while is still at us: Geddon's Inferno is
-- eight seconds without a target, the fight was called over, all gathered at
-- the leader beside him, and thirty-six died in three seconds (13:20).
local function still_on(obs, foes)
  local on = {}
  for _, u in ipairs(foes) do on[u.guid] = true end
  local fighting = #foes > 0
  -- A boss in the fight whom the twenty-four enemies shown leave out: her swarm crowded Ayamiss
  -- out, the leader's log was silent on her for 98 seconds from 68% to 8% and no hunter saw her
  -- rage (25 Dec 07:42). wb.foes has no such limit: she is a foe of ours while she fights.
  if fighting and rawget(wb, "foes") then
    for _, u in ipairs(wb.foes(100) or {}) do
      if not on[u.guid] and not u.dead and u.x and u.in_combat and is_boss(u.entry or 0) then
        u.distance = u.distance or math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
        on[u.guid] = true
        foes[#foes + 1] = u
      end
    end
  end
  -- One who stamps (data.stamps) is a foe of ours at whomever he looks: two were at a demon, on nobody's list, no
  -- tank was given either for thirty seconds, and the fight was called over while they came (30 Dec 21:30:28).
  local stampers = 0
  for _, u in ipairs(rawget(wb, "foes") and next(data.stamps) and wb.foes(100) or {}) do
    if data.stamps[u.entry or 0] and not u.dead and u.x and u.in_combat then
      stampers = stampers + 1
      if not on[u.guid] then
        u.distance = u.distance or math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
        on[u.guid] = true
        foes[#foes + 1] = u
      end
    end
  end
  if stampers > 1 then memory.pet_stays = obs.tick end      -- no pet among them
  for _, u in ipairs(obs.units) do
    if fighting and data.idle[u.entry] and not on[u.guid] and not u.dead and u.hostile and u.distance < 50 then foes[#foes + 1] = u end
    -- The same for one who bursts as he dies: marked, he is stunned six seconds and looks at nobody,
    -- so he was no foe, nothing kept us from him, and ten who had left him twenty seconds before
    -- stood in his burst (a Guardian, 25 Dec 14:22:19 to 14:22:25).
    if data.dying[u.entry or 0] then
      memory.dying_on = memory.dying_on or {}
      local was = memory.dying_on[u.guid]
      if u.dead then memory.dying_on[u.guid] = nil
      elseif on[u.guid] then memory.dying_on[u.guid] = obs.tick
      elseif was and obs.tick >= was and obs.tick - was < 60 and u.health < u.max_health * 0.2 and u.distance < 80 then on[u.guid] = true foes[#foes + 1] = u end
    end
    if is_boss(u.entry) then
      memory.boss_on = memory.boss_on or {}
      local was = memory.boss_on[u.guid]
      if u.dead then memory.boss_on[u.guid] = nil
      elseif on[u.guid] then memory.boss_on[u.guid] = obs.tick
      elseif was and obs.tick >= was and is_boss(u.entry).rooted then
        -- Under the lava he is nobody's foe for 90 s, or until his Sons are
        -- dead: them first, and with none left he is waited for.
        if #foes == 0 and obs.tick - was < 400 and u.health < u.max_health then foes[#foes + 1] = u end
      elseif was and obs.tick >= was and obs.tick - was < 60 and u.health < u.max_health and u.distance < 80 then foes[#foes + 1] = u end
    end
  end
  return foes
end

-- Out of a boss's burst, and with a bomb on us away from everybody: before
-- anything else, tank or healer. A way that is closed: another after two seconds.
-- Whether we burn: by the aura, or by our greatest health, of which it takes a
-- twentieth each second. One who burned stood among six and all died (17:47).
local function burns(obs)
  local seen = false
  for _, a in ipairs(wb.auras(obs.guid) or {}) do seen = seen or data.bomb[a.spell] ~= nil end
  local h = memory.hale
  if not h or obs.tick < h.seen or obs.tick - h.seen > 40 then h = { most = obs.max_health } memory.hale = h end
  h.seen, h.most = obs.tick, math.max(h.most, obs.max_health)
  local wanes = role ~= "tank" and obs.max_health < h.most * 0.82
  if (seen or wanes) and not h.told then
    h.told = true
    wb.log(string.format("BURNS: by the aura %s, greatest health %d of %d, at %.0f %.0f", tostring(seen), obs.max_health, h.most, obs.x, obs.y))
  end
  return seen or wanes
end
-- Where one goes who burns: the first place, or the second when somebody stands at the first.
local function burn_place(obs, s)
  if memory.burn_to and memory.burning_off then return memory.burn_to end
  if not s.burn2 or near(obs, s.burn, 5) then return s.burn end
  if near(obs, s.burn2, 5) then return s.burn2 end
  local function at(p)
    local n = 0
    for _, m in ipairs(allies.list(obs, 80)) do
      if not m.dead and m.x and (m.x - p.x) ^ 2 + (m.y - p.y) ^ 2 < 12 ^ 2 then n = n + 1 end
    end
    return n
  end
  return at(s.burn2) < at(s.burn) and s.burn2 or s.burn
end
-- The bodies about us, but not while the ground burns where one of them fell (raid/rot.lua).
function loot_bodies(obs) return not include("raid/rot").near(obs) and camp.loot(obs) end
local function clear_off(obs, foes)
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    if s and s.burn then
      if burns(obs) then
        if role == "tank" and u.target == obs.guid then return false end      -- he comes along with his tank: stay
        local to = burn_place(obs, s)
        memory.burn_to = to
        if near(obs, to, 5) then
          if memory.burning_off then memory.burning_off = nil stand(obs) end
          return false
        end
        if not near(obs, to, 9) or memory.burning_off then
          if not memory.burning_off then count("cleared_off") end
          memory.burning_off = true
          go(obs, to)
          return true
        end
        return false
      end
      memory.burning_off, memory.burn_to = nil, nil
      return false
    end
  end
  local from, yards
  local left_alone = {}      -- those it is time to leave, whether we are out of their burst yet or not
  for _, u in ipairs(foes) do
    local s, dying = is_boss(u.entry), data.dying[u.entry]
    if s or dying and not u.dead then
      local far = data.burst[u.casting_spell or 0]
      -- One whose power strikes only those beyond his reach (data.close), known to each of us by
      -- his cast: remembered, and stood on (below).
      if dying and wb.casts and not (memory.close_on and memory.close_on[u.guid]) then
        for _, c in ipairs(wb.casts(u.guid, 10) or {}) do
          if data.close[c.spell or 0] then memory.close_on = memory.close_on or {} memory.close_on[u.guid] = true end
        end
      end
      -- What this one carries, by his casts, once each: to read which pair he has.
      if dying and me == data.leader then
        memory.casts = memory.casts or {}
        local seen = { { spell = u.casting_spell or 0 } }
        if wb.casts then seen = wb.casts(u.guid, 10) or seen end
        for _, c in ipairs(seen) do
          local key = u.guid .. ":" .. (c.spell or 0)
          if (c.spell or 0) ~= 0 and not memory.casts[key] then
            memory.casts[key] = true
            local f = wb.spell(c.spell)
            say(obs, string.format("%s casts %s (%d)", u.name or "it", c.name or f and f.name or "?", c.spell))
          end
          -- His kind, by the first cast that tells it, said once, and the place of those who stand
          -- back chosen from it (data.kind).
          local kind = data.kind[c.spell or 0]
          memory.kinds = memory.kinds or {}
          if kind and not memory.kinds[u.guid] then
            memory.kinds[u.guid] = kind.name
            local to = "as they stand"
            if kind.go == "in" and memory.anchor then
              memory.behind, to = memory.anchor, "everyone in to our place"
            elseif kind.out and memory.anchor then
              local back = field.back(obs, kind.out)
              if back then memory.behind, to = back, string.format("those who stand back, %d yards back", kind.out) end
            end
            say(obs, string.format("KIND %s is of %s: %s", u.name or "it", kind.name, to))
          end
          -- What strikes those who stand far off (data.close): the others come in to our place. His
          -- auras show nothing of it at the pull, so it is known by the first cast (25 Dec 00:28).
          if data.close[c.spell or 0] and memory.anchor and memory.behind ~= memory.anchor then
            memory.behind = memory.anchor
            say(obs, string.format("%s strikes those far off: everyone in to our place", u.name or "it"))
          end
        end
      end
      -- Or he looks at nobody: that is how his Inferno shows if nothing else does.
      if not far and s and s.burst and (not u.target or not string.find(u.target, "[1-9a-f]")) then far = s.burst end
      if not far then for _, a in ipairs(wb.auras(u.guid) or {}) do far = far or data.burst[a.spell] end end
      -- Or by what he has cast these eight seconds (wb.casts, a later build): an instant or a short
      -- cast never shows as his casting_spell, and no raider saw the Guardian's mark (24 Dec 22:38).
      if not far and wb.casts then for _, c in ipairs(wb.casts(u.guid, 8) or {}) do far = far or data.burst[c.spell] end end
      if far and dying and memory.saw_burst ~= u.guid then memory.saw_burst = u.guid say(obs, string.format("%s is about to burst, %.0f yards from me", u.name or "it", u.distance or 0)) end
      -- Two fifths, not one: from a fifth he was dead in five seconds and nine stood in his burst;
      -- from a third he fell in eleven (25 Dec 05:59, and eight so at 05:04).
      -- Leaving at a fifth without his cast seen is taken out (25 Dec 10:55): five blades left one
      -- eighteen seconds before he fell, the slowest part of the kill, and of six Guardians
      -- since 09:15 one burst and four enraged. He is left when the cast or its mark is seen (above).
      -- Put back the same hour (25 Dec 11:21): with it out, fourteen died in the second a Guardian
      -- fell and no line of ours held his cast, as none had at 10:50. His burst is not seen
      -- coming by every one of us; his health is.
      -- Taken out again (30 Dec 01:02:43): all left one at a fifth and his mark came eighteen seconds later;
      -- nobody struck him, he killed a healer, the next came into the fight at 43 s and all died. That night
      -- every one of ours alive saw the mark (wb.casts) within 0.4 s, at six bursts of six, and he fell five
      -- to six seconds after it: time for thirty yards. Six others of the twelve never burst, they enraged.
      -- To read why six stood in his burst with this rule loaded (24 Dec 22:38): once for each of him.
      if dying and u.health < u.max_health * 0.35 and memory.saw_low ~= u.guid then
        memory.saw_low = u.guid
        wb.log(string.format("LOW %s at %.0f%%: I am %.0f yards off, he looks at %s, leave=%s", u.name or "it", u.health / math.max(u.max_health, 1) * 100,
          math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2), u.target == obs.guid and "me" or "another", tostring(far)))
      end
      if far then left_alone[u.guid] = true end
      if far and (u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2 < far * far then from, yards = u, far + 3 end
    end
  end
  if not from then
    for _, a in ipairs(wb.auras(obs.guid) or {}) do
      local left = data.bomb[a.spell]
      if left and data.kept[a.spell] then for _, u in ipairs(foes) do if u.target == obs.guid then left = nil end end end
      if left and (left == true or (a.remaining or 0) <= left) then
        local n, x, y = 0, 0, 0
        for _, m in ipairs(allies.list(obs, 25)) do if not m.dead and m.x then n, x, y = n + 1, x + m.x, y + m.y end end
        if n == 0 then if memory.clearing_off then memory.clearing_off = nil stand(obs) end return true end   -- far enough: wait for it here
        from, yards = { x = x / n, y = y / n }, 32
      end
    end
  end
  -- On him, healers too, while his power strikes only those who stand off: "in to our place" left
  -- the healers 28 and 29 yards from one held elsewhere, each storm landed on them for a whole
  -- fight and all four died (25 Dec 06:43). The guides say it of his Shadow Storm; one fight is
  -- to show it. Not his tanks, who are there; and not when it is time to leave him (above).
  if not from and role ~= "tank" and memory.close_on then
    for _, u in ipairs(foes) do
      -- Only the one we kill: a second of his kind is held aside by one tank, and nobody goes there.
      local target = memory.orders and memory.orders.target
      -- Nor when he has been left: past the thirty yards of his burst nobody was "leaving" any
      -- more, this rule sent them in again, and all went to and fro on its edge until it took ten
      -- of them, ten seconds after they had set off (25 Dec 13:40:14).
      if memory.close_on[u.guid] and not left_alone[u.guid] and not u.dead and u.x and (not target or target == u.guid) then
        local d = math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
        if d > 6 and d < 60 then
          if memory.close_said ~= u.guid then memory.close_said = u.guid wb.log(string.format("IN ON %s: his power strikes those who stand off, I am %.0f yards from him", u.name or "him", d)) end
          go(obs, { x = u.x, y = u.y, z = u.z or obs.z })
          return true
        end
      end
    end
  end
  -- Several who stamp (data.stamps): out of their reach for all but the tanks who hold one of them, or whom one is at.
  local keep_off = false
  if not from then
    local n, close, mine = 0, nil, false
    local held = memory.orders and memory.orders.holds or memory.holds or {}
    for _, u in ipairs(role == "tank" and foes or {}) do
      if data.stamps[u.entry or 0] and not u.dead then held = include("raid/guards").deal(u.entry, foes, held, data.tanks, living_tank(obs)) break end
    end
    for _, u in ipairs(foes) do
      if data.stamps[u.entry or 0] and not u.dead and u.x then
        n = n + 1
        if u.target == obs.guid or held[u.guid] == me then mine = true end
        local d = (u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2
        if not close or d < close.d then close = { d = d, u = u, reach = data.stamps[u.entry] } end
      end
    end
    if n > 1 and not mine then
      if close.d < close.reach ^ 2 then from, yards = close.u, close.reach + 3
      elseif role == "tank" or role == "damage" and MELEE[obs.class] then keep_off = true end      -- no blade goes in: it waits outside until one is left
    end
  end
  -- Where one fell whose body poisons the ground: out of it before anything else (raid/rot.lua).
  do
    local place, far = include("raid/rot").from(obs)
    if place then from, yards = place, far end
  end
  -- One who spins: away from it, whoever we are; only a tank it looks at stays (raid/spin.lua).
  if not from then
    local blade = role == "damage" and MELEE[obs.class]
    from, yards = include("raid/spin").from(obs, foes, role == "tank")
    if not from and blade and include("raid/spin").wait(obs, foes, memory.orders and memory.orders.target or memory.target) then keep_off = true end
  end
  local c = memory.clearing_off
  if not from then
    if c then memory.clearing_off = nil stand(obs) end
    if keep_off then if obs.moving then stand(obs) end return true end
    return false
  end
  if not c or obs.tick < c.tick or obs.tick - c.tick > 40 then
    count("cleared_off")
    wb.log(string.format("LEAVE %s: %.0f yards from it, to %.0f", from.name or "a spot", math.sqrt((from.x - obs.x) ^ 2 + (from.y - obs.y) ^ 2), yards))
    c = { tick = obs.tick, turn = place_in(data.members, me) % 3, x = obs.x, y = obs.y }
    memory.clearing_off = c
  elseif obs.tick - c.tick >= 8 and (obs.x - c.x) ^ 2 + (obs.y - c.y) ^ 2 < 9 then
    c.tick, c.turn, c.x, c.y = obs.tick, c.turn + 1, obs.x, obs.y
    c.to = nil
  end
  if not c.to or near(obs, c.to, 3) then
    local dx, dy = obs.x - from.x, obs.y - from.y
    local angle = (dx * dx + dy * dy < 1 and place_in(data.members, me) or math.atan2(dy, dx)) + (c.turn % 2 == 1 and 1 or -1) * math.ceil(c.turn / 2) * 0.8
    c.to = { x = from.x + yards * math.cos(angle), y = from.y + yards * math.sin(angle), z = obs.z }
    -- Not to where something stands that we have not pulled: stepping out of a Guardian's plague,
    -- one of ours came within reach of the next Guardian, 52 yards from the leader, and a third
    -- followed at another (25 Dec 03:33). The first way of three with nothing unpulled within
    -- forty yards of its end; with none such, the way first meant.
    local asleep = {}
    for _, u in ipairs(wb.foes and wb.foes(120) or obs.units or {}) do
      if u.hostile ~= false and not u.dead and u.x and not u.in_combat and not (u.target and string.find(u.target, "[1-9a-f]")) then asleep[#asleep + 1] = u end
    end
    if #asleep > 0 then
      -- Never a way that leads round to his far side: seven of ours, twenty yards out and going,
      -- ended twelve to fifteen yards from a Guardian as he burst (25 Dec 05:04).
      for _, turn in ipairs({ 0, 0.8, -0.8 }) do
        local p = { x = from.x + yards * math.cos(angle + turn), y = from.y + yards * math.sin(angle + turn), z = obs.z }
        local clear = true
        for _, u in ipairs(asleep) do if (u.x - p.x) ^ 2 + (u.y - p.y) ^ 2 < (data.alone[u.entry or 0] and 70 or 40) ^ 2 then clear = false end end      -- seventy from one who must be fought alone
        if clear then c.to = p break end
      end
    end
    if here.lava and obs.map == here.map and not lava.dry(c.to.x, c.to.y, c.to.z) then c.to = lava.away(obs, from, yards, angle) or c.to end
  end
  go(obs, c.to)
  return true
end

-- Priests and shamans: a boss's own magic off him.
local function strip(obs, foes)
  local name = obs.class == 5 and "Dispel Magic" or obs.class == 7 and "Purge"
  if not name or not camp.known(name) then return false end
  for _, u in ipairs(foes) do
    if is_boss(u.entry) and u.distance < 30 then
      for _, a in ipairs(wb.auras(u.guid) or {}) do
        if data.strip[a.spell] then return camp.press(obs, name, u.guid) end
      end
    end
  end
  return false
end
-- One whose bursts reach far (Shazzrah): spells and healing from beyond them.
local BLADES = { [1] = true, [4] = true }
-- (13:32: 800 to 1,700 to each near him every 4.6 seconds, on eight tanks and
-- all the blades.) His tank and the second stay; the other tanks keep out; blades
-- go out at six tenths of their health and in again at nine.
local band
-- A place of one's own on the arc about one who stands in the lava: healers in
-- its middle, in reach of both his tanks; the spare tanks a little before them.
-- One's place among those who stand off, by the clumps of data.lua; whoever is
-- in none (blades drawn back for healing, a guest) in among them.
local function arc_place(s)
  local a, off, x, y = 206, 38, 0, 0
  for _, c in ipairs(s.arc.clumps) do
    for i, name in ipairs(c) do
      if name == me then
        a, off = c.at, role == "healer" and c.off or math.min(memory.edge or c.off, c.off)
        x, y = 1.3 * math.cos(i * 1.2566), 1.3 * math.sin(i * 1.2566)
      end
    end
  end
  a = math.rad(a)
  return { x = s.body.x + off * math.cos(a) + x, y = s.body.y + off * math.sin(a) + y, z = s.arc.z }
end
local function on_arc(obs, boss, s)
  memory.edge = memory.edge or 32.7
  local seen = memory.edge_seen
  if role ~= "healer" and role ~= "tank" and boss.distance > 29 and (not seen or obs.tick < seen or obs.tick - seen >= 8) then
    for _, p in ipairs(obs.presses or {}) do
      if p.stage == "failed" and p.reason == 97 and (p.age or 9) < 1 then
        memory.edge, memory.edge_seen, memory.arc = math.max(memory.edge - 1, 29), obs.tick, nil
        say(obs, string.format("out of range %.1f yards from him, in to %.1f", boss.distance, memory.edge))
        break
      end
    end
  end
  local p = arc_place(s)
  if near(obs, p, 2) then memory.arc = nil if obs.moving then stand(obs) end return false end
  local since = memory.arc
  if not since or obs.tick < since.seen or obs.tick - since.seen > 8 then since = { at = obs.tick } memory.arc = since end
  since.seen = obs.tick
  -- Closed that way, and out of his blast already: from here, then.
  if obs.tick - since.at > 12 and not obs.moving and boss.distance > 26 then return false end
  go(obs, p)
  return true
end
-- With another boss walking by on one side (`passer`): from him only the arc
-- about our own place, more of it away from that one. Firemaw turns 46 yards
-- east of Broodlord every hundred seconds, and our ring of 27 reached to him.
local function sided(s, boss, angle)
  if not s or not s.passer then return angle, false end
  local base = math.atan2(s.wait.y - boss.y, s.wait.x - boss.x)
  local off = math.atan2(math.sin(angle - base), math.cos(angle - base))
  if off >= -1.15 and off <= 0.4 then return angle, false end
  return base - 1.0 + 1.25 * (place_in(data.members, me) % 8) / 7, true
end
local function wide(obs, foes, orders)
  local boss, s = alone_with(foes)
  -- Those with him do not make it safe to stand close (`packed`).
  if not boss and role ~= "tank" and not MELEE[obs.class] then
    for _, u in ipairs(foes) do local b = is_boss(u.entry) if b and b.packed and u.x then boss, s = u, b end end
  end
  if not boss or not s.wide then return false end
  if s.arc then
    if role == "tank" then return false end        -- all up at him, clear of the clumps, and at hand for his Sons
    if MELEE[obs.class] then
      local hp = obs.health / math.max(obs.max_health, 1)
      if hp < 0.6 then memory.dip = true elseif hp > 0.9 then memory.dip = nil end
      if memory.dip then on_arc(obs, boss, s) return true end
      return false
    end
    return on_arc(obs, boss, s)
  end
  local waits = false
  if role == "tank" then
    local holder = orders.holds and orders.holds[boss.guid]
    if boss.target == obs.guid or holder == me or not holder or second(obs, holder) == me then return false end
    -- No taunt takes this one: with his tank dead and no other near his anger he
    -- went through the raid (22:37). Nor a ring about him: its east side was in
    -- among eight more, and woke them (20:58).
    if s.before then return false end
    if not tank_guids(obs)[boss.target] and nearest_tank(obs, boss) == me then return false end
    waits = true
    -- The six spread about the ring, so that one is near wherever he lands.
    local angle = place_in(data.tanks, me) * math.pi / 4
    local p = { x = boss.x + (s.wide + 2) * math.cos(angle), y = boss.y + (s.wide + 2) * math.sin(angle), z = obs.z }
    local r = memory.ring_at
    if not r or obs.tick < r.tick or obs.tick - r.tick > 40 then
      r = { x = p.x, y = p.y, z = p.z, tick = obs.tick, from = { x = obs.x, y = obs.y } }
      memory.ring_at = r
    end
    local stuck = obs.tick - r.tick > 12 and not obs.moving      -- closed there: any place out of reach will do
    if not near(obs, r, 6) and not stuck then go(obs, r) return true end
  elseif BLADES[obs.class] or role ~= "healer" and obs.class == 7 then
    local hp = obs.health / math.max(obs.max_health, 1)
    if hp < 0.6 then memory.dip = true elseif hp > 0.9 then memory.dip = nil end
    if not memory.dip then return false end
    waits = true
  end
  local dx, dy = obs.x - boss.x, obs.y - boss.y
  local d = math.sqrt(dx * dx + dy * dy)
  if not waits and role ~= "healer" then return band(obs, boss, d, math.atan2(dy, dx), s) end
  local w = memory.wide
  if w and (obs.tick < w.tick or obs.tick - w.tick > 24) then w = nil memory.wide = nil end
  local turned, astray = sided(s, boss, math.atan2(dy, dx))
  if w and (near(obs, w, 3) or d > s.wide + 1 and not astray) then memory.wide = nil stand(obs) return waits end
  if not w then
    if d >= s.wide - 1 and not astray then return waits end
    local angle = astray and turned or d < 1 and place_in(data.members, me) or math.atan2(dy, dx) + (place_in(data.members, me) % 3 - 1) * 0.35
    w = { x = boss.x + (s.wide + 2) * math.cos(angle), y = boss.y + (s.wide + 2) * math.sin(angle), z = obs.z, tick = obs.tick }
    memory.wide = w
  end
  -- Closed that way: what can be done from here is done, until the next look.
  if obs.tick - w.tick > 8 and not obs.moving then return false end
  go(obs, w)
  return true
end

-- Who shoots or casts stands out of his burst (30 yards and our own body) and
-- still in reach of a spell of thirty, which is measured between the bodies:
-- 32 to 33.6. The class files walk in to 22 to cast, and this sent them out
-- again: a mage cast 3% of its last minute and stood in the bursts (13:57).
-- "Out of range" (97) from there: a yard nearer.
-- One whose spells carry farther (a hunter, a mage with Arctic Reach) stands a
-- yard inside the shortest of them, at 35.5 at most: never hit.
local EDGE = 32.7
local MAIN = { [3] = { "Steady Shot", "Explosive Shot", "Arcane Shot", "Serpent Sting" }, [8] = { "Frostbolt" },
               [9] = { "Shadow Bolt", "Corruption", "Haunt", "Unstable Affliction" } }
local function reach_of(class)
  local least
  for _, name in ipairs(MAIN[class] or {}) do
    local id = camp.known(name)
    local f = id and wb.spell(id)
    if f and (f.range or 0) > 0 then least = math.min(least or f.range, f.range) end
  end
  return math.min(math.max((least or 30) - 1, EDGE), 35.5)
end
band = function(obs, boss, d, angle, s)
  local edge = memory.edge
  if not edge then
    edge = s and s.edge or reach_of(obs.class)
    say(obs, string.format("stands at %.1f yards from him", edge))
  end
  local seen = memory.edge_seen
  if not seen or obs.tick < seen or obs.tick - seen >= 8 then
    for _, p in ipairs(obs.presses or {}) do
      if p.stage == "failed" and p.reason == 97 and (p.age or 9) < 1 and d > 29 and d < edge + 1 then
        edge, memory.edge_seen = math.max(edge - 1, 29), obs.tick
        say(obs, string.format("out of range %.1f yards from him, in to %.1f", d, edge))
        break
      end
    end
  end
  memory.edge = edge
  -- Refused for want of sight: round to the side where our own place is, from
  -- which he is seen (at 33 yards behind the wall two hunters shot at nothing
  -- for a minute, 02:59).
  local unseen = memory.unseen_at
  if unseen and (obs.tick < unseen or obs.tick - unseen > 40) then unseen, memory.unseen_at = nil, nil end
  if s and s.edge and s.wait and not unseen then
    for _, p in ipairs(obs.presses or {}) do
      if p.stage == "failed" and p.reason == 47 and (p.age or 9) < 1 then unseen, memory.unseen_at, memory.band = obs.tick, obs.tick, nil break end
    end
  end
  local clear = unseen and math.atan2(s.wait.y - boss.y, s.wait.x - boss.x) + (place_in(data.members, me) % 5 - 2) * 0.1
  if clear then
    local x, y = boss.x + edge * math.cos(clear), boss.y + edge * math.sin(clear)
    if near(obs, { x = x, y = y }, 2.5) then
      if obs.moving then stand(obs) end
      return false
    end
    go(obs, { x = x, y = y, z = obs.z })
    return true
  end
  local b = memory.band
  if b and (obs.tick < b.tick or obs.tick - b.tick > 24) then b = nil end
  local turned, astray = sided(s, boss, angle)
  -- Where his reach ends well short of ours (`packed`), any place between will do:
  -- one yard more was fifty round a wall, and a hunter walked a whole fight
  -- without a shot (Venoxis, 24 Dec 08:42).
  local least = s and s.packed and math.min(s.packed, edge - 0.7) or edge - 0.7
  local ok = d > least and d < edge + 0.9 and not astray
  if ok and (not b or s and s.packed or math.abs(d - edge) < 0.5 or not obs.moving) then
    if b or obs.moving then stand(obs) end
    memory.band = nil
    return false
  end
  if b and obs.tick - b.tick > 8 and not obs.moving then memory.band = b return false end   -- closed that way
  if not b or (b.bx - boss.x) ^ 2 + (b.by - boss.y) ^ 2 > 4 then
    if astray then angle = turned
    elseif d < edge then angle = sided(s, boss, angle + (place_in(data.members, me) % 3 - 1) * 0.2) end
    b = { x = boss.x + edge * math.cos(angle), y = boss.y + edge * math.sin(angle), z = obs.z, bx = boss.x, by = boss.y, tick = obs.tick }
  end
  memory.band = b
  go(obs, b)
  return true
end

-- With blades at Golemagg: what he splashes on whoever strikes him (50 each three
-- seconds, thirty seconds long) is let run out when it hurts, and the earth
-- shakes about him in his last tenth (1,388 within 18 yards): out until he is dead.
local function step_out(obs, foes, orders)
  local boss, s = alone_with(foes)
  if not boss or not s.quake or role == "healer" then memory.out = nil return false end
  if orders.holds and orders.holds[boss.guid] == me or boss.target == obs.guid then return false end
  if not (role == "tank" or MELEE[obs.class] or obs.class == 7 and not camp.known("Lightning Bolt")) then return false end
  local shakes = boss.health < boss.max_health * s.quake
  local hp = obs.health / math.max(obs.max_health, 1)
  local n = pile(obs.guid)
  if n > 0 and hp < 0.55 then memory.out = true elseif n == 0 and hp > 0.85 or n > 0 and hp > 0.95 then memory.out = nil end
  for _, u in ipairs(foes) do                              -- one with a Core Rager has its own work
    if data.leave[u.entry] and orders.holds and orders.holds[u.guid] == me then return false end
  end
  if role == "tank" then memory.out = true end             -- clean until it is its turn (Nordan, 14:25: nobody was left to relieve it)
  if not shakes and not memory.out then return false end
  local reach = shakes and s.quake_reach or 8
  if boss.distance >= reach then
    if obs.moving then stand(obs) end
    return true
  end
  local angle = math.atan2(obs.y - boss.y, obs.x - boss.x)
  go(obs, { x = boss.x + (reach + 2) * math.cos(angle), y = boss.y + (reach + 2) * math.sin(angle), z = obs.z })
  return true
end

-- Low, and close to those whose fire bursts on all about them (data.blasts): out of its reach of all of
-- them until whole again. Below 55% out, over 85% back in. Not a tank, and not who has one of them at
-- him: it would come along. Out there a caster and a hunter fight on; the others wait to be mended.
local function out_of_blast(obs, foes)
  local hp = obs.health / math.max(obs.max_health, 1)
  local all, near_one, mine = {}, false, false
  for _, u in ipairs(foes) do
    local reach = data.blasts[u.entry]
    if reach and not u.dead and u.x then
      all[#all + 1] = { x = u.x, y = u.y, reach = reach }
      near_one = near_one or (u.distance or 99) < reach
      mine = mine or u.target == obs.guid
    end
  end
  local b = memory.blast
  if #all == 0 or mine or role == "tank" or b and (obs.tick < b.at or hp > 0.85) then memory.blast = nil return false end
  if not b then
    if hp >= 0.55 or not near_one then return false end
    b = { at = obs.tick }
    memory.blast = b
    say(obs, string.format("low at %.0f%% beside a fire that bursts: out of it", hp * 100))
  end
  if not near_one then
    if obs.moving and memory.going then stand(obs) end
    return MELEE[obs.class] == true
  end
  if b.to and obs.tick - (b.set or 0) < 12 then go(obs, b.to) return true end
  -- The nearest place clear of every one of them that can be walked, and is not in lava.
  for d = 4, 28, 4 do
    for i = 0, 15 do
      local x, y, z = obs.x + d * math.cos(i * math.pi / 8), obs.y + d * math.sin(i * math.pi / 8), obs.z
      local clear = true
      for _, u in ipairs(all) do clear = clear and (u.x - x) ^ 2 + (u.y - y) ^ 2 > (u.reach + 1) ^ 2 end
      if clear and wb.walkable then x, y, z = wb.walkable(x, y, obs.z, 4) clear = x ~= nil end
      if clear and here.lava then clear = lava.dry(x, y, z) end
      if clear then
        b.to, b.set = { x = x, y = y, z = z }, obs.tick
        go(obs, b.to)
        return true
      end
    end
  end
  return false
end

-- How far from him one is when his burst comes: nobody has told us his reach.
local function caught(obs, foes)
  local boss, s = alone_with(foes)
  local was = memory.wide_hp
  memory.wide_hp = boss and s.wide and obs.health or nil
  if not memory.wide_hp then memory.edge = nil end      -- measured anew in each fight
  if not memory.wide_hp or not was or boss.target == obs.guid or was - obs.health < obs.max_health * 0.1 then return end
  say(obs, string.format("caught %.0f yards from him, %d down", math.sqrt((obs.x - boss.x) ^ 2 + (obs.y - boss.y) ^ 2), was - obs.health))
end

local CURSE_ORDER = { [8] = true, [11] = true }
local function uncurse(obs, foes)
  local boss, s = alone_with(foes)
  if not boss or not s.wide or role == "tank" or not CURSE_ORDER[obs.class] then return false end
  return dispel.beside(obs, boss, place_in(data.members, me), 35)
end

-- A cast that must not end (data.broken) is broken by whoever is in reach, one
-- after another half a second apart: a break that misses has a next. Who is
-- first changes with every tenth of the caster's health, which all see alike:
-- five spent theirs on one cast, and the next one burned everybody (19:17).
local function break_turn(obs, u)
  local mine, n = 0, 1
  for _, m in ipairs(allies.list(obs, 60)) do
    local ways = not m.dead and m.x and m.guid ~= obs.guid and data.breaks[m.class or 0]
    if ways then
      local reach = 0
      for _, w in ipairs(ways) do reach = math.max(reach, w[2]) end
      if u.x and (m.x - u.x) ^ 2 + (m.y - u.y) ^ 2 <= reach ^ 2 then
        n = n + 1
        if m.guid < obs.guid then mine = mine + 1 end
      end
    end
  end
  return (mine + math.floor(u.health / math.max(u.max_health, 1) * 10) * 3) % n
end
local function break_cast(obs, foes)
  local ways = data.breaks[obs.class]
  if not ways then return false end
  for _, u in ipairs(foes) do
    local cast = u.casting_spell or 0
    if cast == 0 then cast = wb.channeling and wb.channeling(u.guid) or 0 end      -- channelled: not among the casts
    local s = cast ~= 0 and wb.spell(cast)
    if s and (data.broken[s.name or ""] or here.broken and here.broken[s.name or ""]) then
      local c = memory.breaking
      if not c or c.guid ~= u.guid or obs.tick < c.seen or obs.tick - c.seen > 2 then c = { guid = u.guid, at = obs.tick } memory.breaking = c end
      c.seen = obs.tick
      -- One that is over in a second leaves no half seconds for turns: a tick each.
      local short = (s.cast_time or 0) > 0 and s.cast_time <= 1
      if obs.tick - c.at >= math.min(break_turn(obs, u) * (short and 1 or 2), 6) then
        for _, w in ipairs(ways) do
          if u.distance <= w[2] and camp.known(w[1]) and (wb.cooldown(camp.known(w[1])) or 0) == 0 then
            if (obs.casting_spell or 0) ~= 0 then wb.cancel(obs.casting_spell) end
            if camp.press(obs, w[1], u.guid) then
              say(obs, string.format("%s at %s, who casts %s", w[1], u.name or u.entry, s.name))
              return true
            end
          end
        end
      end
    end
  end
  return false
end

-- At him, the end of a march; and still so a few steps back: the minute before
-- he is taken began anew each time our tank went after a whelp (20:57).
local function at_door(obs, s)
  -- One fetched as he walks by, with no march before him (Ebonroc): his door is where we wait, as wide as he is near
  -- to us at. Without it the leader's rules failed at each look, 17 times in five seconds (30 Dec 20:29:17).
  local yards = s.march and s.march.near or s.before and s.near_us
  if memory.backfor or not yards then return false end      -- on the way back to those who lie behind
  -- Each door by itself: two who are met at one place took the word from each other at every look.
  memory.doors = type(memory.doors) == "table" and memory.doors or {}
  if near(obs, s, yards) then memory.doors[s.boss] = true
  elseif memory.doors[s.boss] and not near(obs, s, yards + 25) then memory.doors[s.boss] = nil end
  return memory.doors[s.boss] == true
end
-- On the march, with none but the small ones at us.
local function marching(obs, foes)
  if obs.map ~= here.map then return nil end
  for _, s in ipairs(here.stops) do
    local m = s.march
    if m and m.small and ruins.past(m, obs) and not near(obs, m, 25) and not at_door(obs, s) and not (memory.run and memory.run.down and memory.run.down[s.boss]) then
      for _, u in ipairs(foes) do if not m.small[u.entry] then return nil end end
      return s
    end
  end
end

-- Slowed by the devices or about to be (they reach 20 yards), and rogues up to
-- see to them: fifteen seconds for them, then on for eight all the same. At a
-- run the raid was in among them before the first was off (19:39). Half a minute
-- while nothing fights us: alone and unseen is when a rogue does most.
local function hush(obs)
  local patience = obs.in_combat and 60 or 120
  local live = camp.aura(obs.guid, "Suppression Aura")
  for _, s in ipairs(here.stops) do
    for _, o in ipairs(s.device and obs.objects or {}) do live = live or o.entry == s.device and o.ready and field.gap(obs, o) < 27 end
  end
  if not live then memory.hush = nil return false end
  local rogue = false
  for _, m in ipairs(allies.list(obs, 60)) do rogue = rogue or m.class == 4 and not m.dead end
  if not rogue then return false end
  local h = memory.hush
  if not h or obs.tick < h or obs.tick - h > patience + 32 then h = obs.tick memory.hush = h end
  return obs.tick - h < patience
end

-- Who lies there, within so many yards: how many, how many healers, the nearest.
local function fallen(obs, yards)
  local n, heal, best, least = 0, 0, nil, nil
  for _, h in ipairs(present(obs, obs.map)) do
    if h.dead and not h.ghost and h.name ~= "guest" and h.x then
      local d = math.sqrt((h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2)
      if d < yards then
        n = n + 1
        if data.role[h.name] == "healer" then heal = heal + 1 end
        if not least or d < least then best, least = h, d end
      end
    end
  end
  return n, heal, best
end
-- Six healers lay in the lower hall while we went on, and with two we took
-- Broodlord (05:06). For a healer, or three of any, the march stands: a minute
-- and a half at one place, in which they are raised between the whelps.
local function mourn(obs)
  local n, heal = fallen(obs, 45)
  -- For a healer or five of any now, and forty-five seconds: the march stood three times in
  -- eighteen minutes of hall, and what it raised died again (24 Dec 19:18 to 19:37).
  -- And since 19:45 not at all (`stands` on a march would bring it back): eighteen minutes and
  -- fifty deaths in the hall. The dead are raised by whoever is beside them out of a fight.
  if not memory.march_stands then return false end
  if n < 5 and heal < 1 then return false end
  local k = memory.mourn
  if not k or obs.tick < k.at or obs.tick - k.last > 160 then
    k = { at = obs.tick } memory.mourn = k
    say(obs, string.format("the march stands: %d lie here, %d of them healers", n, heal))
  end
  k.last = obs.tick
  return obs.tick - k.at < 180
end
-- At his door with bodies out of reach behind us: back to the nearest, twice in one try.
local function go_back(obs)
  local n, heal, body = fallen(obs, 1000)
  if n < 3 and heal < 2 or not body then return false end
  local r = memory.run
  if (r.backs or 0) >= 2 or fallen(obs, 40) > 0 then return false end
  r.backs = (r.backs or 0) + 1
  memory.backfor = { x = body.x, y = body.y, z = body.z, at = obs.tick }
  say(obs, string.format("back for those behind us: %d lie there, %d of them healers", n, heal))
  return true
end

-- Elsewhere, somebody dead out of reach: the raid walks back to the nearest and
-- stands there until they are up; three times in one try, five minutes each.
-- Nil: nobody to go for. True: standing by them. Else the place to walk to.
local function back_to_dead(obs)
  local r, b = memory.run, memory.dead_behind
  local n, _, body = fallen(obs, 1000)
  if n == 0 or b and (obs.tick < b.at or obs.tick - b.at > 1200) then memory.dead_behind = nil return nil end
  if not b then
    if (r.back_for or 0) >= 3 or fallen(obs, 40) > 0 then return nil end
    r.back_for = (r.back_for or 0) + 1
    b = { at = obs.tick }
    memory.dead_behind = b
    say(obs, string.format("back for %s, who lies at %.0f %.0f: %d dead behind us", body.name, body.x, body.y, n))
  end
  -- The three minutes are this body's own: counted on from an earlier one, a tank seventy seconds
  -- dead was told to release while the half walked to it (25 Dec 05:24).
  if b.name ~= body.name then b.name, b.at, b.by, b.told = body.name, obs.tick, nil, nil end
  -- Stood by the body three minutes and it lies there still (a raise refused for want of sight,
  -- seventeen minutes, 25 Dec 00:23): that one is told to release, and comes back by the door.
  if near(obs, body, 20) then
    b.by = b.by or obs.tick
    -- One refused for sight three times by one standing on it (raise.lua tells us): a minute. It
    -- lay three yards under the floor and twenty stood over it for four (25 Dec 14:52).
    local blind = memory.unreached and memory.unreached[string.lower(body.name)]
    blind = blind and obs.tick >= blind and obs.tick - blind < 1200
    if obs.tick - b.by > (blind and 240 or 720) and not b.told then
      b.told = true
      wb.tell(body.name, "rx")
      say(obs, string.format("%s is not raised in %s beside it: told to release", body.name, blind and "a minute, no raise reaches it," or "three minutes"))
    end
  end
  -- Nor reached in three minutes of going there: the leader stood 43 yards from a body, flipping
  -- between walking and standing, and it lay fourteen minutes (25 Dec 03:29 to 03:43).
  if not near(obs, body, 20) and obs.tick - b.at > 720 and not b.told then
    b.told = true
    wb.tell(body.name, "rx")
    say(obs, string.format("%s is not reached in three minutes, %.0f yards off: told to release", body.name, math.sqrt((body.x - obs.x) ^ 2 + (body.y - obs.y) ^ 2)))
  end
  return near(obs, body, 20) or body
end

-- Whoever leads the march: six seconds of walking, two of standing; only with
-- three healers close by, most of the raid with us and half our health.
local function step_on(obs, stop)
  local all, back, heal, healers = 0, 0, 0, 0
  for _, m in ipairs(allies.list(obs, 80)) do
    if not m.dead and m.x then
      local far = (m.x - obs.x) ^ 2 + (m.y - obs.y) ^ 2 > 24 ^ 2
      all = all + 1
      if far then back = back + 1 end
      for name, guid in pairs(grouped()) do
        if guid == m.guid and data.role[name] == "healer" then healers = healers + 1 if not far then heal = heal + 1 end end
      end
    end
  end
  local b = memory.backfor
  if b then
    if obs.tick < b.at or obs.tick - b.at > 720 or near(obs, b, 8) then memory.backfor = nil else stop = b end
  end
  if not mourn(obs) and not hush(obs) and obs.tick % 32 < 24 and back <= all * 0.25 and heal >= math.min(3, healers) and obs.health > obs.max_health * 0.5 then
    memory.on_the_way = true
    go(obs, stop)
    return true
  end
  if memory.on_the_way then memory.on_the_way = nil stand(obs) end
  return false
end

-- He turned to one of us who is no tank. That one goes to a tank and never away:
-- a hunter ran from him backwards, off the ledge into the hall below, he could
-- not follow, and was whole again from 22% (01:48). A hunter plays dead.
local SHED = { [3] = "Feign Death", [4] = "Feint", [5] = "Fade" }
local function shed_him(obs, him, tanks, since)
  -- Not at a boss marked `steady` (Ayamiss): each time her victim drops from her list she is
  -- engaged anew and, by the public script, gets another set of timers. Her Poison Stinger came
  -- once a second where one set gives one in two to three, and at 70% her Stinger Spray struck
  -- seven times in a second (24 Dec 17:11). Nobody plays dead, fades or feints there.
  local steady = is_boss(him.entry)
  if steady and steady.steady then return false end
  local f = memory.feigned
  if f and (obs.tick < f or obs.tick - f > 40) then f, memory.feigned = nil, nil end
  if f then
    if obs.tick - f < 8 then return true end
    local a = camp.aura(obs.guid, "Feign Death")
    if a then wb.cancel_aura(a.spell) end
    memory.feigned = nil
  end
  -- Before he turns, too: two minutes in, a Knock Away took half his tank's
  -- hold and he went through the warlocks and hunters from 48% (05:50).
  if him.target ~= obs.guid then
    local turn = place_in(data.members, me)
    if obs.class == 3 and since > 280 + turn * 2 and (not memory.feign_at or obs.tick < memory.feign_at or obs.tick - memory.feign_at > 240) and
       camp.press(obs, "Feign Death") then
      stand(obs)
      memory.feigned, memory.feign_at = obs.tick, obs.tick
      return true
    end
    if obs.class == 7 and role ~= "healer" and since > 200 and him.distance < 24.5 and (not memory.sheared or obs.tick < memory.sheared or obs.tick - memory.sheared > 40) and
       camp.press(obs, "Wind Shear", him.guid) then
      memory.sheared = obs.tick
      return true
    end
    return false
  end
  local name = SHED[obs.class]
  if name and camp.press(obs, name) then
    if obs.class == 3 then stand(obs) memory.feigned = obs.tick say(obs, "plays dead") end
    return true
  end
  local to, best
  for _, u in ipairs(allies.list(obs, 60)) do
    if tanks[u.guid] and not u.dead and u.x then
      local d = (u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2
      if not best or d < best then to, best = u, d end
    end
  end
  if not to then return false end
  if best > 5 ^ 2 then go(obs, to) return true end
  if role == "healer" then return false end
  stand(obs)
  return true
end
-- His Mortal Strike and a Cleave a second later are more than a whole tank
-- (5,758 and 1,255 of 6,379, 02:07). A shield on whoever has him, from the
-- priests in turn; and from 25 seconds after one Mortal Strike until the next
-- has come, Pain Suppression, one priest after another.
local function ward(obs, him, tanks)
  if obs.class ~= 5 or not tanks[him.target] then return false end
  local t = find(allies.list(obs, 40), him.target)
  if not t or t.dead then return false end
  local w = memory.ward
  if not w or obs.tick < w.seen or obs.tick - w.seen > 80 then w = { seen = obs.tick, blow = obs.tick - 30 } memory.ward = w end      -- the first comes 20 s in
  w.seen = obs.tick
  if camp.aura(t.guid, "Mortal Strike") then w.blow = obs.tick end
  local turn = (place_in(data.priests, me) or 1) - 1
  if obs.tick - w.blow >= 100 + turn * 4 and not camp.aura(t.guid, "Pain Suppression") and not camp.aura(t.guid, "Shield Wall") and
     not camp.aura(t.guid, "Last Stand") then
    local id = camp.known("Pain Suppression")
    local last = memory.suppressed      -- three minutes; the client did not say so, and one priest asked every two seconds (03:55)
    if id and (not last or obs.tick < last or obs.tick - last > 720) and camp.press(obs, "Pain Suppression", t.guid) then
      memory.suppressed = obs.tick
      say(obs, "WARD Pain Suppression")
      return true
    end
  end
  if math.floor(obs.tick / 4) % #data.priests == turn and not camp.aura(t.guid, "Weakened Soul") and not camp.aura(t.guid, "Power Word: Shield") and
     camp.press(obs, "Power Word: Shield", t.guid) then return true end
  return false
end
-- Ninety seconds in: each paladin takes a fifth off what a warlock has drawn on itself.
local function salve(obs, spent)
  local mine, since = place_in(data.paladins, me), obs.tick - (spent.from or obs.tick)
  if obs.class ~= 2 or not mine or since < 200 or not camp.known("Hand of Salvation") then return false end
  local all = {}
  for _, u in ipairs(allies.list(obs, 60)) do if u.class == 9 and not u.dead then all[#all + 1] = u end end
  table.sort(all, function(a, b) return a.guid < b.guid end)
  local u = all[(spent.salved or 0) * #data.paladins + mine]
  if not u or u.distance and u.distance > 29 or spent.salved_at and since - spent.salved_at < 490 then return false end
  if camp.press(obs, "Hand of Salvation", u.guid) then
    spent.salved, spent.salved_at = (spent.salved or 0) + 1, since
    return true
  end
  return false
end

-- The tanks beyond the first five living, where whelps never cease: by those
-- who heal and cast, 27 yards behind him, and the whelps there are theirs. They
-- were at him instead, and the casters bitten down one after another (02:33).
local function guard(obs, foes, him, stop, tanks)
  local up, have = 0, grouped()
  for _, t in ipairs(data.tanks) do
    if t == me then break end
    local u = have[t] and allies.find(obs, have[t])
    if u and not u.dead then up = up + 1 end
  end
  if up < FIRST or him.target == obs.guid then return false end
  local best, score
  for _, u in ipairs(foes) do
    if small_one(u.entry) and field.gap(u, stop.wait) < 28 and field.gap(u, him) > 10 then
      local v = u.distance + (u.target == obs.guid and 30 or tanks[u.target] and 45 or 0)
      if not best or v < score then best, score = u, v end
    end
  end
  if best then
    if memory.going then stand(obs) end
    if not tank.raid(obs, best) then combat.fight(obs, best) end
  -- No small ones about, and he stays at his tank (`keeps`): then they strike him as the others do. Two bears and a paladin
  -- stood sixteen yards from Chromaggus through a whole fight and gave not one blow (2 Jan 2027, 03:17 to 03:19).
  elseif stop.keeps then return false
  elseif not near(obs, stop.wait, 8) then go(obs, stop.wait)
  else stand(obs) end
  return true
end

-- (moved out of fight(), to run before the area spells and the specials: three tries on Ayamiss
-- and the mages and the warlock were never on her, 25 Dec 00:55.)
-- A boss in the air among these, or nil. By height over us, or by health where `air` names a share.
local function air_boss(obs, foes)
  local up
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    local high = (u.z or obs.z) - obs.z > 8 or type(s and s.air) == "number" and u.health > u.max_health * s.air
    if s and s.air and not u.dead and high then up = u end
  end
  return up
end
-- One line from whoever shoots or casts, when it changes: on her, or why not. Two guesses at why
-- the casters were not on Ayamiss missed, forty minutes a try (25 Dec).
local function air_note(obs, boss, text)
  if obs.class == 1 or obs.class == 2 or obs.class == 4 or role ~= "damage" then return end
  local key = boss.guid .. text
  if memory.air_said == key then return end
  memory.air_said = key
  wb.log(string.format("AIR %s %.0f%%: %s", boss.name or "the boss", boss.health / math.max(boss.max_health, 1) * 100, text))
end
-- What that line says of being on her is what has happened, not what is meant: "on her" only when
-- a press that carries twenty yards has launched these eight seconds. Five wrote "on her" and
-- pressed nothing at her, and it cost a try (25 Dec 02:09).
local function air_fact(obs)
  local why
  for _, p in ipairs(obs.presses or {}) do
    if (p.age or 99) < 8 then
      local f = wb.spell(p.spell)
      -- A press at her carries the tag 509 back (at_her below); where the tag could not be put
      -- on, any press that carries twenty yards counts.
      if p.stage == "launched" and (p.tag == 509 or not memory.air_tagged and f and (f.range or 0) >= 20) then return "on her" end
      if p.stage == "failed" and not why then why = (f and f.name or tostring(p.spell)) .. " failed, " .. (p.reason_name or tostring(p.reason or "?")) end
    end
  end
  if obs.casting_spell and obs.casting_spell ~= 0 then return "at her, casting, nothing launched yet" end
  return "at her, nothing launched: " .. (why or "nothing pressed")
end
-- Fight her, every press at her tagged 509 so that obs.presses tells it from any other press of
-- ours. The class files press through wb.cast: wrapped for this one call, put back after it.
local function at_her(obs, her, as)
  local real = wb.cast
  local ok = pcall(function()
    wb.cast = function(spell, guid, tag) return real(spell, guid, tag or (guid == her.guid and 509) or nil) end
  end)
  memory.air_tagged = ok or nil
  local fine, err = pcall(combat.fight, obs, as or her)
  if ok then wb.cast = real end
  if not fine then error(err, 0) end
end
-- Her swarm comes down together (eleven Swarmers joined within fifteen seconds, 25 Dec 03:57): a
-- short phase with its own place. Three and more of it new within five seconds: everyone to the
-- point under her and what hits many, for as long as three and more of it live within ten yards
-- of that point (six seconds at least, thirty at most). This is the opposite of chasing her swarm
-- one by one, which loses the fight (24 Dec 16:54): all of it at once, in one place, and back.
local AT_MANY = {
  [8] = { "Arcane Explosion" }, [1] = { "Thunder Clap", "Whirlwind", "Cleave" }, [2] = { "Consecration" },
  [3] = { "Multi-Shot" }, [9] = { "Hellfire" }, [5] = { "Holy Nova" },
}
local function swarm_time(obs, foes, up)
  local w = memory.swarm
  if w and (w.boss ~= up.guid or obs.tick < w.seen_at) then w = nil memory.swarm = nil end
  w = w or { boss = up.guid, seen = {}, seen_at = obs.tick }
  memory.swarm = w
  local fresh, live, close, nearest = 0, 0, 0, nil
  for _, u in ipairs(foes) do
    if not u.dead and u.guid ~= up.guid and not is_boss(u.entry) and not data.idle[u.entry] then
      live = live + 1
      w.seen[u.guid] = w.seen[u.guid] or obs.tick
      if obs.tick - w.seen[u.guid] <= 20 then fresh = fresh + 1 end
      if w.at and u.x and (u.x - w.at.x) ^ 2 + (u.y - w.at.y) ^ 2 <= 100 then close = close + 1 end
      if not nearest or (u.distance or 99) < (nearest.distance or 99) then nearest = u end
    end
  end
  if not w.at then
    if fresh < 3 then return false end
    w.at, w.since = { x = up.x, y = up.y, z = obs.z }, obs.tick
    if wb.walkable then local x, y, z = wb.walkable(w.at.x, w.at.y, obs.z, 12) if x then w.at = { x = x, y = y, z = z } end end
    say(obs, string.format("SWARM: gathering at %.0f %.0f, %d swarmers", w.at.x, w.at.y, live))
  end
  local long = obs.tick - w.since
  if long > 120 or long > 24 and close < 3 then
    say(obs, string.format("SWARM over after %.0f s", long / 4))
    w.at, w.since = nil, nil
    return false
  end
  if not near(obs, w.at, 5) then go(obs, w.at) return true end
  if memory.going then stand(obs) end
  if obs.casting_spell and obs.casting_spell ~= 0 then return true end
  for _, name in ipairs(AT_MANY[obs.class] or {}) do
    local ok = not (name == "Hellfire" and obs.health < obs.max_health * 0.6)
    if ok and camp.known(name) and camp.press(obs, name, name == "Multi-Shot" and nearest and nearest.guid or nil) then return true end
  end
  if role ~= "healer" and nearest and (nearest.distance or 99) < 30 then combat.fight(obs, nearest) return true end
  return role ~= "healer"
end

local function aloft(obs, foes, orders)
  -- A boss up in the air (Ayamiss until 70%): no blade reaches her, so whoever shoots or casts is
  -- at her and at nothing else but her larva, and the blades take what she sends down. All on her
  -- swarm, she lost a sixth in three minutes and twelve of us died of her stings (24 Dec 16:54).
  local up = air_boss(obs, foes)
  if up then
    local blade = obs.class == 1 or obs.class == 2 or obs.class == 4
    local small
    -- What is at a healer comes first of all for the blades: all four healers died before the tank,
    -- in reach of it, with 135 of her swarm come down (third try, 25 Dec 00:55).
    local healer = {}
    for name, guid in pairs(grouped()) do if data.role[name] == "healer" then healer[guid] = true end end
    -- Her larva above all: every eight to seventeen seconds she lays one of us at her altar (the
    -- server's "placed us at" line, thirty times in two tries) and a larva walks there; the third
    -- larva of the try came with her swarm, nobody left the swarm for it, and the healer at the
    -- altar was dead nine seconds later (25 Dec 03:58).
    local function rank(u) return (data.idle[u.entry] and 4 or 0) + (u.target and healer[u.target] and 2 or 0) end
    for _, u in ipairs(foes) do
      -- The larva too is for the blades, and before her swarm: with the casters at larvae, many of
      -- them dead already, she lost no more than before (second try, 17:09).
      if blade and u.guid ~= up.guid and not u.dead then
        local better = not small or rank(u) > rank(small) or (rank(u) == rank(small) and u.distance < small.distance)
        if better then small = u end
      end
    end
    if memory.air ~= up.guid then memory.air = up.guid say(obs, string.format("%s is in the air: %s", up.name or "the boss", blade and "her swarm for me" or "at her")) end
    if blade then
      if not (small and data.idle[small.entry]) and swarm_time(obs, foes, up) then return true end
      if small then if memory.going then stand(obs) end combat.fight(obs, small) return true end
      -- With nothing down: at the healers' place, where her swarm goes, not under her.
      local p = orders.behind and orders.behind.x and orders.behind or post(obs, orders)
      if not near(obs, p, 7) then go(obs, p) else
        stand(obs)
        -- Standing there with nothing to strike, a blade shoots or throws at her: her time in
        -- the air is what kills (her Spray, 98 blows and 81,789 in eleven seconds, eleven dead,
        -- after 99 seconds aloft; 25 Dec 10:09), and a half with six who reach her by trade has
        -- seven blades more. The server decides whether there is a weapon for it.
        if up.distance and up.distance <= 34 and not obs.moving then
          if memory.air_shot ~= up.guid then memory.air_shot = up.guid say(obs, string.format("in the air and nothing down: I shoot at her from %.0f yards", up.distance)) end
          wb.face_unit(up.guid)
          include("raid/arrows").load(obs, camp.holdings(obs), function(s) say(obs, s) end)
          if obs.tick % 8 == 0 then camp.press(obs, include("raid/arrows").shot(obs, (obs.tick / 8) % 4 == 3 and "Throw" or "Shoot"), up.guid) end
        end
      end
      return true
    end
    -- Whoever shoots or casts takes a larva within its reach before her.
    local swarm, larva = 0, nil
    for _, u in ipairs(foes) do
      if not u.dead and u.guid ~= up.guid and not is_boss(u.entry) then
        swarm = swarm + 1
        if data.idle[u.entry] and (u.distance or 99) <= 34 and (not larva or u.distance < larva.distance) then larva = u end
      end
    end
    -- The hunters only, of those who shoot or cast: with all ten turned to each larva the mages
    -- lost seven of sixty seconds on her to two larvae that fell in four (25 Dec 04:50); the blades
    -- have it first of all, and a hunter's shot needs no cast.
    if larva and obs.class == 3 then
      air_note(obs, up, "at her larva first")
      if memory.going then stand(obs) end
      combat.fight(obs, larva)
      return true
    end
    -- Her Stinger Spray reaches a hundred yards (the spell's own figure), so no place escapes it:
    -- whoever shoots or casts stays on her through her swarm (the blades and the healers gather
    -- for it) and to her landing. A hold just short of it, until all stood above 85%, cost each
    -- caster eight of sixty seconds and never ended early (25 Dec 04:50): taken out.
    local at = small or up
    -- She hangs twenty-seven yards up: from twenty-six yards off along the ground she is thirty-seven
    -- away, and from right under her still twenty-seven, one more than the reach at which a caster
    -- counts itself close enough to cast (the spell's range less four). So: under her, and there
    -- she counts as in reach, the server deciding each cast. All "on her", five casters pressed
    -- nothing at her but a Counterspell and she lost 5% in ninety-five seconds (25 Dec 02:09).
    local hunter = obs.class == 3 or (at.z or obs.z) - obs.z <= 15      -- a hunter's shot carries; and one that hangs low is reached from afar
    local flat = math.sqrt((at.x - obs.x) ^ 2 + (at.y - obs.y) ^ 2)
    -- Each at its own place on a ring of twelve yards about the point under her, by its place in the
    -- raid: all on one spot, her Stinger Spray (a cone, 650 to 1,030 a blow, two and three blows at
    -- once) took everyone before her at each cast; it is in every death record of 03:08 and 03:11.
    local ring = place_in(data.members, me) * 2 * math.pi / math.max(#data.members, 1)
    -- One spot again, right under her (25 Dec 04:20): her Spray reaches a hundred yards, so the ring
    -- saved nobody and the walk to it lengthened her time in the air, which is what kills.
    local mine_under = { x = at.x + 2 * math.cos(ring), y = at.y + 2 * math.sin(ring), z = obs.z }
    -- In place: within four yards of that spot, or anywhere within thirteen of the point under her
    -- once the walk there has ended (she drifts, and a spot off the walking map is never reached).
    if not memory.under_walk or obs.tick < memory.under_walk or memory.under_for ~= at.guid then memory.under_walk, memory.under_for, memory.under_her = obs.tick, at.guid, nil end
    local there = (mine_under.x - obs.x) ^ 2 + (mine_under.y - obs.y) ^ 2 <= 16 or
                  flat <= 15 and (memory.under_her == at.guid or obs.tick - memory.under_walk > 32)      -- eight seconds of walking, and near enough
    if there then memory.under_her = at.guid end
    if flat > 15 then memory.under_her = nil end
    -- The hunters open on her and the others begin three seconds after: whom she shoots in the air
    -- is whoever is highest on her, and a hunter has the health for it and the healers' eyes.
    if not memory.air_first or memory.air_first.guid ~= up.guid or obs.tick < memory.air_first.tick then memory.air_first = { guid = up.guid, tick = obs.tick } end
    if false and at == up and obs.class ~= 3 and there and obs.tick - memory.air_first.tick < 12 and up.health >= up.max_health * 0.97 then      -- off: it cost seconds aloft (04:20)
      air_note(obs, up, "at her, holding three seconds for the hunters to open")
      if memory.going then stand(obs) end
      return true
    end
    if at == up and not hunter and there and (at.distance or 99) <= 34 then
      air_note(obs, up, air_fact(obs))
      if memory.going then stand(obs) end
      at_her(obs, up, setmetatable({ distance = math.min(at.distance or 20, 20) }, { __index = at }))
      return true
    end
    if at == up and not hunter or flat > 26 then
      -- The place under her is on the ground, not at her height: asked for at her height it was
      -- "not on walkable ground", and a mage stood out of reach and cast nothing at her for
      -- eighty seconds while its line said "on her" (fourth try, 25 Dec 01:57).
      local p = (at == up and not hunter) and mine_under or combat.spot(obs, at, 18)
      p = { x = p.x, y = p.y, z = obs.z }
      if wb.walkable then
        local x, y, z = wb.walkable(p.x, p.y, obs.z, 12)
        if x then p = { x = x, y = y, z = z } end
      end
      air_note(obs, up, at == up and "going under her, out of reach" or "not on her because a small one is mine")
      go(obs, p)
      return true
    end
    air_note(obs, up, at == up and air_fact(obs) or "not on her because a small one is mine")
    if memory.going then stand(obs) end
    if at == up then at_her(obs, up) else combat.fight(obs, at) end
    return true
  end
  return false
end

local function fight(obs, foes, orders)
  caught(obs, foes)
  if break_cast(obs, foes) then return true end
  if here.sheep and obs.class == 8 then
    local mages = { obs.guid }
    for _, m in ipairs(allies.list(obs, 60)) do if m.class == 8 and not m.dead then mages[#mages + 1] = m.guid end end
    if include("raid/prophet").hold(obs, { known = camp.known, press = camp.press, aura = camp.aura, mages = mages, say = function(text) say(obs, text) end }) then return true end
  end
  if clear_off(obs, foes) then return true end
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    if s and s.blood and memory.met and orders.phase == "fight" then
      local have = grouped()
      if blood.run(obs, foes, u, s.blood, memory.met, { me = me, holds = u.target == obs.guid or orders.holds and orders.holds[u.guid] == me,
        go = function(p) go(obs, p) end, stand = function() stand(obs) end, say = function(t) say(obs, t) end,
        alive = function(name)
          if name == me then return true end
          local o = have[name] and allies.find(obs, have[name])
          return have[name] ~= nil and not (o and (o.dead or o.ghost))
        end }) then return true end
      break
    end
  end
  if ruins.step(obs, foes, orders.holds) then return true end
  if obs.class == 9 and orders.phase == "fight" then
    for _, u in ipairs({ include("raid/prophet").fullest(foes, data.mana) }) do
      if include("raid/prophet").drain(obs, u, { known = camp.known, press = camp.press, say = function(text) say(obs, text) end }) then return true end
    end
  end
  -- What we alone can see is ours (Jin'do's shades): nobody else can strike it.
  if role ~= "healer" and not (memory.orders and memory.orders.holds and next(memory.orders.holds) and role == "tank") then
    local shade
    for _, u in ipairs(foes) do
      if data.seen_alone[u.entry] and not u.dead and (not shade or u.distance < shade.distance) then shade = u end
    end
    if shade and shade.distance < 40 then
      if obs.moving and memory.going then stand(obs) end
      combat.fight(obs, shade)
      return true
    end
  end
  -- Our leader walks on through them: we stay close, and fight from there.
  if marching(obs, foes) and orders.map == obs.map then
    -- Apart from each other: a Flamestrike burns five yards about, and in one
    -- heap it burned everybody (19:25).
    if memory.catching_up or not near(obs, orders, 16) then
      local spot = combat.spot(obs, orders, 12)
      memory.catching_up = not near(obs, spot, 3) or nil
      if memory.catching_up then go(obs, spot) return true end
      stand(obs)
    end
  end
  if orders.phase == "fight" and role ~= "tank" and MELEE[obs.class] and cloud(obs, foes) then return true end
  local hung = role == "damage" and air_boss(obs, foes)
  if orders.phase == "fight" then
    local why = out_of_blast(obs, foes) and "out of a fire that bursts" or strip(obs, foes) and "taking magic off a foe" or uncurse(obs, foes) and "lifting a curse" or step_out(obs, foes, orders) and "stepping out of a burst"
    if why then if hung then air_note(obs, hung, "not on her because " .. why) end return true end
  elseif hung then air_note(obs, hung, "not on her because the leader's phase is " .. tostring(orders.phase)) end
  -- One of the dead raised in the fight, by the druid the leader named: after what keeps the druid itself alive.
  if obs.class == 11 and role == "healer" and orders.phase == "fight" and include("raid/rebirth").run(obs, {
       go = function(p) go(obs, p) end, stand = function() stand(obs) end, log = function(t) say(obs, t) end,
       bars = raise.bars and function(b) return raise.bars(obs, b, 24) end }) then return true end
  if orders.phase == "fight" and role == "damage" and aloft(obs, foes, orders) then return true end
  -- In the seconds she comes down nobody but a tank touches her: her landing wipes her list (the
  -- guides), so whoever strikes first has her. Five seconds from when she was last seen aloft, or
  -- until she looks at a tank, whichever is first: no cast, no shot, the pet back, no burn. She
  -- landed on those who had burned her and never left them: fifteen taunts in thirty seconds, the
  -- half dead one by one from 68% to 55% (25 Dec 04:51).
  if orders.phase == "fight" and role == "damage" then
    local up = air_boss(obs, foes)
    local k = memory.came_down
    if up then memory.came_down = { guid = up.guid, aloft = obs.tick }
    elseif k and k.aloft and not k.over and obs.tick >= k.aloft and obs.tick - k.aloft < 120 then
      -- Not on the clock: until she looks at a tank (thirty seconds at the very most, and not at
      -- all once no tank lives near). At five and at eight seconds no tank had yet walked to her.
      local her
      for _, u in ipairs(foes) do if u.guid == k.guid and not u.dead then her = u end end
      local tanks, living = tank_guids(obs), false
      for _, m in ipairs(allies.list(obs, 100)) do if tanks[m.guid or 0] and not m.dead and (m.health or 1) > 0 then living = true end end
      if her and tanks[her.target or 0] or not living then k.over = true end
      if her and not k.over then
        if not k.told then
          k.told = true
          memory.burn_until = nil
          air_note(obs, her, "landed: nothing pressed until a tank has her")
          if rawget(wb, "stop_attack") then wb.stop_attack() end
          if rawget(wb, "pet_follow") and rawget(wb, "pet") and wb.pet() then wb.pet_follow() memory.pet_on = nil end
          if obs.casting_spell and obs.casting_spell ~= 0 and rawget(wb, "cancel") then wb.cancel() end
        end
        if memory.going then stand(obs) end
        return true
      end
    end
  end
  -- Landed, she stays theirs who shoot or cast: come down at 64% after a minute, she lost 6% in the
  -- next two with the casters back on her swarm and only her tank at her (25 Dec 02:32). The
  -- blades keep her swarm; one who has something at it turns to that first (below 8 yards).
  if orders.phase == "fight" and role == "damage" and not (obs.class == 1 or obs.class == 2 or obs.class == 4) then
    for _, u in ipairs(foes) do
      local s = is_boss(u.entry)
      if s and s.air and not u.dead and tank_guids(obs)[u.target or 0] then
        local mine
        for _, v in ipairs(foes) do if v.target == obs.guid and not v.dead and (v.distance or 99) < 8 and v.guid ~= u.guid then mine = v end end
        -- A mage keeps to her swarm while four and more of it live: with every caster on her, 28
        -- were on us at once, the healers died from eighty seconds on and all twenty by 2 min 56 s,
        -- her at 42% (25 Dec 02:54). The area spells are a mage's; the rest stay on her.
        local swarm = 0
        for _, v in ipairs(foes) do if not v.dead and v.guid ~= u.guid and not is_boss(v.entry) then swarm = swarm + 1 end end
        if obs.class == 8 and swarm >= 4 then
          air_note(obs, u, string.format("landed: at her swarm, %d of it", swarm))
          mine = true
        end
        -- A hunter needs room: she lands on the spot all stood on, and the one Tranquilizing Shot
        -- at her Frenzy (8269, on her at 20%) was refused at 1.9 yards (25 Dec 05:50).
        if not mine and obs.class == 3 and (u.distance or 99) < 10 then
          local dx, dy = obs.x - u.x, obs.y - u.y
          local angle = dx * dx + dy * dy < 1 and place_in(data.members, me) or math.atan2(dy, dx)
          air_note(obs, u, "landed: back from her for room to shoot")
          go(obs, { x = u.x + 16 * math.cos(angle), y = u.y + 16 * math.sin(angle), z = obs.z })
          return true
        end
        if not mine then
          air_note(obs, u, "landed: " .. air_fact(obs))
          if memory.going then stand(obs) end
          at_her(obs, u)
          return true
        end
      end
    end
  end
  -- What is at a healer comes before the one the raid is on, for whoever deals damage: a Guardian
  -- summoned seven Warriors in ninety-four seconds, each went for one of ours who was no tank, the
  -- healers died to them one after another and then all twenty (25 Dec 02:17).
  -- Not the small ones of a careful boss, who never cease: those are three mages' and the tanks'
  -- behind the first five. Twenty of us turned from Broodlord forty to sixty times each (25 Dec 17:41).
  -- Nor while a big one is up on the march: with this above the step out of the fire and above the
  -- kill order, nobody left three Hatchers' Flamestrike and nobody turned to them; 78,000 of fire,
  -- and forty dead in the hall (25 Dec 18:18:15 to 18:18:58). Who stands in fire leaves it first.
  if orders.phase == "fight" and role == "damage" and not memory.off_fire and not in_rain(obs) then
    local healer, at = {}, nil
    for name, guid in pairs(grouped()) do if data.role[name] == "healer" then healer[guid] = true end end
    local his = false
    for _, u in ipairs(foes) do his = his or not u.dead and not small_one(u.entry) end
    his = his and not small_keeper(obs)
    -- The blades do not leave one they are to stay at (throne.stay) for what is out of their reach: at Nefarian's last fifth all
    -- seven ran twenty yards to the corrupted totems and did nothing to him for 25 seconds (2 Jan 2027, 04:04:17 to 04:04:42).
    -- Who shoots and casts takes those.
    local stays = false
    if obs.class == 1 or obs.class == 4 then
      for _, u in ipairs(foes) do stays = stays or not u.dead and include("raid/throne").stay(is_boss(u.entry)) end
    end
    for _, u in ipairs(foes) do
      if not u.dead and u.target and healer[u.target] and not (his and small_one(u.entry)) and not is_boss(u.entry) and (u.distance or 99) < (stays and 8 or 45) and (not at or u.distance < at.distance) then at = u end
    end
    if at then
      if memory.saving ~= at.guid then memory.saving = at.guid say(obs, string.format("%s is at a healer: mine first", at.name or "it")) end
      if memory.going then stand(obs) end
      combat.fight(obs, at)
      return true
    end
  end
  if orders.phase == "fight" and wide(obs, foes, orders) then return true end
  local tanks = tank_guids(obs)
  local lone, stop = alone_with(foes)
  memory.unpressed = obs.tick      -- classes/mage.lua
  for _, u in ipairs(foes) do if u.target == obs.guid then memory.unpressed = nil end end
  memory.no_bounce = lone and stop.before and true or nil      -- a thrown shield sprang on to Firemaw, sixty yards off (02:09)
  local mine_to_hold = lone and orders.holds and orders.holds[lone.guid] == me
  local spent = memory.spent
  if lone and (not spent or obs.tick < spent.seen or obs.tick - spent.seen > 80) then
    spent = { all = 0, fire = 0, place = 0, cast = 0, from = obs.tick } memory.spent = spent
    if role == "tank" then      -- which set a tank wears as the fight begins
      local fire, worn = 0, 0
      for _, item in ipairs(camp.holdings(obs)) do
        if item.worn then
          worn = worn + 1
          for _, w in ipairs(data.fire_gear) do if item.entry == w[1] then fire = fire + 1 end end
        end
      end
      wb.log(string.format("TANK SET %s at %s: %d of %d worn pieces are fire resistance, health=%d/%d", me, lone.name or "the boss", fire, worn, obs.health, obs.max_health))
    end
  end
  if lone then spent.all, spent.seen = spent.all + 1, obs.tick if obs.casting_spell then spent.cast = spent.cast + 1 end end
  if not mine_to_hold and burning(obs, foes) then if lone then spent.fire = spent.fire + 1 end return true end
  if lone and stop.before and orders.phase == "fight" and role == "tank" and not mine_to_hold and guard(obs, foes, lone, stop, tanks) then return true end
  if lone and stop.before and orders.phase == "fight" and role ~= "tank" and shed_him(obs, lone, tanks, obs.tick - (spent.from or obs.tick)) then return true end
  if lone and stop.before and orders.phase == "fight" and not mine_to_hold and salve(obs, spent) then return true end
  -- (Not a tank of his whom no taunt turns: it has him if he looks at it, and waits at his front if he does not. Kept
  -- with us at his back, the next one to draw him turned his breath on us all, 31 Dec 06:20:35.)
  -- Nor a tank where no taunt holds him (`from`) and the tanks have a post of their own (`flank`): that lies before him, so they were sent round his back, and
  -- called to the post again, all through the fight. Vendan struck Vaelastrasz for 7,040 in a minute, his tank for 33,902, and
  -- with that one dead he went to three warlocks in turn (1 Jan 2027 21:16:15, he at 12%, lost at 2%).
  local settled = lone and not stop.still and not mine_to_hold and orders.phase == "fight" and not ((stop.waves or stop.from and stop.flank) and role == "tank")
  if settled and role ~= "tank" and specials(obs, foes) then return true end
  if settled and place(obs, lone, orders) then spent.place = spent.place + 1 return true end
  -- The warlocks draw more than any tank of his: after two minutes, with a
  -- quarter of him left, he went from one to the next (01:47). A minute and a
  -- half they strike him, then the whelps, and him again at the very end.
  -- (At 05:50 it came at two minutes again: so from a minute on they
  -- strike him by turns of forty, half of them at a time: in turns of ten their
  -- curses burned on through the pause, 263 a second as before, 06:08.) And none
  -- while he is loose from his tanks.
  local at_it = lone and spent and obs.tick - (spent.from or obs.tick) or 0
  -- (Nor where he stays at his tank whatever they draw, `keeps`: all five had their turn at once, from 80 to 118 seconds, and
  -- wanded through the fifteen in which Shadow Bolt struck Chromaggus for 2,500; 2 Jan 2027, 03:18:45.)
  local eased = lone and stop.before and not stop.keeps and obs.class == 9 and at_it > 80 and
    (at_it > 240 and (math.floor(at_it / 160) + place_in(data.members, me)) % 2 == 0 or lone.target and lone.target ~= "" and not tanks[lone.target]) and
    lone.health > lone.max_health * 0.1
  -- And the rogues: a hundred a second into him each, and every Blast Wave of
  -- his took 2,900 from each of them, which the healers had not got (02:34).
  local burner = obs.class == 8 or eased or obs.class == 4 and stop and stop.before
  -- Small ones about while he is fetched and settled: those are for all but his
  -- tank. Idle, the raid was bitten down before he came (22:12).
  if lone and not mine_to_hold and stop.before and role ~= "healer" and
     (burner or orders.phase == "pull" or memory.place and memory.place.guid == lone.guid and obs.tick - memory.place.since < SETTLE) then
    local near_by = {}
    for _, u in ipairs(foes) do if small_one(u.entry) and u.distance < (burner and 30 or 25) and field.gap(u, lone) > 12 then near_by[#near_by + 1] = u end end
    if #near_by > 0 then
      if role == "tank" then return hold(obs, near_by, orders.holds or {}, tanks) end
      table.sort(near_by, function(a, b) return a.distance < b.distance end)
      if memory.going then stand(obs) end
      if not crowd(obs, near_by, tanks) then combat.fight(obs, near_by[1]) end
      return true
    end
    if eased then      -- nothing else about: the wand, which draws next to nothing
      if not near(obs, post(obs, orders), 12) then go(obs, post(obs, orders)) return true end
      if not obs.casting_spell and obs.tick % 8 == 0 then camp.press(obs, "Shoot", lone.guid) end
      return true
    end
  end
  -- The other tanks as well: he is not to be won from the one who fetches him.
  if role == "tank" and lone and not mine_to_hold and staged(orders) and not (stop.waves and orders.phase == "fight") and
     (orders.phase == "pull" or memory.place and memory.place.guid == lone.guid and obs.tick - memory.place.since < SETTLE) then
    local p = post(obs, orders)
    -- Met and held: over to the far flank already, hands still off him.
    local a = orders.anchor
    if stop.flank and orders.phase == "fight" and (lone.x - a.x) ^ 2 + (lone.y - a.y) ^ 2 < 12 ^ 2 and tanks[lone.target] then p = flank_of(stop) end
    if not near(obs, p, stop.flank and p == flank_of(stop) and 3 or 7) then go(obs, p) else stand(obs) end
    return true
  end
  if role == "tank" and orders.phase == "pull" then      -- not yet come: waited for, not met on their way
    local theirs = false
    for _, u in ipairs(foes) do theirs = theirs or data.shot_at[u.entry or 0] and not data.stamps[u.entry] end
    for _, u in ipairs(foes) do
      if is_boss(u.entry) or u.target == obs.guid or u.x and orders.anchor.x and (u.x - orders.anchor.x) ^ 2 + (u.y - orders.anchor.y) ^ 2 <= RANGED_BACK ^ 2 then theirs = false end
    end
    if theirs then
      local p = post(obs, orders)
      if not near(obs, p, 6) then go(obs, p) elseif obs.moving then stand(obs) end
      return true
    end
  end
  if role == "tank" then return hold(obs, foes, orders.holds, tanks) end
  if specials(obs, foes) then return true end
  local mine                                   -- on us: bring it to a tank, not away from one
  for _, u in ipairs(foes) do if u.target == obs.guid then mine = u end end
  if role == "healer" then
    -- Healing draws him as well: four seconds in, with his tank's first blow
    -- missed, he went for a healer and stood among us (17:52). Seven seconds
    -- without, unless his tank is down to half.
    local first = lone and stop.from and staged(orders) and (orders.phase == "pull" or memory.place and obs.tick - (memory.place.first or 0) < 28)
    if first then
      local t = find(allies.list(obs, 60), lone.target)
      if not t or (t.health or 0) > (t.max_health or 1) * 0.5 then
        local p = post(obs, orders)
        if not near(obs, p, 6) then go(obs, p) end
        return true
      end
    end
    if lone and stop.before and ward(obs, lone, tanks) then return true end
    if mend(obs, orders) then return true end
    if orders.phase == "pull" then local p = post(obs, orders) if not near(obs, p, 6) then go(obs, p) end end
    return true
  end
  if dispel.cures[obs.class] and dispel.run(obs, place_in(data.members, me)) then return true end
  if orders.phase == "fight" and crowd(obs, foes, tanks) then return true end
  local guarded = false
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    guarded = guarded or data.guarded[u.entry] or include("raid/throne").stay(s) or s and s.before      -- whelps about him never cease: the blades go in all the same
  end
  if #foes >= MANY and not guarded and (obs.class == 1 or obs.class == 4) and not (mine and mine.distance < 8) then
    local p = combat.spot(obs, orders.behind, 7)
    if not near(obs, p, 7) then go(obs, p) else stand(obs) end
    return true
  end
  if orders.phase == "fight" and not mine then foes = memory.come(foes, orders.anchor) end
  local target = find(foes, orders.target)
  -- A careful boss in the fight heads the kill order of everyone who deals damage, but for three
  -- mages who keep his small ones down: he lost 24% in 230 seconds to forty of us (24 Dec 19:41).
  if role == "damage" and orders.phase == "fight" then
    local u = careful_up(foes)
    if u and not small_keeper(obs) then target = u end
  end
  -- One that bursts or rages at the end and calls others meanwhile (`dying`: a Guardian) is not
  -- brought under a quarter while any of those he called lives: they first.
  if role == "damage" and target and data.dying[target.entry] and target.health < (target.max_health or 0) * 0.25 then
    for _, u in ipairs(foes) do
      if not u.dead and not data.dying[u.entry] and not is_boss(u.entry) and (u.distance or 99) < 45 then target = u break end
    end
  end
  -- Somebody is attacked where the leader does not see it, or its target is
  -- out of our sight: help with what is here rather than stand by.
  local alone = orders.phase ~= "pull" and orders.phase ~= "fight"
  if not target and orders.phase ~= "pull" then
    for _, u in ipairs(foes) do
      if (alone or tanks[u.target]) and (not target or u.distance < target.distance) then target = u end
    end
    if target and alone then
      if memory.going then stand(obs) end
      combat.fight(obs, target)
      return true
    end
  end
  local held = target and (tanks[target.target] or data.idle[target.entry])
  -- The tank has it first: no blow until it looks at a tank and is a little hurt.
  local early = not (target and data.idle[target.entry]) and settled and obs.tick - memory.place.since < settle(obs, lone)   -- five seconds for his tank
  if early and not (mine and mine.distance < 8) or not target or orders.phase == "pull" or not lone and not held and target.health > target.max_health * 0.9 then
    if mine and mine.distance < 8 and mine.health < mine.max_health * 0.2 then combat.fight(obs, mine) return true end
    local p = post(obs, orders)
    if not near(obs, p, 7) then go(obs, p) else stand(obs) end
    return true
  end
  -- He gives up, he is not killed: no blow at him, his own come first.
  local s = is_boss(target.entry)
  -- A boss whose holder must stay his holder (`careful`): nobody but him above 90% of his threat
  -- within blade's reach, 110% farther off. Who is above it stops until he is not. The list is
  -- the server's (wb.threat); with none, or one older than three seconds, nothing is held back.
  if s and s.careful and wb.threat then
    local list = wb.threat(target.guid)
    local held_by, mine = nil, nil
    if list and list.holder and (list.age or 0) < 3 then
      for _, e in ipairs(list) do
        if e.guid == list.holder then held_by = e.threat end
        if e.guid == obs.guid then mine = e.threat end
      end
    end
    local limit = target.distance < 8 and 0.9 or 1.1
    -- No taunt takes him and his Knock Away halves his holder's threat: then he goes to whoever is
    -- highest. That must be a tank, so the measure is the next tank's threat, and half the holder's
    -- where no tank stands that high (55 seconds among the damage dealers, 24 Dec 20:12).
    if held_by then
      local next_tank, third = 0, 0
      local guids = {}
      for name, guid in pairs(grouped()) do if data.role[name] == "tank" then guids[guid] = true end end
      for _, e in ipairs(list) do if guids[e.guid] and e.guid ~= list.holder then
        if e.threat > next_tank then next_tank, third = e.threat, next_tank elseif e.threat > third then third = e.threat end
      end end
      -- The holder dead and the next one thrown off as well: he goes to the third, or to half the
      -- second. Three warlocks at three quarters of a dead holder's were dead in twenty seconds (25 Dec 17:47).
      local second = next_tank
      if next_tank > 0 then next_tank = math.max(third, next_tank / 2) end
      -- Not for one who has no such blow (`keeps`): stopped at 45% of his holder's threat some ninety times in four
      -- tries at Chromaggus, who stayed at his tank in all of them until that tank was dead.
      if not s.keeps then limit = 0.9 * math.min(1, math.max(next_tank / math.max(held_by, 1), 0.5)) end
      -- One no taunt turns goes to whoever is next when his tank dies: that has to be a tank. Four warlocks at 94 to 99% of
      -- a dead tank's threat died one after the other, and the fight with them (Nefarian, 31 Dec 10:56:25).
      -- (`under_second`: the same for Broodlord, whose Knock Away halves it besides. At 46 and 47% of his holder's, under the
      -- half allowed above, four warlocks stood over every other tank: he went from one to the next, and lost us the fight at
      -- 60%, 1 Jan 2027 21:53:59 to 21:54:33.)
      if (s.untaunted or s.under_second) and second > 0 then limit = math.min(limit, 0.9 * second / math.max(held_by, 1)) end
      -- At one who is no tank (Taunt missed him twice of twice, 24 Dec 20:48): nobody adds to it,
      -- so that a tank passes the one he is at. He went to a mage 23 seconds after the fetch.
      if not guids[list.holder] and list.holder ~= obs.guid then limit = 0 mine = mine or 1 end
      -- And nobody in the first fifteen seconds he is on his list: the tanks alone, so that the
      -- first halving halves a real lead.
      local c = memory.careful_at
      -- Counted once for each of him, and never once he is under 97%: who came late or went to a
      -- whelp and back stood fifteen seconds again, 23 times in one fight (24 Dec 21:06).
      if not c or c.guid ~= target.guid or obs.tick < c.tick then c = { guid = target.guid, tick = obs.tick } memory.careful_at = c end
      if not s.keeps and obs.tick - c.tick < 60 and target.health >= (target.max_health or 0) * 0.97 and list.holder ~= obs.guid then limit = 0 mine = mine or 1 end
    end
    -- Room for what is in the air and for a list a second old: five hunters put 4,000 to 5,300 each
    -- into him in eight seconds, his tank had 4,400, and with the first Knock Away one of them
    -- stood at 124% (25 Dec 18:32:35).
    local air = held_by and not s.untaunted and math.min(1500, held_by * 0.15) or 0
    if held_by and mine and list.holder ~= obs.guid and held_by > 0 and mine > math.max(held_by * limit - air, 0) then
      if not memory.over_threat then
        memory.over_threat = obs.tick
        say(obs, string.format("my threat on %s is %.0f%% of his holder's, over %.0f%%: I stop", target.name or "him", mine / held_by * 100, limit * 100))
      end
      -- Meanwhile his small ones, within reach from here.
      local one
      for _, u in ipairs(foes) do if not u.dead and small_one(u.entry) and (u.distance or 99) < (MELEE[obs.class] and 8 or 30) and (not one or u.distance < one.distance) then one = u end end
      if one then
        if (obs.casting_spell or 0) ~= 0 and obs.attack_target == target.guid then wb.cancel(obs.casting_spell) end
        if memory.going then stand(obs) end
        combat.fight(obs, one)
        return true
      end
      if (obs.casting_spell or 0) ~= 0 then wb.cancel(obs.casting_spell) end
      if obs.attacking then wb.stop_attack() end
      stand(obs)
      return true
    elseif memory.over_threat then
      say(obs, string.format("under it again after %.0f s", (obs.tick - memory.over_threat) / 4))
      memory.over_threat = nil
    end
  end
  if s and obs.class == 9 and orders.phase == "fight" and include("raid/school").curse(obs, target, { known = camp.known, press = camp.press }) then return true end
  if s and s.weak and orders.phase == "fight" and
     include("raid/school").run(obs, target, s, { known = camp.known, press = camp.press, say = function(text) say(obs, text) end,
       ready = function(name) local id = camp.known(name) return id and (wb.cooldown(id) or 0) <= 0 end }) then return true end
  if s and s.yields then
    if obs.attacking then wb.stop_attack() end
    stand(obs)
    return true
  end
  -- What it wears turns our spells or our blows back on us: stop until it is off.
  if data.guarded[target.entry] then
    local magic = not (obs.class == 1 or obs.class == 4 or obs.class == 3)
    for _, a in ipairs(wb.auras(target.guid) or {}) do
      local f = wb.spell(a.spell)
      local kind = f and data.shields[f.name or ""]
      if kind == "magic" and magic or kind == "blades" and not magic then
        if magic and (obs.casting_spell or 0) ~= 0 then wb.cancel(obs.casting_spell) end
        if obs.attacking then wb.stop_attack() end
        stand(obs)
        return true
      end
    end
  end
  -- He blinked and forgot his tank: no blow until one has him, six seconds at most.
  if lone and stop.wide then
    if held then memory.loose = nil else memory.loose = memory.loose or obs.tick end
    if memory.loose and obs.tick - memory.loose < 24 then stand(obs) return true end
  end
  -- It bursts as it dies: those with blades step back and spells finish it.
  if data.apart[target.entry] and (obs.class == 1 or obs.class == 4 or obs.class == 7 and not camp.known("Lightning Bolt")) and
     target.health < target.max_health * 0.12 then
    local p = combat.spot(obs, orders.behind, 7)
    if not near(obs, p, 7) then go(obs, p) else stand(obs) end
    return true
  end
  if s and s.rooted and (MELEE[obs.class] or role == "tank") and go_up(obs, target, s) then return true end
  if memory.going then stand(obs) end
  -- From the band he is in reach: the class files would walk in first.
  if lone and stop.wide and target.guid == lone.guid and memory.edge and target.distance > 20 and target.distance < memory.edge + 1.8 then target.distance = 21 end
  combat.fight(obs, target)
  return true
end

-- ------------------------------------------------------------- leading

-- Why the raid cannot move on, or nil. `big`: a boss is next.
local function unready(obs, big, fetches)   -- fetches: he goes back for the dead himself (go_back)
  local far, low, drink, down, dry, healers = {}, {}, {}, {}, {}, false
  -- Stopped for those behind, he waits until they are well up: one step brought
  -- them within reach, the next out of it, twice a second (24 Dec 09:22, 10:12).
  local reach = memory.far_wait and 30 or 45
  memory.far_wait = nil
  if obs.health < obs.max_health * 0.85 then low[#low + 1] = me end
  local with = grouped()
  local seen_far, stuck = {}, nil
  for _, h in ipairs(present(obs)) do
    if not with[h.name] then   -- sits out: nothing to wait for
    elseif h.map ~= obs.map and here.closed and h.ghost then      -- nobody gets in there on foot: not waited for, said once
      if type(memory.closed_out) ~= "table" then memory.closed_out = {} end
      if not memory.closed_out[h.name] then memory.closed_out[h.name] = true say(obs, "CLOSED OUT: " .. h.name .. " cannot walk in: we go on without") end
    elseif h.map ~= obs.map then far[#far + 1] = h.name
    elseif h.dead or h.ghost then   -- one out of the healers' reach is raised when we get there
      -- But no boss is begun while somebody lies dead anywhere here: two healers
      -- lay 140 yards behind and he was pulling Hakkar (24 Dec 11:44).
      if big and not fetches or (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 < 40 ^ 2 then down[#down + 1] = h.name end
    elseif (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 > reach ^ 2 then
      -- One we have waited a whole minute for and who stands where it stood is shut in there:
      -- not waited for again at every stop (Garbel, 24 Dec 16:18). It says so itself, each minute.
      local l = memory.left_far and memory.left_far[h.name]
      if l and (l.x - h.x) ^ 2 + (l.y - h.y) ^ 2 < 9 then stuck = (stuck or 0) + 1 else far[#far + 1], seen_far[h.name] = h.name, h end
    elseif h.hp < 80 then low[#low + 1] = h.name
    elseif h.mana < (data.role[h.name] == "healer" and (big and 90 or 75) or big and 80 or 40) then
      drink[#drink + 1], healers = h.name, healers or data.role[h.name] == "healer"
    elseif (h.water or 99) < DRINKS then dry[#dry + 1] = h.name end
  end
  -- The guest is a person: never waited for.
  -- Counted from when we stopped at this place, not from the phase: one step on,
  -- and the same body was waited for all over again (21:50).
  local w = memory.wait_at
  if not w or obs.tick < w.tick or (w.x - obs.x) ^ 2 + (w.y - obs.y) ^ 2 > 15 ^ 2 then w = { tick = obs.tick, x = obs.x, y = obs.y } memory.wait_at = w end
  local waited = (obs.tick - w.tick) / 4
  -- Each kind is waited for only so long: the dead longest, the far least.
  -- Still held in a fight by something out of sight, nobody can raise or drink:
  -- four minutes stood beside one body (21:44). Ten seconds, then on.
  if obs.in_combat and waited >= 10 then return end
  -- (It may be the healers alone who are held, and he not: one or two dead are worth a minute and a half: thirty seconds were one cast, 24 Dec 13:19.)
  -- Nobody alive who can raise, and no fight: the dead are told to release, once, and are waited
  -- for where we stand (they walk up from the way in: seven minutes, not three). A half stood six
  -- minutes beside its four healers, its shaman and its paladin, all dead (25 Dec 05:10).
  -- Where the way in is closed to a ghost (here.bridge) they must be set down at the door by hand:
  -- said, and the living wait for as long as that takes, the ghosts out of our sight too. The
  -- leader would have led twenty-four without one healer to the next boss when his four minutes
  -- were over (Molten Core, 25 Dec 21:55).
  if (#down > 0 or here.bridge and #far > 0) and not obs.in_combat and waited >= 20 and rawget(wb, "roster") then
    local r = wb.roster()
    local can, known, lost = false, false, {}
    for _, m in ipairs(r and r.members or {}) do
      if m.class then
        known = true
        if (m.class == 2 or m.class == 5 or m.class == 7 or m.class == 11) and m.online ~= false then
          local h = memory.heard[string.lower(m.name or "")]
          if m.dead or m.health == 0 or h and (h.dead or h.ghost) then lost[#lost + 1] = m.name or "?" else can = true end
        end
      end
    end
    if obs.class == 2 or obs.class == 5 or obs.class == 7 or obs.class == 11 then can = true end
    if known and not can and (not memory.released or obs.tick < memory.released or obs.tick - memory.released > 1200) then
      memory.released = obs.tick
      say(obs, string.format("RELEASE: nobody alive can raise, %d dead: told to release, waited for here%s", #down, here.bridge and "; no ghost gets in by itself: to be set down at the door" or ""))
      -- Each by name: the phase alone was set over by "ready" in the same tick, and sixteen lay
      -- there who had never heard it (25 Dec 21:52).
      for _, name in ipairs(down) do wb.tell(name, "rx") end
      return "dead", down
    end
    if known and not can and here.bridge then return "dead", lost end
  end
  if #down > 0 and waited < ((big and not fetches or memory.dead_behind or #down > 2) and 240 or 90) then return "dead", down end
  if #low > 0 and waited < 60 then return "hurt", low end
  if #drink > 0 and waited < (not healers and 30 or big and 150 or 90) then return "mana", drink end   -- damage alone: half a minute
  -- Before trash twenty seconds in three minutes, however far we walked: counted anew every
  -- fifteen yards, one healer's water cost two minutes (24 Dec 15:41).
  if #dry > 0 then
    local d = memory.dry_wait
    if not d or obs.tick < d.tick or obs.tick - d.tick > 720 then d = { tick = obs.tick } memory.dry_wait = d end
    if big and waited < 60 or not big and obs.tick - d.tick < 80 then return "water", dry end
  end
  if #far > 0 and waited < 60 then memory.far_wait = true return "far", far end
  -- One who lives and walks up is waited for three minutes, not one: a pull went at nineteen
  -- with a mage 190 yards off and coming, and nine died in it (25 Dec 05:02). Walking: it stands
  -- nearer to us now than ten seconds ago.
  local long = memory.released and obs.tick >= memory.released and obs.tick - memory.released < 1920
  if #far > 0 and waited < (long and 420 or 180) then
    local c = memory.coming
    if not c or obs.tick < c.tick then c = { tick = obs.tick, at = {}, walks = {} } memory.coming = c end
    if obs.tick - c.tick >= 40 or not next(c.at) then
      local walks = {}
      for name, h in pairs(seen_far) do
        local d = math.sqrt((h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2)
        if c.at[name] and d < c.at[name] - 5 then walks[#walks + 1] = name end
        c.at[name] = d
      end
      c.tick, c.walks = obs.tick, next(c.at) and walks or {}
    end
    if #c.walks > 0 or waited < 72 or long then memory.far_wait = true return "far", far end
  end
  if #far > 0 and memory.coming and #(memory.coming.walks or {}) > 0 then
    say(obs, string.format("going on without %s: three minutes waited, still walking up", table.concat(memory.coming.walks, " ")))
  end
  memory.coming = nil
  if #far > 0 then
    memory.left_far = memory.left_far or {}
    for name, h in pairs(seen_far) do
      if not memory.left_far[name] then say(obs, string.format("%s is left at %.0f %.0f %.0f: a minute waited, it does not come", name, h.x, h.y, h.z or 0)) end
      memory.left_far[name] = { x = h.x, y = h.y }
    end
  end
end

local function tally(obs)
  memory.fought = memory.fought or {}
  memory.run.down = memory.run.down or {}
  -- When each fell, and when it stands again: the trash here comes back.
  memory.fell = memory.fell or {}
  -- What is in sight is the twenty-four nearest. In a crowd a dead boss is not among them: Broodlord,
  -- thirteen yards off, was fetched again as if he lived, the healers at 38% (27 Dec 03:29:45). His
  -- body is looked for in the longer list, once a second, at a boss who is not yet known dead.
  local all, stop = obs.units, here.stops[memory.stop or 0]
  if obs.tick % 4 == 0 and stop and stop.boss > 0 and not memory.run.down[stop.boss] and rawget(wb, "foes") then
    local shown = {}
    for _, u in ipairs(obs.units) do shown[u.guid] = true end
    for _, u in ipairs(wb.foes(60) or {}) do
      if u.entry == stop.boss and u.dead and not shown[u.guid] then
        if all == obs.units then all = { unpack(obs.units) } end
        u.name = u.name or stop.name
        all[#all + 1] = u
      end
    end
  end
  for _, u in ipairs(all) do
    local f = memory.fell[u.guid]
    if f and not u.dead and u.hostile then
      memory.fell[u.guid] = nil
      if obs.time - f > 60 then say(obs, string.format("back: %s at %.0f %.0f, %.0f s after it fell", u.name or u.entry, u.x, u.y, obs.time - f)) end
    end
    -- A boss found dead whom this leader did not see die: Moam fell to the eleven who lived after
    -- the run was called lost at his 1%, the leader dead, and no line said so (25 Dec 07:45). His
    -- body is his death: written when it is seen, once.
    local body = u.dead and not memory.fought[u.guid] and is_boss(u.entry)
    if body and not memory.run.down[u.entry] then
      memory.run.down[u.entry] = true
      count("bosses")
      wb.log(string.format("FOUND DEAD %s at %.0f %.0f: not seen to die by me", body.name, u.x or 0, u.y or 0))
      say(obs, "boss down " .. body.name)
    end
    if u.dead and memory.fought[u.guid] then
      memory.fought[u.guid] = nil
      if not is_boss(u.entry) then
        memory.fell[u.guid] = obs.time
        say(obs, string.format("fell: %s at %.0f %.0f", u.name or u.entry, u.x, u.y))
      end
      -- Once each: a Core Hound may stand up and die again.
      memory.run.killed = memory.run.killed or {}
      if not memory.run.killed[u.guid] then
        memory.run.killed[u.guid] = true
        count("kills")
        say(obs, "killed " .. (u.name or "something"))   -- read by the stream's footer
        -- One who gives up when his own are dead (Majordomo).
        for _, stop in ipairs(here.stops) do
          if stop.yields and stop.yields[u.entry] and not memory.run.down[stop.boss] then
            memory.run.yielded = (memory.run.yielded or 0) + 1
            if memory.run.yielded >= stop.eight then
              memory.run.down[stop.boss] = true
              count("bosses")
              say(obs, "boss down " .. stop.name)
            end
          end
        end
      end
      local s = is_boss(u.entry)
      if s and not memory.run.down[u.entry] then
        memory.run.down[u.entry] = true
        count("bosses")
        say(obs, "boss down " .. s.name)
      end
    end
  end
end

local function finish(obs, text)
  local r = memory.run
  local waits = {}
  for k, s in pairs(r.waits or {}) do waits[#waits + 1] = string.format("%s=%.0f", k, s / 4) end
  table.sort(waits)
  memory.unbuffed = nil      -- the word "unbuffed" is for the run it was said in: it lasted through three (25 Dec 03:27 on)
  say(obs, string.format("run %d end %s: %s seconds=%.0f pulls=%d kills=%d bosses=%d deaths=%d wipes=%d gap=%.1f fight=%.0f most=%d waits: %s", r.n, here.name, text,
    obs.time - (r.at or obs.time), r.pulls or 0, r.kills or 0, r.bosses or 0, r.deaths or 0, r.wipes or 0,
    (r.gaps or 0) / math.max(r.pulls or 0, 1), r.fighting or 0, r.most or 0, table.concat(waits, " ")))
end

local function skip(unit)
  if data.never[unit.entry] then return true end
  local s = is_boss(unit.entry)                          -- his eggs first: he is not pulled
  if s and s.orb and not (memory.orb and memory.orb.over) then return true end
  if data.leave[unit.entry] then return true end          -- they come with their master, and do not die before him
  local shun = memory.shun and memory.shun[unit.entry]
  if shun and (memory.now_tick or 0) < shun and (memory.now_tick or 0) > shun - 2400 then return true end
  return memory.skip and memory.skip[unit.guid] and memory.skip[unit.guid] > (memory.now_tick or 0) or false
end

-- Where a boss alone is and at whom, every two seconds: to read a fight afterwards.
local function trace(obs, foes)
  local boss
  for _, u in ipairs(foes) do if is_boss(u.entry) then boss = u end end   -- his guards still up or not
  if not boss or obs.tick % 8 ~= 0 then return end
  local at, t = "nobody", where(obs, boss.target)
  for name, guid in pairs(grouped()) do if guid == boss.target then at = name end end
  if boss.target == obs.guid then at = me end
  local h = memory.holds and memory.holds[boss.guid]
  local s, seen = is_boss(boss.entry), memory.boss_seen
  if not seen or seen.guid ~= boss.guid or obs.tick < seen.tick or obs.tick - seen.last > 80 then
    seen = { guid = boss.guid, tick = obs.tick } memory.boss_seen = seen
    -- He came by himself before we were in place (into a whelp fight, 24 Dec 19:37): that is a
    -- pull. To his place with him, and the lines a pull writes.
    if me == data.leader and s and s.before and s.stand and memory.pulled_boss ~= "him" and memory.pulled_boss ~= boss.guid then
      memory.anchor, memory.behind, memory.pulled_boss = s.stand, s.wait, boss.guid
      say(obs, string.format("pulling %s: he came to us before we were in place, to his place with him", s.name))
      for _, l in ipairs((include("raid/buffs").tanks(obs, function(n) return data.role[n] == "tank" end))) do wb.log(string.format("TANK %s %s", s.name, l)) end
    end
  end
  seen.last = obs.tick
  if me == data.leader and not seen.told and obs.tick - seen.tick >= 120 then
    seen.told = true
    local on, all = 0, 0
    -- From his own list: whoever of our damage dealers has threat on him has struck him.
    local has = {}
    for _, e in ipairs(wb.threat and wb.threat(boss.guid) or {}) do if (e.threat or 0) > 0 then has[e.guid] = true end end
    for name, guid in pairs(grouped()) do
      if data.role[name] == "damage" then
        all = all + 1
        if has[guid] then on = on + 1 end
      end
    end
    say(obs, string.format("on %s: %d of %d damage dealers", boss.name or "him", on, all))
  end
  wb.log(string.format("BOSS %.1f hp=%.0f%% at %.0f %.0f on %s %.0f %.0f holder=%s pile=%d", obs.time, boss.health / math.max(boss.max_health, 1) * 100, boss.x, boss.y,
    at, t and t.x or 0, t and t.y or 0, h or "none", (pile(boss.target))) ..
    ((boss.max_power or 0) > 0 and boss.power_type == 0 and string.format(" mana=%.0f%%", (boss.power or 0) / boss.max_power * 100) or ""))
end

-- At the door of one whose small ones never cease there is no quiet to wait
-- for, and he may be hidden among them: with the raid whole he is taken from
-- where we know him to be (nineteen minutes at his door, 23:49 to 00:09).
-- Another boss walks past him (data.lua, `passer`): Firemaw came by in the
-- fifty-fifth second of the best start we had, and eight died in four (04:49).
-- So he is let come and go, and ours is taken as he walks off. Five minutes.
local function passing(obs, s)
  if not s.passer or s.passer == s.boss or not wb.foes then return false end      -- his own passer: waited for in our places (staging)
  local w = memory.pass_wait
  if not w or obs.tick < w.at or obs.tick - w.last > 400 then
    w = { at = obs.tick } memory.pass_wait = w
    say(obs, "waiting for the one who walks past " .. s.name)
  end
  w.last = obs.tick
  if obs.tick - w.at > 1200 then return false end
  local p = memory.passer
  return not (p and p.away and obs.tick >= p.tick and obs.tick - p.tick < 60 and (p.d > 45 or obs.tick - p.tick > 8))
end
local function watch_passer(obs)
  if me ~= data.leader or obs.map ~= here.map or not wb.foes then return end
  -- Measured from the place of the one who is next, and of no other: two stops have him for a passer.
  for i, s in ipairs(here.stops) do
    if s.passer and i >= (memory.stop or 1) and near(obs, s, 90) then
      for _, u in ipairs(wb.foes(150) or {}) do
        if u.entry == s.passer and not u.dead then
          local d = math.sqrt((u.x - s.stand.x) ^ 2 + (u.y - s.stand.y) ^ 2)
          local p = memory.passer
          if not p or obs.tick < p.tick or obs.tick - p.tick > 40 then p = { d = d } memory.passer = p end
          p.tick = obs.tick
          if math.abs(d - p.d) > 2 then p.away, p.d = d > p.d, d end
          if obs.tick % 12 == 0 then say(obs, string.format("PASSER at %.0f %.0f %.0f, %.0f yards%s", u.x, u.y, u.z or 0, d, p.away and ", going" or "")) end
        end
      end
      return
    end
  end
end
local function whole(obs)
  local dead, hurt, mana, healers = 0, 0, 0, 0
  for _, h in ipairs(present(obs, obs.map)) do
    if h.dead or h.ghost then dead = dead + 1
    else
      if (h.hp or 100) < 70 then hurt = hurt + 1 end
      if data.role[h.name] == "healer" then healers, mana = healers + 1, mana + (h.mana or 0) end
    end
  end
  return not (dead > 2 or hurt > 5 or healers < 6 or mana / healers < 80), dead, hurt, mana / math.max(healers, 1)
end
local function take_him(obs, s)
  if not s or not s.before or not memory.begun or not memory.at_him or obs.tick - memory.at_him < 60 or not near(obs, s, 80) then return false end
  if memory.phase == "pull" or memory.run and memory.run.down and memory.run.down[s.boss] then return false end
  if memory.no_take and obs.tick >= memory.no_take and obs.tick - memory.no_take < 80 then return false end
  -- No wait for health or mana here: in a hall whose small ones never cease the rest never
  -- finishes and the packs come back (fifteen minutes stood, forty dead, 24 Dec 19:13). Only the
  -- dead count: more than two lying, and we are too few for him.
  local _, dead, hurt, mana = whole(obs)
  local alive = 1
  for _, h in ipairs(present(obs, obs.map)) do if not (h.dead or h.ghost) then alive = alive + 1 end end
  if alive < 30 then
    if not memory.too_few or obs.tick < memory.too_few or obs.tick - memory.too_few > 240 then
      memory.too_few = obs.tick
      say(obs, string.format("%d alive at %s's door: under thirty, he is not pulled", alive, s.name))
    end
    return false
  end
  -- But a careful one is a long fight: begun at 61% of the healers' mana the tanks fell from its fourth
  -- minute on (25 Dec 19:05). Three minutes at most from our coming to his door, and they drink.
  if s.careful and mana < 85 and obs.tick - memory.at_him < 720 then
    if not memory.mana_said or obs.tick < memory.mana_said or obs.tick - memory.mana_said > 120 then
      memory.mana_said = obs.tick
      say(obs, string.format("at %s's door: healers' mana %.0f%%, they drink first", s.name, mana))
    end
    if obs.in_combat then return false end      -- a whelp at us: it is seen to as ever, and he waits
    if memory.phase ~= "ready" then set_phase(obs, "ready") end
    stand(obs)
    if not camp.consume(obs, true) then combat.upkeep(obs) end
    return true
  end
  if passing(obs, s) then return false end
  -- Every tank's line, and no pull while one lacks Fortitude, Kings or the Mark (five minutes at
  -- most): the first pull with that rule went by this way and logged none (24 Dec 18:41).
  local lines, short = buffs.tanks(obs, function(n) return data.role[n] == "tank" end)
  local w = memory.tank_wait
  if not w or w.boss ~= s.boss or obs.tick < w.tick then w = { boss = s.boss, tick = obs.tick, told = -1000 } memory.tank_wait = w end
  -- Nor a wait for a tank's buffs at this door: they are seen to before the hall; here the lines only.
  for _, l in ipairs(lines) do wb.log(string.format("TANK %s %s", s.name, l)) end
  memory.tank_wait = nil
  if memory.hall_at and obs.tick >= memory.hall_at then say(obs, string.format("from the hall's first yard to this pull: %.0f s", (obs.tick - memory.hall_at) / 4)) end
  memory.hall_at = nil
  say(obs, string.format("pulling %s from his door: %d dead, %d hurt, healers' mana %.0f%%", s.name, dead, hurt, mana))
  memory.anchor, memory.behind, memory.home_to = s.stand, s.wait, nil
  memory.pulling, memory.pulled_boss, memory.pull_seen, memory.staging, memory.no_take = "him", "him", obs.tick, obs.tick, obs.tick
  set_phase(obs, "pull")
  return true
end

-- He who woke one who is led a long way raises his wall: at arm's length at once, else when he is
-- close behind and our place near (each blow is six thousand, 15,528 when it is critical).
local function wall_up(obs, u, s)
  if not s.stand or not ((u.distance or 99) < 12 or (u.distance or 99) < 22 and near(obs, s.stand, 60)) then return end
  for _, name in ipairs({ "Shield Wall", "Divine Protection", "Barkskin" }) do
    if camp.known(name) and (memory.wall_at or -4000) + 400 < obs.tick and camp.press(obs, name) then
      memory.wall_at = obs.tick
      say(obs, string.format("%s: he is %.0f yards behind me", name, u.distance or 0))
      return
    end
  end
end
local function lead_fight(obs, foes)
  -- Awake he is a foe, and this is where we come, not to the rule of the pull: the wall stood only
  -- there, and three leaders died within four seconds of waking him without it (25 Dec 15:11, 15:30, 15:33).
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    if s and s.escort and role == "tank" and u.target == obs.guid and (u.health or 0) >= (u.max_health or 1) * 0.995 then wall_up(obs, u, s) end
  end
  trace(obs, foes)
  -- Where each of a kind that must be fought alone (data.alone) stood when the fight began, and
  -- where it is when it comes into the fight: twice a second Guardian came into a fight and
  -- nothing in the log said from where (25 Dec 04:29, 05:19).
  if rawget(wb, "foes") and memory.fighting then
    local w = memory.kin
    if not w or w.fight ~= memory.fighting then
      w = { fight = memory.fighting, at = {}, said = {} }
      memory.kin = w
      local list = {}
      for _, u in ipairs(wb.foes(200) or {}) do
        if data.alone[u.entry or 0] and not u.dead and u.x then
          w.at[u.guid] = { x = u.x, y = u.y, fought = u.in_combat or false }
          list[#list + 1] = string.format("%.0f %.0f %s", u.x, u.y, u.in_combat and "in the fight" or "asleep")
        end
      end
      wb.log(string.format("KIN at the fight's beginning, I at %.0f %.0f: %s", obs.x, obs.y, #list > 0 and table.concat(list, "; ") or "none in sight"))
    elseif obs.tick % 4 == 0 then
      for _, u in ipairs(wb.foes(200) or {}) do
        if data.alone[u.entry or 0] and not u.dead and u.x and u.in_combat and not w.said[u.guid] and u.guid ~= memory.pulling and u.guid ~= memory.target then
          local was = w.at[u.guid]
          if not was or not was.fought then
            w.said[u.guid] = true
            wb.log(string.format("KIN CAME %s into the fight after %.0f s: now at %.0f %.0f, %s, I at %.0f %.0f", u.name or "one", obs.time - memory.fighting, u.x, u.y,
              was and string.format("stood at %.0f %.0f at its beginning", was.x, was.y) or "not in sight at its beginning", obs.x, obs.y))
          end
        end
      end
    end
  end
  local r = memory.run
  memory.fought = memory.fought or {}
  for _, u in ipairs(foes) do
    if memory.fighting and not memory.fought[u.guid] and obs.time - memory.fighting > 10 then
      count("late_joins")
      -- Whom it came for: to tell who brought a second Guardian into a fight (25 Dec 01:14).
      local whom = "nobody"
      for name, guid in pairs(grouped()) do if guid == u.target then whom = name end end
      say(obs, string.format("joined: %s after %.0f s, at %s, %.0f yards from me", u.name or tostring(u.entry), obs.time - memory.fighting, whom, u.distance or 0))
    end
    memory.fought[u.guid] = true
  end
  memory.staging = nil
  if not memory.fighting then
    memory.fighting = obs.time
    -- Set upon, not by a pull of ours, with our last place far behind: the fight is here, where the
    -- healers are. The leader walked 58 yards back to the last fight's place while a Guardian was
    -- among the healers, and three of four were dead before it (25 Dec 00:39).
    local upon = memory.phase ~= "pull" and foes[1] and (foes[1].distance or 99) < 40
    if upon and memory.anchor and not near(obs, memory.anchor, 30) then
      memory.anchor, memory.behind = nil, nil
      say(obs, "set upon far from our last place: fought here")
    end
    if not memory.anchor then
      memory.anchor = { x = obs.x, y = obs.y, z = obs.z }
      memory.behind = field.back(obs, RANGED_BACK) or memory.anchor
      -- Set upon on open ground: the fight is taken to our place off it all the same.
      for _, f in ipairs(ruins.open(here, obs)) do
        -- Only within 220 yards of it, as at a pull: from 308 yards the healers ran for it past
        -- another Guardian, who came at one of them 57 yards from the leader (25 Dec 02:25).
        if not upon and (obs.x - f.x) ^ 2 + (obs.y - f.y) ^ 2 < f.wide ^ 2 and (obs.x - f.anchor.x) ^ 2 + (obs.y - f.anchor.y) ^ 2 < (f.reach or 100) ^ 2 then
          -- The others behind it as at any pull: with all on the one spot seven died in his burst (21:57).
          memory.anchor, memory.behind = f.anchor, foes[1] and foes[1].x and ruins.beyond(foes[1], f.anchor, RANGED_BACK) or f.anchor
          say(obs, "set upon on open ground: fought at our place off it")
        elseif not upon and (obs.x - f.x) ^ 2 + (obs.y - f.y) ^ 2 < f.wide ^ 2 and (function()
          -- Only for one who must be fought alone: for a Swarmguard left over from the Guardian
          -- just killed, the leader went eighty yards back twice in two seconds, away from a
          -- raid at 42% of its health, and into the next two Guardians (25 Dec 09:24).
          for _, u in ipairs(foes) do if data.alone[u.entry or 0] then return true end end
          return false
        end)() then
          -- Farther in: eighty yards back along our own way, as a pull there is, not where we
          -- stand. Fought where it met us on the walk, a Guardian was joined by a second at 21
          -- seconds and a third at 66, 38 to 42 yards from the leader (25 Dec 04:28).
          -- But not towards one of that kind who sleeps: "back along our way" after walking to and
          -- fro for three who were far led sixty yards nearer a second Guardian, who stood 66 yards
          -- from the first and was in the fight at sixteen seconds (25 Dec 06:08). The first of
          -- eighty, a hundred and ten, a hundred and forty yards back, or where we stand, with
          -- none of them asleep within seventy yards; with no such place, where we stand.
          local asleep = {}
          for _, u in ipairs(rawget(wb, "foes") and wb.foes(200) or {}) do
            if data.alone[u.entry or 0] and not u.dead and u.x and not u.in_combat then asleep[#asleep + 1] = u end
          end
          local function clear(p)
            for _, u in ipairs(asleep) do if (u.x - p.x) ^ 2 + (u.y - p.y) ^ 2 < 70 ^ 2 then return false end end
            return true
          end
          local back, yards
          for _, y in ipairs({ 80, 110, 140 }) do
            local p = field.back(obs, y)
            if p and clear(p) then back, yards = p, y break end
          end
          if back then
            memory.anchor, memory.behind = back, field.back(obs, yards + RANGED_BACK) or back
            -- And he is led there, as one who was fetched is: named "eighty yards back", the fight
            -- stayed where the leader stood, 43 yards from the next sleeper, who was in it at
            -- eight seconds (25 Dec 08:40).
            set_phase(obs, "pull")
            memory.since = obs.tick
            say(obs, yards == 80 and "set upon on open ground far from our place: fought eighty yards back along our way" or string.format("set upon on open ground far from our place: fought %d yards back along our way", yards))
          else
            local here_ = { x = obs.x, y = obs.y, z = obs.z }
            memory.anchor, memory.behind = here_, here_
            say(obs, string.format("set upon on open ground far from our place: fought where we stand, %d of his kind asleep about our way back", #asleep))
          end
        end
      end
      -- Set upon where packs stand close: not here, back along our own way (raid/fallback.lua).
      if here.apart and upon and not is_boss(foes[1].entry) and not small_one(foes[1].entry) and not data.alone[foes[1].entry or 0] then
        local ours, near_ = {}, {}
        for _, u in ipairs(foes) do ours[u.guid] = true end
        for _, u in ipairs(rawget(wb, "foes") and wb.foes(120) or {}) do
          if u.x and not u.dead and not u.in_combat and not ours[u.guid] and math.abs((u.z or obs.z) - obs.z) < 25 and
             not is_boss(u.entry) and not data.never[u.entry] and not skip(u) then near_[#near_ + 1] = u end
        end
        local p, yards, n = include("raid/fallback").place(near_, function(y) return field.back(obs, y) end, obs.x, obs.y)
        if p then
          memory.anchor, memory.behind = p, field.back(obs, yards + RANGED_BACK) or p
          set_phase(obs, "pull")
          memory.since = obs.tick
          say(obs, string.format("set upon with %d more near: fought %d yards back", n, yards))
        end
      end
    end
    count("pulls")
    if r.last then count("gaps", obs.time - r.last) end
    memory.fight_deaths = r.deaths or 0
    memory.fight_kills, memory.fight_first = r.kills or 0, foes[1].entry
    say(obs, string.format("fight %d size=%d first=%s here=%d", r.pulls, #foes, foes[1].name or tostring(foes[1].entry), #present(obs, obs.map) + 1))
    if obs.class == 1 and is_boss(foes[1].entry) then wb.log(string.format("RAGE as the fight begins: %.0f", (obs.power or 0) / 10)) end
    if is_boss(foes[1].entry) or data.dying[foes[1].entry] then wb.log(string.format("FIGHT BEGINS on %s at %.0f yards: healers %s", foes[1].name or "it", foes[1].distance or 0, healers_at(obs))) end
  end
  memory.fight_most = math.max(memory.fight_most or 0, #foes)
  r.most = math.max(r.most or 0, #foes)
  assign(obs, foes)
  relieve(obs, foes)
  -- No taunt holds him: whichever tank he looks at has him, and is healed.
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    if s and (s.from or s.before) then
      for name, guid in pairs(grouped()) do
        if guid == u.target and data.role[name] == "tank" and memory.holds[u.guid] ~= name then
          say(obs, string.format("%s has %s now", name, s.name))
          memory.holds[u.guid], memory.changed = name, true
        end
      end
      if u.target == obs.guid then memory.holds[u.guid] = me end
    end
  end
  -- Awake before he was fetched: the same, won first where he is met.
  for _, u in ipairs(foes) do
    local s = is_boss(u.entry)
    if s and (s.before or s.comes and memory.pulled_boss ~= u.guid) and memory.led ~= (r.n or 0) then
      memory.led = r.n or 0
      memory.anchor, memory.behind = s.stand, s.wait
      set_phase(obs, "pull")
    end
  end
  -- Fetched to a place out of the others' sight: all the way there, however long it takes, and nobody is gone after
  -- who has not come into sight of it. The fifteen seconds below ran out 18 yards short of it, in sight of the
  -- stairs: their casters stayed at the top and we went up to them (27 Dec 22:01).
  local below = (memory.phase == "pull" or memory.phase == "fight") and ruins.hidden(here, obs, memory.anchor)
  if below then
    local come = ruins.come(obs, below, foes)
    if memory.phase == "pull" and not near(obs, below.anchor, 4) then return go(obs, below.anchor) end
    if #come == 0 then
      if memory.phase ~= "pull" then set_phase(obs, "pull") end
      if obs.tick % 80 == 0 then say(obs, string.format("%d fight us, none in sight of our place: they come to us", #foes)) end
      if not near(obs, below.anchor, 4) then return go(obs, below.anchor) end
      return stand(obs)
    end
    foes = come
  end
  local come = memory.phase == "fight" and memory.come(foes, memory.anchor) or foes
  local target = kill_order(#come > 0 and come or foes)
  if target and target.guid ~= memory.target then memory.target, memory.changed = target.guid, true end
  -- Through the small ones, walking.
  local on = memory.begun and marching(obs, foes)
  if on and (not memory.hall_at or obs.tick < memory.hall_at or obs.tick - memory.hall_at > 7200) then memory.hall_at = obs.tick end
  if on then
    memory.anchor, memory.behind = { x = obs.x, y = obs.y, z = obs.z }, { x = obs.x, y = obs.y, z = obs.z }
    if step_on(obs, on) then set_phase(obs, "fight") return end
  elseif memory.marching and (memory.on_the_way or memory.going) then
    -- One who counts is at us: the walk is over. Not called off, it took our
    -- tank on through the first Hatcher into the second, to his death (20:41).
    memory.on_the_way = nil
    stand(obs)
  end
  -- At his door, small ones about us: brought to where the raid waits, not gone after.
  local s = here.stops[memory.stop or 0]
  if memory.begun and memory.at_him and s and s.march and s.wait then
    local only = true
    for _, u in ipairs(foes) do only = only and small_one(u.entry) end
    if only and take_him(obs, s) then return end
    if only then
      memory.anchor, memory.behind = s.wait, s.wait
      if memory.home_to or not near(obs, s.wait, s.before and 36 or 12) then   -- one we go on to from there: no whelp calls us back (eight minutes at his door, 23:49)
        memory.home_to = not near(obs, s.wait, 4) or nil
        set_phase(obs, "fight")
        if memory.home_to then return go(obs, s.wait) end
        stand(obs)
      end
    elseif memory.home_to then
      -- A big one is at us: the walk there is over as well. Not called off, it
      -- took our tank 18 yards on with four Hatchers behind him (23:31).
      memory.home_to = nil
      memory.anchor, memory.behind = { x = obs.x, y = obs.y, z = obs.z }, field.back(obs, RANGED_BACK) or { x = obs.x, y = obs.y, z = obs.z }
      -- But he himself is brought to his place: on the way back with a whelp our leader met him,
      -- and he was fought where he stood, 31 yards short of the raid (25 Dec 19:48).
      for _, u in ipairs(foes) do
        local b = is_boss(u.entry)
        if b == s and b.careful and b.stand and near(obs, b.stand, 50) then
          memory.anchor, memory.behind = b.stand, b.wait
          if memory.phase ~= "pull" then set_phase(obs, "pull") end
        end
      end
      stand(obs)
    end
  end
  -- One who stays where he is: the tank goes up to him and the raid stands
  -- about that spot, spells and healing well back of it.
  local rooted
  for _, u in ipairs(foes) do local s = is_boss(u.entry) if s and s.rooted then rooted = u end end
  if rooted and memory.phase == "pull" then
    local s = is_boss(rooted.entry)
    if not near(obs, s.stand, 3) and obs.tick - memory.since < 100 then return go(obs, s.stand) end
    memory.anchor = { x = obs.x, y = obs.y, z = obs.z }
    memory.behind = s.wait
    set_phase(obs, "fight")
  end
  -- Held where we meet him, struck from the first step: nobody else has his eye.
  if memory.phase == "pull" then
    for _, u in ipairs(foes) do
      local s = is_boss(u.entry)
      if s and s.from then
        if u.distance <= 6 then
          memory.anchor = { x = obs.x, y = obs.y, z = obs.z }
          set_phase(obs, "fight")
        end
        if not tank.raid(obs, u) then combat.fight(obs, u) end
        return
      end
    end
  end
  -- No taunt takes him back: his anger is won before he is led anywhere. Woken
  -- and led off without a blow, he went for a hunter in four seconds (22:12).
  if memory.phase == "pull" and memory.anchor then
    for _, u in ipairs(foes) do
      local s = is_boss(u.entry)
      -- The same for one who must be fought alone, fetched by himself: woken with one blow and
      -- led eighty yards, he left the leader for a healer, three tanks went to him where he stood
      -- and died there, "it cannot be fetched" (25 Dec 08:48). Three seconds of blows first.
      -- Taken out for one crossing and put back: without the blows he left the leader in three
      -- fetches of four (08:48, 08:57, 09:15), with them he came along to our place and stood
      -- at 34% (09:08). That a sleeper 48 yards from the blows woke at thirteen seconds stands
      -- beside it, unexplained.
      local lone = not s and data.alone[u.entry or 0] and #foes == 1
      -- Woken with a shot, he is won at the place itself: straight there, and stood still until he comes.
      if s and s.shot and s.stand and u.target == obs.guid then
        -- `tight`: how near one can get to a place at a wall. With him at arm's length no step more: told to within 0.6 yards
        -- of a point nobody can stand on, he walked on the spot for 47 seconds, struck nobody, and lost him to the healers (2 Jan 2027 00:49:14).
        if not near(obs, s.stand, u.distance >= 7 and s.tight or 3) then return go(obs, s.stand) end
        if u.distance >= 7 then
          memory.since = obs.tick
          if obs.moving then stand(obs) end
          if rawget(wb, "face_unit") then wb.face_unit(u.guid) end
          return
        end
      end
      if s and s.before or lone then
        local won = memory.won
        if not won or won.guid ~= u.guid or obs.tick < won.last or obs.tick - won.last > 120 then won = { guid = u.guid, n = 0, last = obs.tick } memory.won = won end
        if u.target == obs.guid and brace(obs, u) then won.last = obs.tick return end
        if won.n < (lone and 12 or 16) then
          if u.distance < 7 then won.n = won.n + 1 end
          won.last, memory.since = obs.tick, obs.tick
          if obs.moving and memory.going then stand(obs) end
          if not tank.raid(obs, u) then combat.fight(obs, u) end
          return
        end
        won.last = obs.tick
      end
    end
  end
  -- Coming back with them: to where the raid waits, for as long as it goes forward. The time ran from when the pull was
  -- called: slowed by the devices he was twenty-nine seconds on his way out, stood still as eight woke, thirty-eight yards
  -- before all who heal, and was dead in ten (1 Jan 2027 23:05:52 to 23:06:32).
  local drawn = memory.drawn
  if memory.phase == "pull" and memory.anchor then
    local gap = field.gap(obs, memory.anchor)
    if type(drawn) ~= "table" or drawn.guid ~= memory.pulling or obs.tick < drawn.last or obs.tick - drawn.last > 20 then drawn = { guid = memory.pulling, at = obs.tick, gap = gap } end
    if gap < drawn.gap - 1 then drawn.gap, drawn.at = gap, obs.tick end
    drawn.last, memory.drawn = obs.tick, drawn
  end
  -- Shot awake and come up with him on his way back: fought there, within the healers' reach, and not run from at a fifth of a walk.
  local caught = false
  if memory.phase == "pull" and memory.anchor and memory.behind and field.gap(obs, memory.behind) <= 29 then
    for _, u in ipairs(foes) do caught = caught or data.shot_at[u.entry or 0] and not data.stamps[u.entry] and u.target == obs.guid and u.distance <= 6 end
  end
  if caught then memory.anchor = { x = obs.x, y = obs.y, z = obs.z } end
  if memory.phase == "pull" and memory.anchor and not near(obs, memory.anchor, 4) and obs.tick - math.max(memory.since, drawn.at) < 100 then
    -- The others coming to meet a leader who leads one a long way was tried once and taken out:
    -- healers two to nine yards from him, he was dead in four seconds all the same and the half
    -- stood far from the crystal (25 Dec 08:41).
    return go(obs, memory.anchor)
  end
  if memory.behind_kept then memory.behind, memory.behind_kept = memory.behind_kept, nil end      -- left from a version before
  set_phase(obs, "fight")
  memory.going = nil
  if clear_off(obs, foes) then return end
  hold(obs, foes, memory.holds, tank_guids(obs))
end

local function fight_over(obs)
  local r = memory.run
  -- Over with the one we fetched whole and living: three wipes hid behind "hp=1.00" (25 Dec).
  local first = memory.pulling and find(obs.units, memory.pulling)
  if first and not first.dead and first.health >= first.max_health then
    wb.log(string.format("OVER BUT ALIVE %s: whole, %.0f yards from me", first.name or "the one fetched", first.distance or 0))
  end
  say(obs, string.format("fight %d over seconds=%.1f most=%d deaths=%d hp=%.2f", r.pulls or 0, obs.time - memory.fighting, memory.fight_most or 0,
    (r.deaths or 0) - (memory.fight_deaths or 0), obs.health / math.max(obs.max_health, 1)))
  count("fighting", obs.time - memory.fighting)
  -- Five short fights in a row that killed nothing, begun by the same kind: that kind is let be
  -- for ten minutes. Two that came and went were "fought" 152 times in 37 minutes (24 Dec 22:13).
  local kind = memory.fight_first
  if kind and (r.kills or 0) == (memory.fight_kills or 0) and obs.time - memory.fighting < 8 and not is_boss(kind) then
    memory.vain = memory.vain or {}
    memory.vain[kind] = (memory.vain[kind] or 0) + 1
    if memory.vain[kind] >= 5 then
      memory.shun = memory.shun or {}
      memory.shun[kind] = obs.tick + 2400
      memory.vain[kind] = nil
      say(obs, string.format("five fights with nothing killed: %d is let be for ten minutes", kind))
    end
  elseif (r.kills or 0) > (memory.fight_kills or 0) then memory.vain = nil end
  r.last = obs.time
  memory.wait_at = nil
  memory.fighting, memory.target, memory.holds, memory.anchor, memory.behind, memory.fight_most = nil, nil, nil, nil, nil, nil
  set_phase(obs, "ready")
end

-- Who wears gear that is as good as gone; told every three minutes while so.
local function worn_out(obs)
  local n, worst, name = 0, 101, "nobody"
  local own = 100 * camp.wear(obs)
  if own < WORN then n = 1 end
  if own < worst then worst, name = own, me end
  for _, h in ipairs(present(obs)) do
    if h.gear and h.gear < WORN then n = n + 1 end
    if h.gear and h.gear < worst then worst, name = h.gear, h.name end
  end
  local bad = n >= 3 or own < WORN
  local told = memory.worn_told
  if bad and not (told and obs.tick >= told and obs.tick - told < 720) then
    memory.worn_told = obs.tick
    say(obs, string.format("repair needed: %d below %d%%, worst %s %.0f%%", n, WORN, name, worst))
  end
  return bad, worst, name
end

-- A repair bot between two fights (raid/bot.lua). `bad`: somebody's gear is as good as gone.
raise.bot = function(obs)
  local gear = { [me] = 100 * camp.wear(obs) }
  for _, h in ipairs(present(obs, obs.map)) do if h.gear and not h.dead and not h.ghost then gear[h.name] = h.gear end end
  local bot = include("raid/bot")
  if memory.bot_wiped then memory.bot_wiped = nil bot.wiped(gear) end
  return bot.lead(obs, { key = string.format("%s/%s", tostring(memory.run and memory.run.at), tostring(memory.stop)), me = me, worn = WORN, gear = gear,
                         tell = wb.tell, log = function(t) say(obs, t) end }), gear
end

-- To the way in. From far off only after two minutes: alone it is a way
-- through what has come back, and somebody may fetch us.
local function homeward(obs)
  local at = arrival(obs)
  local far = field.gap(obs, at)
  -- Where a hall begins, wider apart: one who burns the ground came down after
  -- those just raised, and in one heap they were dead again (21:00).
  local apart = 10
  for _, s in ipairs(here.stops) do if s.march and field.gap(at, s.march) < 5 then apart = 18 end end
  if far < apart + 4 then
    memory.stranded = nil
    -- All are set down on one point: each to its own place, five seconds for it.
    if apart > 10 and not obs.in_combat then
      local spot, t = combat.spot(obs, at, apart), memory.apart
      if near(obs, spot, 3) then memory.apart = nil return false end
      if not t or obs.tick < t or obs.tick - t > 240 then t = obs.tick memory.apart = t end
      if obs.tick - t < 20 then go(obs, spot) return true end
    end
    return false
  end
  -- What fights us would come along (Magmadar, 11:58). But a few steps are
  -- nothing: five stood for minutes thirty yards up the ramp, at the hall's
  -- mouth, and the hall came down (21:25).
  if obs.in_combat and (apart == 10 or far > 45) then memory.stranded = nil return false end
  if far > 80 then
    memory.stranded = memory.stranded and obs.tick >= memory.stranded and memory.stranded or obs.tick
    if obs.tick - memory.stranded < 480 then return false end
  end
  go(obs, combat.spot(obs, at, apart))
  return true
end

-- Greets somebody and takes the first thing there is to say. True while at it;
-- `t.chosen` once it is said.
local function speak(obs, npc, t)
  if npc.distance > 4 then
    if not obs.moving then wb.approach(npc.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  local answer = include("answered").to(obs, t.sent)   -- (the menu the client still holds may be last week's)
  if answer == "waiting" then return true end
  local d = answer == "yes" and wb.dialog and wb.dialog()
  if t.asked and d and d.npc == npc.guid and not d.closed and d.options and d.options[1] then
    if t.picked and obs.tick - t.picked < 8 then return true end
    t.picked = obs.tick
    local _, sent = wb.gossip_select(npc.guid, d.options[1].index)
    t.sent = sent
    say(obs, string.format("said to %s: %s", npc.name or npc.entry, d.options[1].text or "yes"))
    t.said, t.hello, t.said_at = true, obs.tick, t.tries                                   -- another menu may follow: answered, not greeted anew
    return true
  end
  if t.said and d and d.closed then t.chosen = obs.tick return true end
  if t.hello and obs.tick - t.hello < 12 then return true end
  -- He answers no more: all is said (Vaelastrasz speaks for a minute, standing there, 16:34).
  if t.said and t.tries - (t.said_at or 0) >= 3 then t.chosen = obs.tick return true end
  if t.tries >= 12 then return false end
  t.tries, t.hello, t.asked = t.tries + 1, obs.tick, true
  local _, sent = wb.quest_hello(npc.guid)
  t.sent = sent
  return true
end

-- The leader's client may be from before wb.gossip_select (Maldan's was, 14:38):
-- then one of us who can is asked, one after another; who cannot says so.
local function deputy(obs, t)
  if t.asked_of and obs.tick - t.asked_at < 160 and t.refused ~= t.asked_of then return true end
  for i = (t.next or 0) + 1, #data.members do
    local name = data.members[i]
    local h = memory.heard and memory.heard[name]
    if name ~= me and h and not h.dead and not h.ghost and h.map == obs.map then
      t.next, t.asked_of, t.asked_at = i, name, obs.tick
      wb.tell(name, "rt " .. tostring(here.stops[memory.stop].talk))
      return true
    end
  end
  return false
end
local function speak_for(obs)   -- asked to
  local t = memory.speaking
  if not t then return false end
  if obs.tick < t.at or obs.tick - t.at > 160 or t.chosen then
    if t.chosen then wb.tell(data.leader, "rd " .. t.npc) end
    memory.speaking = nil
    return false
  end
  for _, u in ipairs(obs.units) do
    if u.entry == t.npc and not u.dead and not u.hostile then return speak(obs, u, t) end
  end
  return false
end

-- A boss who comes when somebody is spoken to: by the leader, with all here and
-- every buff on. True while there is something to say or to wait for.
local function call_out(obs, stop)
  local npc
  for _, u in ipairs(obs.units) do
    if u.entry == stop.talk and not u.dead and not u.hostile then npc = u end
    -- Said once, he is an enemy like any other after a wipe: pulled, not waited for.
    if stop.talk == stop.boss and u.entry == stop.boss and not u.dead and u.hostile then memory.call = nil return false end
  end
  local t = memory.call
  if not t or t.boss ~= stop.boss or obs.tick < t.at then t = { boss = stop.boss, at = obs.tick, tries = 0 } memory.call = t end
  local risen = false
  for _, u in ipairs(obs.units) do risen = risen or u.entry == stop.boss and not u.dead and (stop.talk ~= stop.boss or u.hostile) end
  if risen or t.said and not npc and not t.chosen then t.chosen = obs.tick end   -- Majordomo is gone the moment it is said
  if t.chosen and obs.tick - t.chosen < 480 then                        -- he comes: two minutes
    -- He is there, though nobody can strike him yet: up to him now, for with
    -- nobody at him his first blow is 6,000.
    for _, u in ipairs(obs.units) do
      if u.entry == stop.boss and not u.dead and stop.rooted then
        memory.anchor, memory.behind = stop.wait, stop.wait
        memory.pulling, memory.target = u.guid, u.guid
        say(obs, string.format("%s is here, %.0f yards: his tanks go up", stop.name, u.distance))
        set_phase(obs, "pull")
        return true
      end
    end
    -- He comes for whoever spoke: the tank goes beyond him meanwhile, the rest behind his back.
    if stop.stand and stop.wait and not stop.waves then      -- (waves: raid/throne.lua)
      memory.anchor, memory.behind = stop.stand, stop.wait
      set_phase(obs, "pull")
      if not near(obs, stop.stand, 3) then go(obs, stop.stand) else stand(obs) end
      return true
    end
    if stop.wait and not near(obs, stop.wait, 4) then set_phase(obs, "walk") go(obs, stop.wait) return true end
    set_phase(obs, "ready")
    if obs.moving then stand(obs) end
    return true
  end
  -- Nobody in sight is no proof: only the 24 nearest are listed, and with forty and their beasts
  -- about the leader Majordomo, 58 yards off, was not among them (25 Dec 22:50). Up to his place
  -- first, eighty seconds at most.
  if not npc and not t.said and t.tries < 12 and not near(obs, stop, 4) and (t.up or 0) < 320 then
    t.up = (t.up or 0) + 1
    set_phase(obs, "walk")
    go(obs, { x = stop.x, y = stop.y, z = stop.z })
    return true
  end
  if not npc or t.tries >= 12 then
    if not t.told then t.told = true say(obs, string.format("cannot call %s: %s", stop.name, npc and "no answer" or "nobody there to talk to")) end
    return false
  end
  local lack = buffs.lacking(obs)
  if lack > 0 and (t.lack or 0) < 120 then
    t.lack = (t.lack or 0) + 1
    set_phase(obs, "ready")
    if not buffs.run(obs) then combat.upkeep(obs) end
    return true
  end
  if not wb.gossip_select then
    if deputy(obs, t) then stand(obs) return true end
    t.tries = 12
    return true
  end
  return speak(obs, npc, t)
end

-- A chest: walked up to and opened, twice at most; what the server says is told.
local function chest(obs, stop)
  local c = memory.chest
  -- Of this chest and this hour: one opened on another day was still "over", and the Cache of the
  -- Firelord, 14 yards from the leader, was passed by (25 Dec 23:08).
  if not c or obs.tick < c.at or c.name ~= stop.name or obs.tick - c.at > 14400 then c = { at = obs.tick, tries = 0, name = stop.name } memory.chest = c end
  if c.used then                                   -- opening: what came of it
    local l = obs.loot
    if l and l.stage ~= c.stage and l.stage ~= "opening" and l.stage ~= "taking" then
      c.stage = l.stage
      say(obs, string.format("%s: %s%s", stop.name, tostring(l.stage), l.error and ", error " .. tostring(l.error) or ""))
    end
    if c.stage == "done" then c.over = true end
    if obs.tick - c.used < 40 and not c.over then return true end
    if not c.stage then say(obs, stop.name .. ": no answer in ten seconds") end
    c.used, c.stage = nil, nil
  end
  if c.over or c.tries >= 2 then return false end
  local best
  for _, o in ipairs(obs.objects or {}) do
    if o.type == 3 and (o.x - stop.x) ^ 2 + (o.y - stop.y) ^ 2 < 70 ^ 2 and (not best or o.distance < best.distance) then best = o end
  end
  if not best then return false end
  if best.distance > 4 then
    if memory.phase ~= "walk" then set_phase(obs, "walk") end
    if not obs.moving then wb.approach(best.guid, 3) end
    c.near = (c.near or 0) + 1
    return c.near < 240
  end
  if obs.moving then wb.stop() return true end
  c.tries, c.used = c.tries + 1, obs.tick
  say(obs, string.format("opening %s (object %s)", best.name or stop.name, tostring(best.entry)))
  wb.use_object(best.guid)
  return true
end

-- Nobody begins, marches or goes to a boss with more than one in ten lacking a
-- buff. No end to it: seven tries were made without Kings, because it waited a
-- minute and then went (24 Dec). What is missing is said once a minute; whoever
-- leads from outside restocks, or says "unbuffed".
-- One with none of what its group buff uses up: said once in half an hour for each, loud. With
-- such a one among us the wait ends after two minutes, and says so: a half stood seven minutes
-- for a Fortitude that could not come (25 Dec 03:20).
local function reagents_out(name, item)
  memory.out_of = memory.out_of or {}
  local key, now = name .. ":" .. item, memory.now_tick or 0
  local o = memory.out_of[key]
  if not o or now < o.told or now - o.told > 7200 then
    o = { told = now } memory.out_of[key] = o
    wb.log(string.format("REAGENTS OUT %s %s", name, item))
  end
  o.last = now
end
buffs.few = function(item, n)
  if me == data.leader then wb.log(string.format("REAGENTS LOW %s %s %d", me, item, n)) else wb.tell(data.leader, string.format("rl %s %d", item, n)) end
end
buffs.out = function(item)
  if me == data.leader then reagents_out(me, item) else wb.tell(data.leader, "rr " .. item) end
end
local function unbuffed(obs, what)
  if memory.unbuffed then return false end
  local lack = buffs.lacking(obs)
  if lack <= 0.1 then memory.unbuffed_told, memory.unbuffed_since = nil, nil return false end
  memory.unbuffed_since = memory.unbuffed_since and obs.tick >= memory.unbuffed_since and memory.unbuffed_since or obs.tick
  if obs.tick - memory.unbuffed_since > 480 then
    for key, o in pairs(memory.out_of or {}) do
      if o.last and obs.tick >= o.last and obs.tick - o.last < 1200 and not string.find(key, "Flash Powder", 1, true) then      -- no buff needs that
        if memory.unbuffed_gone ~= memory.unbuffed_since then
          memory.unbuffed_gone = memory.unbuffed_since
          say(obs, string.format("going on without: %s; two minutes, and %s has none", buffs.missing(obs), (string.gsub(key, ":", " of "))))
        end
        return false
      end
    end
  end
  -- With nobody out of anything: every five minutes of it a loud line naming who has not given
  -- what to whom, and we go on only when nobody alive and near can give what is lacked. A stuck
  -- buff is a named fault, not a silent wait.
  local fives = math.floor((obs.tick - memory.unbuffed_since) / 1200)
  if fives >= 1 and memory.unbuffed_fives ~= memory.unbuffed_since + fives then
    memory.unbuffed_fives = memory.unbuffed_since + fives
    local given = false
    for _, r in ipairs(buffs.stuck(obs)) do
      if #r.givers > 0 then
        given = true
        wb.log(string.format("BUFF STUCK %s: %s has not given it to %s", r.buff, table.concat(r.givers, ", "), table.concat(r.to, ", ")))
      end
    end
    if not given then
      say(obs, string.format("going on without: %s; %d minutes, and nobody here alive can give it", buffs.missing(obs), fives * 5))
      memory.unbuffed_go = memory.unbuffed_since
    end
  end
  if memory.unbuffed_go == memory.unbuffed_since then return false end
  local at = memory.unbuffed_told
  if not at or obs.tick < at or obs.tick - at >= 240 then
    memory.unbuffed_told = obs.tick
    say(obs, string.format("no %s yet: %.0f%% lack a buff: %s", what, lack * 100, buffs.missing(obs)))
  end
  return true
end

-- A boss who comes when a thing is struck (data.lua, `strike`: the object). A
-- door may fall shut behind whoever is there: all of us first, and buffed. Struck
-- three times at most, half a minute apart; a menu, should one open, is answered.
local function strike(obs, stop)
  local g = memory.struck
  if not g or g.boss ~= stop.boss or obs.tick < g.at then g = { boss = stop.boss, at = obs.tick, tries = 0 } memory.struck = g end
  for _, u in ipairs(obs.units) do if u.entry == stop.boss and not u.dead then g.tries = 0 return false end end
  local thing
  for _, o in ipairs(obs.objects or {}) do if o.entry == stop.strike and (not thing or o.distance < thing.distance) then thing = o end end
  if g.used and obs.tick - g.used < 120 then
    local d = wb.dialog and wb.dialog()
    if thing and d and d.npc == thing.guid and not d.closed and d.options and d.options[1] and not g.picked then
      g.picked = true
      wb.gossip_select(thing.guid, d.options[1].index)
      say(obs, string.format("%s: chose %s", thing.name or stop.strike, d.options[1].text or "the first thing"))
    end
    set_phase(obs, "ready")
    if obs.moving then stand(obs) end
    return true
  end
  if not thing or g.tries >= 3 then
    if near(obs, stop, 9) and not g.told then g.told = true say(obs, string.format("cannot call %s: %s", stop.name, thing and "struck three times, nobody came" or "nothing there to strike")) end
    return false
  end
  local far = 0
  for _, h in ipairs(present(obs, obs.map)) do
    if not h.dead and not h.ghost and (h.x - thing.x) ^ 2 + (h.y - thing.y) ^ 2 > 25 ^ 2 then far = far + 1 end
  end
  if thing.distance > 4 then
    if memory.phase ~= "walk" then set_phase(obs, "walk") end
    if not obs.moving then wb.approach(thing.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if far > 0 and obs.tick - (g.here or obs.tick) < 240 or unbuffed(obs, stop.name) then
    g.here = g.here or obs.tick
    set_phase(obs, "ready")
    return buffs.run(obs) or camp.consume(obs, true) or combat.upkeep(obs) or true
  end
  g.tries, g.used, g.picked = g.tries + 1, obs.tick, nil
  say(obs, string.format("striking %s for %s, %d not here", thing.name or stop.strike, stop.name, far))
  wb.use_object(thing.guid)
  return true
end

local function lead_inside(obs, foes)
  local r = memory.run
  if not r.at or r.over then
    -- The bosses dead already stay dead: a new try goes straight to the next.
    memory.call, memory.round = nil, nil
    local down = {}
    for guid_or_entry, v in pairs(r.down or {}) do if is_boss(guid_or_entry) then down[guid_or_entry] = v end end
    memory.run = { n = (r.n or 0) + 1, at = obs.time, down = down }
    -- After a hold in the middle of it we go on where we were: held 93 yards short of Moam and
    -- released, half B walked back towards Kurinnaxx's place (24 Dec 16:57).
    memory.stop, r, memory.cleared, memory.held_stop = memory.held_stop or 1, memory.run, nil, nil
    if memory.orb then memory.orb = nil for _, name in ipairs(data.members) do if name ~= me then wb.tell(name, "ro off") end end end
    say(obs, string.format("run %d start %s with %d", r.n, here.name, #present(obs, obs.map) + 1))
    set_phase(obs, "ready")
  end
  field.track(obs)
  tally(obs)
  -- Before a try begins all gather at the way in, not at the leader: raised
  -- beside the boss, it drew seventeen through the imps one by one (11:52).
  local home = field.gap(obs, arrival(obs)) < 60 and math.abs((obs.z or arrival(obs).z) - arrival(obs).z) < 20
  -- On hold far in, a passing pack is fought where we stand. "door" sent all home at each
  -- one: two healers walked off through the crocolisks alone (24 Dec 13:19 to 13:39).
  if #foes > 0 and not memory.begun and not home and not memory.on_hold then
    set_phase(obs, "door")
    -- Awake but not at us: let him be, he goes home.
    for _, u in ipairs(foes) do if is_boss(u.entry) and u.target ~= obs.guid then return stand(obs) end end
    return hold(obs, foes, {}, tank_guids(obs))
  end
  -- Fetching a boss goes on with small ones at us: they never cease.
  local fetching = memory.phase == "pull" and memory.begun and #foes > 0
  if fetching then
    -- Among a dozen whelps he drops out of what we are shown: still he (00:01, twice).
    local at = is_boss((find(obs.units, memory.pulling) or {}).entry or 0) or memory.pulling == memory.pulled_boss and here.stops[memory.stop or 0]
    fetching = at and at.before
    for _, u in ipairs(foes) do fetching = fetching and small_one(u.entry) end
  end
  local seat = memory.begun and not obs.dead and not obs.ghost and here.stops[memory.stop or 0]
  if seat and seat.waves and not (memory.run.down and memory.run.down[seat.boss]) and
     include("raid/throne").lead(obs, seat, foes, { go = go, stand = stand, near = near, say = say, set_phase = set_phase, kills = memory.run.kills or 0 }) then return end
  if #foes > 0 and not fetching then return lead_fight(obs, foes) end
  -- Hakkar takes the mind of his tank: for some seconds he is no foe of the leader's, the fight was
  -- called over and begun anew, and who was out for a son came back (24 Dec 12:19). Fifteen
  -- seconds from when he was last seen fighting, unless he is dead or whole again.
  if memory.fighting and memory.phase == "fight" and #foes == 0 then
    for guid, at in pairs(memory.boss_on or {}) do
      local u = find(obs.units, guid)
      if obs.tick >= at and obs.tick - at < 60 and not (u and (u.dead or u.health >= u.max_health)) then return end
    end
  end
  -- Led a long way back, the one we fetched falls behind and for some seconds is no foe of the
  -- leader's: the fight was called over after 9.5 seconds with him whole, and he and his came
  -- upon a raid that believed itself at rest (25 Dec 02:25 and 03:19). While he lives, is seen
  -- and is in a fight or looks at someone, it is not over: a minute from its beginning at most.
  -- One who set upon us was never "pulled": he too is known, from those in sight who fight us and
  -- are fought alone. Drawn eighty yards back from one held by three tanks, the leader saw no foe,
  -- called it over and walked off with sixteen; a tank died (25 Dec 15:40:58).
  -- And whatever the leader believes: called "ready" with him alive, it stood and drank with
  -- sixteen while two bears held him 190 yards off and two of ours died there (25 Dec 16:56:06).
  if #foes == 0 and memory.phase ~= "pull" and memory.phase ~= "door" and not obs.dead and not obs.ghost and rawget(wb, "foes") then
    for _, u in ipairs(wb.foes(200) or {}) do
      if data.alone[u.entry or 0] and not u.dead and u.in_combat and u.target and u.target ~= obs.guid then
        local ours
        for name, g in pairs(grouped()) do if g == u.target then ours = name end end
        if ours and (memory.phase ~= "fight" or not memory.fighting or obs.time - memory.fighting >= 85) then
          say(obs, string.format("%s fights %s, and I am %s: back to them", u.name or "one of his kind", ours, memory.phase or "idle"))
          memory.pulling, memory.fighting, memory.trailing = u.guid, obs.time, nil
          if memory.phase ~= "fight" then set_phase(obs, "fight") end
        end
        if ours then break end
      end
    end
  end
  if memory.fighting and memory.phase == "fight" and #foes == 0 and rawget(wb, "foes") then
    local seen = memory.pulling and find(obs.units, memory.pulling) or memory.pulling and find(wb.foes(200) or {}, memory.pulling)
    if not seen or seen.dead or not seen.in_combat then
      for _, u in ipairs(wb.foes(200) or {}) do
        if data.alone[u.entry or 0] and not u.dead and u.in_combat and u.target and string.find(u.target, "[1-9a-f]") then memory.pulling = u.guid break end
      end
    end
  end
  if memory.fighting and memory.phase == "fight" and #foes == 0 and memory.pulling and obs.time - memory.fighting < 90 then
    -- Seen from afar too (wb.foes): beyond what the leader's own sight lists he was "gone", and
    -- the fight was called over at 9.5 and 10.8 seconds with nineteen still on him, 60 to 130
    -- yards from a leader who walked on to the place alone (25 Dec 05:05, 06:20, 06:22).
    local u = find(obs.units, memory.pulling)
    if not u and rawget(wb, "foes") then u = find(wb.foes(200) or {}, memory.pulling) end
    if u and not u.dead and (u.in_combat or u.target and string.find(u.target, "[1-9a-f]")) then
      local d = u.x and math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2) or u.distance or 0
      -- Held by another of ours and not coming: the fight is where he is, and the leader goes there.
      local held = u.target and u.target ~= obs.guid and string.find(u.target, "[1-9a-f]") and d > 30
      if not memory.trailing or obs.tick < memory.trailing or obs.tick - memory.trailing > 240 then
        memory.trailing = obs.tick
        say(obs, string.format(held and "not over: %s lives and is held %.0f yards from me: to him" or "not over: %s lives and comes, %.0f yards behind", u.name or "the one fetched", d))
      end
      if held and u.x then
        return go(obs, { x = u.x, y = u.y, z = u.z or obs.z })
      end
      if memory.anchor and not near(obs, memory.anchor, 4) then return go(obs, memory.anchor) end
      return stand(obs)
    end
  end
  if memory.fighting and memory.phase ~= "pull" then          -- ended during a fetch, it called the fetch off (00:02)
    if obs.in_combat and obs.time - (memory.quiet or obs.time) < 5 then memory.quiet = memory.quiet or obs.time return end
    memory.quiet = nil
    fight_over(obs)
  end
  field.crumb(obs)
  -- Everyone in first: they come through the door a few at a time.
  local inside = 1
  for _, h in ipairs(present(obs, obs.map)) do
    -- The living who are deep inside count too, once a run has been here: ten alive 560 yards in
    -- were not counted and the leader waited at the door for eighteen (25 Dec 07:56). Deep: more
    -- than two hundred yards from where we arrive, so no newcomer on the way in.
    local deep = h.x and (h.x - arrival(obs).x) ^ 2 + (h.y - arrival(obs).y) ^ 2 > 200 ^ 2
    if not h.dead and not h.ghost and (memory.begun or deep or (h.x - arrival(obs).x) ^ 2 + (h.y - arrival(obs).y) ^ 2 < 80 ^ 2 and math.abs((h.z or arrival(obs).z) - arrival(obs).z) < 25) then inside = inside + 1 end
  end
  if not memory.begun then
    -- All of us, or enough of us and nobody new for fifteen seconds.
    local all = 1
    for name in pairs(grouped()) do if name ~= me and data.role[name] then all = all + 1 end end
    if inside ~= memory.inside or obs.tick < (memory.inside_at or 0) then memory.inside, memory.inside_at = inside, obs.tick end
    local few = inside < data.need or memory.on_hold or inside < all and obs.tick - memory.inside_at < 60
    local bad, worst, name = worn_out(obs)
    if not few and home and not r.gear_told then r.gear_told = true say(obs, string.format("gear: worst %s %.0f%%", name, worst)) end
    if not few and home and raise.bot(obs) then
      set_phase(obs, "door")
      return combat.upkeep(obs) or stand(obs)
    end
    few = few or bad
    if memory.called then few, home = false, true end      -- told "pull": with whoever is here, wherever
    if few or not home then r.buffing = nil else r.buffing = r.buffing or obs.tick end
    -- Told "hold" far in: all stay with the leader. They walked 250 yards back to
    -- the door, from before a boss (24 Dec 08:35).
    -- On hold says so, each minute: held after a new login, half B stood twelve minutes at the
    -- way in with nothing in its log, and nobody knew the word was wanted (25 Dec 02:30).
    if memory.on_hold and (not memory.hold_said or obs.tick < memory.hold_said or obs.tick - memory.hold_said >= 240) then
      memory.hold_said = obs.tick
      say(obs, "ON HOLD: nothing begins until told \"pull\"")
    end
    if memory.on_hold and not home then
      -- Whoever is dead or far off meanwhile is named every half minute: one lay dead for
      -- eight minutes and nobody read it anywhere (24 Dec 13:31).
      if obs.tick % 120 == 0 then
        local names, heard = {}, {}
        for _, h in ipairs(present(obs)) do
          heard[h.name] = true
          local off = h.map == obs.map and math.sqrt((h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2) or nil
          if h.dead or h.ghost then names[#names + 1] = string.format("%s dead at %.0f %.0f", h.name, h.x, h.y)
          elseif not off then names[#names + 1] = h.name .. " in another place"
          elseif off > 100 then names[#names + 1] = string.format("%s %.0f yards off", h.name, off) end
        end
        for name in pairs(grouped()) do if name ~= me and data.role[name] and not heard[name] then names[#names + 1] = name .. " not heard from" end end
        if #names > 0 then say(obs, "ON HOLD, astray: " .. table.concat(names, ", ")) end
      end
      set_phase(obs, "ready")
      if obs.moving then stand(obs) end
      return buffs.run(obs) or camp.consume(obs, true) or combat.upkeep(obs) or true
    end
    if few or not home or obs.tick - r.buffing < 12 or unbuffed(obs, here.name) then
      set_phase(obs, "door")
      if obs.tick % 80 == 0 then say(obs, string.format("inside: %d of %d", inside, data.need)) end
      -- Told "pull" we begin from where we are: gathered first at a place a room on, the healers stayed
      -- behind with four dead, and twenty-three fell (27 Dec 02:54). Once begun, the dead are gone back for.
      return buffs.run(obs, not here.dry_door) or camp.consume(obs, true) or combat.upkeep(obs) or not memory.called and homeward(obs)
    end
    memory.begun, memory.called = true, nil
    say(obs, string.format("beginning with %d, %.0f%% lack a buff", inside, buffs.lacking(obs) * 100))
  end
  local stop = here.stops[memory.stop]
  if stop and stop.orb and orb.on() then               -- between two waves: at the orb, drinking
    if not near(obs, stop, 8) then set_phase(obs, "walk") return go(obs, stop) end
    set_phase(obs, "ready")
    if obs.moving then stand(obs) end
    return shielded(obs) or camp.consume(obs, true) or combat.upkeep(obs)
  end
  -- Begun anew in the hall: the place before it lies behind us (19:13).
  local on = here.stops[memory.stop + 1]
  if stop and stop.boss < 0 and on and on.march and ruins.past(on.march, obs) and not near(obs, on.march, 25) then
    memory.stop = memory.stop + 1
    return
  end
  if stop and (r.down and r.down[stop.boss] or stop.orb and memory.orb_done) then memory.stop = memory.stop + 1 return end
  if not stop then
    if not r.done then r.done = true finish(obs, "route done") end
    set_phase(obs, "ready")
    return loot_bodies(obs) or camp.consume(obs, true) or combat.upkeep(obs)
  end
  if memory.gear_stop ~= memory.stop and stop.boss > 0 then
    local wait, gear = raise.bot(obs)
    if wait then set_phase(obs, "ready") return combat.upkeep(obs) or stand(obs) end
    include("raid/bot").set_out(gear)
  end
  if memory.gear_stop ~= memory.stop then   -- told on setting out, while there is time to mend
    memory.gear_stop = memory.stop
    local _, worst, name = worn_out(obs)
    say(obs, string.format("next %s; gear: worst %s %.0f%%; %.0f%% lack a buff", stop.name, name, worst, buffs.lacking(obs) * 100))
  end
  r.done = nil                       -- a stop more than there was (a policy loaded anew)
  -- While he who was spoken to makes his speech, nothing is pulled: all go to their places. What was
  -- pulled last, alive yet and far off, called the pull off at every second look, nobody kept a place,
  -- and Vaelastrasz's first breaths took all forty (27 Dec 02:18:14 to 02:20:04).
  local c = memory.call
  if memory.phase == "pull" and stop.talk and stop.stand and stop.wait and not stop.rooted and c and c.boss == stop.boss and c.chosen then
    memory.pulling, memory.pull_from = nil, nil
    if call_out(obs, stop) then return end
    for _, u in ipairs(obs.units) do      -- risen: he is the one pulled, and the places stay as they are
      if u.entry == stop.boss and not u.dead then memory.pulling, memory.pulled_boss, memory.since = u.guid, u.guid, obs.tick end
    end
  end
  if memory.phase == "pull" then
    local u = find(obs.units, memory.pulling)
    -- Not among the enemies shown, he is looked for in all that are in sight: Ossirian, 44 to 54
    -- yards off on his height, was "pulled" and let go every five seconds for seven minutes (25 Dec 08:13).
    if not u and rawget(wb, "foes") then
      u = find(wb.foes(150) or {}, memory.pulling)
      if u and u.x and not u.distance then u.distance = math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2) end
    end
    if not u and stop.before then
      for _, v in ipairs(obs.units) do if v.entry == stop.boss and not v.dead then u = v memory.pulling, memory.pulled_boss = v.guid, v.guid end end
    end
    -- One who walks a round is met where he is, not at a fixed place. Over sixty yards off he is
    -- not among those shown (whole_sight): twice the leader ran the other way, to the stop, as he came by (27 Dec 03:44, 03:46).
    if not u and not memory.staging and (stop.passer and stop.passer == stop.boss or stop.lies) and rawget(wb, "foes") then
      for _, v in ipairs(wb.foes(150) or {}) do
        if v.entry == stop.boss and not v.dead then
          u = v
          u.name = u.name or stop.name
          u.distance = u.distance or math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
        end
      end
    end
    local at = u and is_boss(u.entry)
    -- Among so many whelps he is out of the list for a moment: that calls nothing off (22:37).
    if u then memory.pull_seen = obs.tick end
    if u and at then memory.pulled_boss = u.guid end
    local hidden = not u and stop.before and memory.pulling == memory.pulled_boss and obs.tick >= (memory.pull_seen or 0) and obs.tick - (memory.pull_seen or 0) < 160
    if stop.lever and stop.before and not memory.staging and (not u or is_boss(u.entry)) then      -- his pen is opened first (raid/pen.lua)
      memory.pull_seen = obs.tick
      if include("raid/pen").pull(obs, stop, { go = go, stand = stand, near = near, say = say }) then memory.since = obs.tick return end
    end
    if hidden and not memory.staging then return go(obs, stop.lies or stop) end
    -- One that walks a beat is not followed to its own: two Mad Servants, 30 yards off as the pull
    -- began, went back up their ramp, the leader 80 yards after them into the whole pack, and twenty
    -- were lost (26 Dec 22:09:28). No farther from where the pull began than it was chosen within.
    local f = memory.pull_from
    local afar = not at and u and #foes == 0 and type(f) == "table" and f.guid == u.guid and (obs.x - f.x) ^ 2 + (obs.y - f.y) ^ 2 > f.reach ^ 2
    -- Nor is it he who leads when we bring it to a place far back: 97 yards of tunnel, called off at 45, and it was
    -- fought at the mouth of the hall (Temple of Ahn'Qiraj, 31 Dec 2026, 15:55:15).
    local home = memory.anchor
    if afar and home and field.gap(obs, home) < field.gap(f, home) - 20 then afar = false end
    if afar then say(obs, string.format("%s leads us off: over %.0f yards from where the pull began", u.name or "it", f.reach)) end
    if afar or not hidden and (not u or u.dead) or obs.tick - memory.since > (at and at.rooted and 400 or 120) then
      if u then
        memory.skip = memory.skip or {} memory.skip[u.guid] = obs.tick + 240
        -- Not fetched in half a minute and no boss: those beside it stand just as
        -- far out of reach (five bats in the air, each tried in turn, 24 Dec 09:03).
        -- Walked off on its beat it is not out of reach: it comes by again, and is waited for (below).
        if afar then memory.walked_off = u.guid end
        if not at and not u.dead and #foes == 0 and not afar then
          local n = 0
          for _, v in ipairs(obs.units) do
            if v.hostile and not v.dead and not is_boss(v.entry) and v.x and u.x and (v.x - u.x) ^ 2 + (v.y - u.y) ^ 2 < 15 ^ 2 then memory.skip[v.guid], n = obs.tick + 2400, n + 1 end
          end
          say(obs, string.format("%s cannot be fetched: %d left alone", u.name or "it", n))
        end
      end
      memory.anchor, memory.behind = nil, nil
      return set_phase(obs, "ready")
    end
    local s = u and is_boss(u.entry) or hidden and stop
    if s and s.rooted and go_up(obs, u, s) then return end
    -- All in their places first, half a minute at most; then he is fetched.
    if memory.staging then
      local all, there = 0, 0
      for _, h in ipairs(present(obs, obs.map)) do
        if not h.dead and not h.ghost and h.x then
          all = all + 1
          -- A healer's place at one met far from the rest is between them and him: in reach of the leader
          -- (32 yards and a step, as they keep it themselves). Uncounted, eight of them left 28 of the
          -- thirty wanted, and Firemaw went by three times (27 Dec 03:31 to 03:33).
          local w = s.guards and memory.guards_up and obs.tick - memory.guards_up < 8 and s.guards.back or s.aside or s.wait
          local mends = s.before and not s.aside and data.role[h.name] == "healer" and (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 < 38 ^ 2
          if mends or (h.x - w.x) ^ 2 + (h.y - w.y) ^ 2 < 14 ^ 2 then there = there + 1 end
        end
      end
      local from = s.before or s.from or s.stand
      -- Whoever lives by his tank's place or by his turn (`turn`) comes first, fetched to where the others wait as he walks away:
      -- the leader went for him past a pack and had nine on us (27 Dec 03:36:19). 45: the reach of a pack's pull.
      local alive
      if s.aside and rawget(wb, "foes") then
        for _, v in ipairs(wb.foes(150) or {}) do
          if v.hostile and not v.dead and v.x and not is_boss(v.entry) and math.abs((v.z or obs.z) - s.stand.z) < 8
            and ((v.x - s.stand.x) ^ 2 + (v.y - s.stand.y) ^ 2 < 45 ^ 2 or s.turn and (v.x - s.turn.x) ^ 2 + (v.y - s.turn.y) ^ 2 < 45 ^ 2) then
            local d = math.sqrt((v.x - obs.x) ^ 2 + (v.y - obs.y) ^ 2)
            if not alive or d < alive.d then alive = { guid = v.guid, entry = v.entry, d = d, name = v.name or tostring(v.entry), x = v.x, y = v.y } end
          end
        end
      end
      if alive then
        from = s.aside
        for _, v in ipairs(s.guards and wb.foes(150) or {}) do
          if v.entry == s.guards.entry and not v.dead then
            if not memory.guards_up or obs.tick - memory.guards_up >= 8 then memory.changed = true end
            memory.guards_up = obs.tick
          end
        end
        local p = memory.passer
        if near(obs, from, 3) and there >= (s.careful and math.min(30, all * 0.95) or all * 0.95) and p and p.away and obs.tick >= p.tick and obs.tick - p.tick < 8 then
          say(obs, string.format("%s lives by our place, at %.0f %.0f: fetched first, %s walks away", alive.name, alive.x, alive.y, s.name))
          memory.pulling, memory.target, memory.pulled_boss, memory.staging, memory.since = alive.guid, alive.guid, nil, nil, obs.tick
          memory.anchor, memory.behind = s.aside, memory.guards_up == obs.tick and s.guards.back or field.back(obs, RANGED_BACK) or s.aside
          -- Woken with a shot they come to us: met before the others, who stay where they wait and all reach him from there.
          -- Not guards with places of their own: called forward to them the raid had all three in its midst, the healers ran from their
          -- stamp, twelve great heals in twelve broke off, and the first tank was dead in three seconds (Ebonroc's, 2 Jan 2027 01:44:53).
          if memory.guards_up ~= obs.tick and data.shot_at[alive.entry or 0] and alive.d > RANGED_BACK then
            local k = RANGED_BACK / alive.d
            memory.anchor, memory.behind = { x = obs.x + (alive.x - obs.x) * k, y = obs.y + (alive.y - obs.y) * k, z = obs.z }, s.aside
          end
          memory.pull_from = { guid = alive.guid, x = obs.x, y = obs.y, reach = math.max(45, alive.d) }
          return
        end
        if obs.tick % 80 == 0 then say(obs, string.format("%s lives by our place, at %.0f %.0f: %d of %d in place", alive.name, alive.x, alive.y, there, all)) end
      end
      if not near(obs, from, 3) then go(obs, from) else stand(obs) end
      -- A careful one waits for thirty in place, a minute at most (21 of 38 were, 24 Dec 20:46).
      local enough, long = all * 0.95, s.before and 110 or s.march and 48 or 110
      if s.careful then enough, long = math.min(30, all * 0.95), 240 end
      -- One who walks a round is waited for in our places, for as long as it takes, till it brings him near.
      if s.passer == s.boss then
        local p = memory.passer
        memory.since, memory.pull_seen = obs.tick, obs.tick
        if not (p and obs.tick >= p.tick and obs.tick - p.tick < 8 and p.d <= s.near_us and not p.away) then
          if obs.tick % 80 == 0 then say(obs, string.format("%d of %d in place: %s is waited for", there, all, s.name)) end
          return
        end
        if there < enough then return end
      end
      if alive then return end
      if include("raid/breaths").early(obs, s) then
        memory.since, memory.pull_seen = obs.tick, obs.tick
        if obs.tick % 80 == 0 then say(obs, string.format("%d of %d in place: %s waits, the potions are drunk", there, all, s.name)) end
        return
      end
      if near(obs, from, 3) and there >= enough or obs.tick - memory.staging > long or obs.tick < memory.staging then
        say(obs, string.format("%d of %d in place: %s is fetched", there, all, s.name))
        memory.staging, memory.since, memory.since_pen = nil, obs.tick, obs.tick
      end
      return
    end
    if not u then return end
    -- He who walks a round has turned and goes: run after, he led the first tank eighty yards into the
    -- Wyrmguards beyond, and five died (27 Dec 03:38). Out of a throw's reach we go back and wait for the next round.
    if s and s.passer == s.boss and s.near_us and memory.passer and memory.passer.away and obs.tick - memory.passer.tick < 8
      and #foes == 0 and u.distance > 30 and not (u.target and string.find(u.target, "[1-9a-f]")) then
      say(obs, string.format("%s has turned, %.0f yards from me: not followed, we wait for his next round", s.name, u.distance))
      memory.staging, memory.since = obs.tick, obs.tick
      return go(obs, s.before or s.from or s.stand)
    end
    -- One who is led a long way: awake, he is run from at once, to our place at the first crystal.
    -- The rule below went on calling him down from eighteen yards with him awake, and he had his
    -- first tank dead two seconds and nine seconds after he woke, 126 yards from the crystal and
    -- before any weakness (25 Dec 13:14:04, 13:15:27). He runs eight yards a second and we seven.
    if s and s.escort and s.stand and u.target and string.find(u.target, "[1-9a-f]") then
      if memory.ran_from ~= u.guid then memory.ran_from = u.guid say(obs, string.format("%s is awake %.0f yards from me: I run to our place", u.name or "he", u.distance or 0)) end
      -- Behind us by twenty yards he strikes: 6,101 and 7,349 killed one who ran with nothing raised,
      -- a second before the crystal was used (25 Dec 13:53:58).
      -- And at any distance from our place once he is at arm's length: woken from nine yards, he
      -- killed one in two blows, 6,083 and 6,158, ninety-seven yards out, the wall unused (25 Dec 15:11:02).
      wall_up(obs, u, s)
      if not near(obs, s.stand, 4) then return go(obs, s.stand) end
    end
    -- Asleep, he is woken with a throw or a shot from twenty-eight yards, where he is in sight: woken
    -- by walking up, at two, three and ten yards, he had his waker dead within four seconds, the wall
    -- up or not; at eleven one lived two and a half minutes (25 Dec 15:30 to 16:09). The shot tried
    -- before was from forty-two yards, and both reach thirty. Not awake after six seconds: walked up to.
    -- Woken, he comes: back to our place, not to him. Our leader had turned, thirteen yards on the way his foes were
    -- for a moment not on the list, and this rule sent him back into the three (30 Dec 21:21:28).
    if data.shot_at[u.entry or 0] and obs.in_combat and memory.waking and memory.waking.guid == u.guid and memory.anchor then
      if near(obs, memory.anchor, 3) then return stand(obs) end
      return go(obs, memory.anchor)
    end
    if (s and (s.escort or s.shot) and s.stand or data.shot_at[u.entry or 0]) and u.distance <= 29 and u.distance > 6 and (not rawget(wb, "sight") or wb.sight(u.guid)) then
      local w = memory.waking
      if type(w) ~= "table" or w.guid ~= u.guid or obs.tick < w.at or obs.tick - w.at > 600 then
        w = { guid = u.guid, at = obs.tick }
        memory.waking = w
        say(obs, string.format("%s in sight at %.0f yards: woken from here", u.name or "he", u.distance))
        include("raid/arrows").load(obs, camp.holdings(obs), function(t) say(obs, t) end)
      end
      if obs.tick - w.at < 24 then
        if obs.moving then return stand(obs) end
        if (obs.casting_spell or 0) == 0 and (obs.tick - w.at) % 6 == 1 then
          if rawget(wb, "face_unit") then wb.face_unit(u.guid) end
          camp.press(obs, include("raid/arrows").shot(obs, (obs.tick - w.at) % 12 == 1 and "Shoot" or "Throw"), u.guid)
        end
        return
      end
      -- Who walks a round comes again: his throw begun as he turned fell short, our first tank walked after him and met him
      -- sixty-five yards from us, no healer within seventy-nine (Firemaw, 2 Jan 2027 00:48:45 to 00:48:58).
      if s and s.passer == s.boss and s.near_us then
        say(obs, "not woken by a shot: we wait for his next round")
        memory.waking, memory.staging, memory.since = nil, obs.tick, obs.tick
        return go(obs, s.before or s.from or s.stand)
      end
      if not w.told then w.told = true say(obs, "not woken by a shot: I walk up to him") end
    end
    if s and s.careful and tank.rage(obs, u) then return end
    if u.distance < 6 then return tank.raid(obs, u) or combat.fight(obs, u) end
    -- One who hangs in the air is walked to by nobody (High Priestess Jeklik, eleven
    -- yards up, 24 Dec 08:52): taunted from below, eighteen yards to one side of
    -- her, and from the next side when she is not seen from there.
    -- A boss only: a Flesh Hunter of the Ruins stands on higher ground, was "called down" from
    -- eighteen yards to one side, and our first tank died there twice, alone (24 Dec 16:41).
    if at and u.x and u.distance < 34 and (u.z or obs.z) - obs.z > 6 then
      local c = memory.called_down
      if not c or c.guid ~= u.guid or obs.tick < c.at then
        c = { guid = u.guid, at = obs.tick, side = math.atan2(obs.y - u.y, obs.x - u.x), n = 0 }
        memory.called_down, memory.since = c, obs.tick
        say(obs, (u.name or "the boss") .. " hangs over us: called down")
      end
      local spot = { x = u.x + 18 * math.cos(c.side), y = u.y + 18 * math.sin(c.side), z = obs.z }
      local there = near(obs, spot, 3)
      if there and raise.unseen(obs, camp.known("Taunt")) or obs.tick - c.at > (there and 48 or 28) then
        c.n, c.at, c.side = c.n + 1, obs.tick, c.side + math.pi / 3
        return stand(obs)
      end
      if not there then return go(obs, spot) end
      if obs.moving then return stand(obs) end
      camp.press(obs, "Taunt", u.guid)
      return
    end
    memory.called_down = nil
    if not obs.moving then
      local ok, why = wb.approach(u.guid, 3)
      if not ok and why and not string.find(why, "planning") then
        memory.skip = memory.skip or {}
        memory.skip[u.guid] = obs.tick + 240
        set_phase(obs, "ready")
      end
    end
    return
  end
  -- Called by us just now: half a minute, and his tanks are to be up by then.
  local c = memory.call
  if stop.talk and c and c.boss == stop.boss and (c.said or c.chosen) and obs.tick >= c.at and obs.tick - c.at < 1200 and
     near(obs, stop, stop.wait and 90 or 40) and call_out(obs, stop) then return end
  -- On the march: past where it begins, and not yet at him.
  local m = stop.march
  local march = m and ruins.past(m, obs) and not near(obs, m, 25) and not at_door(obs, stop)
  if m and not march and near(obs, m, 25) and not at_door(obs, stop) and unbuffed(obs, "march to " .. stop.name) then
    set_phase(obs, "ready")
    if obs.moving then stand(obs) end
    return tank.rest(obs) or buffs.run(obs) or camp.consume(obs, true) or combat.upkeep(obs)
  end
  if march and not memory.marching then say(obs, "marching to " .. stop.name) end
  memory.marching = march or nil
  if tank.rest(obs) or not march and (shielded(obs) or loot_bodies(obs) or buffs.run(obs)) then return end
  -- Several who stamp before a boss' door: all behind first, then one is woken from the first place (raid/guards.lua).
  local before = stop.guards and stop.guards.first and rawget(wb, "foes") and include("raid/guards").next(stop.guards, wb.foes(150) or {})
  if before then
    local g, all, here_now = stop.guards, 0, 0
    for _, h in ipairs(present(obs, obs.map)) do
      if not h.dead and not h.ghost and h.x then
        all = all + 1
        if (h.x - g.back.x) ^ 2 + (h.y - g.back.y) ^ 2 < 30 ^ 2 then here_now = here_now + 1 end
      end
    end
    if not near(obs, g.back, 4) then set_phase(obs, "walk") return go(obs, g.back) end
    if obs.moving then return stand(obs) end
    set_phase(obs, "ready")
    if here_now < all * 0.95 then
      if obs.tick % 80 == 0 then say(obs, string.format("%d of %d here: then the %s before %s' door", here_now, all, before.name or "guards", stop.name)) end
      return
    end
    say(obs, string.format("%d of %d here: one %s is woken, each of them goes to its own place", here_now, all, before.name or "guard"))
    memory.pulling, memory.target, memory.pulled_boss, memory.staging, memory.since = before.guid, before.guid, nil, nil, obs.tick
    memory.anchor, memory.behind = g.at[1], g.back
    memory.pull_from = { guid = before.guid, x = obs.x, y = obs.y, reach = field.gap(obs, before) }
    return set_phase(obs, "pull")
  end
  local boss
  for _, u in ipairs(obs.units) do if is_boss(u.entry) and u.hostile and not u.dead and u.distance < 60 then boss = u end end
  local small = m and m.small or {}                    -- back as fast as they fall: never fetched
  local pack, others = field.pack(obs, 45, function(u) return small[u.entry] or skip(u) end)
  for i = #(others or {}), 1, -1 do if small[others[i].entry] then table.remove(others, i) end end
  -- One who must be fought alone is fetched before he comes of himself: from fifty-five yards,
  -- seen among all in sight. Walking the known way across his field a half was set upon three
  -- times by a Guardian 37 to 51 yards off it, fought where it stood among five more, and
  -- wiped (25 Dec 08:11, 08:22). Pulled, he is led to our place off the field as the rule has it.
  -- Not with one of ours dead or a summoned one of his still about: the next is not woken
  -- until the last is done with (ten lay dead as the fourth came, 25 Dec 10:51).
  local all_up = true
  for _, h in ipairs(present(obs, obs.map)) do if h.dead or h.ghost then all_up = false end end
  for _, u in ipairs(obs.units or {}) do if u.hostile and not u.dead and u.in_combat and (u.distance or 99) < 60 then all_up = false end end
  if not pack and not march and not obs.in_combat and all_up and rawget(wb, "foes") then
    local nearest
    for _, u in ipairs(wb.foes(55) or {}) do
      if data.alone[u.entry or 0] and not u.dead and u.x and not u.in_combat and not skip(u) then
        u.distance = u.distance or math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
        if not nearest or u.distance < nearest.distance then nearest = u end
      end
    end
    if nearest then pack, others = { nearest }, {} end
  end
  local lying = nil
  if not march and not stop.before and not obs.in_combat then lying = back_to_dead(obs) end
  if type(lying) == "table" then      -- on the way: what stands close by is fought, a boss never begun
    pack, others = field.pack(obs, 28, function(u) return is_boss(u.entry) or skip(u) end)
    boss = nil
  end
  -- On the road to one who is led a long way, Guardians walk about, and each is a boss's work: we
  -- are ready there as for a boss. Two halves went on, or were come upon, just raised, without buffs
  -- and with half their mana, and died on that road (25 Dec 15:56, 17:03).
  local why, who = unready(obs, boss ~= nil or stop.escort, stop.before)
  if not why and stop.escort and not boss and not pack and type(lying) ~= "table" and not obs.in_combat and unbuffed(obs, "the road to " .. (stop.name or "him")) then
    if memory.phase ~= "ready" then set_phase(obs, "ready") end
    if obs.moving then stand(obs) end
    return tank.rest(obs) or buffs.run(obs) or camp.consume(obs, true) or combat.upkeep(obs)
  end
  -- A wait is not taken within a boss's reach: twice Moam came at a half that waited on water 43
  -- and 49 yards from him, all on one spot and nobody at a place, and both fights began so (25 Dec
  -- 07:30, 07:42). Within seventy-five yards of where the stop's boss stands, the wait is taken
  -- back along our way until it is eighty.
  if why and stop and stop.x and stop.still and not obs.in_combat and not (memory.run.down or {})[stop.boss] then
    local d = math.sqrt((obs.x - stop.x) ^ 2 + (obs.y - stop.y) ^ 2)
    if d < 75 then
      local p = field.back(obs, 85 - d)
      if p then
        if memory.wait_back ~= stop.boss then memory.wait_back = stop.boss say(obs, string.format("waiting on %s %.0f yards from %s: back to eighty first", why, d, stop.name or "him")) end
        if memory.phase ~= "walk" then set_phase(obs, "walk") end
        return go(obs, p)
      end
    else memory.wait_back = nil end
  end
  -- Going back for one who lies there, only our own hurt holds us: the dead one himself, those far
  -- off and a healer's mana each stopped the walk and sent the leader to the place off open ground,
  -- walk and ready by turns every two seconds, a quarter of an hour 43 yards from the body (25 Dec 03:29).
  if type(lying) == "table" and (not why or why ~= "hurt") and not pack then
    memory.retiring = nil
    if memory.phase ~= "walk" then set_phase(obs, "walk") end
    return go(obs, lying)
  end
  -- Before a hall we march through without a stop: the one gate there is. Healers at 80% and every
  -- tank with Fortitude, Kings and the Mark, five minutes at most; each tank's line is written.
  if m and not march and not why and not at_door(obs, stop) and near(obs, m, 30) then
    local _, _, _, mana = whole(obs)
    local lines, short = buffs.tanks(obs, function(n) return data.role[n] == "tank" end)
    local g = memory.hall_gate
    if not g or obs.tick < g.tick or obs.tick - g.last > 400 then g = { tick = obs.tick, told = -1000 } memory.hall_gate = g end
    g.last = obs.tick
    if (mana < 80 or short and not memory.unbuffed) and obs.tick - g.tick < 1200 then
      if obs.tick - g.told >= 240 then
        g.told = obs.tick
        say(obs, string.format("before the hall: healers' mana %.0f%%, tanks %s", mana, short and "not all buffed" or "buffed"))
        for _, l in ipairs(lines) do wb.log("TANK waiting " .. l) end
      end
      if memory.phase ~= "ready" then set_phase(obs, "ready") end
      stand(obs)
      return buffs.run(obs) or camp.consume(obs, true) or combat.upkeep(obs)
    end
    if not g.done then
      g.done = true
      say(obs, string.format("into the hall after %.0f s at its gate: healers' mana %.0f%%", (obs.tick - g.tick) / 4, mana))
      for _, l in ipairs(lines) do wb.log(string.format("TANK before the hall %s%s", l, short and " (five minutes waited)" or "")) end
    end
  end
  -- Near him there is no quiet either: a minute to drink, then he is taken.
  if march or not at_door(obs, stop) then memory.at_him = nil
  elseif not memory.at_him or obs.tick < memory.at_him then memory.at_him = obs.tick end
  if memory.at_him and obs.tick - memory.at_him > 240 and why ~= "dead" and why ~= "far" then why = nil end
  if not march and stop.before and at_door(obs, stop) and why ~= "dead" and go_back(obs) then return end
  if not march and not why and take_him(obs, stop) then return end
  if march then      -- three and more dead, or some left behind: for them we stop
    if why and not (why == "dead" and #who > 2 or why == "far") then why = nil end
    pack, others = nil, nil
  end
  -- On the way off open ground to wait: all the way, and up again only when nothing is waited
  -- for there. Turning at every flicker of somebody's mana, the leader stood on the ramp (22:41).
  if memory.retiring and not march and not pack then
    -- With all of us: no farther from anyone alive than the forty yards within which they follow. The
    -- leader went down by himself while healers drank, a Guardian came upon one of them 76 yards
    -- behind him, a third joined, and all twenty died (27 Dec 00:48).
    local left = false
    for _, h in ipairs(present(obs, obs.map)) do
      if not h.dead and not h.ghost and h.x and (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 > 40 ^ 2 then left = true end
    end
    if left and not near(obs, memory.retiring, 8) then
      if not why then memory.retiring = nil
      else
        if memory.phase ~= "ready" then set_phase(obs, "ready") end
        if obs.moving then stand(obs) end
        return camp.consume(obs, true) or combat.upkeep(obs)
      end
    elseif not near(obs, memory.retiring, 8) then set_phase(obs, "ready") return go(obs, memory.retiring) end
    if not why then memory.retiring = nil end
  elseif memory.retiring then memory.retiring = nil end
  if why then
    r.waits = r.waits or {}
    r.waits[why] = (r.waits[why] or 0) + 1
    if memory.phase ~= "ready" then set_phase(obs, "ready") end
    -- Health and mana are not waited for on open ground others walk: at our place off it. Two
    -- Guardians came to us on the ramp while we drank (24 Dec 22:09).
    -- Not for those far off: going back for them and up again, the leader went to and fro on the
    -- ramp for ten minutes (22:25 to 22:35).
    if why ~= "dead" and why ~= "far" then
      for _, f in ipairs(ruins.open(here, obs)) do
        if (obs.x - f.x) ^ 2 + (obs.y - f.y) ^ 2 < (f.wide + 40) ^ 2 and not near(obs, f.anchor, 8) then
          memory.retiring = f.anchor      -- all the way there, whatever the wait says meanwhile
          return go(obs, f.anchor)
        end
      end
    end
    stand(obs)
    if obs.tick % 80 == 0 then say(obs, string.format("waiting: %s: %s", why, table.concat(who, " "))) end
    if obs.tick % 80 == 0 then wb.log(string.format("WAIT at %s: march=%s door=%s at_him=%s z=%.0f", stop.name or "?", tostring(march), tostring(m and at_door(obs, stop)), tostring(memory.at_him and obs.tick - memory.at_him), obs.z or 0)) end
    return camp.consume(obs, true) or combat.upkeep(obs)
  end
  -- The crystals' boss is not woken with a Guardian alive on a way his runner may take: we go to
  -- the nearest such, and from fifty-five yards the rule for those fought alone fetches it.
  if stop.ruins == "crystals" and not march and not obs.in_combat and rawget(wb, "foes") and near(obs, stop.stand, 200) then
    local his = not pack
    for _, u in ipairs(pack or {}) do his = his or is_boss(u.entry) end
    memory.route_known = type(memory.route_known) == "table" and memory.route_known or {}
    local g, lost
    if his then g, lost = ruins.hunted(obs, wb.foes(200), function(u) return data.alone[u.entry or 0] and not skip(u) end, memory.route_known) end
    if g then
      if memory.route_foe ~= g.guid or obs.tick % 120 == 0 then
        memory.route_foe = g.guid
        wb.log(string.format("ROUTE it is at %.0f %.0f", g.x, g.y))
        say(obs, string.format("ROUTE %s alive on the runner's way, %.0f yards off: that one before %s", g.name or "one", math.sqrt((g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2), stop.name or "him"))
      end
      -- All who live within eighty yards of us first, three minutes at most: with a healer stuck 398
      -- yards behind, a Guardian was gone up to and eighteen died (25 Dec 15:56:06). After one minute
      -- we go back towards the one missing, who may see no whole way to us from where it is stuck.
      local missing, away
      local ours = grouped()
      for _, h in ipairs(present(obs)) do
        local d = h.map == obs.map and math.sqrt((h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2) or 999
        if ours[h.name] and not (h.dead or h.ghost) and d > 80 and (not away or d > away) then missing, away = h, d end
      end
      local gather = memory.route_gather
      if gather and (obs.tick < gather or obs.tick - gather > 2400) then gather = nil end
      if missing and (not gather or obs.tick - gather < 720) then
        if not gather then gather = obs.tick say(obs, string.format("ROUTE all of us first: %s is %.0f yards off", missing.name, away)) end
        memory.route_gather = gather
        if obs.tick - gather >= 240 and missing.map == obs.map and away > 60 then return go(obs, { x = missing.x, y = missing.y, z = missing.z }) end
        if obs.moving then stand(obs) end
        return camp.consume(obs, true) or combat.upkeep(obs)
      end
      memory.route_gather = missing and gather or nil
      -- Another of them near it: waited for at ninety yards until they part, a minute and a half at
      -- most. Gone up to the first, the leader waited forty-six yards off; it set upon us in four
      -- seconds, the second was in the fight in thirty-eight, and eighteen died (25 Dec 15:56:06).
      local second
      for _, u in ipairs(wb.foes(200) or {}) do
        if u.guid ~= g.guid and data.alone[u.entry or 0] and not u.dead and u.x and (u.x - g.x) ^ 2 + (u.y - g.y) ^ 2 < 100 ^ 2 then second = u end
      end
      local off = math.sqrt((g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2)
      local two = memory.route_two
      if two and (obs.tick < two or obs.tick - two > 1200) then two = nil end
      if second and off < 95 and (not two or obs.tick - two < 360) then
        if not two then two = obs.tick say(obs, string.format("ROUTE a second one is near it: waited for at %.0f yards until they part", off)) end
        memory.route_two = two
        local b = off < 80 and field.back(obs, 30)
        if b and (b.x - g.x) ^ 2 + (b.y - g.y) ^ 2 > off * off then return go(obs, b) end
        if obs.moving then stand(obs) end
        return camp.consume(obs, true) or combat.upkeep(obs)
      end
      memory.route_two = two
      if memory.phase ~= "walk" then set_phase(obs, "walk") end
      return go(obs, { x = g.x, y = g.y, z = g.z })
    end
    -- Known and out of sight: to where it was last, and there a minute's wait for it to come round.
    -- Then it is given up and said: after a restart of the realm it lives on under another guid.
    if lost then
      if memory.route_lost ~= lost.guid then
        memory.route_lost, memory.route_wait = lost.guid, nil
        say(obs, string.format("ROUTE one seen alive at %.0f %.0f is out of sight: looked for before %s", lost.x, lost.y, stop.name))
      end
      if not near(obs, lost, 40) then
        memory.route_far = memory.route_far and obs.tick >= memory.route_far and memory.route_far or obs.tick
        if obs.tick - memory.route_far < 480 then
          if memory.phase ~= "walk" then set_phase(obs, "walk") end
          return go(obs, { x = lost.x, y = lost.y, z = lost.z })
        end
      end
      memory.route_wait = memory.route_wait and obs.tick >= memory.route_wait and memory.route_wait or obs.tick
      if near(obs, lost, 40) and obs.tick - memory.route_wait < 240 then
        if obs.moving then stand(obs) end
        return camp.consume(obs, true) or combat.upkeep(obs)
      end
      memory.route_known[lost.guid], memory.route_lost, memory.route_wait, memory.route_far = nil, nil, nil, nil
      say(obs, string.format("ROUTE the one seen at %.0f %.0f was not found again: given up", lost.x, lost.y))
      return
    end
    memory.route_far = nil
    if his and memory.route_foe then memory.route_foe = nil say(obs, "ROUTE clear: no such one alive on the runner's way") end
    -- And once a try from further in: one sees two hundred yards, the farthest crystals are two
    -- hundred and forty from where he is fetched to, and a Guardian from there came into the
    -- fight with him at 44% and thirteen of us alive (25 Dec 14:44:34).
    if his and stop.look and memory.route_looked ~= (memory.run and memory.run.n or 0) then
      if near(obs, stop.look, 8) then
        memory.route_ticks = (memory.route_ticks or 0) + 1
        if obs.moving then stand(obs) end
        if memory.route_ticks >= 12 then
          memory.route_ticks, memory.route_looked = nil, memory.run and memory.run.n or 0
          say(obs, "ROUTE looked at from further in: none alive there")
        end
        return
      end
      memory.route_ticks = nil
      if memory.phase ~= "walk" then set_phase(obs, "walk") end
      return go(obs, stop.look)
    end
  end
  -- One who must be alone and is not: off his ground, and there until he is (raid/standoff.lua).
  if memory.standoff then
    local kin = {}
    for _, u in ipairs(wb.foes and wb.foes(250) or {}) do if u.entry == memory.standoff.entry and not u.dead and u.x then kin[#kin + 1] = u end end
    local o = memory.standoff
    local what, p = include("raid/standoff").step(memory, obs, kin, function(y) return field.back(obs, y) end)
    if o.new then
      o.new = nil
      say(obs, string.format("STANDOFF off to %.0f %.0f, %.0f yards from the nearest of his kind", (o.p or obs).x, (o.p or obs).y, math.min(o.room or 0, 999)))
    end
    if what == "go" then if memory.phase ~= "walk" then set_phase(obs, "walk") end return go(obs, p) end
    if what == "stay" then
      if memory.phase ~= "ready" then set_phase(obs, "ready") end
      if (obs.tick - o.at) % 240 == 0 then say(obs, string.format("STANDOFF for %.0f s", (obs.tick - o.at) / 4)) end
      if obs.moving then stand(obs) end
      return camp.consume(obs, true) or combat.upkeep(obs)
    end
    say(obs, string.format("STANDOFF over after %.0f s", (obs.tick - o.at) / 4))
  end
  -- A boss that walks about is not let into another fight: Lucifron and his
  -- two guards came into the first pack of core hounds and it was over (10:44).
  -- He passes, or comes within reach and is taken by himself. Three minutes.
  -- Not when he stands in this very pack: before Gehennas and his two we stood
  -- the whole three minutes (12:41 to 12:44).
  -- Up already, from a try before: all of us to the side with ground first, and
  -- made ready there; the tanks go up from there.
  if stop.wait and stop.rooted and not near(obs, stop.wait, 5) and (memory.round or 0) < 480 then
    for _, u in ipairs(obs.units) do
      if u.entry == stop.boss and not u.dead and u.distance < 70 then
        memory.round = (memory.round or 0) + 1
        if memory.round == 1 then say(obs, stop.name .. " is up already: round to the south of him first") end
        if memory.phase ~= "walk" then set_phase(obs, "walk") end
        go(obs, stop.wait)
        return
      end
    end
  end
  if stop.clear and memory.cleared == stop.boss then   -- cleared before him: he and his, and nothing else
    pack, others = field.pack(obs, 45, function(u) return u.entry ~= stop.boss end)
  end
  local walker                                         -- one who walks about: where he is, every five seconds
  for _, u in ipairs(obs.units) do
    local s = is_boss(u.entry)
    if s and s.roams and u.hostile and not u.dead then
      walker = u
      if obs.tick - (memory.walker_told or -20) >= 20 or obs.tick < (memory.walker_told or 0) then
        memory.walker_told = obs.tick
        say(obs, string.format("%s at %.0f %.0f, %.0f yards%s", s.name, u.x, u.y, u.distance, u.moving and ", walking" or ""))
      end
      -- In reach: he is taken now, whatever else stands about.
      if u.distance <= 45 then pack, others = field.pack(obs, 45, function(v) return v.guid ~= u.guid end) end
    end
  end
  local with_him = false
  for _, u in ipairs(pack or {}) do with_him = with_him or is_boss(u.entry) end
  -- He of the whelps is taken with the raid counted whole, or not at all: shown
  -- to us a moment after a load, he was fetched with 26 of us (05:06).
  if with_him and stop.before and (not whole(obs) or passing(obs, stop)) then
    stand(obs)
    set_phase(obs, "ready")
    return camp.consume(obs, true) or combat.upkeep(obs)
  end
  -- Garr's nine came into a fight with a core hound 45 yards from him, and five
  -- that walk about after them (12:53). Short of him we stand until nothing
  -- has come by for forty seconds, three minutes at most without a fight.
  local fetching = false
  if stop.clear and memory.cleared ~= stop.boss and near(obs, stop, stop.clear) then
    -- What stands about his room is fetched to us, not only what walks by: two
    -- Molten Destroyers and an Annihilator 57 yards from Garr came into both
    -- fights (12:54, 13:02).
    local function his(u) return is_boss(u.entry) or (u.x - stop.x) ^ 2 + (u.y - stop.y) ^ 2 < (stop.own or 40) ^ 2 end
    local far, rest = field.pack(obs, 85, function(u) return skip(u) or his(u) end)
    for _, u in ipairs(far or {}) do if his(u) then far = nil break end end
    if not (walker and with_him) then pack, others, with_him = far, rest, false else far = nil end
    fetching = far ~= nil
    local c = memory.clearing
    if not c or c.boss ~= stop.boss or obs.tick < c.at then
      c = { boss = stop.boss, at = obs.tick, quiet = obs.tick }
      memory.clearing = c
      say(obs, string.format("%d yards short of %s: what walks about comes first", stop.clear, stop.name))
    end
    -- One that walked off from a pull is about still: the quiet begins when it may be pulled again.
    -- A Flesh Hunter let go so was left alone for ten minutes; it came into the fight with Moam at 97
    -- seconds, all twenty alive and he at 27%, and all were lost (27 Dec 00:23:30, 00:26:18).
    local stray = memory.walked_off and memory.skip and memory.skip[memory.walked_off]
    if stray and stray > obs.tick then c.quiet = obs.tick end
    if with_him then c.quiet, c.at = obs.tick, obs.tick
    elseif pack then
      c.quiet, c.at = obs.tick, obs.tick        -- pulled below, to where we stand
    elseif stop.sweep and not c.sweep and (obs.tick - c.quiet > 160 or obs.tick - c.at > 720) then
      -- Last before him, the side his blinks carry him to: a pack stood 93 yards
      -- east of Shazzrah, out of reach from where we clear (13:44).
      c.sweep, c.quiet, c.at = true, obs.tick, obs.tick
      say(obs, string.format("last round before %s, at %.0f %.0f", stop.name, stop.sweep.x, stop.sweep.y))
      stand(obs)
      return combat.upkeep(obs)
    elseif c.sweep and not near(obs, stop.sweep, 6) and obs.tick - c.at <= 720 then
      c.quiet = obs.tick
      set_phase(obs, "walk")
      return go(obs, stop.sweep)
    elseif obs.tick - c.quiet > (c.sweep and 40 or 160) or obs.tick - c.at > 720 then
      memory.cleared, memory.clearing = stop.boss, nil
      say(obs, "nothing walks about, going in to " .. stop.name)
    else
      stand(obs)
      set_phase(obs, "ready")
      return camp.consume(obs, true) or combat.upkeep(obs)
    end
  end
  if pack and not with_him and (not fetching or walker) and (memory.boss_wait or 0) < 720 then
    for _, u in ipairs(obs.units) do
      -- One a floor below or above is no matter (Golemagg, 25 yards under the way to Sulfuron).
      if is_boss(u.entry) and u.hostile and not u.dead and math.abs((u.z or obs.z) - obs.z) < 18 and (u.distance < 80 or field.gap(u, pack[1]) < 80) then
        memory.boss_wait = (memory.boss_wait or 0) + 1
        -- One who only stands there will not walk off: twenty seconds, not three
        -- minutes (Venoxis, 24 Dec 08:33). One known to walk about may be resting.
        local p = memory.boss_stood
        if not p or p.guid ~= u.guid or memory.boss_wait == 1 or (p.x - u.x) ^ 2 + (p.y - u.y) ^ 2 > 4 then memory.boss_stood = { guid = u.guid, x = u.x, y = u.y, from = memory.boss_wait }
        elseif memory.boss_wait - p.from >= 80 and not is_boss(u.entry).roams then
          memory.boss_wait = 720
          say(obs, string.format("%s only stands there: the next pack all the same", u.name or "the boss"))
          break
        end
        if memory.boss_wait % 80 == 1 then say(obs, string.format("%s is %.0f yards off: the next pack waits", u.name or "a boss", u.distance)) end
        stand(obs)
        set_phase(obs, "ready")
        return camp.consume(obs, true) or combat.upkeep(obs)
      end
    end
  end
  if pack then memory.boss_wait = nil end
  -- A big pack from close by: brought 45 yards, eighteen imps had the first
  -- tank to themselves for twelve seconds and killed it (10:33).
  if pack and #pack >= MANY and pack[1].distance > 29 then
    set_phase(obs, "walk")
    if not obs.moving then wb.approach(pack[1].guid, 27) end
    return
  end
  if pack then
    stand(obs)
    local patrol = field.patrol_near(pack, others or {}, obs)
    if patrol and (memory.patrol_wait or 0) < 160 then
      memory.patrol_wait = (memory.patrol_wait or 0) + 1
      return combat.upkeep(obs)
    end
    memory.patrol_wait = 0
    if with_him then
      -- Nobody goes to a boss without every buff: half a minute for the last
      -- of them, and no end while many lack one; but at the end of a march we
      -- cannot stand about, there it was asked before setting out.
      local lack = buffs.lacking(obs)
      if lack > 0 and (memory.buff_wait or 0) < (stop.from and 400 or stop.march and 40 or 120) or not stop.march and unbuffed(obs, stop.name) then
        memory.buff_wait = (memory.buff_wait or 0) + 1
        if memory.buff_wait == 1 then say(obs, string.format("before %s: %.0f%% lack a buff, waiting for it", stop.name, lack * 100)) end
        set_phase(obs, "ready")
        return buffs.run(obs) or combat.upkeep(obs)
      end
      memory.buff_wait = 0
      -- Every tank's line before a boss; at a careful one (Broodlord) no pull while a tank lacks
      -- Fortitude, Kings or the Mark, five minutes at most, and then it is said plainly.
      local lines, short = buffs.tanks(obs, function(n) return data.role[n] == "tank" end)
      local w = memory.tank_wait
      if not w or w.boss ~= stop.boss or obs.tick < w.tick then w = { boss = stop.boss, tick = obs.tick, told = -1000 } memory.tank_wait = w end
      if short and stop.careful and not memory.unbuffed and obs.tick - w.tick < 1200 then      -- "unbuffed" from our leader's owner lifts it
        if obs.tick - w.told >= 240 then w.told = obs.tick for _, l in ipairs(lines) do wb.log("TANK waiting " .. l) end end
        set_phase(obs, "ready")
        return buffs.run(obs) or combat.upkeep(obs)
      end
      for _, l in ipairs(lines) do wb.log(string.format("TANK %s %s%s", stop.name, l, short and stop.careful and " (pulled all the same after five minutes)" or "")) end
      memory.tank_wait = nil
      local by = {}
      for _, u in ipairs(others or {}) do
        if (u.x - stop.x) ^ 2 + (u.y - stop.y) ^ 2 < 40 ^ 2 then by[#by + 1] = u.name or tostring(u.entry) end
      end
      say(obs, string.format("%d within 40 of %s: %s; %.0f%% lack a buff", #by, stop.name, #by > 0 and table.concat(by, ", ") or "nobody", lack * 100))
    end
    memory.anchor = { x = obs.x, y = obs.y, z = obs.z }
    local at
    for _, u in ipairs(pack) do at = at or is_boss(u.entry) end
    memory.behind = field.back(obs, at and at.packed or RANGED_BACK) or memory.anchor
    at = is_boss(pack[1].entry)
    -- Others near this pack, and it no boss: fought farther back, where they do not notice us.
    if not at then
      local alone = data.alone[pack[1].entry]
      local by, wide = 0, alone or 40
      -- Behind a wall they count too: fifteen came round a corner to six Drones (24 Dec 15:51).
      local inside = {}
      -- Two of his kind who come together are one pack, and he was "alone" with the second nine
      -- yards from him: 19 dead (25 Dec 15:00:52). Of his kind only he himself is left out.
      for i, u in ipairs(pack) do
        inside[u.guid] = true
        if alone and i > 1 and u.entry == pack[1].entry and not u.dead then by = by + 1 end
      end
      -- His own kind from forty yards farther, for they walk: the next was 91 yards from him and
      -- coming, he was pulled with it at 88, it was in the fight in twelve seconds, and the two
      -- of them killed all twenty (25 Dec 14:52:24).
      for _, u in ipairs(wb.foes and wb.foes(alone and 160 or 90) or others or {}) do
        if not u.dead and not inside[u.guid] and u.x and field.gap(u, pack[1]) < (alone and u.entry == pack[1].entry and wide + 40 or wide) and math.abs((u.z or obs.z) - pack[1].z) < 25 and
           not is_boss(u.entry) and not data.never[u.entry] and not skip(u) then by = by + 1 end
      end
      -- One who patrols with others like him: until he is by himself, a minute at most.
      local w = memory.alone_wait
      if not w or obs.tick < w.tick or obs.tick - w.tick > 480 then w = { tick = obs.tick } end
      if alone and by > 0 and obs.tick - w.tick < 360 then
        if w ~= memory.alone_wait then say(obs, string.format("%d more within %d of %s: waited for until he is alone", by, wide, pack[1].name or "it")) end
        memory.alone_wait, memory.anchor, memory.behind = w, nil, nil
        set_phase(obs, "ready")
        -- From the next tick on the wait is held far off him, wherever he is met: asked only within the
        -- 130 yards of the field's middle, half B stood 143 from it, waited 54 yards from one with three
        -- more near, was set upon in four seconds, and all died (30 Dec 00:50:05).
        include("raid/standoff").begin(memory, obs, pack[1])
        -- Not waited for on the open ground he walks: at our place off it. He came to us at the
        -- ramp's top while we waited, and a second with him (24 Dec 21:30).
        for _, f in ipairs(ruins.open(here, obs)) do
          if (obs.x - f.x) ^ 2 + (obs.y - f.y) ^ 2 < f.wide ^ 2 and not near(obs, f.anchor, 6) then return go(obs, f.anchor) end
        end
        -- Nor within his reach: waited for at forty yards he came of himself in five seconds
        -- and the second with him (25 Dec 11:12). Back along our way until he is sixty-five off.
        local d = math.sqrt((pack[1].x - obs.x) ^ 2 + (pack[1].y - obs.y) ^ 2)
        if d < 65 then
          local b = field.back(obs, 30)
          if b and (b.x - pack[1].x) ^ 2 + (b.y - pack[1].y) ^ 2 > d * d then
            if memory.stood_off ~= w then memory.stood_off = w say(obs, string.format("%.0f yards from %s as we wait: back until sixty-five", d, pack[1].name or "it")) end
            return go(obs, b)
          end
        end
        if obs.moving then stand(obs) end
        return camp.consume(obs, true) or combat.upkeep(obs)
      end
      memory.alone_wait = nil
      -- Where the others stand goes by what he carries: out of a Thunderclap, inside a Shadow Storm.
      memory.pack_by = { guid = pack[1].guid, n = by }      -- how many others stand near this pack, for the rule on large packs
      local ranged = RANGED_BACK
      for name, yards in pairs(data.stand_off) do if camp.aura(pack[1].guid, name) then ranged = yards end end
      -- Eighty yards for one who must be alone: at forty, a second and a third Guardian walked into
      -- the fight after 31 and 107 seconds, three times running (24 Dec 17:31, 17:44, 17:54).
      local yards = (by > 0 or alone or here.apart) and (alone and 80 or APART) or 0
      -- Not for the small ones of a hall we march through: they never cease, and a step back there is a step lost.
      if small_one(pack[1].entry) then yards = 0 end
      -- Open ground that others walk (`open` in data.lua): whatever is pulled on it is fought at
      -- its one fixed place off it, however far, and that place does not move as kills are made.
      -- "Back along our trail" moved with us: deep in the Guardians' field it lay in the field,
      -- and a second Guardian walked into every fight there (24 Dec, four wipes).
      local home
      for _, f in ipairs(ruins.open(here, obs)) do
        -- Within a hundred yards only (220 until 25 Dec 03:19: led 195 yards back across the field,
        -- he brought three more Guardians into the fight, at 32 to 41 yards from the leader as they joined).
        -- Only while that place is near enough: from 342 and 363 yards the others ran back to it at
        -- once while the leader fetched him, the healers 41 to 60 yards from it as the fight began,
        -- and it was dead in sixteen and twenty-one seconds (25 Dec 01:04, 01:24). From 178 and 181 it held.
        if (pack[1].x - f.x) ^ 2 + (pack[1].y - f.y) ^ 2 < f.wide ^ 2 and (obs.x - f.anchor.x) ^ 2 + (obs.y - f.anchor.y) ^ 2 < (f.reach or 100) ^ 2 then home = f.anchor end
      end
      if home then
        local d = math.sqrt((pack[1].x - home.x) ^ 2 + (pack[1].y - home.y) ^ 2)
        memory.anchor, memory.behind = home, ranged > 0 and ruins.beyond(pack[1], home, ranged) or home
        say(obs, string.format("%s stands on open ground: fought at our place off it, %.0f yards back, the others %d behind", pack[1].name or "it", d, ranged))
      elseif yards > 0 or ranged ~= RANGED_BACK then
        local spot = yards > 0 and field.back(obs, yards)
        if not spot then spot, yards = memory.anchor, 0 end
        memory.anchor, memory.behind = spot, ranged > 0 and field.back(obs, yards + ranged) or spot
        say(obs, string.format("%d more within %d of %s: fought %d yards back, the others %d behind", by, wide, pack[1].name or "it", yards, ranged))
      end
    end
    if at and at.rooted then memory.anchor, memory.behind = at.wait, at.wait
    elseif at and at.stand and at.wait and not at.comes then memory.anchor, memory.behind = at.stand, at.wait end      -- `comes`: that place is for when he comes by himself, too far to fetch him to (14:57)
    -- One who must be alone is fought only at a place sixty yards from every other of his kind in
    -- sight: where our place has one nearer, a place farther back along our way is taken, and
    -- with none to be had the pull waits for him to walk on (a minute, then it goes as it is).
    if not at and data.dying[pack[1].entry] and memory.anchor and not obs.in_combat then
      local function nearest(p)
        local best
        for _, u in ipairs(wb.foes and wb.foes(150) or foes) do
          if not u.dead and u.guid ~= pack[1].guid and u.entry == pack[1].entry and u.x then
            local d = math.sqrt((u.x - p.x) ^ 2 + (u.y - p.y) ^ 2)
            if not best or d < best then best = d end
          end
        end
        return best
      end
      -- Where we stand first of all, when none of his kind is within a hundred yards of it: led
      -- eighty yards back from a raid that stood thirty-seven behind its leader, he stayed with
      -- the raid both times, the leader arrived alone, and the half fought in two places sixty
      -- yards apart (25 Dec 08:48, 08:57).
      do
        local p = { x = obs.x, y = obs.y, z = obs.z }
        local n = nearest(p)
        -- Sixty yards, not a hundred: with another 89 and 62 yards off a place farther back was
        -- taken, and led there he was lost both times (25 Dec 10:02, 10:46).
        if (not n or n >= 60) and (memory.anchor.x - p.x) ^ 2 + (memory.anchor.y - p.y) ^ 2 > 30 ^ 2 then
          memory.anchor, memory.behind = p, field.back(obs, RANGED_BACK) or p
          say(obs, string.format("%s is fought where we stand: the nearest of his kind is %s yards from it", pack[1].name or "he", n and string.format("%.0f", n) or "over 150"))
          memory.stood_for = pack[1].guid
        end
      end
      local d = memory.stood_for == pack[1].guid and 999 or nearest(memory.anchor)
      -- A hundred yards, not sixty: the others stand fourteen and up to forty yards behind our
      -- place, and a Guardian 68 yards from it was in the fight fifteen seconds on; our way back
      -- led towards him, the half being on its way out (25 Dec 06:20). And where we stand is a
      -- place too, when no place back will do.
      if d and d < 100 then
        local found
        for _, back in ipairs({ 80, 110, 140, 170 }) do
          local p = field.back(obs, back)
          local n = p and nearest(p)
          if p and (not n or n >= 100) then found = p memory.anchor, memory.behind = p, field.back(obs, back + RANGED_BACK) or p break end
        end
        if not found then
          local p = { x = obs.x, y = obs.y, z = obs.z }
          local n = nearest(p)
          if not n or n >= 100 then found = p memory.anchor, memory.behind = p, p end
        end
        local w = memory.kind_wait
        if not w or obs.tick < w.at or obs.tick - w.last > 40 then
          w = { at = obs.tick } memory.kind_wait = w
          say(obs, string.format("another %s %.0f yards from our place: %s", pack[1].name or "of his kind", d, found and "a place farther back is taken" or "no pull until he has walked on"))
        end
        w.last = obs.tick
        if not found and obs.tick - w.at < 240 then return stand(obs) end
      end
    end
    -- No pull goes out with a healer out of reach of the one who pulls: half a minute is waited
    -- for them, standing. Four blows kill a tank of 5,159; the healers were 41 to 48 yards off (01:04).
    do
      local far
      for _, h in ipairs(present(obs, obs.map)) do
        if data.role[h.name] == "healer" and not h.dead and not h.ghost and h.x and (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 > 28 ^ 2 then far = h.name end
      end
      local w = memory.heal_wait
      if far and not obs.in_combat then
        if not w or obs.tick < w.at or obs.tick - w.last > 40 then w = { at = obs.tick } memory.heal_wait = w say(obs, "no pull yet: " .. far .. " is out of reach of me") end
        w.last = obs.tick
        if obs.tick - w.at < 120 then return stand(obs) end
      end
    end
    -- Five and more that are no boss's: not fetched by one of us. All go to them together, so
    -- that each tank takes one as it comes and the healers have the first of us in reach. Our
    -- leader fetched six from 44 yards and was dead six seconds after the first reached it,
    -- three charges in 2.4 seconds (24 Dec 23:05).
    -- A boss is not fetched while a pack we were going to still lives beside the way: Ayamiss was
    -- called down with five of the hive thirty yards off, and they joined at eighteen seconds (24 Dec 23:48).
    if at and memory.together and obs.tick >= memory.together.last and obs.tick - memory.together.last < 80 then
      local u = find(obs.units, memory.together.guid)
      if u and not u.dead then memory.together.last = obs.tick return go(obs, u) end
    end
    -- Not with another pack within forty yards of it: gone to together beside its neighbours, a
    -- healer woke four more at twenty-eight seconds and twenty died (25 Dec 01:41). Such a pack is
    -- fetched back as before; the healers keep the puller in reach now.
    local beside = memory.pack_by and memory.pack_by.guid == pack[1].guid and memory.pack_by.n > 0
    -- Off unless the instance asks for it (`together`): in the hive it cost three wipes in three
    -- hours, each time others woke by whoever stood thirty yards from the leader (25 Dec 01:41,
    -- 01:43, 01:51), and what it was built against is met by the healers keeping the puller in reach.
    if here.together and not at and #pack >= 5 and not small_one(pack[1].entry) and not beside then
      local g = memory.together
      if not g or obs.tick < g.tick or obs.tick - g.last > 80 then      -- said once, whichever of them is nearest this tick
        g = { guid = pack[1].guid, tick = obs.tick }
        memory.together = g
        say(obs, string.format("%d in the pack of %s: we go to it together", #pack, pack[1].name or "it"))
      end
      g.last, g.guid = obs.tick, pack[1].guid
      local all, by = 0, 0
      for _, h in ipairs(present(obs, obs.map)) do
        if not h.dead and not h.ghost and h.x then
          all = all + 1
          if (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 < 18 ^ 2 then by = by + 1 end
        end
      end
      memory.anchor, memory.behind, memory.target = nil, nil, pack[1].guid
      if memory.phase ~= "walk" then set_phase(obs, "walk") end
      -- Within forty yards of them not a step more until three in four of us are beside us, half a minute at most.
      if pack[1].distance < 40 and by < all * 0.75 and obs.tick - (g.near or obs.tick) < 120 then
        g.near = g.near or obs.tick
        return stand(obs)
      end
      return go(obs, pack[1])
    end
    memory.pulling, memory.target = pack[1].guid, pack[1].guid
    if at then memory.pulled_boss, memory.pull_seen = pack[1].guid, obs.tick end
    memory.staging = at and at.stand and at.wait and not at.rooted and not at.comes and obs.tick or nil
    memory.pull_from = { guid = pack[1].guid, x = obs.x, y = obs.y, reach = math.max(45, pack[1].distance) }      -- 45: the reach of field.pack above
    say(obs, string.format("pulling %s, %d with it, %.0f yards", pack[1].name or tostring(pack[1].entry), #pack, pack[1].distance))
    return set_phase(obs, "pull")
  end
  if stop.talk and near(obs, stop, stop.wait and 90 or 40) and call_out(obs, stop) then return end
  if stop.strike and near(obs, stop, 40) and strike(obs, stop) then return end
  -- Out on his round. One who only passes here (Firemaw, 200 s a round) is waited for until he comes:
  -- "no Firemaw at its place, going on" ended the route on 27 Dec at 20:59 and at 21:26.
  -- Not without end: two rounds without a sight of him walking, and he is looked for (raid/fallen.lua).
  if near(obs, stop, 9) and (stop.passer == stop.boss and include("raid/fallen").walks(obs, stop, function(s) say(obs, s) end) or stop.roams and (memory.home_wait or 0) < 720
     or stop.lies and memory.at_him) then      -- he lies farther on: fetched from here, not gone to by all
    memory.home_wait = (memory.home_wait or 0) + 1
    if memory.home_wait == 1 then say(obs, stop.name .. " is out, waiting at his place") end
    stand(obs)
    set_phase(obs, "ready")
    return camp.consume(obs, true) or combat.upkeep(obs)
  end
  if stop.chest and (near(obs, stop, 5) or memory.chest and memory.chest.tries > 0 and near(obs, stop, 25) or memory.chest and memory.chest.near) and chest(obs, stop) then return end
  if stop.orb and near(obs, stop, 9) and not memory.orb then return orb.begin(obs, say) end
  -- Nor is one passed by who stands farther off than the nearest twenty-four: forty of ours and their pets
  -- were nearer than Firemaw, 105 yards away (27 Dec 20:59). He is walked up to, and not turned back from.
  if near(obs, stop, 9) or memory.far_boss then
    local far = include("raid/fallen").seen(obs, stop)
    if far and (far.distance or 0) > 9 then
      if memory.far_boss ~= far.guid then memory.far_boss = far.guid say(obs, string.format("%s is not at his place, he stands %.0f yards from me: to him", stop.name, far.distance or 0)) end
      set_phase(obs, "walk")
      return go(obs, far)
    end
    memory.far_boss = nil
  end
  if near(obs, stop, 9) then
    -- Here he is, come this very moment (Arlokk at her gong, 24 Dec 10:27): not passed by.
    -- Only here: seen from farther off he is walked up to (Jin'do, 47 yards, two minutes stood).
    for _, u in ipairs(obs.units) do if u.entry == stop.boss and not u.dead then return stand(obs) end end
    memory.home_wait = nil
    say(obs, string.format(stop.boss < 0 and "at %s, going on" or "no %s at its place, going on", stop.name))
    if stop.boss < 0 then memory.run.down = memory.run.down or {} memory.run.down[stop.boss] = true end      -- its march is over
    memory.stop = memory.stop + 1
    return
  end
  -- To a place beside ground that kills: only by a way that keeps off it.
  if stop.chest and memory.way ~= "clear" then
    local ok, why = way_clear(obs, stop)
    if ok == nil then set_phase(obs, "ready") return stand(obs) end
    if not ok then
      if obs.tick - (memory.way_told or -999) > 240 or obs.tick < (memory.way_told or 0) then
        memory.way_told = obs.tick
        say(obs, string.format("not going to %s: %s", stop.name, tostring(why)))
      end
      set_phase(obs, "ready")
      return stand(obs)
    end
    memory.way = "clear"
    say(obs, string.format("the way to %s keeps off the coals", stop.name))
  end
  if march and hush(obs) then set_phase(obs, "walk") if obs.moving then stand(obs) end return end
  -- A minute standing on the walk: said, so that somebody looks.
  memory.still = obs.moving and 0 or (memory.still or 0) + 1
  if memory.still == 240 then say(obs, string.format("no way on to %s from %.0f %.0f %.0f", stop.name, obs.x, obs.y, obs.z)) memory.still = 0 end
  set_phase(obs, "walk")
  go(obs, stop)
end

-- Nobody who can mend or raise is left standing, and no tank: it is over.
-- One of ours lives in here who can raise, of whatever role.
local function raiser(obs)
  if not obs.dead and not obs.ghost and raise.can(obs.class) then return true end
  local class = {}
  local r = rawget(wb, "roster") and wb.roster()
  for _, m in ipairs(r and r.members or {}) do if m.name then class[string.lower(m.name)] = m.class end end
  for _, h in ipairs(present(obs, here.map)) do
    if not h.dead and not h.ghost and raise.can(class[h.name]) then return true end
  end
  return false
end
local function lost(obs)
  if obs.map ~= here.map or not memory.run.at then return false end
  local up, healer = 0, false
  for _, h in ipairs(present(obs, here.map)) do
    if not h.dead and not h.ghost then
      up = up + 1
      if data.role[h.name] == "healer" then healer = true end
    end
  end
  -- One healer left, raising them one by one into what killed the rest: two
  -- minutes went that way (21:14). Fewer than five for twenty seconds is over.
  if up >= 5 or not obs.dead and not obs.ghost then memory.few_since = nil
  else memory.few_since = memory.few_since and obs.tick >= memory.few_since and memory.few_since or obs.tick end
  if memory.few_since and obs.tick - memory.few_since > 80 then memory.few_since = nil return true end
  return not healer and (obs.dead or up < 5)
end

-- One who fought us is himself again: out of the fight, whole, and still for
-- three seconds. Until then the server lets nobody in, and with none of ours
-- left inside he never walks home: twenty raised outside stood before a shut
-- door (24 Dec 08:11). Whoever fetches the dead waits for this word.
local function homes(obs)
  memory.away = memory.away or {}
  -- Lying dead we say it of any boss in view who stands there whole, once each time:
  -- Hakkar stood at home and nobody was fetched, five minutes (24 Dec 12:02).
  if not obs.dead then memory.home_said = nil else memory.home_said = memory.home_said or {} end
  -- Dead, farther than the list of those about us goes: General Rajaxx stood whole at his place,
  -- 73 yards from the leader's body, and nobody was fetched for three minutes (24 Dec 14:44).
  local list = {}
  for _, u in ipairs(obs.units) do list[#list + 1] = u list[u.guid or ""] = true end
  for _, u in ipairs(obs.dead and wb.foes and wb.foes(150) or {}) do if not list[u.guid] and is_boss(u.entry) then list[#list + 1] = u end end
  for _, u in ipairs(list) do
    local was = memory.away[u.guid]
    if not is_boss(u.entry) then
    elseif u.dead then memory.away[u.guid] = nil
    elseif u.in_combat then memory.away[u.guid] = { x = u.x, y = u.y, at = obs.tick }
    elseif not was and obs.dead and not memory.home_said[u.guid] then
      memory.away[u.guid] = { x = u.x, y = u.y, at = obs.tick }
    elseif was then
      -- (Jin'do stood at home with 319,386 of 319,800, and nobody was fetched, 24 Dec 10:58.)
      if u.health < u.max_health * 0.99 or obs.tick < was.at or (u.x - was.x) ^ 2 + (u.y - was.y) ^ 2 > 1 then
        was.x, was.y, was.at = u.x, u.y, obs.tick
      elseif obs.tick - was.at >= 12 then
        memory.away[u.guid] = nil
        if obs.dead then memory.home_said[u.guid] = true end
        say(obs, string.format("boss home: %s at %.0f %.0f", u.name or is_boss(u.entry).name, u.x, u.y))
      end
    end
  end
end

local function lead(obs, foes)
  homes(obs)
  -- Deaths, as each is heard of.
  for _, h in ipairs(present(obs)) do
    if h.dead and not h.counted then h.counted = true count("deaths") say(obs, h.name .. " is dead")
    elseif not h.dead and not h.ghost then h.counted = nil end
  end
  -- A boss who died out of our leader's sight, on the word of one who sees the body (raid/fallen.lua).
  for _, d in ipairs(include("raid/fallen").news(here)) do
    count("bosses")
    wb.log(string.format("SEEN DEAD %s by %s", d.name, d.by))
    say(obs, "boss down " .. d.name)
  end
  -- Down without a try (11:53, between two): no wipe, but a word for whoever
  -- fetches us: fifteen dead for twenty seconds and fewer than five alive, told every three
  -- minutes. With more alive it is no such case: at sixteen dead and twenty-four standing the
  -- line had all forty raised from outside (25 Dec 21:56).
  local down = (obs.dead or obs.ghost) and 1 or 0
  local up = 1 - down
  for _, h in ipairs(present(obs)) do if h.dead or h.ghost then down = down + 1 else up = up + 1 end end
  if memory.begun or memory.fighting or down < 15 or up >= 5 then memory.down_since = nil
  else
    memory.down_since = memory.down_since and obs.tick >= memory.down_since and memory.down_since or obs.tick
    local told = memory.down_told
    if obs.tick - memory.down_since > 80 and not (told and obs.tick >= told and obs.tick - told < 720) then
      memory.down_told = obs.tick
      say(obs, string.format("regroup needed: %d dead, no try begun", down))
    end
    -- Counted lost with four still fighting, the try was over, the phase went on to "ready", and as the last
    -- fell there was no try left to lose: twenty lay there three minutes until released by hand (30 Dec
    -- 01:54:43 to 01:58:33). The same forty seconds as after a try (below), and only where we walk in again.
    if up == 0 and #foes == 0 and here.walk_back and obs.dead and obs.map == here.map and memory.phase ~= "lost" and memory.phase ~= "wipe"
       and obs.tick - memory.down_since > 160 then
      say(obs, "RELEASE: all dead and no try begun: released, and we walk in")
      set_phase(obs, "wipe")
    end
  end
  -- Only a try that has begun can be lost: raised one by one afterwards, the
  -- few on their feet are no second wipe (11:37, three told for one).
  -- And not while an enemy still fights the last of us, two minutes at most:
  -- the word fetches help from outside, which raised us in front of a living
  -- boss (16:09), and he died to people who had no business being up.
  local gone = (memory.begun or memory.fighting) and lost(obs) and memory.phase ~= "wipe" and memory.phase ~= "lost"
  if not gone then memory.lost_at = nil
  elseif not memory.lost_at or obs.tick < memory.lost_at then memory.lost_at = obs.tick end
  -- Nor with the fight over and one alive who can raise: Chromaggus lay dead, a paladin and a druid of our tanks
  -- stood by him, the raid was called lost in the same tick, and the thirty-eight dead released before either had
  -- begun (31 Dec 00:44:11 to 00:44:33).
  if gone and #foes == 0 and raiser(obs) then
    if not memory.raiser_told then memory.raiser_told = true say(obs, "few of us are up and one of them can raise: not lost") end
    gone = false
  elseif memory.begun or memory.fighting then memory.raiser_told = nil end
  if gone and (#foes == 0 or obs.tick - memory.lost_at > 480) then
    memory.lost_at = nil
    count("wipes")
    -- The map is loaded anew once we are all outside, every creature with a new id: the one hunted
    -- on the runner's way is no longer known by his.
    memory.route_known, memory.route_lost, memory.route_wait, memory.route_far = nil, nil, nil, nil
    set_phase(obs, "lost")
    memory.fighting, memory.target, memory.holds, memory.anchor, memory.behind = nil, nil, nil, nil, nil
    finish(obs, "wipe")
    memory.bot_wiped = true
    memory.begun, memory.fought = nil, nil   -- the next try waits for everyone at the door again
    memory.run.over = true                   -- and is a run of its own
  end
  if memory.phase == "lost" then
    -- Called lost with some of ours alive, none of them a healer, and no fight: the dead release
    -- after twenty seconds, not ten minutes. Eleven stood alive by Moam at 1% and nine lay there
    -- ten minutes, the watcher outside waiting for a wipe's signs (25 Dec 07:45).
    local alive = 0
    for _, h in ipairs(present(obs, here.map)) do if not h.dead and not h.ghost then alive = alive + 1 end end
    if not lost(obs) then set_phase(obs, "ready")
    elseif alive > 0 and #foes == 0 and obs.tick - memory.since > 80 then
      say(obs, string.format("RELEASE: lost with %d alive and no healer among them: the dead release and walk in", alive))
      set_phase(obs, "wipe")
    -- All dead: whoever has a stone was up within eighteen seconds (four wipes of 29 and 30 Dec), so after forty
    -- nobody comes. Three times that night all twenty lay there until released by hand. Only where
    -- our ghosts have walked in by themselves (`walk_back`): elsewhere help from outside is waited for as before.
    elseif alive == 0 and #foes == 0 and here.walk_back and obs.tick - memory.since > 160 then
      say(obs, "RELEASE: all dead and nobody got up: released, and we walk in")
      set_phase(obs, "wipe")
    elseif obs.tick - memory.since > 2400 then set_phase(obs, "wipe") end
  end
  form(obs)
  if obs.dead or obs.ghost then
    -- A dead leader still says what to hit and when it is over: with nobody
    -- to say it, 23 stood by while one held the enemy (10:18, Molten Core).
    if obs.dead and obs.map == here.map and memory.phase ~= "lost" and memory.phase ~= "wipe" then
      if #foes > 0 then
        memory.target = (kill_order(foes) or {}).guid
        assign(obs, foes)
        trace(obs, foes)
        set_phase(obs, "fight")
      elseif memory.phase == "pull" or memory.phase == "fight" or memory.phase == "walk" then
        memory.target, memory.holds = nil, nil
        set_phase(obs, "ready")
      end
    end
    return dead(obs)
  end
  if memory.phase == "lost" then   -- the last of us up: fight on where we stand, or wait for help
    if #foes > 0 then return hold(obs, foes, {}, tank_guids(obs)) end
    return stand(obs)
  end
  -- The word to release stands until nobody lies dead inside, a minute at most.
  if memory.phase == "wipe" then
    local lying = 0
    for _, h in ipairs(present(obs, here.map)) do if h.dead and not h.ghost then lying = lying + 1 end end
    if obs.tick - memory.since < 240 and (lying > 0 or obs.tick - memory.since < 20) then
      if #foes > 0 then return hold(obs, foes, {}, tank_guids(obs)) end
      return stand(obs)
    end
    set_phase(obs, obs.map == here.map and "ready" or "gather")
  end
  if obs.map == here.map then return lead_inside(obs, foes) end
  if #foes > 0 then
    memory.target = kill_order(foes).guid
    assign(obs, foes)
    set_phase(obs, "fight")
    return hold(obs, foes, memory.holds, tank_guids(obs))
  end
  memory.target, memory.holds = nil, nil
  if obs.map ~= here.map and memory.run.at and not memory.begun then memory.run.at = nil end
  if obs.map ~= here.outside.map then return combat.upkeep(obs) end
  if memory.phase == "enter" then
    -- Minutes at a door that let nobody in, and not a word (24 Dec 08:11).
    local waited = obs.tick - memory.since
    if waited > 0 and waited % 120 == 0 then
      say(obs, string.format("still outside: the door has not let us in for %d s (the client's log says why: transfer refused)", waited / 4))
    end
    return through(obs, here.outside.door, here.outside.meet)
  end
  set_phase(obs, "gather")
  if not near(obs, here.outside.meet, 6) then return go(obs, here.outside.meet) end
  local at, have = 0, grouped()
  for _, h in ipairs(present(obs, obs.map)) do
    if have[h.name] and not h.dead and not h.ghost and (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 < 40 ^ 2 then at = at + 1 end
  end
  local shut = include("raid/opens").shut(obs, memory.instance or data.place)
  if shut then
    if obs.tick % 240 == 0 then say(obs, string.format("the door is shut to us for %.0f s yet, %d of %d here and grouped", shut, at + 1, #data.members)) end
    return camp.consume(obs, true) or combat.upkeep(obs)
  end
  if at + 1 >= (memory.start and 1 or data.need) then
    say(obs, string.format("going in with %d", at + 1))
    return set_phase(obs, "enter")
  end
  if obs.tick % 240 == 0 then say(obs, string.format("gathering: %d of %d here and grouped, %d heard from", at + 1, #data.members, #present(obs) + 1)) end
  return camp.consume(obs, true) or combat.upkeep(obs)
end

-- ------------------------------------------------------------- following

-- A thing that slows all about it (data.lua, `device`): the rogues switch it
-- off, the first the nearest, the second the next. Three tries at each. Only
-- from Stealth (refused with 94, 18:30), which these things do not slow: so
-- they do not fight in there, and hide again when they can.
--
-- While a boss is fought among them (data.lua, `quiet`): the first rogues living each keep one off
-- for the whole fight, hidden, and strike nobody; the rest fight.
local function quieten(obs, foes, entry)
  local l = memory.orders
  if not l or l.map ~= obs.map or l.phase ~= "fight" and l.phase ~= "pull" then return nil end
  -- By himself being up, not by our leader's place alone: he was met 31 yards short of it, the
  -- leader gave out where he stood as the place, and all three went off to strike (25 Dec 19:48).
  local s = staged(l)
  if not (s and s.quiet) then
    for _, u in ipairs(foes) do local b = is_boss(u.entry) if b and b.quiet and not u.dead then s = b end end
  end
  if not (s and s.quiet) and memory.quiet and memory.quiet_seen and obs.tick >= memory.quiet_seen and obs.tick - memory.quiet_seen < 40 then
    for _, b in ipairs(here.stops) do if b.quiet then s = b end end
  end
  if not s or not s.quiet or memory.run and memory.run.down and memory.run.down[s.boss] then return nil end
  local mine = 1
  for _, m in ipairs(allies.list(obs, 100)) do
    if m.class == 4 and not m.dead and m.guid < obs.guid then mine = mine + 1 end
  end
  local place = s.quiet[mine]
  if not place then return nil end
  for _, u in ipairs(foes) do if u.target == obs.guid and u.distance < 6 then return nil end end
  if not camp.aura(obs.guid, "Stealth") then
    if not obs.in_combat then return camp.press(obs, "Stealth") or nil end
    if not camp.known("Vanish") or memory.vanished and obs.tick >= memory.vanished and obs.tick - memory.vanished < 480 then return nil end
    if camp.press(obs, "Vanish") then memory.vanished = obs.tick return true end
    return nil
  end
  if obs.attacking then wb.stop_attack() end
  if memory.quiet ~= mine then
    memory.quiet = mine
    say(obs, string.format("from %.0f %.0f I keep the devices off while he is fought", place.x, place.y))
  end
  memory.quiet_seen = obs.tick
  memory.devices, memory.quiet_off = memory.devices or {}, type(memory.quiet_off) == "table" and memory.quiet_off or {}
  local pick
  for _, o in ipairs(obs.objects or {}) do
    if o.entry == entry and o.x and (o.x - place.x) ^ 2 + (o.y - place.y) ^ 2 < 18 ^ 2 then
      local off = memory.quiet_off[o.guid]
      if o.ready and off then
        wb.log(string.format("DEVICE at %.0f %.0f on again after %.0f s", o.x, o.y, (obs.tick - off) / 4))
        memory.quiet_off[o.guid] = nil
      elseif not o.ready and not off then
        wb.log(string.format("DEVICE at %.0f %.0f is off", o.x, o.y))
        memory.quiet_off[o.guid] = obs.tick
      end
      local t = memory.devices[o.guid]
      -- One just pressed is given its two seconds; of two rogues at the same ones each begins at another end.
      if o.ready and not (t and obs.tick >= t.at and obs.tick - t.at < 7) and
         (not pick or (mine % 2 == 1) == (o.guid < pick.guid)) then pick = o end
    end
  end
  if not near(obs, place, 3) then go(obs, { x = place.x, y = place.y, z = l.z or obs.z }) return true end
  if obs.moving then stand(obs) return true end
  if obs.casting_spell and obs.casting_spell ~= 0 then return true end
  if pick then
    local t = memory.devices[pick.guid] or { n = 0 }
    t.n, t.at = t.n + 1, obs.tick
    memory.devices[pick.guid] = t
    wb.log(string.format("DEVICE at %.0f %.0f, try %d, in the fight", pick.x, pick.y, t.n))
    camp.press(obs, "Disarm Trap", pick.guid)
  end
  return true
end
local function disarm(obs, foes)
  if obs.class ~= 4 or obs.map ~= here.map then return false end
  local entry
  for _, s in ipairs(here.stops) do entry = entry or s.device end
  if not entry or not camp.known("Disarm Trap") then return false end
  if quieten(obs, foes, entry) then return true end
  local hidden = camp.aura(obs.guid, "Stealth")
  for _, u in ipairs(foes) do if is_boss(u.entry) and not hidden or u.target == obs.guid and u.distance < 6 then return false end end
  -- What it does (22247): four fifths off all walking and casting, and a blow
  -- where there were five. So this is the rogues' whole work in there. Hidden
  -- while the raid still gathers: once in the hall something is on them at once.
  local l = memory.orders
  local on = marching(obs, {}) ~= nil
  -- At him too: three of them reach where he is fought.
  for _, s in ipairs(here.stops) do
    on = on or s.device and s.march and ruins.past(s.march, obs) and (near(obs, s, s.march.near) or s.stand and near(obs, s.stand, 45)) and not (memory.run and memory.run.down and memory.run.down[s.boss])
  end
  local before = false
  if not on and l and l.phase ~= "fight" and l.phase ~= "pull" then
    for _, s in ipairs(here.stops) do before = before or s.march and s.device and near(obs, s.march, 75) end      -- as far as the ramp, where the first one stands
  end
  -- And about the place where we wait for one to be fetched, as long as nothing fights us: with Broodlord dead nobody kept them
  -- off any more, and before Firemaw all forty walked and cast at a fifth (1 Jan 2027, three wipes on the pack by his corner).
  local calm = not on and not before and not obs.in_combat and #foes == 0 and l and l.phase == "pull" and l.map == obs.map and l.behind and l.behind.x and l.behind or nil
  if not (on or before or calm) then return false end
  if not hidden then
    if obs.in_combat then
      if not on then return false end
      -- Vanish spent: no blow at anything, by our leader's side. What we do not
      -- strike forgets us, and out of the fight we hide again (19:57).
      if not camp.known("Vanish") or memory.vanished and obs.tick >= memory.vanished and obs.tick - memory.vanished < 480 then
        for _, u in ipairs(foes) do if u.target == obs.guid and u.distance < 8 then return false end end
        if not (l and l.map == obs.map and not l.down) then return false end
        if obs.attacking then wb.stop_attack() end
        if not near(obs, l, 9) then go(obs, combat.spot(obs, l, 5)) elseif obs.moving then stand(obs) end
        return true
      end
      if camp.press(obs, "Vanish") then memory.vanished = obs.tick return true end
      return false
    end
    if before and obs.health < obs.max_health * 0.9 then return false end
    return camp.press(obs, "Stealth") or false
  end
  if before and l.phase ~= "walk" then return false end   -- the raid still gathers
  memory.devices = memory.devices or {}
  -- Those that reach our leader first (20 yards), then those ahead.
  -- One beside a boss who sleeps is let be until he fights: a rogue went to it
  -- alone, was struck dead, and he was loose among the healers for forty
  -- seconds before a tank had him (04:11).
  local roused = false
  for _, u in ipairs(foes) do roused = roused or is_boss(u.entry) ~= nil and is_boss(u.entry) ~= false end
  local function asleep_by(o)
    if roused then return false end
    for _, s in ipairs(here.stops) do
      if s.device and s.boss > 0 and not (memory.run and memory.run.down and memory.run.down[s.boss]) and near(o, s, 27) then return true end
    end
    return false
  end
  local open = {}
  for _, o in ipairs(obs.objects or {}) do
    if o.entry == entry and o.ready and not asleep_by(o) then
      local gap = calm and field.gap(o, calm) or l and l.map == obs.map and field.gap(o, l) or o.distance
      -- No farther ahead than the healers reach: 45 yards out all four were
      -- bitten to death within the minute, and nobody switched off the rest (20:27).
      if gap < (before and 65 or 32) then open[#open + 1] = { o = o, rank = (gap < 24 and 0 or 100) + o.distance } end
    end
  end
  table.sort(open, function(a, b) return a.rank < b.rank end)
  local mine = 1
  for _, m in ipairs(allies.list(obs, 60)) do
    if m.class == 4 and not m.dead and m.guid < obs.guid then mine = mine + 1 end
  end
  local pick = open[mine] or open[1]
  -- The one begun is finished, though another comes nearer meanwhile.
  for _, c in ipairs(open) do if c.o.guid == memory.device and c.o.distance < 12 then pick = c end end
  local o = pick and pick.o
  memory.device = o and o.guid
  if not o and calm then return false end
  if not o then      -- none in sight: hidden beside our leader, not out among them
    if l and l.map == obs.map then
      if not near(obs, l, 10) then go(obs, combat.spot(obs, l, 5)) elseif obs.moving then stand(obs) end
      return true
    end
    return false
  end
  -- It is reached from twenty yards. They walked up to each, in among the pack that is about it,
  -- lost their hiding there, and switched off three in three minutes: fourteen of us could not
  -- walk out of the fire (25 Dec 19:17). Only where it is not seen from afar are they beside it.
  local t = memory.devices[o.guid] or { n = 0, at = -99 }
  for _, p in ipairs(obs.presses or {}) do
    if p.stage == "failed" and (p.reason == 47 or p.reason == 97) and (p.age or 9) < 1 and memory.device_try == o.guid and o.distance > 4 then t.close = true memory.devices[o.guid] = t end
  end
  if o.distance > (t.close and 4 or 18) then
    if not obs.moving then wb.approach(o.guid, t.close and 3 or 16) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if obs.tick >= t.at and obs.tick - t.at < 7 then return true end
  t.n, t.at = t.n + 1, obs.tick
  memory.devices[o.guid], memory.device_try = t, o.guid
  wb.log(string.format("DEVICE at %.0f %.0f, try %d", o.x or 0, o.y or 0, t.n))
  camp.press(obs, "Disarm Trap", o.guid)
  return true
end

-- One who is fetched from his place (data.lua, `before`) sleeps until his tank
-- goes: a rogue at a device, a mage and a tank after whelps each woke him, and
-- three tries were over before they began (04:11, 05:25, 06:26). Nobody else
-- comes within 33 yards of him; whoever is there goes back to our place.
local function keep_off(obs)
  if obs.map ~= here.map then return false end
  for _, u in ipairs(obs.units) do
    local s = is_boss(u.entry)
    if s and s.before and s.wait and not u.dead and not u.in_combat and not (u.target and string.find(u.target, "[^0]")) then
      local d = math.sqrt((u.x - obs.x) ^ 2 + (u.y - obs.y) ^ 2)
      if d < 33 and math.abs((u.z or obs.z) - obs.z) < 8 then memory.kept_off = obs.tick end
      -- (Ossirian's rule kept a name here, and three tanks' policies stopped at each look, 25 Dec 16:54.)
      local k = type(memory.kept_off) == "number" and memory.kept_off or nil
      if k and (obs.tick < k or obs.tick - k > 40 or d > 38) then k, memory.kept_off = nil, nil end
      if not k then return false end
      if obs.attacking then wb.stop_attack() end
      go(obs, s.wait)
      return true
    end
  end
  return false
end

-- What each of us did with a boss's time, said once when he is done or we are:
-- a hunter walked through half a fight without a shot, and nobody saw it.
local function hours(obs, foes)
  local t, on = memory.hours, nil
  if t and obs.tick < t.seen then t = nil end
  if not obs.dead and not obs.ghost then for _, u in ipairs(foes) do if is_boss(u.entry) then on = u end end end
  if on then
    if t and t.boss ~= on.entry then t = nil end
    t = t or { boss = on.entry, name = on.name, all = 0, cast = 0, walk = 0 }
    t.all, t.seen = t.all + 1, obs.tick
    if obs.moving then t.walk = t.walk + 1
    elseif obs.casting_spell or wb.channeling and wb.channeling() then t.cast = t.cast + 1 end
  elseif t and obs.tick - t.seen > 20 then
    if t.all >= 40 then
      wb.log(string.format("HOURS %s seconds=%.0f walking=%.0f%% casting=%.0f%%", t.name or t.boss, t.all / 4, t.walk / t.all * 100, t.cast / t.all * 100))
    end
    t = nil
  end
  memory.hours = t
end

-- The fight is over and the ground still burns: hurt twice within four seconds
-- with nobody at us, off that spot, ten yards, each time another way. One died
-- so with the boss already dead (Jeklik, 24 Dec 09:01).
-- And what burns on our own body is no ground: an aura of damage laid on us (effect 6) goes where we go, one of a place is
-- effect 27. With Chromaggus dead his Ignite Flesh burned on for 30 seconds, all walked ten yards off at each of its blows,
-- the healers broke every cast for it (21 of 50 heals came through, 148 of 151 in the fight), and sixteen died (2 Jan 2027).
local function embers(obs, foes)
  local function carried()
    local mine = false
    for _, a in ipairs(wb.auras(obs.guid) or {}) do
      local f = a.harmful and wb.spell(a.spell)
      for i = 1, 3 do
        local kind = f and f.auras and f.auras[i]
        if kind == 3 or kind == 53 or kind == 89 then      -- damage by and by, a leech, damage by the hundredth
          if f.effects and f.effects[i] == 27 then return false end
          mine = true
        end
      end
    end
    return mine
  end
  local e = memory.embers
  -- The Plague is carried, not stood in: five steps "off it" took one away from every healer.
  if #foes > 0 or obs.dead or obs.ghost or e and obs.tick < e.tick or camp.aura(obs.guid, "Plague") or carried() then memory.embers = nil return false end
  e = e or { hp = obs.health, turn = place_in(data.members, me) }
  if obs.health < e.hp - obs.max_health * 0.05 then
    if not e.to and not e.tries and e.hurt and obs.tick - e.hurt <= 16 then e.tries = 0 end
    e.hurt = obs.tick
  end
  e.hp, e.tick, memory.embers = obs.health, obs.tick, e
  -- Only to where a whole and short way leads, and within a healer's reach if one is about. One way
  -- is asked for at a time and answered a tick later; eight looked at, and we stay for this time.
  if e.tries and not e.to then
    if not e.cand then
      local healers = {}
      for _, u in ipairs(allies.list(obs, 60)) do
        if not u.dead and u.name and data.role[string.lower(u.name)] == "healer" and u.x then healers[#healers + 1] = u end
      end
      while not e.cand and e.tries < 8 do
        e.turn, e.tries = e.turn + 1, e.tries + 1
        local p = { x = obs.x + 10 * math.cos(e.turn * 2.4), y = obs.y + 10 * math.sin(e.turn * 2.4), z = obs.z }
        local seen = #healers == 0 or role == "healer"
        for _, u in ipairs(healers) do if (u.x - p.x) ^ 2 + (u.y - p.y) ^ 2 < 35 ^ 2 then seen = true end end
        if seen then e.cand = top_ground(obs, p) end
        if e.cand and here.lava and obs.map == here.map and not lava.dry(e.cand.x, e.cand.y, e.cand.z) then e.cand = nil end
      end
    end
    if not e.cand then e.tries = nil return false end
    if rawget(wb, "path") then
      local way, why = wb.path(e.cand.x, e.cand.y, e.cand.z)
      if not way and why and string.find(why, "planning") then return true end
      if not way or way.partial or (way.length or 99) > 20 then e.cand = nil return true end
    end
    e.to, e.by, e.cand, e.tries = e.cand, obs.tick + 16, nil, nil
    say(obs, "the ground burns here: off it")
  end
  if not e.to then return false end
  if near(obs, e.to, 2) or obs.tick > e.by then e.to = nil stand(obs) return false end
  go(obs, e.to)
  return true
end

-- Left behind and standing: from where we are no way is known (three stood on
-- one spot for a minute, 52 yards back, 24 Dec 09:13). Ten yards off it, each
-- time another way, and on from there.
local function unstick(obs, foes, o)
  -- A known way off a piece of ground the walking map joins to nothing (`ways_out` in data.lua):
  -- plain steps one after another, each begun when the last has landed, and nothing between.
  local w = memory.way_out
  if w and (obs.tick < w.tick or obs.tick - w.tick > 240 or obs.dead or obs.ghost or obs.in_combat) then w, memory.way_out = nil, nil end
  if w then
    local p = w.steps[w.i]
    if near(obs, p, 1.5) then
      w.i, w.tick = w.i + 1, obs.tick
      p = w.steps[w.i]
      if not p then memory.way_out, memory.stuck = nil, nil say(obs, "off the island by the known way") return false end
    end
    if not obs.moving then wb.step(p.x, p.y, p.z) end
    return true
  end
  local k = memory.stuck
  if k and obs.tick < k.tick then k = nil end
  if not o or o.down or #foes > 0 or obs.in_combat or obs.dead or obs.ghost or o.map ~= obs.map or field.gap(obs, o) < 30 then memory.stuck = nil return false end
  -- In our place while one is fetched: nobody is left behind there (each stepped aside every ten seconds).
  if o.phase == "pull" and o.behind and near(obs, o.behind, 14) then memory.stuck = nil return false end
  k = k or { x = obs.x, y = obs.y, since = obs.tick, n = place_in(data.members, me) }
  k.tick, memory.stuck = obs.tick, k
  if k.to then
    if near(obs, k.to, 2) or obs.tick > k.by then k.to, k.x, k.y, k.since = nil, obs.x, obs.y, obs.tick return false end
    go(obs, k.to)
    return true
  end
  if obs.casting_spell or camp.aura(obs.guid, "Drink") or camp.aura(obs.guid, "Food") or (obs.x - k.x) ^ 2 + (obs.y - k.y) ^ 2 > 9 then k.x, k.y, k.since = obs.x, obs.y, obs.tick return false end
  if obs.tick - k.since < 32 then return false end
  -- Rooted out of any fight, for good: two were left so when a Gurubashi Berserker
  -- died (24 Dec). No step helps, a new login does: said each minute, for whoever watches.
  if obs.rooted then
    if not k.told or obs.tick - k.told >= 240 then
      k.told = obs.tick
      say(obs, string.format("ROOTED at %.0f %.0f %.0f for %d s: needs a new login", obs.x, obs.y, obs.z, (obs.tick - k.since) / 4))
    end
    return false
  end
  for _, out in ipairs(here.ways_out or {}) do
    if wb.step and (obs.x - out.x) ^ 2 + (obs.y - out.y) ^ 2 < out.within ^ 2 then
      memory.way_out = { steps = out.steps, i = 1, tick = obs.tick }
      say(obs, string.format("left behind at %.0f %.0f %.0f on ground joined to nothing: out by the known way", obs.x, obs.y, obs.z))
      return true
    end
  end
  -- No landing from which there is no whole way back to where we stand (wb.path_from, where the
  -- client has it): a step aside from the ledge landed three of us on ground joined to nothing,
  -- seven minutes (25 Dec 01:18). Asked once a tick; six landings refused, and we stand a while.
  local c = k.cand
  if not c then
    k.n = k.n + 1
    c = top_ground(obs, { x = obs.x + 10 * math.cos(k.n * 2.4), y = obs.y + 10 * math.sin(k.n * 2.4), z = obs.z })
    k.cand, k.asked = c, (k.asked or 0) + 1
    if here.lava and obs.map == here.map and not lava.dry(c.x, c.y, c.z) then      -- another next tick
      k.cand = nil
      if k.asked >= 6 then k.asked, k.x, k.y, k.since = nil, obs.x, obs.y, obs.tick end
      return true
    end
  end
  if rawget(wb, "path_from") then
    local way, why = wb.path_from(c.x, c.y, c.z, obs.x, obs.y, obs.z)
    if not way and why == "planning" then return true end
    if not way or way.partial or (way.length or 99) > 30 then
      k.cand = nil
      if k.asked >= 6 then k.asked, k.x, k.y, k.since = nil, obs.x, obs.y, obs.tick end
      return true
    end
  end
  k.cand, k.asked = nil, nil
  k.to, k.by = c, obs.tick + 16
  say(obs, string.format("left behind at %.0f %.0f %.0f: a step aside", obs.x, obs.y, obs.z))
  return true
end

-- Down from the saddle. Zul'Gurub is open to the sky: the main tank and two of
-- five healers sat mounted through a fight, every press refused (64), and all
-- twenty died (24 Dec 09:24). What a raid presses does not pass class.lua,
-- which gets down only for its own.
local function saddle(obs, foes)
  if not wb.mounted or not wb.mounted() then memory.rode = nil return false end
  if obs.moving or not memory.rode or obs.tick < memory.rode then memory.rode = obs.tick end
  local refused = false
  for _, p in ipairs(obs.presses or {}) do refused = refused or p.stage == "failed" and p.reason == 64 and (p.age or 9) < 2 end
  if not (#foes > 0 or obs.in_combat or refused or memory.phase == "pull" or memory.orders and memory.orders.phase == "pull" or
          obs.tick - memory.rode > 8) then return false end
  if memory.got_down and obs.tick >= memory.got_down and obs.tick - memory.got_down < 4 then return false end
  memory.got_down, memory.unsaddled, memory.mounting = obs.tick, obs.tick, nil      -- no mounting for half a minute (class.lua)
  wb.dismount()
  return true
end

-- Mana that comes back in a fight counts as threat with everyone in it. A mage's Evocation and
-- gem ran while a boss no taunt holds was met with one blow of 145: he went past his tank for the
-- mage, then through five healers, and the try was over in a minute (25 Dec 18:09:55). So neither those nor
-- a potion while he is fetched, nor until his tanks have had him down to 97%.
local function spare_mana(obs, o)
  for _, u in ipairs(obs.units) do
    local s = not u.dead and is_boss(u.entry)
    if s and s.careful and (o and o.phase == "pull" or u.target and string.find(u.target, "[1-9a-f]")) and u.health >= (u.max_health or 0) * 0.97 then
      memory.no_mana = obs.tick
      return
    end
  end
end

local function follow(obs, foes)
  hours(obs, foes)
  if unstick(obs, foes, memory.orders) then return end
  if embers(obs, foes) then return end
  local o = memory.orders
  if o and (obs.time - o.time > FRESH or obs.time < o.time) then o = nil end
  spare_mana(obs, o)
  -- In a group without our leader (a five from before): leave it, so the invitation can land.
  if #group() > 0 and not grouped()[data.leader] and obs.tick % 20 == 0 then wb.leave_party() end
  if obs.dead or obs.ghost then return dead(obs, o) end
  memory.died = nil
  if not o then
    if #foes > 0 then
      local hung = air_boss(obs, foes)
      if hung then air_note(obs, hung, "not on her because no orders have come from the leader") end
      return combat.fight(obs, foes[1])
    end
    if obs.map == here.outside.map and not near(obs, here.outside.meet, 14) then return go(obs, combat.spot(obs, here.outside.meet, 10)) end
    return camp.consume(obs, true) or combat.upkeep(obs)
  end
  include("raid/fallen").tell(obs, here, data.leader)
  if keep_off(obs) then return end
  if disarm(obs, foes) then return end
  -- Our leader fell on the march: the next tank leads it, or all stand round
  -- the body until the last is dead (18:41).
  local on = o.down and o.map == obs.map and marching(obs, foes)
  if on then
    local name = second(obs, data.leader)
    if name == me then
      if not memory.heads then memory.heads = true wb.log("MARCH: leading it now") end
      if step_on(obs, on) then return end
      if #foes == 0 then return end
    else
      local u = name and allies.find(obs, grouped()[name] or "")
      if u and u.x then
        local moved = {}
        for k, v in pairs(o) do moved[k] = v end
        moved.x, moved.y, moved.z, moved.down = u.x, u.y, u.z, false
        o = moved
      end
    end
  else
    memory.heads = nil
  end
  if #foes > 0 then return fight(obs, foes, o) end
  -- With no foe in our own reach, a boss of the crystals who fights somewhere on his field is
  -- still ours (see ruins.step).
  -- Out of the fight as well, for who has been in this one: his stomp threw three of our five blades fifty
  -- yards, with nothing struck they were out of it, and they stood at the waiting place for the rest of the
  -- weakness, 82 yards from him (30 Dec 02:28:40).
  if (obs.in_combat or memory.his_fight) and ruins.step(obs, foes, o.holds) then return end
  -- Our leader lies dead far off, and we were raised and set down elsewhere:
  -- not back to the body, which lies by the boss (16:46: each batch ran from
  -- the entrance to Vaelastrasz as it was raised, and he came after them).
  if o.down and o.map == obs.map and field.gap(obs, o) > 60 then
    if raise.run(obs, place_in(data.members, me)) then return end
    -- The boss's body is opened meanwhile: Ossirian lay seven minutes with all he had, fifteen of us alive
    -- about him, because our leader was dead 175 yards off (30 Dec 03:39:54 to 03:46:38).
    if role ~= "healer" and loot_bodies(obs) then return end
    if camp.consume(obs, true) or combat.upkeep(obs) then return end
    -- But with no boss by the body: a healer goes and raises him. He died eighty
    -- yards ahead of us at a Flesh Hunter and lay four minutes, nobody coming (24 Dec 16:42).
    -- From however far, that same night: a boss by him is looked for at every step among all the client
    -- knows of, so one who comes from the entrance stops as soon as he is in sight.
    if role == "healer" and not obs.in_combat then
      local boss_by = false
      for _, u in ipairs(rawget(wb, "foes") and wb.foes(400) or obs.units) do
        -- On a long way (150 yards and more, not gone at all until that night) nor past one living near us.
        if is_boss(u.entry) and not u.dead and u.x and (field.gap(u, o) < 60 or field.gap(obs, o) >= 150 and field.gap(obs, u) < 60) then boss_by = true end
      end
      if not boss_by then
        if not memory.to_leader or obs.tick - memory.to_leader > 240 or obs.tick < memory.to_leader then
          memory.to_leader = obs.tick
          say(obs, string.format("our leader lies dead %.0f yards off, no boss by him: to him", field.gap(obs, o)))
        end
        return go(obs, combat.spot(obs, o, 20))
      end
    end
    if obs.moving then stand(obs) end
    return
  end
  -- Our leader away (at the smith's, say): inside we stay inside.
  if o.phase == "door" and o.map ~= obs.map then
    if obs.map == here.outside.map then return through(obs, here.outside.door, here.outside.meet) end
    if obs.map ~= here.map then return combat.upkeep(obs) end
  elseif o.map ~= obs.map then
    if o.map == here.map and obs.map == here.outside.map then return through(obs, here.outside.door, here.outside.meet) end
    if obs.map == here.map then return go(obs, here.exit) end
    return combat.upkeep(obs)
  end
  if o.phase == "enter" then return through(obs, here.outside.door, here.outside.meet) end
  if o.phase == "gather" then
    if not near(obs, here.outside.meet, 14) then return go(obs, combat.spot(obs, here.outside.meet, 10)) end
    return camp.consume(obs, true) or combat.upkeep(obs)
  end
  if o.phase == "pull" or o.phase == "fight" then
    if o.phase == "pull" and specials(obs, foes) then return end
    if o.phase == "pull" and role == "tank" and second(obs, data.leader) == me then
      for _, u in ipairs(obs.units) do
        local s = is_boss(u.entry)
        if s and s.rooted and not u.dead then
          if not go_up(obs, u, s, true) and u.hostile then wb.attack(u.guid) end
          return
        end
      end
    end
    -- A healer keeps the leader in reach before it keeps its place: while he was fetched, the
    -- others went back to the fight's place and the leader took him alone, healers 37 to 65 yards
    -- off, dead in ten to twenty seconds (25 Dec 01:04, 01:24, 01:39).
    -- Under a boss in the air the healers stand with those who cast at her: she shoots whoever she
    -- looks at, and it is one of them, not a tank. Read from eight records: a hunter took her
    -- Poison Stinger, 400 to 900 a second, for fourteen blows with no heal in the record, the
    -- healers at their place behind the tanks (25 Dec 03:08).
    if role == "healer" and o.phase == "fight" then
      local up = air_boss(obs, foes)
      if up and (up.z or obs.z) - obs.z > 15 then
        local flat = math.sqrt((up.x - obs.x) ^ 2 + (up.y - obs.y) ^ 2)
        if flat > 24 and not obs.casting_spell then
          local ring = place_in(data.members, me) * 2 * math.pi / math.max(#data.members, 1)      -- apart from one another, for her Stinger Spray
          local p = { x = up.x + 8 * math.cos(ring + 0.16), y = up.y + 8 * math.sin(ring + 0.16), z = obs.z }      -- between two places of the casters' ring, not behind one
          if wb.walkable then local x, y, z = wb.walkable(p.x, p.y, obs.z, 12) if x then p = { x = x, y = y, z = z } end end
          if memory.under ~= up.guid then memory.under = up.guid say(obs, "under her with those who cast: she shoots one of them") end
          return go(obs, p)
        end
        -- The one she looks at is whom she shoots: the first two healers are his alone, the others
        -- take him when he is below six tenths.
        -- One laid at her altar cannot act (a healer lay there 59 seconds and cast nothing, 03:57):
        -- the two are the first two healers who live and are not laid down, and the next says so.
        local turn, have = 0, grouped()
        for i, name in ipairs(data.healers) do
          if i < HEALER then
            local h = have[name] and allies.find(obs, have[name])
            if h and not h.dead and not camp.aura(h.guid, "Paralyze") then turn = turn + 1 end
          end
        end
        local mine = turn < 2
        if mine and HEALER > 2 and memory.took_over ~= up.guid then memory.took_over = up.guid say(obs, "one of the two on whom she shoots is dead or laid at her altar: I take over") end
        if not mine then memory.took_over = nil end
        local shot = up.target and allies.find(obs, up.target)
        if shot and not shot.dead and (shot.distance or 99) < 38 then
          local hp = shot.health / math.max(shot.max_health, 1)
          if memory.shot ~= shot.guid then memory.shot = shot.guid say(obs, string.format("she shoots %s: %s", shot.name or "one of ours", mine and "mine to heal" or "mine below six tenths")) end
          if obs.casting_spell and obs.casting_spell ~= 0 then return end
          if (mine or hp < 0.6) and hp < 0.75 and press_one(obs, BIG[obs.class], shot.guid) then return end
          if mine and hp < 0.95 and press_one(obs, SMALL[obs.class], shot.guid) then return end
        end
        if not mine and swarm_time(obs, foes, up) then return end
        if mend(obs, o) then return end
        return stand(obs)
      end
    end
    -- Not where all wait on his flank and the first tank sets out from elsewhere (`from`): Vaelastrasz's
    -- eight healers went back toward the leader, 43 yards from their place; so we were never all in
    -- place, he was never fetched, and he woke for one of them (27 Dec 02:32:49).
    local flank, below = staged(o), ruins.hidden(here, obs, o.anchor)
    -- Nor back up to him while we go before him and Ossirian (mend).
    local woke = type(memory.boss_woke) == "table" and memory.boss_woke.at
    local before = woke and memory.before_him == woke and memory.met_at ~= woke
    if role == "healer" and o.x and not below and not before and not (flank and (flank.from or flank.aside)) and not include("raid/guards").of(here.stops, o.anchor) and field.gap(obs, o) > 32 and not obs.casting_spell then return go(obs, combat.spot(obs, o, 24)) end
    -- The other tanks go with the one who fetches, where no boss's places are set: what comes
    -- finds four tanks, not one. Fetching five Wasps from 43 yards with its healers at 19 to 29
    -- yards, the leader was dead five seconds after the fight began (25 Dec 02:05); going to
    -- them all twenty together woke their neighbours three times (01:41, 01:43, 01:51).
    if o.phase == "pull" and role == "tank" and me ~= data.leader and o.x and o.anchor and not staged(o) and not include("raid/guards").of(here.stops, o.anchor) and not below and
       field.gap(o, o.anchor) > 12 and field.gap(obs, o) > 8 then
      return go(obs, combat.spot(obs, o, 5))
    end
    if role == "healer" and mend(obs, o) then return end
    local p = post(obs, o)
    if not near(obs, p, 7) then go(obs, p) else stand(obs) end
    return
  end
  if speak_for(obs) then return end
  if tank.rest(obs) or raise.run(obs, place_in(data.members, me)) or dispel.run(obs, place_in(data.members, me)) then return end
  -- Raised before those who killed us had let go, we count as fighting for
  -- minutes with nobody near: nobody was mended, nobody buffed (02:13, 02:37).
  -- To drink is refused then; to mend and to buff is not.
  local flagged = obs.in_combat
  if flagged and role == "healer" and mend(obs, o) then return end
  -- The fight over, one near us still sinking: him before the walk to our leader. Two carried a
  -- Guardian's Plague out of the fight, five hundred every three seconds, and died of it in half a
  -- minute while all four healers went "to him first" (25 Dec 14:52).
  if role == "healer" and not flagged then
    local low
    for _, u in ipairs(allies.list(obs, 40)) do
      if not u.dead and (u.health or 0) > 0 and (u.max_health or 0) > 0 and u.health < u.max_health * 0.6 then low = u end
    end
    if low then
      if memory.late_mend ~= low.guid then memory.late_mend = low.guid say(obs, string.format("%s is at %.0f%% after the fight: mended before I go on", low.name or "one of us", 100 * low.health / low.max_health)) end
      -- Not mend(): that goes to its own tank first, and he is on ahead with our leader.
      if druid.shape(obs) or obs.casting_spell and obs.casting_spell ~= 0 then return end
      -- A heal just begun does not show as a cast for a tick or two: not walked out of.
      local at = memory.late_at
      if at and obs.tick >= at and obs.tick - at <= 3 then return end
      if obs.moving then return stand(obs) end
      if anyone(obs) then memory.late_at = obs.tick return end
    else memory.late_mend = nil end
  end
  -- Far behind our leader, with nothing to fight and nobody to raise: to him first, and only there
  -- to drink and to buff. Three stood sixty yards back at some duty, stepped aside every ten
  -- seconds and were waited for at every stop (24 Dec 16:23).
  if (o.phase == "ready" or o.phase == "walk") and not o.down and not flagged and field.gap(obs, o) > 40 and
     not obs.casting_spell and not camp.aura(obs.guid, "Drink") then
    if not memory.caught_up or obs.tick - memory.caught_up > 240 or obs.tick < memory.caught_up then
      memory.caught_up = obs.tick
      say(obs, string.format("%.0f yards behind our leader: to him first", field.gap(obs, o)))
    end
    -- No whole way to him: by the known place of a stop here, as he went, and not to the end of
    -- the partial way. One raised late came up alone, walked straight at the leader fifty yards
    -- off and stood on ground joined to nothing for minutes, the half waiting (25 Dec 05:00).
    if rawget(wb, "path") then
      local c = memory.catch
      if not c or obs.tick < c.tick or obs.tick - c.tick > 80 then
        local way, why = wb.path(o.x, o.y, o.z)
        if way or not (why and string.find(why, "planning")) then
          c = { tick = obs.tick, cut = not way or way.partial == true }
          memory.catch = c
        end
      end
      if c and c.cut then
        local by, best
        for _, st in ipairs(here.stops) do
          if st.via then
            local d = (obs.x - st.via.x) ^ 2 + (obs.y - st.via.y) ^ 2
            if not best or d < best then by, best = st.via, d end
          end
        end
        if by and best > 14 ^ 2 then
          if not c.told then c.told = true say(obs, string.format("no whole way to our leader from here: by %s", by.name or "the known place")) end
          return go(obs, by)
        end
      end
    end
    return go(obs, combat.spot(obs, o, 10))
  end
  if o.phase == "ready" and obs.class == 9 and include("raid/stone").run(obs, function(t) wb.tell(data.leader, t) end) then return end
  if o.phase == "ready" or o.phase == "door" then
    obs.in_combat = false
    local done = buffs.run(obs, o.phase == "door" and not here.dry_door)
    obs.in_combat = flagged
    if done then return end
  end
  if o.phase == "door" then
    if camp.consume(obs, true) or camp.care(obs, role) or combat.upkeep(obs) then return end
    -- He who leads stands deep inside: we stay by him, and do not go to the way in.
    if o.map == obs.map and obs.map == here.map and not near(o, arrival(obs), 60) then
      memory.stranded = nil
      if field.gap(obs, o) > 16 then go(obs, combat.spot(obs, o, 10)) end
      return
    end
    homeward(obs)
    return
  end
  memory.stranded = nil      -- told something else: the two minutes begin anew
  if o.phase == "ready" then
    if shielded(obs) or loot_bodies(obs) then return end
    if camp.consume(obs, true) or camp.care(obs, role) or combat.upkeep(obs) then return end
  end
  if field.gap(obs, o) > 16 then return go(obs, combat.spot(obs, o, 10)) end
end

-- ---------------------------------------------------------- entry points

-- We are shown the nearest twenty-four, our own forty and their pets among
-- them: with a dozen whelps about, a boss 32 yards off was shown to hardly
-- anyone, and lost a hundredth in eighty seconds (23:05). Every enemy that is
-- left out is put in: a boss, and those who are at us. Not those who sleep:
-- shown forty of them below the ramp, we woke them (00:18).
local function whole_sight(obs)
  if not wb.foes or obs.map ~= here.map or memory.gathering then return end      -- gathering, only what is near is fought (00:50)
  local seen = {}
  memory.names = memory.names or {}
  for _, u in ipairs(obs.units) do
    seen[u.guid] = true
    if u.name and u.entry and not u.is_player then memory.names[u.entry] = u.name end
  end
  local n = 0
  for _, u in ipairs(wb.foes(60) or {}) do
    if not seen[u.guid] and not u.is_player and not u.dead and u.hostile and (u.entry or 0) ~= 0 and (is_boss(u.entry) or u.on_group and u.in_combat) then
      u.name = memory.names[u.entry]
      u.moving, u.unit_flags, u.npc_flags, u.dynamic_flags, u.power, u.max_power = false, 0, 0, 0, 0, 0
      u.targeting_me = u.target == obs.guid
      if u.casting_spell == 0 then u.casting_spell = nil end
      local b = math.atan2(u.y - obs.y, u.x - obs.x) - (obs.facing or 0)
      u.bearing = math.atan2(math.sin(b), math.cos(b))
      obs.units[#obs.units + 1] = u
      n = n + 1
    end
  end
  if n > (memory.sight_most or 0) then
    memory.sight_most = n
    wb.log(string.format("SIGHT %d enemies beyond the twenty-four shown", n))
  end
end

-- A tank beside one of data.binds as it dies says so, and how it stands itself: three
-- were left rooted without an aura in that moment (24 Dec).
local function beside_death(obs)
  if role ~= "tank" then return end
  local near_one = memory.beside
  if near_one and obs.tick < near_one.tick then near_one, memory.beside = nil, nil end
  for _, u in ipairs(obs.units) do
    if data.binds[u.entry] then
      if not u.dead and u.distance < 12 then
        memory.beside = { guid = u.guid, tick = obs.tick, held = u.target == obs.guid }
      elseif u.dead and near_one and near_one.guid == u.guid then
        memory.beside = nil
        local on_me = {}
        for _, a in ipairs(wb.auras(obs.guid) or {}) do if a.harmful then on_me[#on_me + 1] = string.format("%s %s", a.spell, a.name or "?") end end
        say(obs, string.format("%s died beside me, %s; rooted=%s, on me: %s", u.name or u.entry, near_one.held and "it was on me" or "it was on another",
          tostring(obs.rooted or false), #on_me > 0 and table.concat(on_me, ", ") or "nothing"))
      end
    end
  end
end

-- Whom a druid raises in the fight with a boss (raid/rebirth.lua). The leader's own client goes on when it lies
-- dead itself, and names its druid from there.
raise.in_fight = function(obs, boss_on)
  local s = boss_on and is_boss(boss_on.entry) and not boss_on.dead and boss_on.in_combat ~= false
  if s then
    memory.boss_fought = obs.tick
    if memory.phase == "fight" then raise.stone_ahead(obs, boss_on) end
  end
  local at = memory.boss_fought
  local on = memory.phase == "fight" and (s or (obs.dead or obs.ghost) and at and obs.tick >= at and at >= ((memory.died or {}).tick or obs.tick) - 4)
  local people = {}
  for _, name in ipairs(on and data.members or {}) do
    local h = memory.heard[name]
    if name == me then
      people[#people + 1] = { name = me, role = role, guid = obs.guid, x = obs.x, y = obs.y, z = obs.z, dead = obs.dead or obs.ghost, ghost = obs.ghost }
    elseif h and obs.time >= h.time and obs.time - h.time < FRESH and h.map == obs.map then
      people[#people + 1] = { name = name, role = data.role[name], guid = h.guid, x = h.x, y = h.y, z = h.z, dead = h.dead or h.ghost, ghost = h.ghost, word = h.rebirth }
    end
  end
  include("raid/rebirth").lead(obs, { boss = on, people = people, tell = wb.tell, log = function(t) say(obs, t) end })
end

function decide(obs)
  if not role then return end
  beside_death(obs)
  if not obs.dead and not obs.ghost and (obs.max_health or 0) > 0 then memory.whole = obs.max_health end      -- what we had alive: death takes the buffs off before it is read
  memory.now, memory.now_tick = obs.time, obs.tick
  -- Free talent points before anything else: at the end of the chain of buffs, food and gear a healer whose
  -- talents had been unlearned spent none of 52 in half a minute on hold (27 Dec), and would have fought so.
  if talents.spend(obs) then return end
  -- Who is in a fight, said of those in sight too: the client says it by a bit of unit_flags and
  -- only wb.foes gives it a name, so what asked u.in_combat of obs.units never heard yes: a second
  -- one was fetched with the first still up, and when a boss woke was never known (25 Dec).
  for _, u in ipairs(obs.units or {}) do
    if u.in_combat == nil and u.unit_flags then u.in_combat = math.floor(u.unit_flags / 0x80000) % 2 == 1 end
  end
  whole_sight(obs)
  watch_passer(obs)
  if not obs.dead and not obs.ghost and include("raid/pets").run(obs) then memory.hands_off = memory.now_tick return end      -- a hunter taming holds still, and strikes nobody
  -- The leader's own watch on itself, begun with the brain and needing nobody's job: not fifteen
  -- yards in ten minutes outside a fight, and it says so each minute, with its phase. Twice in one
  -- night a half stood, twenty minutes the second time, while a watch from outside had lapsed.
  if me == data.leader then
    -- Where the leader walked, every ten seconds while it moves: the line a half took, for the
    -- map and for every later "how did it come there" (one was shut in beside the way, 05:00).
    local at = memory.at_log
    if not at or obs.tick < at.tick or (obs.tick - at.tick >= 40 and (obs.x - at.x) ^ 2 + (obs.y - at.y) ^ 2 > 25) then
      memory.at_log = { tick = obs.tick, x = obs.x, y = obs.y }
      wb.log(string.format("AT %.1f %.1f %.1f map %d", obs.x, obs.y, obs.z or 0, obs.map or 0))
    end
    local k = memory.stood
    if not k or obs.tick < k.tick or obs.map ~= k.map or obs.in_combat or (obs.x - k.x) ^ 2 + (obs.y - k.y) ^ 2 > 15 ^ 2 then
      if not k then wb.log("STANDSTILL watch begun: said after ten minutes within fifteen yards") end
      k = { tick = obs.tick, x = obs.x, y = obs.y, map = obs.map, told = 0 }
      memory.stood = k
    elseif obs.tick - k.tick >= 2400 and obs.tick - math.max(k.told, k.tick) >= ((k.told == 0 or memory.on_hold) and 2400 or 240) then      -- on hold it is meant: every ten minutes
      k.told = obs.tick
      wb.log(string.format("STANDSTILL %s: %d minutes at %.0f %.0f map %d, phase %s%s", me, math.floor((obs.tick - k.tick) / 240), obs.x, obs.y, obs.map,
        tostring(memory.phase), memory.on_hold and ", on hold" or ""))
    end
  end
  -- When a boss with a clock of his own was met: first seen fighting one of us.
  local up = false
  for _, u in ipairs(obs.units) do
    local s = not u.dead and not u.is_player and is_boss(u.entry)
    up = up or s and (s.before or s.blood) and u.target and string.find(u.target, "[^0]") and u.in_combat ~= false
  end
  -- The wall is back after five minutes: on the way to a careful one it is kept for him.
  local ahead = leading and here.stops[memory.stop or 0]
  tank.keep_wall = ahead and ahead.careful and not up or nil
  if up then
    if not memory.met or obs.tick < memory.met_seen or obs.tick - memory.met_seen > 80 then memory.met = obs.tick end
    memory.met_seen = obs.tick
  end
  -- A new login remembers no raid: taken for one of the forty, a tank of the second half
  -- left its group in the middle of Zul'Gurub (24 Dec 13:10). The group it wakes in tells.
  if not memory.raid and not visitor and not memory.woke then
    local have = grouped()
    if next(have) then
      memory.woke = true
      local half = data.half(me, have)
      if half and join_raid(half) then say(obs, "woke in a raid of our half: " .. half) end
    end
  end
  if memory.rolls and #memory.rolls > 0 then gift.rolls(obs, allies.list(obs, 200)) gift.spare(obs) end
  if combat.rolls then combat.rolls(obs) end
  if not visitor then memory.water_low, memory.water_ahead = DRINKS, obs.class == 8 and 80 or nil end
  hello(obs)
  memory.aura = obs.map == here.map and (here.aura or {})[me] or nil
  -- A paladin who tanks or heals keeps Devotion Aura up where nothing else is asked: the main
  -- tank, read from its client, stood under Retribution Aura and no Devotion (25 Dec 02:18).
  if not memory.aura and obs.map == here.map and obs.class == 2 and (role == "tank" or role == "healer") then memory.aura = "Devotion Aura" end
  if memory.aura and not (obs.dead or obs.ghost) and not camp.aura(obs.guid, memory.aura) and camp.press(obs, memory.aura) then return end
  if wb.avoid and memory.avoiding ~= obs.map then      -- ground no route may cross; again after each load
    memory.avoiding = obs.map
    wb.avoid(obs.map == here.map and here.avoid or {})
  end
  if leading then
    broadcast(obs)
    raise.stone_ahead(obs)
  end
  if memory.on_map ~= obs.map then
    memory.on_map, memory.arrived = obs.map, obs.tick
    stand(obs)
  end
  if obs.tick >= memory.arrived and obs.tick - memory.arrived < 12 and not obs.in_combat then return end
  -- Another raid's place: its stops are ours from here on.
  for key, place in pairs(data.instances) do
    if place.map == obs.map and place ~= here and not (obs.dead or obs.ghost) then
      here, memory.instance = place, key
      memory.stop, memory.run, memory.begun, memory.orb, memory.orb_word = 1, { n = memory.run.n or 0 }, nil, nil, nil
      memory.cleared, memory.call, memory.gear_stop, memory.avoiding, memory.way = nil, nil, nil, nil, nil
      say(obs, "this is " .. place.name)
    end
  end
  -- The client names the last one attacked even after we died and rose again, and one who
  -- keeps his guid from try to try was never attacked anew: two tanks without one swing in
  -- 57 seconds (17:26). Not attacking: say so again, every two seconds.
  if not obs.attacking and obs.attack_target and obs.tick % 8 == 0 and role ~= "healer"
     and (role == "tank" or MELEE[obs.class] or obs.class == 2) then obs.attack_target = nil end
  -- The big are struck from farther off: an arm's length is counted from their
  -- hide, not their middle. (Vaelastrasz: his tank ran for his middle and struck
  -- eleven times in 29 seconds.) Casters too: at 22 yards from his middle his
  -- tail took twenty at once, and they cast nothing for up to 24 seconds (18:01).
  if role ~= "healer" then
    for _, u in ipairs(obs.units) do
      if u.hostile and (u.reach or 0) > 2.5 then
        -- Once for each: two in sight by turns told it at every look (27 Dec 02:32).
        if type(memory.reach_told) ~= "table" then memory.reach_told = {} end
        if is_boss(u.entry) and not memory.reach_told[u.entry] then
          memory.reach_told[u.entry] = true
          wb.log(string.format("REACH of %s: %.1f", u.name or tostring(u.entry), u.reach))
        end
        u.middle = u.distance
        u.distance = math.max(0.5, u.distance - (math.min(u.reach, 15) - ((role == "tank" or MELEE[obs.class] or obs.class == 2) and 1.5 or 4)))
      end
    end
  end
  local egg_stop
  for _, s in ipairs(obs.map == here.map and here.stops or {}) do if s.orb then egg_stop = s end end
  if egg_stop then
    if leading then
      local guarded = false
      for _, u in ipairs(obs.units) do
        if egg_stop.orb.guards[u.entry] and not u.dead and u.hostile then guarded = true end
        if u.entry == egg_stop.boss and not u.dead and not memory.orb and memory.begun and (u.health < u.max_health or u.target) then orb.begin(obs, say) end
      end
      if orb.on() and memory.anchor then              -- fought at the orb, where the hand stands
        memory.anchor = { x = egg_stop.x, y = egg_stop.y, z = egg_stop.z }
        memory.behind = memory.anchor
      elseif memory.orb and memory.anchor then
        memory.anchor, memory.behind = egg_stop.orb.tank, egg_stop.orb.back
      end
      orb.lead(obs, egg_stop.orb, function(name)
        local h = memory.heard[name]
        return h ~= nil and obs.time - h.time < FRESH and obs.time >= h.time and h.map == obs.map and not h.dead and not h.ghost
      end, function(text) for _, name in ipairs(data.members) do if name ~= me then wb.tell(name, text) end end end, say, guarded)
    elseif orb.hand(obs, me, egg_stop.orb, go, function(text) wb.tell(data.leader, text) end) then return end
  end
  if egg_stop and leading then
    for _, u in ipairs(obs.units) do if u.entry == egg_stop.boss and not u.dead and u.health > 0 then memory.orb_done = nil end end
    if orb.vain(obs, egg_stop.orb, egg_stop.boss) then
      memory.orb, memory.orb_done, memory.anchor, memory.behind = nil, true, nil, nil
      for _, name in ipairs(data.members) do if name ~= me then wb.tell(name, "ro off") end end
      say(obs, string.format("%s is gone and so are his eggs: going on", egg_stop.name))
    end
  end
  local foes = still_on(obs, field.engaged(obs, ours(obs)))
  local seat = obs.map == here.map and include("raid/throne").of(here.stops)
  if not obs.dead and not obs.ghost then include("raid/rot").note(obs, foes) end
  -- He on the throne cannot be harmed while his waves come (the guides): he is nobody's foe.
  for i = seat and #foes or 0, 1, -1 do if foes[i].entry == seat.talk then table.remove(foes, i) end end
  -- A kind let be (five fights, nothing killed) is no foe while it is: we walk on under its blows.
  if memory.shun then
    for i = #foes, 1, -1 do
      local till = memory.shun[foes[i].entry]
      if till and obs.tick < till and obs.tick > till - 2400 then table.remove(foes, i) end
    end
  end
  -- Taken from the hand he showed no enemy of ours for 74 seconds, and nobody
  -- led the fight (16:07): he is one from then on.
  if egg_stop and orb.free(obs, leading) then
    for _, u in ipairs(obs.units) do
      if u.entry == egg_stop.boss and not u.dead and u.health > 0 and u.distance < 90 and not find(foes, u.guid) then
        foes[#foes + 1] = u
        if leading and obs.tick - (memory.odd_told or -99) >= 40 then
          memory.odd_told = obs.tick
          say(obs, string.format("%s shows as no enemy: target %s, hostile %s, flags %x", egg_stop.name, tostring(u.target), tostring(u.hostile), u.unit_flags or 0))
        end
      end
    end
  end
  if egg_stop and orb.spared(obs, leading) then
    local him
    for i = #foes, 1, -1 do if foes[i].entry == egg_stop.boss then him = table.remove(foes, i) end end
    if not him then for _, u in ipairs(obs.units) do if u.entry == egg_stop.boss and u.hostile and not u.dead and (u.health < u.max_health or u.target) then him = u end end end
    if him and orb.keeps(obs, me) and not (obs.dead or obs.ghost) then
      if not tank.raid(obs, him) then combat.fight(obs, him) end
      return
    end
    if obs.attacking and #foes == 0 then wb.stop_attack() end
  end
  -- One on another floor is not gone after: he comes to us, or he does not.
  for i = #foes, 1, -1 do
    if not is_boss(foes[i].entry) and raise.other_floor(obs, foes[i]) then table.remove(foes, i) end
  end
  -- Nor is anybody gone after who has not come down to a place out of sight (the leader's part: lead_fight).
  local below = not leading and memory.orders and memory.orders.anchor and ruins.hidden(here, obs, memory.orders.anchor)
  if below then foes = ruins.come(obs, below, foes) end
  -- Nor is a boss woken by going after one who stands beside him (19:59).
  for _, s in ipairs(obs.map == here.map and here.stops or {}) do
    -- (Not for one who walks a round: his place is ours, and who stands there is not beside him.)
    if s.before and s.passer ~= s.boss and not (memory.run and memory.run.down and memory.run.down[s.boss]) then
      local up = false
      for _, u in ipairs(foes) do up = up or u.entry == s.boss end
      for i = up and 0 or #foes, 1, -1 do
        -- Beside where he `lies`, if his stop is elsewhere: Flamegor's is our own fighting place, and with it the three
        -- guards we fought there were nobody's foes past six yards, in four wipes of four (30 Dec 21:00 to 21:30).
        if foes[i].distance > 6 and field.gap(foes[i], s.lies or s) < 27 then table.remove(foes, i) end
      end
    end
  end
  -- Gathering, we stay where we gather: raised one by one, each ran up at the
  -- one who had killed us, alone (19:09). What wants us comes.
  -- A fight there does not end the gathering: one whelp answered, and a dozen
  -- were up in the hall after others (19:37).
  local word = memory.orders and memory.orders.phase
  -- Nor does "beginning" while we still drink where a hall begins: one whelp
  -- came, forty went up after others and brought six Hatchers down (20:38).
  local before = false
  for _, s in ipairs(obs.map == here.map and here.stops or {}) do
    -- Only at the very place: forty yards on, waiting for one body, the raid let
    -- the whole hall come at it and lifted no hand (21:53).
    before = before or s.march and near(obs, s.march, 25) and not (memory.run and memory.run.down and memory.run.down[s.boss])
  end
  if leading then
    if not memory.begun or before and memory.phase == "ready" then memory.gathering = true
    elseif memory.phase ~= "fight" or not before then memory.gathering = nil end
  elseif word == "door" or before and word == "ready" then memory.gathering = true
  elseif word ~= "fight" or memory.gathering and not before and not near(obs, arrival(obs), 60) then memory.gathering = nil end
  raise.reach = memory.gathering and 25 or 45
  if memory.gathering and word == "ready" and not before then memory.gathering = nil end
  if memory.gathering and obs.map == here.map and near(obs, arrival(obs), 60) then
    local at = arrival(obs)
    for i = #foes, 1, -1 do
      if foes[i].distance > 8 and (foes[i].x - at.x) ^ 2 + (foes[i].y - at.y) ^ 2 > (before and 25 or 30) ^ 2 and foes[i].distance > 15 then table.remove(foes, i) end
    end
  end
  -- By the back door: near the bridge, everyone goes through, fight or not.
  local b = here.bridge
  if b and obs.map == b.map and not (obs.dead or obs.ghost) and (obs.x - b.door.x) ^ 2 + (obs.y - b.door.y) ^ 2 < 120 ^ 2 then
    return through(obs, b.door, b.back)
  end
  -- Before rest and town: the vendor stands in a town, and there the tick ends below (25 Dec 23:19).
  if #foes == 0 and include("raid/bot").run(obs, function(t)
    if me ~= data.leader then return wb.tell(data.leader, t) end
    local w = {}
    for one in string.gmatch(t, "%S+") do w[#w + 1] = one end
    include("raid/bot").heard(me, w, obs.tick, true)
  end) then return end
  if memory.spare and #foes == 0 and spare.run(obs) then return end
  if memory.handin and #foes == 0 and include("raid/coins").run(obs) then return end
  if memory.resting then
    if #foes > 0 and not obs.dead then return combat.fight(obs, foes[1]) end
    return
  end
  raise.bars = here.lava and obs.map == here.map and lava.bars or nil
  if lava.out(obs, here.lava and obs.map == here.map and not (role == "tank" and lava.edge(obs, here.stops)), go) then return end
  calm(obs)
  memory.gear_kept = visitor or obs.map == here.map
  -- What we are here for: rolls and upgrades are judged by it (combat.worth).
  local role = data.role[me]
  memory.job = role and (role ~= "damage" and role or ({ [1] = "melee", [2] = "melee", [3] = "ranged", [4] = "melee" })[obs.class] or "caster") or nil
  memory.blessed = obs.map == here.map
  memory.dark = memory.blessed and here.dark or nil
  local boss_on = alone_with(foes) or nil
  for _, u in ipairs(foes) do if is_boss(u.entry) then boss_on = u end end
  if here.cloak or memory.flame then include("raid/cloak").watch(obs, boss_on, boss_on and is_boss(boss_on.entry)) end
  if boss_on and me == data.leader then include("raid/breath").trace(obs, boss_on, is_boss(boss_on.entry), function(n) return data.role[string.lower(n or "")] == "healer" end) end
  if not boss_on and here.thrifty then boss_on = select(2, ruins.lot(foes)) end      -- his officers are his fight already
  -- Come down from the air she is taken by her tank at once, from as far as a taunt carries: she
  -- landed on the hunter she had been shooting and killed him with nine blows of 500 to 620 in
  -- eight seconds, while her tank taunted her swarm (25 Dec 03:09). One press every two seconds.
  -- How long a boss of the air was aloft, and at what health she came down: on every try. Each
  -- twenty seconds aloft cost a Stinger Spray more in the instant of landing (three tries, 25 Dec).
  -- What is on a boss when it is low, once at each tenth under 30%: to know its rage by name.
  if leading and boss_on and is_boss(boss_on.entry) and not boss_on.dead and boss_on.health < boss_on.max_health * 0.3 then
    local tenth = math.floor(boss_on.health / math.max(boss_on.max_health, 1) * 10)
    if memory.low_auras ~= boss_on.guid .. tenth then
      memory.low_auras = boss_on.guid .. tenth
      local list = {}
      for _, a in ipairs(wb.auras(boss_on.guid) or {}) do list[#list + 1] = string.format("%s (%s)", tostring(a.name or "?"), tostring(a.spell)) end
      wb.log(string.format("AURAS on %s at %.0f%%: %s", boss_on.name or "the boss", boss_on.health / math.max(boss_on.max_health, 1) * 100, #list > 0 and table.concat(list, ", ") or "none"))
    end
  end
  if leading and boss_on and (is_boss(boss_on.entry) or {}).air then
    local k = memory.aloft
    if air_boss(obs, foes) then
      if not k or k.guid ~= boss_on.guid or obs.tick < k.tick or k.down or boss_on.in_combat == false or boss_on.health >= boss_on.max_health then memory.aloft = { guid = boss_on.guid, tick = obs.tick } end      -- from her first loss, not from the wipe before ("AIR 1156 s", 05:31)
    elseif k and k.guid == boss_on.guid and not k.down and not boss_on.dead then
      k.down = true
      wb.log(string.format("AIR %.0f s, landed at %.0f%%", (obs.tick - k.tick) / 4, 100 * boss_on.health / math.max(boss_on.max_health, 1)))
    end
  end
  -- A phase that is a race (data: race = seconds): called once as he is first fought, to every
  -- raider; each presses what its class has for it (class.race, where the class file gives one).
  if leading and boss_on and (is_boss(boss_on.entry) or {}).race and boss_on.in_combat ~= false then
    local s = is_boss(boss_on.entry)
    -- Once for each try, not once for each boss: the same one comes back after a wipe, and three
    -- tries went without the word (25 Dec 05:30 to 05:44).
    local again = boss_on.health >= boss_on.max_health * 0.97 and not (obs.dead or obs.ghost) and (memory.phase == "fight" or memory.phase == "pull") and (not memory.burn_at or obs.tick < memory.burn_at or obs.tick - memory.burn_at > 480)
    if memory.burn_for ~= boss_on.guid or again then
      memory.burn_for, memory.burn_at = boss_on.guid, obs.tick
      wb.log(string.format("BURN called at %s for %d s", boss_on.name or "the boss", s.race))
      for _, name in ipairs(data.members) do if name ~= me then wb.tell(name, "rb " .. s.race) end end
      memory.burn_until = obs.tick + s.race * 4
    end
  end
  if leading then raise.in_fight(obs, boss_on) end
  do
    local s = boss_on and is_boss(boss_on.entry) or nil
    include("raid/last_third").look(obs, s, boss_on and boss_on.health / math.max(boss_on.max_health or 1, 1) or 1)
    memory.aspect = nil
    if obs.class == 3 and s and s.aspect then
      local all = { { name = me, class = 3 } }
      for _, m in ipairs(allies.list(obs, 150)) do all[#all + 1] = m end
      if include("raid/last_third").wearer(all) == me then memory.aspect = s.aspect end
    end
  end
  do
    local till = memory.burn_until
    if till and obs.tick < till and till - obs.tick < 2400 and not (obs.dead or obs.ghost) then
      local class = include("class")
      -- A priest's Power Infusion goes to one caster of its own raid, the same each time and not
      -- the other priest's: the priests in their order, the mages (then warlocks) by name.
      if obs.class == 5 and memory.burn_pi_for ~= till then
        local mine, casters = place_in(data.priests, me), {}
        for _, c in ipairs({ 8, 9 }) do
          local some = {}
          for _, m in ipairs(allies.list(obs, 100)) do if m.class == c and not m.dead and m.name then some[#some + 1] = m end end
          table.sort(some, function(x, y) return x.name < y.name end)
          for _, m in ipairs(some) do casters[#casters + 1] = m end
        end
        local to = casters[math.max(mine, 1)] or casters[1]
        memory.burn_pi_for, memory.burn_pi = till, to and to.guid or nil
        if to then say(obs, string.format("BURN: my Power Infusion is for %s", to.name)) end
      end
      if type(class) == "table" and class.burn then class.burn(obs, (till - obs.tick) / 4) end
      -- A raid healer's tick does not pass through class.support, where the class file presses it:
      -- pressed here, once for each burn, between two heals.
      if obs.class == 5 and role == "healer" and memory.burn_pi and memory.burn_pi_done ~= till and camp.known("Power Infusion") and
         not (obs.casting_spell and obs.casting_spell ~= 0) then
        local to = allies.find(obs, memory.burn_pi)
        if to and not to.dead and (to.distance or 99) < 30 and camp.press(obs, "Power Infusion", to.guid) then
          memory.burn_pi_done = till
          wb.log(string.format("BURN: Power Infusion on %s", to.name or "my caster"))
        end
      end
    elseif till then memory.burn_until = nil end
  end
  if boss_on and role == "tank" and not (obs.dead or obs.ghost) then
    local s = is_boss(boss_on.entry)
    local holds = leading and memory.holds or memory.orders and memory.orders.holds or {}
    local taunt = ({ [1] = 355, [11] = 6795, [2] = 62124 })[obs.class]
    -- Every tank in its turn, two seconds each: one tank's taunt holds her three seconds of its
    -- eight, and she had been burned by ten of ours for a minute while no tank could touch her:
    -- fifteen taunts of her one tank in thirty seconds and she stayed on those who cast, the half
    -- dying one by one from 68% to 55% (25 Dec 04:51).
    local turn = math.floor(obs.tick / 8) % math.max(#data.tanks, 1) == place_in(data.tanks, me) - 1
    if s and s.air and not air_boss(obs, foes) and boss_on.target == obs.guid and memory.have_her ~= boss_on.guid then
      memory.have_her = boss_on.guid
      wb.log(string.format("LANDED: I have %s, %.0f yards from me", boss_on.name or "the boss", boss_on.distance or 0))
    end
    if air_boss(obs, foes) then memory.have_her = nil end
    -- No taunt lands on her: Taunt and Growl "launched (hit 0, missed 1, kind 8)", immune, six
    -- times of six by three tanks, who stood 21 to 29 yards off as she came down; the first tank
    -- had her 26 seconds after her landing and thirteen were dead by then (25 Dec 05:12). So the
    -- tanks stand under her before she lands, and landed they walk to her and strike: the first
    -- blow on a wiped list has her.
    local up = air_boss(obs, foes)
    if s and s.air and up and type(s.air) == "number" and up.health <= up.max_health * (s.air + 0.06) then
      local close
      for _, u in ipairs(foes) do if not u.dead and u.guid ~= up.guid and u.target == obs.guid and (u.distance or 99) < 8 then close = true end end
      if (up.x - obs.x) ^ 2 + (up.y - obs.y) ^ 2 > 6 ^ 2 then
        if memory.under_told ~= up.guid then memory.under_told = up.guid wb.log(string.format("LANDING: under %s at %.0f%%, to strike first", up.name or "her", up.health / math.max(up.max_health, 1) * 100)) end
        go(obs, { x = up.x, y = up.y, z = obs.z })
        if not close then return end
      end
    end
    -- Landed, every tank is at her and stays at her, whoever holds her: the one who had her was
    -- laid at her altar twelve seconds on, the three others stood beside her with nothing on her
    -- list, and she went to the hunters for twenty seconds (25 Dec 05:32).
    if s and s.air and not up and not boss_on.dead and boss_on.target ~= obs.guid and tank_guids(obs)[boss_on.target or 0] and (boss_on.distance or 99) < 45 then
      if obs.attack_target ~= boss_on.guid then wb.attack(boss_on.guid) end
      if (boss_on.distance or 99) > 6 then go(obs, boss_on) return end
      if memory.going then stand(obs) end
      combat.fight(obs, boss_on)
      return
    end
    if s and s.air and not up and turn ~= nil and
       boss_on.target ~= obs.guid and not tank_guids(obs)[boss_on.target or 0] and (boss_on.distance or 99) < 45 then
      if obs.attack_target ~= boss_on.guid then wb.attack(boss_on.guid) end
      -- Within six yards she is in reach of a blade (her own reach is three): at four and five
      -- yards three tanks walked "to her" for twenty-six seconds and struck nothing (05:49).
      if (boss_on.distance or 99) > 6 then
        if not memory.landed_taunt or obs.tick < memory.landed_taunt or obs.tick - memory.landed_taunt >= 8 then
          memory.landed_taunt = obs.tick
          wb.log(string.format("LANDED %s is at one who is no tank, %.0f yards from me: to her", boss_on.name or "the boss", boss_on.distance or 0))
        end
        go(obs, boss_on)
        return
      end
      if memory.going then stand(obs) end
      combat.fight(obs, boss_on)
      return
    end
  end
  if include("raid/healthstone").eat(obs) then return end
  -- A plague outlives him who gave it: the fight over, its bearers came back among us and it took ten in twenty
  -- seconds (26557, 223,000 in all; the Temple's first Defender, 1 Jan 2027, 08:06:35). So apart after the fight too.
  if #foes == 0 and not (obs.dead or obs.ghost) and obs.map == here.map and clear_off(obs, foes) then return end
  -- Or the tank he looks at, where he goes to whoever struck him most: who holds him is the
  -- leader's word, and at Ossirian the leader is dead within seconds.
  if boss_on and buffs.fight(obs, (leading and memory.holds or memory.orders and memory.orders.holds or {})[boss_on.guid] == me or
     role == "tank" and boss_on.target == obs.guid and (is_boss(boss_on.entry) or {}).ruins == "crystals", (is_boss(boss_on.entry) or {}).draught, boss_on.health / math.max(boss_on.max_health or 1, 1)) then return end
  -- What keeps the tick from the raid for a minute on end is named (GATE): a leader stood ten
  -- minutes after a new login with nothing in its log (25 Dec 02:30).
  local function gate(name)
    local g = memory.gate
    if not g or g.name ~= name or obs.tick - g.last > 8 or obs.tick < g.last then g = { name = name, since = obs.tick } memory.gate = g end
    g.last = obs.tick
    if obs.tick - g.since >= 40 and (obs.tick - g.since == 40 or (obs.tick - g.since) % 240 == 0) then wb.log(string.format("GATE %s keeps %s from the raid for %d s", name, me, (obs.tick - g.since) / 4)) end
    return true
  end
  if not (obs.dead or obs.ghost) then
    include("raid/breaths").note(obs)
    if dress(obs) then return gate("dress") end
    if drink_fire(obs, foes) then return gate("drink_fire") end
  end
  include("raid/opens").tick(obs)
  if include("raid/second_bow").take(obs) then return end
  if in_town(obs) and not (obs.dead or obs.ghost) then
    if leading then set_phase(obs, "door") memory.begun = nil end
    -- The raid is made here too, on the word "hold": nobody is let into a raid's place without one, and forty stood
    -- at Cenarion Hold in the fives of the day before, 1,717 yards from the nearest door (30 Dec 19:45 to 19:48).
    if leading and memory.on_hold then if not other_raid(obs) then form(obs) end
    elseif not leading and #group() > 0 and not grouped()[data.leader] and obs.tick % 20 == 0 then wb.leave_party() end
    return town(obs)
  end
  if other_raid(obs) then return gate("other_raid") end
  if saddle(obs, foes) then return gate("saddle") end
  if #foes == 0 and not obs.in_combat and not (obs.dead or obs.ghost) and obs.tick % 4 == 0 then
    gift.full(obs)
    if memory.drops and gift.drop(camp.holdings(obs)) then return end
    if memory.junk and gift.junk(camp.holdings(obs)) then return end
  end
  if memory.gift and #foes == 0 and gift.run(obs, grouped()) then return gate("gift") end
  if #foes == 0 and data.role[me] then      -- a Healthstone for each healer and tank (raid/healthstone.lua)
    local nine = {}
    for _, m in ipairs(allies.list(obs, 200)) do if m.class == 9 then nine[m.guid] = true end end
    local warlocks, group = {}, grouped()
    for _, name in ipairs(data.members) do if group[name] and nine[group[name]] then warlocks[#warlocks + 1] = name end end
    if include("raid/healthstone").run(obs, { role = role, warlocks = warlocks, first = place_in(data.members, me) or 1, group = group, tell = wb.tell }) then return gate("healthstone") end
  end
  if watched(obs) then return gate("watched") end
  if boss_on and (is_boss(boss_on.entry) or {}).sand then
    include("raid/pen").sand(obs, { holdings = function() return camp.holdings(obs) end })
  end
  if boss_on and obs.class == 11 then
    local held
    for _, u in ipairs(foes) do if u.target == obs.guid then held = true end end
    if include("raid/innervate").run(obs, { ready = function(name) local id = camp.known(name) return id and (wb.cooldown(id) or 0) <= 0 end,
         press = camp.press, aura = camp.aura, shape = druid.shape, held = held }) then return gate("innervate") end
  end
  if obs.class == 5 and include("raid/breaths").shield(obs, foes, { boss = is_boss, priests = data.priests, role = data.role, me = me, list = allies.list, known = camp.known, press = camp.press }) then return gate("shield") end
  if seat then
    include("raid/throne").hush(obs, camp.known)
    local heard = not leading and memory.orders and obs.time - memory.orders.time <= FRESH and obs.time >= memory.orders.time and memory.orders
    if heard and heard.map == obs.map then include("raid/throne").clear(seat, foes, heard) end
    if include("raid/throne").save(obs, seat, foes, { tank = function(guid) return tank_guids(obs)[guid] end, priests = data.priests, me = me, known = camp.known, press = camp.press }) then return gate("throne") end
    if include("raid/throne").hide(obs, seat, { go = go, stand = stand, near = near, say = say, behind = heard and heard.map == obs.map and heard.behind or nil,
         mend = role == "healer" and function() mend(obs, memory.orders) end or nil, shadow = function() return buffs.shadow(obs) end, cloaked = function()
         for _, item in ipairs(camp.holdings(obs)) do if item.worn and item.entry == here.cloak then return true end end
         return false
       end }) then return gate("throne") end
    if heard and heard.map == obs.map and seat.waves and (heard.phase == "pull" or heard.phase == "fight") and not memory.resting and buffs.elixir(obs) then return gate("throne") end
    if role ~= "tank" and heard and heard.map == obs.map and include("raid/throne").home(obs, seat, heard.anchor, { go = go }) then return gate("throne") end
    if role == "healer" and include("raid/throne").reach(obs, seat, foes, { go = go, stand = stand, tank = function(guid) return tank_guids(obs)[guid] end }) then return gate("throne") end
    if role ~= "tank" and include("raid/throne").aside(obs, seat, foes, { go = go, stand = stand, near = near, tanks = function()
         for guid in pairs(tank_guids(obs)) do local t = allies.find(obs, guid) if t and not t.dead and not t.ghost then return true end end
       end, tank = function(guid) return tank_guids(obs)[guid] end }) then return gate("throne") end
    if include("raid/throne").rain(obs, seat, foes, { known = camp.known, stand = stand, cast_at = wb.cast_at, channeling = rawget(wb, "channeling") }) then return gate("throne") end
  end
  -- Out of his sight till what he piles on us is gone, half of each trade at a time (raid/hide.lua).
  if role ~= "tank" and not leading and include("raid/hide").run(obs, boss_on, boss_on and is_boss(boss_on.entry), place_in(role == "healer" and data.healers or data.members, me) % 2 == 0, go, stand, say) then return end
  -- A druid who tanks is a bear from the pull's call on, not from its first press at a target.
  if role == "tank" then
    local called = leading and memory.phase or memory.orders and obs.time - memory.orders.time <= FRESH and obs.time >= memory.orders.time and memory.orders.phase
    if tank.guard(obs, obs.map == here.map and (called == "pull" or called == "fight" or obs.in_combat and #foes > 0)) then return end
  end
  if leading then
    if not (obs.dead or obs.ghost) then memory.died = nil end
    return lead(obs, foes)
  end
  return follow(obs, foes)
end

function on_message(peer, text)
  peer = string.lower(peer)
  -- Nobody passed this on, and no mage ever answered: a hunter without a drop held the
  -- raid for three minutes beside two mages with ninety each (24 Dec 13:29).
  if data.everyone[peer] and water.heard(peer, text) then return end
  local w = {}
  for word in string.gmatch(text, "%S+") do w[#w + 1] = word end
  if w[1] == "rh" and leading and data.role[peer] then
    local was = memory.heard[peer]
    memory.heard[peer] = { time = memory.now or 0, map = tonumber(w[2]), x = tonumber(w[3]), y = tonumber(w[4]), z = tonumber(w[5]), hp = tonumber(w[6]),
                           mana = tonumber(w[7]), dead = w[8] == "1", ghost = w[9] == "1", guid = w[10], gear = tonumber(w[11] or ""), water = tonumber(w[12] or ""), rebirth = w[13], counted = was and was.counted }
  elseif w[1] == "ri" and peer == data.leader and w[2] then wb.invite(proper(w[2]))
  elseif w[1] == "ro" and peer == data.leader then orb.heard(w, memory.now_tick or 0)
  elseif w[1] == "rz" and peer == data.leader then include("raid/rebirth").heard(w, memory.now_tick or 0)
  elseif w[1] == "rx" and peer == data.leader then memory.release_told = memory.now_tick or 0
  elseif w[1] == "rk" and data.role[peer] and tonumber(w[3]) and tonumber(w[4]) then      -- the runner sees a crystal
    if not (type(memory.called_c) == "table" and memory.called_c.guid == w[2]) then
      wb.log(string.format("CRYSTAL called by %s at %s %s", peer, w[3], w[4]))
    end
    memory.called_c = { guid = w[2], x = tonumber(w[3]), y = tonumber(w[4]), z = tonumber(w[5]), tick = memory.now_tick or 0 }
  elseif w[1] == "ru" and w[2] then
    memory.unreached = type(memory.unreached) == "table" and memory.unreached or {}
    local now, at = memory.now_tick or 0, memory.unreached[w[2]]
    if not at or now < at or now - at >= 1200 then
      memory.unreached[w[2]] = memory.now_tick or 0
      wb.log(string.format("BODY OUT OF REACH %s at %s %s height %s, map %s; %s stands on it at height %s", w[2], w[3] or "?", w[4] or "?", w[5] or "?", w[6] or "?", peer, w[7] or "?"))
    end
  elseif w[1] == "rg" and leading then
    for _, s in ipairs(here.stops) do
      if s.orb then orb.heard_by_leader(peer, w, s.orb, memory.now_tick or 0, function(t) wb.log(string.format("RAID %.1f %s", memory.now or 0, t)) end) end
    end
  elseif w[1] == "rt" and peer == data.leader then
    if wb.gossip_select then memory.speaking = { npc = tonumber(w[2]), at = memory.now_tick or 0, tries = 0 }
    else wb.tell(data.leader, "rn") end
  elseif w[1] == "rfell" and data.role[peer] and leading then include("raid/fallen").word(peer, w)
  elseif w[1] == "rj" and data.role[peer] then include("raid/healthstone").heard(peer, w, memory.now_tick or 0)
  elseif w[1] == "rv" then include("raid/bot").heard(string.lower(peer), w, memory.now_tick or 0, leading, peer == data.leader)
  elseif w[1] == "rq" and leading then include("raid/stone").no(peer, w, memory.now_tick or 0)      -- a soulstone: the warlock's no, or the order
  elseif w[1] == "rq" and peer == data.leader then include("raid/stone").heard(w, memory.now_tick or 0)
  elseif w[1] == "rb" and peer == data.leader then
    memory.burn_until = (memory.now_tick or 0) + (tonumber(w[2]) or 0) * 4
  elseif w[1] == "rl" and leading then wb.log(string.format("REAGENTS LOW %s %s", string.lower(peer), table.concat(w, " ", 2)))
  elseif w[1] == "rr" and leading then
    reagents_out(peer, table.concat(w, " ", 2))
  elseif (w[1] == "rn" or w[1] == "rd") and leading and memory.call then
    if w[1] == "rn" then memory.call.refused = peer else memory.call.chosen = memory.now_tick or 0 end
  elseif w[1] == "rs" and peer == data.leader then
    local with = w[16] ~= "none" and w[16] or nil
    local holds = {}
    for name, guid in string.gmatch(w[15] or "", "(%a+)=(%w+)") do holds[guid] = name end
    memory.orders = { time = memory.now or 0, phase = w[2], map = tonumber(w[3]), x = tonumber(w[4]), y = tonumber(w[5]), z = tonumber(w[6]), target = w[7],
                      anchor = { x = tonumber(w[8]), y = tonumber(w[9]), z = tonumber(w[10]) },
                      behind = { x = tonumber(w[11]), y = tonumber(w[12]), z = tonumber(w[13]) }, leader = w[14], holds = holds, guest = with, down = w[17] == "1" }
    if w[18] and not leading then include("raid/fallen").heard(here, w[18], tonumber(w[3])) end
  end
end

function on_invite(name)
  if data.role[string.lower(name)] and not memory.resting then return wb.accept_invite() end
  wb.log(string.format("RAID %.1f invitation from %s declined: %s", memory.now or 0, name,
                       memory.resting and "told to rest (say go)" or "our leader is " .. tostring(data.leader)))
  wb.decline_invite()
end

function on_input(text)
  if talents.input(text) then return end      -- "talents five": the build our points go to (talents.lua)
  if include("raid/breaths").input(text) then return end
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = nil
  elseif text == "start" then memory.start = true
  elseif text == "pull" then memory.called, memory.on_hold = true, nil
  elseif text == "unbuffed" then memory.unbuffed = true
  -- Between raids: "free" hands us to the life policy, "raid" calls us back. This file only keeps
  -- the sign (memory.free); world/raider.lua reads it and gives the tick to one half or the other.
  -- Run alone, as today, the raid goes on as if nothing were said.
  elseif text == "free" then memory.free = true wb.log("RAID free: released to life between raids")
  elseif text == "raid" then memory.free = nil wb.log("RAID raid: called back")
  elseif string.match(text, "^raid %a+$") then
    local ok, why = join_raid(string.match(text, "^raid (%a+)$"))
    if not ok then error(why) end
    memory.free = nil
  elseif data.instances[string.match(text, "^place (%a+)$") or ""] then
    -- Which raid is ours next, told to each of us while we stand outside: the one we were last
    -- inside stayed ours, and both halves stood silent at another's door (24 Dec 21:14).
    local key = string.match(text, "^place (%a+)$")
    here, memory.instance = data.instances[key], key
    memory.stop, memory.run, memory.begun, memory.orb, memory.orb_word = 1, { n = memory.run and memory.run.n or 0 }, nil, nil, nil
    memory.cleared, memory.call, memory.gear_stop, memory.avoiding, memory.way, memory.changed = nil, nil, nil, nil, nil, true
    wb.log("RAID place: " .. here.name)
  elseif string.match(text, "^lava %-?[%d.]+ %-?[%d.]+ %-?[%d.]+$") then      -- what the ground is there, for a place we mean to stand on
    local x, y, z = string.match(text, "^lava (%S+) (%S+) (%S+)$")
    lava.tell(tonumber(x), tonumber(y), tonumber(z))
  elseif string.match(text, "^errors %a+ %d+$") then      -- from dev/raid-errors.sh, to the leader
    local name, n = string.match(text, "^errors (%a+) (%d+)$")
    wb.log(string.format("ERRORS %s %s", name, n))
  elseif text == "hold" then   -- to the leader: everyone to it, and nothing more until told "pull"
    memory.on_hold, memory.called, memory.unbuffed = true, nil, nil
    memory.held_stop = memory.begun and memory.run.at and not memory.run.over and memory.stop or nil
    memory.resting, memory.begun, memory.fighting, memory.target, memory.holds, memory.anchor, memory.behind = nil, nil, nil, nil, nil, nil, nil
    memory.run.at, memory.phase, memory.since, memory.changed = nil, "ready", memory.now_tick or 0, true
  elseif string.match(text, "^guest %a+$") then
    memory.guest = string.lower(string.match(text, "^guest (%a+)$"))
    if memory.guest == "none" then memory.guest = nil end
  elseif data.role[string.match(text, "^leader (%a+)$") or ""] == "tank" then
    memory.leader, memory.orders = string.match(text, "^leader (%a+)$"), nil
    follow_leader(memory.leader)
  elseif text == "release" or text == "release anyway" then
    -- Not while one of us lives here who can raise: twenty-four were told to by hand with a priest, a
    -- druid and a shaman alive, and stood as ghosts outside a door no ghost gets in by (27 Dec 02:14).
    -- "anyway": for one who lives and cannot get to them.
    local can = {}
    local r = text == "release" and rawget(wb, "roster") and wb.roster()
    for _, m in ipairs(r and r.members or {}) do
      local h = memory.heard[string.lower(m.name or "")]
      if (m.class == 2 or m.class == 5 or m.class == 7 or m.class == 11) and m.online ~= false and h and h.map == here.map and not h.dead and not h.ghost then can[#can + 1] = m.name end
    end
    if #can > 0 then
      local why = "RELEASE refused: alive here and able to raise: " .. table.concat(can, " ")
      wb.log(why)
      error(why, 0)
    end
    memory.phase, memory.since, memory.changed = "wipe", memory.now_tick or 0, true
  elseif string.match(text, "^stop %d+$") then
    memory.stop = tonumber(string.match(text, "%d+"))
    memory.call = nil
    memory.run.down = memory.run.down or {}      -- those before it are dead, in later tries too
    for i = 1, math.min(memory.stop - 1, #here.stops) do memory.run.down[here.stops[i].boss] = true end
  -- "boss N": that one stop and no other before it, though an earlier "stop" counted it dead:
  -- "stop 3" after a night of "stop 5" left Moam counted dead and the half walked on to the fifth.
  elseif string.match(text, "^boss %d+$") then
    memory.stop = tonumber(string.match(text, "%d+"))
    memory.call = nil
    memory.run.down = memory.run.down or {}
    for i = 1, math.min(memory.stop - 1, #here.stops) do memory.run.down[here.stops[i].boss] = true end
    if here.stops[memory.stop] then memory.run.down[here.stops[memory.stop].boss] = nil end
  elseif spare.order(text) then return      -- gear nobody wears (raid/spare.lua)
  elseif include("raid/bot").order(text) then return        -- "bots on": a repair bot between two fights (raid/bot.lua)
  elseif include("raid/coins").order(text) then return      -- Zul'Gurub's coins and bijous (raid/coins.lua)
  elseif include("raid/opens").order(text) then return      -- "opens zg 1200" (raid/opens.lua)
  elseif include("raid/pets").order(text) then return      -- "pets in", "pets out" (raid/pets.lua)
  elseif gift.order(text) then return      -- loot to who can use it (raid/gift.lua)
  else error("unknown input: " .. text) end
end

include("raid/strike").wrap()      -- last of all: nobody takes blows and does nothing
