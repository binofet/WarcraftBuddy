-- A party's mounts: the lesson and the mount bought by each with its own money, and riding together on every long way
-- out of doors. (The owner, 1 Jan 2027, of Ragdan's five on foot from Grom'gol to the Sunken Temple: "Why aren't they
-- riding their mounts?" Five of level 51 with 74 to 327 gold, and none had the 65 for both steps spent on it: nothing
-- in the party's code bought either.) What is wanted, what it costs, who teaches and who sells is world/mount.lua's,
-- the residents' own; here is only what five who walk together do otherwise:
--   word(obs)          in each one's "hi": our race's number while there is something to buy and the money for it, else 0;
--                      and a hundred more for one who has no mount
--   walks(obs, heard)  the leader, out of doors: one of us is on foot, so he does not ride
--   errand(obs, t)     the leader, between two runs: to each place on this land where one of us buys
--   buy(obs, go)       each, once there
--   ride(obs, leader)  a follower: up when the leader is up, down when he is down beside us
--   hold(obs)          a mount is being called: nobody walks out of his own cast
local M = {}
local mount
local function shop()
  if mount == nil then
    local ok, m = pcall(include, "world/mount")
    mount = ok and type(m) == "table" and m or false
  end
  return mount
end
local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local FRESH = 15     -- seconds a word counts: party.lua's, for all it hears
local BESIDE = 12    -- yards: "at the stop", as party.lua says it of a shop
local FOOT = 100     -- in our word, on top of the race's number (there are eleven): no mount of our own
local WAIT = 720     -- ticks: three minutes, as long as party.lua holds a shop's stop for the others

local function seat(id)
  local f = id and wb.spell(id)
  return f and type(f.auras) == "table" and f.auras[1] == 78 and f or nil
end
local function up() return rawget(wb, "mounted") and wb.mounted() or false end

local function ours()
  local best, speed
  for _, sp in ipairs(wb.spellbook() or {}) do
    local f = not sp.passive and seat(sp.id)
    if f and f.auras[2] == 32 and (not speed or f.points[2] > speed) then best, speed = sp.id, f.points[2] end
  end
  return best
end

function M.word(obs)
  local m = shop()
  local ok, place = pcall(function() return m and m.owed(obs) end)
  return (ok and place and obs.race or 0) + (ours() and 0 or FOOT)
end

-- One of us has no mount: all at his pace. (Ragdan's five, 1 January 2027, 13:16 to 13:23: four on swift mounts and the
-- healer without one, left 250 yards behind within a minute, twice, and at last 1,400.)
function M.walks(obs, heard)
  local one
  for name, h in pairs(heard or {}) do
    if type(h) == "table" and type(h.time) == "number" and obs.time - h.time < FRESH and h.map == obs.map and not h.dead and
       type(h.saddle) == "number" and h.saddle >= FOOT then one = name end
  end
  if not one then return false end
  memory.unsaddled = obs.tick      -- class.lua: no mount is called for thirty seconds after
  if not up() or obs.in_combat then return false end
  wb.dismount()
  return true
end

function M.buy(obs, go)
  local m = shop()
  if not m or obs.in_combat or obs.dead or obs.ghost then return false end
  return m.at(obs, function(o, p)
    go(o, p, "to the riding trainer")
    local s = memory.saddle_still
    s = not o.moving and type(s) == "number" and s + 1 or 0
    memory.saddle_still = s
    return s > 20 and "stuck" or "going"      -- five seconds ordered and not moving
  end)
end

-- Who of us buys, by race: names, and the place on this land.
local function wanted(obs, t)
  local by = {}
  local function one(name, race)
    local p = shop() and shop().PLACES[race]
    if p and p.map == obs.map then
      if not by[race] then by[race] = { race = race, place = p, names = {} } end
      table.insert(by[race].names, name)
    end
  end
  if M.word(obs) % FOOT ~= 0 then one(t.me, obs.race) end
  for name, h in pairs(t.heard or {}) do
    if type(h) == "table" and type(h.time) == "number" and obs.time - h.time < FRESH and not h.dead and type(h.saddle) == "number" and h.saddle % FOOT > 0 then one(name, h.saddle % FOOT) end
  end
  return by
end

-- True while it uses the leader's tick. t: me, heard, run, go, say, way_top, upkeep.
function M.errand(obs, t)
  local e = memory.saddle
  if type(e) ~= "table" or type(e.off) ~= "table" or e.map ~= obs.map or e.run ~= t.run then
    e = { map = obs.map, run = t.run, off = {} }
    memory.saddle = e
  end
  local by = wanted(obs, t)
  local to
  for race, w in pairs(by) do
    if not e.off[race] and (race == e.race or not to or to.race ~= e.race and gap(obs, w.place) < gap(obs, to.place)) then to = w end
  end
  if not to then
    if e.race then t.say(obs, "riding: nobody is left who buys here: on") e.race, e.there = nil, nil end
    return false
  end
  table.sort(to.names)
  if e.race ~= to.race then
    -- A whole way, and none over ground far above us: as for a smith (party.lua, shop_stop).
    local p = to.place
    local way, why = wb.path(p.x, p.y, p.z)
    if way == nil and why == "planning" then
      if type(e.asked) ~= "number" or obs.tick < e.asked then e.asked = obs.tick end
      if obs.tick - e.asked < 120 then return true end       -- thirty seconds, as there
    end
    e.asked = nil
    local top = type(way) == "table" and not way.partial and t.way_top(obs, way)
    if type(way) ~= "table" or way.partial or top and top >= obs.level + 8 then
      e.off[to.race] = true
      t.say(obs, string.format("riding: %s could buy at %s, %.0f yards off: %s", table.concat(to.names, ", "), p.at, gap(obs, p),
                               top and "ground of level " .. top .. " on the way" or "no whole way on foot from here"))
      return true
    end
    e.race, e.there, e.names, e.since = to.race, nil, nil, nil
    t.say(obs, string.format("riding: to %s, %.0f yards, where %s buy%s", p.at, gap(obs, p), table.concat(to.names, ", "), #to.names == 1 and "s" or ""))
  end
  if M.buy(obs, t.go) then return true end
  if gap(obs, to.place) > BESIDE then t.go(obs, { x = to.place.x, y = to.place.y, z = to.place.z }, "to the riding trainer") return true end
  -- There: each says for itself when it has bought or given up (its word is 0 then).
  memory.waited = obs.tick
  if not e.there then e.there = obs.tick t.say(obs, "riding: at " .. to.place.at .. ", waiting for " .. table.concat(to.names, ", ")) end
  -- One who says that it buys and cannot come holds nobody for ever (Uther). The time begins anew when one of them is done.
  local names = table.concat(to.names, ", ")
  if e.names ~= names or type(e.since) ~= "number" or obs.tick < e.since then e.names, e.since = names, obs.tick end
  if obs.tick - e.since > WAIT then
    e.off[to.race], e.race, e.there, e.names, e.since = true, nil, nil, nil, nil
    t.say(obs, string.format("riding: three minutes at %s and %s not done: on without", to.place.at, names))
    return false
  end
  if obs.moving then wb.stop() end
  t.upkeep(obs)
  return true
end

-- A mount called and not yet under us: till its cast is over, or the press has failed.
function M.hold(obs)
  local p, at = obs.presses and obs.presses[1], memory.mount_pressed
  if type(at) ~= "number" or obs.tick < at or obs.in_combat or not p or p.stage == "failed" or up() then return false end
  local f = seat(p.spell)
  return f ~= nil and obs.tick - at <= (f.cast_time or 0) * 4 + 4      -- and a second for the answer
end

-- A follower's own walk is never long, so the class's rule (70 yards still to go) never seats it.
function M.ride(obs, leader)
  if not leader or not leader.guid or obs.in_combat or not rawget(wb, "mounted") then return false end
  if M.hold(obs) then return true end
  local his = false
  for _, a in ipairs(wb.auras(leader.guid) or {}) do if seat(a.spell) then his = true end end
  if up() then
    if not his and type(leader.distance) == "number" and leader.distance < 15 then wb.dismount() return true end
    return false
  end
  local was = memory.mount_pressed
  if not his or type(was) == "number" and obs.tick >= was and obs.tick - was < 40 then return false end     -- refused (a roof): again in ten seconds
  local id = ours()
  if not id then return false end
  if obs.moving then wb.stop() return true end
  memory.mount_pressed = obs.tick
  wb.cast(id)
  return true
end

return M
