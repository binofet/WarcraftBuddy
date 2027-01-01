-- A party that cannot get where it was sent does not stand and ask for ever: after a short
-- wait it takes the next dungeon it can reach by itself, a lead's order or not. (Degdan's five,
-- 2026-12-28: ordered to Zul'Farrak over the sea, it stood at Southshore from 08:36 to 23:47,
-- fifteen hours, and asked 183 times. Thrall's rule of that night; it overrules the one of 25 Dec
-- that an order is never changed for another.)
local M = {}
local ride = include("world/ride")
local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }
M.WAIT = 300        -- seconds asked first: what party.lua's stranded() gave a party without an order (Thrall, 2026-12-24)
local PLAN = 120    -- ticks a way may be planned: as party.lua gives the way to a far door
local ABOVE = 8     -- levels over ours at which ground is not walked over: party.lua's "deadly"

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function levels(obs)
  local low, high = obs.level, obs.level
  for _, m in ipairs(obs.party or {}) do
    if type(m.level) == "number" and m.level > 0 then low, high = math.min(low, m.level), math.max(high, m.level) end
  end
  return low, high
end

-- Given up in this life of the memory: not taken again before all others were.
local function given_up()
  if type(memory.given_up) ~= "table" then memory.given_up = {} end
  return memory.given_up
end

-- May this one be taken at all: not the raid team's, not on the other side's land, and its door no
-- place only a placement reaches.
function M.open(obs, inst)
  local side = HORDE[obs.race] and "horde" or "alliance"
  return type(inst) == "table" and type(inst.levels) == "table" and type(inst.outside) == "table" and type(inst.outside.meet) == "table" and
         not inst.outside.cut_off and not inst.outside.untried and not inst.raid and not inst.team and (inst.land == nil or inst.land == side) or false
end

-- Those we could try from here, the likeliest first: for our levels the nearest; then those over the sea
-- our ships go to; then what lies below us, the highest first.
local function list(obs, instances, key)
  local low, high = levels(obs)
  local crossing, next_one, gone = include("crossing"), include("next"), given_up()
  local all = {}
  ride.side, ride.allow = HORDE[obs.race] and "horde" or "alliance", true
  for k, inst in pairs(instances) do
    if k ~= key and gone[k] == nil and M.open(obs, inst) and low >= next_one.from(k, inst) then
      local out, fits = inst.outside, high <= inst.levels[2]
      if out.map == obs.map and not ride.other_land({ map = obs.map, x = obs.x, y = obs.y }, { map = out.map, x = out.meet.x, y = out.meet.y }) then
        all[#all + 1] = { key = k, rank = fits and 1 or 3, by = fits and gap(obs, out.meet) or -inst.levels[1] }
      else
        local way = crossing.way(obs, inst)
        if fits and way and way.by and not way.bare and not way.dress and ride.route(obs, { map = out.map, x = way.by.x, y = way.by.y }) then
          all[#all + 1] = { key = k, rank = 2, by = -inst.levels[1], sea = true }
        end
      end
    end
  end
  table.sort(all, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end if a.by ~= b.by then return a.by < b.by end return a.key < b.key end)
  return all
end

-- Which: its key; nil: none; false: still looking (asked of the planner, one after another).
local look
function M.pick(obs, instances, key, way_top)
  if not look or look.key ~= key or obs.tick < look.seen or obs.tick - look.seen > 40 then
    look = { key = key, all = list(obs, instances, key), i = 1, since = obs.tick }
  end
  look.seen = obs.tick
  while look.i <= #look.all do
    local c = look.all[look.i]
    if c.sea or not rawget(wb, "path") then look = nil return c.key end
    local p = instances[c.key].outside.meet
    local way, why = wb.path(p.x, p.y, p.z)
    if not way and why == "planning" and obs.tick - look.since < PLAN then return false end
    local top = way and not way.partial and way_top(obs, way)
    if way and not way.partial and not (type(top) == "number" and top >= obs.level + ABOVE) then look = nil return c.key end
    look.i, look.since = look.i + 1, obs.tick
  end
  look = nil
  if next(given_up()) then memory.given_up = nil return M.pick(obs, instances, key, way_top) end   -- all tried: from the start
  return nil
end

-- One tick of asking for `key`. t: instances, way_top, say, take(key), busy (a shop round under way).
-- True: another was taken. The wait is one: a new ask, or 50 yards farther, does not begin it again. While one
-- of us is `short` of what the dungeon wants nobody has asked yet, and nobody sets out (ask.lua ends that by itself).
function M.step(obs, key, t)
  local w = memory.asked_since
  if type(w) ~= "table" or w.key ~= key or type(w.at) ~= "number" or obs.time < w.at then
    if t.short and t.short() then return false end
    w = { key = key, at = obs.time }
    memory.asked_since = w
  end
  if obs.time - w.at < M.WAIT or t.busy or obs.in_combat or obs.dead or obs.ghost or t.short and t.short() then return false end
  if type(w.none) == "number" and obs.time >= w.none and obs.time - w.none < M.WAIT then return false end
  local other = M.pick(obs, t.instances, key, t.way_top)
  if other == false then return false end
  if not other then                              -- none: asked on, and looked again after as long
    if not w.none then t.say(obs, "nor is there another dungeon for us that we can reach from here") end
    w.none = obs.time
    return false
  end
  given_up()[key] = true
  memory.asked_since = nil
  t.say(obs, string.format("not placed in %d minutes: %s instead of %s, a way there is known", M.WAIT / 60, t.instances[other].name or other, t.instances[key].name or key))
  t.take(other)
  return true
end

function M.over() memory.asked_since = nil end

return M
