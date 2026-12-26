-- Plants that grow under water: Stranglekelp, half of every Lesser Mana and Mana Potion. One plant a dive.
-- Only for who is switched on ("artisan dive on"); without the client's water calls nothing changes.
--
--   local dive = include("artisan_dive")
--   dive.able(obs, s, p)                 -- a growing place deeper than we wade, that we would dive for
--   dive.begin(obs, s, place, safe)      -- true when a shore to start from was found; then s.dive is set
--   dive.step(obs, s, go, open, safe)    -- true while on it. go: as in artisan.lua; open(node): picks it; safe(p): no danger there
--   dive.wet(s)                          -- true once in the water: nothing else may take the tick
--   dive.air(obs)                        -- every tick, by the policy, before all but the dead: up for air at half the
--                                        -- breath, and out of the water when the work ended under it. True when it used the tick.
--
-- To the nearest shore; along the surface to above the plant; down when nothing hostile is near and nobody fights us;
-- pick; up; back to the shore. Only a third to a quarter of the places hold a plant at a time (the public data's
-- pools), so a place in sight and empty is not swum to, and from an empty one it goes on along the surface to the next.
local M = {}

M.WADE, M.DEEP = 1.5, 30              -- yards of water over a plant: under the first it is waded to, past the second left alone
local FAR_OUT = 180                   -- yards from the shore (the client swims 200 in one line)
local CLEAR = 25                      -- yards about the plant without an enemy
local WEAK = 20                       -- levels under ours at which a creature is none, unless an elite: a Lake Frenzy of 15 kept one of 43 from its plant twice
local REACH = 4
local SIGHT, ON = 60, 150             -- yards: a plant that near would show; how far on to the next place
local HERB = 2045
local MOST = 720                      -- ticks in the water, all in all
local AGAIN, LONG = 2400, 57600       -- ticks before a place is tried again: nothing there, and a death or no way
local TIRED = 2                       -- deaths at it after which it is switched off

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function calls() return wb.water ~= nil and wb.swim_to ~= nil and wb.breath ~= nil end
local function cover(p) local depth, top = wb.water(p.x, p.y, p.z) if type(depth) == "number" and type(top) == "number" then return top - p.z, top end end

function M.able(obs, s, p)
  if not s.dives or not calls() then return false end
  local over = cover(p)
  return over ~= nil and over > M.WADE and over <= M.DEEP
end

function M.wet(s) return s.dive ~= nil and s.dive.phase ~= "shore" end

-- From the plant outward in sixteen directions: where the water ends. All between is water, so the swim is a straight line.
local function shores(place, top, safe)
  local list = {}
  for i = 0, 15 do
    local dx, dy = math.cos(i * math.pi / 8), math.sin(i * math.pi / 8)
    local edge
    for r = 5, FAR_OUT, 5 do
      local p = { x = place.x + dx * r, y = place.y + dy * r, z = top, map = place.map }
      if type((wb.water(p.x, p.y, p.z))) ~= "number" then
        if edge then list[#list + 1] = { x = p.x, y = p.y, z = top, map = place.map, edge = edge, r = r } end
        break
      end
      edge = p
    end
  end
  table.sort(list, function(a, b) return a.r < b.r end)
  local out = {}
  for _, p in ipairs(list) do if #out < 3 and safe(p) then out[#out + 1] = p end end
  return out
end

function M.begin(obs, s, place, safe)
  local over, top = cover(place)
  if not over then return false end
  local list = shores(place, top, safe)
  if #list == 0 then return false end
  s.dive = { place = place, top = top, over = over, shores = list, phase = "shore", at = obs.tick }
  return true
end

local function done(obs, s, rest, why)
  local d = s.dive
  s.visited[d.place.key] = obs.tick + rest
  wb.log(string.format("artisan: dive for %s, %.0f yd deep, %.0f yd out: %s, %.0f s in the water, %.0f under", d.place.name, d.over, d.shores[1] and d.shores[1].r or 0,
    (why or d.why or "nothing") .. (d.on and string.format(" (%d places looked at)", d.on + 1) or ""), d.entered and (obs.tick - d.entered) / 4 or 0, (d.under or 0) / 4))
  s.dive, s.place = nil, nil
end

local function home(d, why) d.why, d.phase, d.refused = d.why or why, "home", 0 end

-- One leg through the water: "there", "going", or nil when the client refuses it for the third time.
local function swim(obs, d, p, within)
  if math.sqrt((obs.x - p.x) ^ 2 + (obs.y - p.y) ^ 2 + (obs.z - p.z) ^ 2) <= within then return "there" end
  if obs.moving and d.to == p.key then return "going" end
  local ok, no = wb.swim_to(p.x, p.y, p.z)
  if ok == false or ok == nil then
    d.refused, d.no = (d.refused or 0) + 1, no
    if d.refused >= 12 then return nil end                      -- three seconds of no
  else d.refused, d.to = 0, p.key end
  return "going"
end

-- Seconds of breath left and in full; nil with the head above water. The lower of the server's word and our own count
-- from the first word on: its reading was seen to stay at full while four drowned (Bolvar, 24 Dec).
local function breath(obs, d)
  local left, full = wb.breath()
  if type(left) ~= "number" or type(full) ~= "number" then d.down_at = nil return nil end
  if not d.down_at or obs.tick < d.down_at then d.down_at = obs.tick end
  return math.min(left, full - (obs.tick - d.down_at) / 4), full
end

local function enemy_near(obs, p)
  for _, u in ipairs(obs.units or {}) do
    local weak = not u.is_player and type(u.level) == "number" and u.level > 0 and u.level <= (obs.level or 0) - WEAK
    if weak then
      local kind = u.entry and wb.creature and wb.creature(u.entry)
      weak = type(kind) == "table" and kind.rank == 0             -- not known: no
    end
    if u.hostile == true and not u.dead and not weak and u.x and apart(u, p) <= CLEAR then return u end
  end
end

local function away(obs, p) return math.sqrt((obs.x - p.x) ^ 2 + (obs.y - p.y) ^ 2 + (obs.z - p.z) ^ 2) end
local function growing(obs, place)
  local node
  for _, o in ipairs(obs.objects or {}) do
    if o.name == place.name and o.ready and apart(o, place) <= 8 and (not node or o.distance < node.distance) then node = o end
  end
  return node
end
-- In sight, and for two seconds nothing there.
local function empty(obs, d)
  if growing(obs, d.place) or away(obs, d.place) > SIGHT then d.looked = nil return false end
  d.looked = d.looked or obs.tick
  return obs.tick - d.looked >= 8
end
-- Water all the way in a straight line: the swim there, and the one home from there, are then not refused.
local function open_water(a, b, z)
  local n = math.max(1, math.floor(apart(a, b) / 5))
  for i = 1, n do
    if type((wb.water(a.x + (b.x - a.x) * i / n, a.y + (b.y - a.y) * i / n, z))) ~= "number" then return false end
  end
  return true
end
-- From an empty place on to the next: a plant that shows, else a place out of sight. False when there is none.
local function onward(obs, s, d, safe)
  local best, least, list
  local function look(p)
    local key = string.format("%d:%d:%d", obs.map, math.floor(p.x), math.floor(p.y))
    local seen, far = s.visited[key], apart(obs, p)
    if key ~= d.place.key and not (seen and obs.tick < seen) and far <= ON and far < (least or math.huge) and M.able(obs, s, p) and safe(p) and open_water(obs, p, d.top) then
      local own = shores({ x = p.x, y = p.y, map = obs.map }, d.top, safe)
      if #own > 0 then best, least, list = { x = p.x, y = p.y, z = p.z, map = obs.map, key = key, name = d.place.name, deep = true }, far, own end
    end
  end
  for _, o in ipairs(obs.objects or {}) do if o.name == d.place.name and o.ready and o.x then look(o) end end
  if not best then
    for _, p in ipairs(wb.object_spawns and wb.object_spawns(HERB, 32) or {}) do if away(obs, p) > SIGHT then look(p) end end
  end
  s.visited[d.place.key] = obs.tick + AGAIN
  if not best then return false end
  d.over, d.top = cover(best)
  d.shores = list
  d.place, s.place, d.looked, d.refused, d.to, d.on = best, best, nil, 0, nil, (d.on or 0) + 1
  return true
end

function M.step(obs, s, go, open, safe)
  local d = s.dive
  if not d then return false end
  local place = d.place
  if place.map ~= obs.map then s.dive = nil return false end
  s.doing = "diving for " .. place.name
  if d.phase == "shore" then
    local shore = d.shores[1]
    if not shore then done(obs, s, LONG, "no way to a shore") return true end
    if obs.tick - d.at > 2400 then done(obs, s, AGAIN, "ten minutes on the way") return true end
    if empty(obs, d) then done(obs, s, AGAIN, "not grown back, seen from the shore") return true end
    -- Close to it: the client swims over ten dry yards at the most, and this point lies up to five from the water.
    if apart(obs, shore) > 4 then
      local how = go(obs, shore, 2)
      if how == "stuck" then table.remove(d.shores, 1) end
      if how ~= "there" then return true end
    end
    if wb.mounted and wb.mounted() then wb.dismount() return true end
    if obs.moving then wb.stop() return true end
    if (obs.health or 1) < 0.7 * (obs.max_health or 1) then return false end          -- a meal first
    if enemy_near(obs, place) then done(obs, s, AGAIN, "an enemy by it") return true end
    d.phase, d.entered = "out", obs.tick
  end
  local shore = d.shores[1]
  if wb.fatigue and wb.fatigue() then home(d, "too far out") end
  local left, full = breath(obs, d)
  if left then d.under = (d.under or 0) + 1 end
  if left and left < full / 2 and d.phase ~= "home" and d.phase ~= "up" then d.why, d.phase = "half the breath gone", "up" end
  if obs.tick - d.entered > MOST and d.phase ~= "home" then home(d, "too long") end
  local above = { x = place.x, y = place.y, z = d.top - 1.2, key = "above" }
  if d.phase == "out" then
    if empty(obs, d) then
      if not onward(obs, s, d, safe or function() return true end) then home(d, "not grown back") end
      return true
    end
    -- Into the water first: from a beach higher than a yard the straight line to the plant runs through the air, and the
    -- client refuses it past ten yards.
    local e = shore and shore.edge
    if e and not d.wet then
      local how = apart(obs, e) > 3 and swim(obs, d, { x = e.x, y = e.y, z = d.top - 1.2, key = "in" }, 1)
      if how == "going" then return true end
      d.wet, d.refused, d.to = true, 0, nil                      -- in, or refused: then the long line is tried as it is
    end
    local how = swim(obs, d, above, 4)
    if not how then home(d, "the way out refused: " .. string.gsub(tostring(d.no), "%s+$", "")) return true end
    if how == "going" then return true end
    local node = growing(obs, place)
    if not node then return true end
    if obs.in_combat or enemy_near(obs, place) then home(d, obs.in_combat and "in a fight" or "an enemy by it") return true end
    d.node, d.phase = node.guid, "down"
  end
  if d.phase == "down" then
    local node
    for _, o in ipairs(obs.objects or {}) do if o.guid == d.node and o.ready then node = o end end
    if not node then d.why, d.phase = "gone", "up" return true end
    -- An object's own distance is over the ground: from the surface, right above it, that says "here" (Gilnus, 26 Dec:
    -- four plants found, each "opened" twice from thirteen yards up, and never once under water).
    if away(obs, node) > REACH then
      local how = swim(obs, d, { x = node.x, y = node.y, z = node.z + 0.5, key = "plant" }, 2.5)
      if not how then d.why, d.phase = "the way down refused", "up" end
      return true
    end
    if obs.moving then wb.stop() return true end
    if d.opened then                                             -- picked, and it is still there: once more, then up
      if d.opened >= 2 then d.why, d.phase = "would not be picked", "up" return true end
    end
    d.opened, d.had = (d.opened or 0) + 1, s.stat.picked or 0
    open(node)
    d.phase = "picked"
    return true
  end
  if d.phase == "picked" then                                    -- artisan.lua holds still until the loot is over
    if (s.stat.picked or 0) > d.had then d.why, d.phase = "picked", "up" else d.phase = "down" end
    return true
  end
  if d.phase == "up" then
    local how = swim(obs, d, { x = obs.x, y = obs.y, z = d.top - 1.2, key = "up" }, 1.5)
    if how == "going" then return true end
    home(d)
  end
  -- Home: to the last of the water, from where one walks.
  local e = shore and shore.edge
  local how = e and swim(obs, d, { x = e.x, y = e.y, z = d.top - 1.2, key = "home" }, 5)
  if how == "going" and apart(obs, e) > 5 then return true end
  if obs.moving then wb.stop() end
  done(obs, s, d.why == "picked" and AGAIN or how and AGAIN or LONG)
  return true
end

-- The last guard, for every tick of the policy's.
function M.air(obs)
  local s = memory.artisan
  if type(s) ~= "table" or not calls() then return false end
  local d = s.dive
  if obs.dead or obs.ghost then
    if d and M.wet(s) then
      s.drowned = (s.drowned or 0) + 1
      done(obs, s, LONG, "died")
      if s.drowned >= TIRED then s.dives, s.dirty = nil, true wb.log("artisan: diving switched off after " .. s.drowned .. " deaths") end
    end
    s.dive = nil
    return false
  end
  -- Taken off the map in the water (a match, a summons): that dive is over, its shore is on another map (Tirion).
  if d and d.place.map ~= obs.map then
    if M.wet(s) then wb.log("artisan: dive for " .. d.place.name .. " dropped: we are on another map") end
    s.dive, s.place, s.pending, d = nil, nil, nil, nil
  end
  if not d or not M.wet(s) then
    -- Under water for some other reason, a diver all the same knows the way up.
    local left, full = wb.breath()
    if not s.dives or type(left) ~= "number" or type(full) ~= "number" or left >= full / 2 then return false end
    local _, top = cover(obs)
    if not top then return false end
    if not obs.moving or obs.tick % 8 == 0 then wb.swim_to(obs.x, obs.y, top - 1.2) end
    return true
  end
  -- Asked by artisan.step within two seconds (ten while the plant is picked: a resident is not asked during a cast):
  -- it looks to the air itself.
  local idle = s.asked == nil or obs.tick < s.asked or obs.tick - s.asked > (s.pending and 40 or 8)
  if not idle and not obs.in_combat then return false end
  local left, full = breath(obs, d)
  local low = left and left < full / 2
  if obs.in_combat then d.fought = obs.tick end
  if obs.in_combat and not low then return false end             -- fought where we are, while there is air
  d.why = d.why or (d.fought and "broken off after a fight" or "broken off")
  if left then
    swim(obs, d, { x = obs.x, y = obs.y, z = d.top - 1.2, key = "up" }, 0.5)
    return true
  end
  if obs.in_combat then return false end
  s.pending = nil
  d.phase = "home"
  return M.step(obs, s, function() return "stuck" end, function() end)
end

return M
