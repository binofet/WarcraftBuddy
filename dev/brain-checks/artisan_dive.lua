-- artisan_dive.lua, through artisan.lua: a plant under water is dived for by who is switched on, and by nobody else;
-- up at half the breath, never down with an enemy near, out of the water when the work ends under it.
local inc = {}
local fought = 0
inc.combat = { fight = function() fought = fought + 1 end }
inc.supply = nil
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
-- The sea: land where x < 0, the bed falls half a yard a yard, level 0; the plant lies at x = 40, 18 yards down.
local w, artisan
local function depth_at(x) return x > 0 and math.min(x / 2, 25) or nil end
local function world(o)
  w = { tick = 1000, x = -60, y = 0, z = 1, sea = depth_at, plant = { x = 40, y = 0, z = -18 }, up = true, breath = 180, full = 180, said = {}, dives = 0, deepest = 0, picks = 0, walked = 0 }
  for k, v in pairs(o or {}) do w[k] = v end
  for k in pairs(inc) do if k ~= "combat" then inc[k] = nil end end
  memory = {}
  wb = setmetatable({
    log = function(t) w.said[#w.said + 1] = t end,
    skills = function() return { { id = 182, name = "Herbalism", category = 11, value = 150, max = 225 } } end,
    object = function(e) return e == 2045 and { name = "Stranglekelp" } or w.leaf and e == 1617 and { name = "Silverleaf" } or nil end,
    object_spawns = function(e) 
      if e == 1617 and w.leaf then return { { x = w.leaf.x, y = w.leaf.y, z = w.leaf.z, distance = 20 } } end
      if e ~= 2045 then return {} end
      local l = { { x = w.plant.x, y = w.plant.y, z = w.plant.z, distance = 100 } }
      for _, p in ipairs(w.empty or {}) do l[#l + 1] = { x = p.x, y = p.y, z = p.z, distance = 100 } end
      return l
    end,
    water = function(x, y) local d = w.sea(x, y) if d then return d, 0, -d end end,
    swim_to = function(x, y, z) w.swims = (w.swims or 0) + 1 if w.refuse then return false, "a wall" end if w.x < -9 then return false, "the line leaves the water" end
      -- Over a yard above the water is dry too, and ten dry yards are the most (character.cpp, swim_to).
      local far = math.sqrt((x - w.x) ^ 2 + (y - w.y) ^ 2 + (z - w.z) ^ 2)
      for i = 1, math.max(1, math.floor(far / 3)) do
        local t = i / math.max(1, math.floor(far / 3))
        local h, deep = w.z + (z - w.z) * t, w.sea(w.x + (x - w.x) * t, w.y + (y - w.y) * t)
        if not (deep and h < 1) and far * t > 10 then return false, "the line leaves the water" end
      end w.goal, w.way = { x = x, y = y, z = z }, "swim" return true end,
    move_to = function(x, y, z) w.goal, w.way = { x = x, y = y, z = w.beach or 1 }, "walk" return true end,
    stop = function() w.goal = nil end,
    breath = function() if w.z < -2 then return w.shown or w.breath, w.full end end,
    use_object = function()                                      -- the server opens nothing from over five yards
      w.tries = (w.tries or 0) + 1
      if math.sqrt((w.x - w.plant.x) ^ 2 + (w.y - w.plant.y) ^ 2 + (w.z - w.plant.z) ^ 2) <= 5 then w.opened = w.tick w.picks = w.picks + 1 end
      return true, 1
    end,
    xp = function() return 0, 1000 end,
    creature = function() return not w.unlisted and { rank = w.elite and 1 or 0 } or nil end,
  }, { __index = function() return none end })
  inc["world/travel"] = { distance = function(ob, p) return math.sqrt((ob.x - p.x) ^ 2 + (ob.y - p.y) ^ 2) end,
    to = function(ob, p, within) if math.abs(ob.x - p.x) <= (within or 4) then return "there" end if w.no_way then return "stuck" end wb.move_to(p.x, p.y, p.z) return "going" end }
  artisan = include("artisan")
  artisan.input("artisan on")
  if w.on ~= false then artisan.input("artisan dive on") end
end
local function obs()
  local objects, units = {}, {}
  local d = math.sqrt((w.x - w.plant.x) ^ 2 + (w.y - w.plant.y) ^ 2 + (w.z - w.plant.z) ^ 2)
  if w.up and d < 90 then objects[1] = { guid = "f1100000000000aa", name = "Stranglekelp", ready = true, x = w.plant.x, y = w.plant.y, z = w.plant.z, distance = math.sqrt((w.x - w.plant.x) ^ 2 + (w.y - w.plant.y) ^ 2) } end   -- over the ground, as the client gives it
  if w.enemy then units[1] = { guid = "murloc", hostile = true, level = w.enemy_level, entry = 7, is_player = w.player, x = w.enemy, y = 0, z = -5, distance = 20 } end
  local loot
  if w.opened and not w.stubborn then
    loot = w.tick - w.opened < 12 and { stage = "taking" } or w.tick - w.opened < 16 and { stage = "done", taken = 2, left = 0 } or nil
    if w.tick - w.opened == 12 then w.up = false end
  end
  return { tick = w.tick, time = w.tick / 4, guid = "0000000000000001", race = 1, level = 43, map = 0, x = w.x, y = w.y, z = w.z, free_slots = 10, health = 100, max_health = 100,
           objects = objects, units = units, party = {}, items = {}, money = 50000, moving = w.goal ~= nil, loot = loot, in_combat = w.fight or false, dead = w.dead or false }
end
local function run(n, f)
  for _ = 1, n do
    w.tick = w.tick + 1
    local g = w.goal
    if g then
      local d = math.sqrt((g.x - w.x) ^ 2 + (g.y - w.y) ^ 2 + (g.z - w.z) ^ 2)
      local step = w.way == "swim" and 1.2 or 1.8
      if d <= step then w.x, w.y, w.z, w.goal = g.x, g.y, g.z, nil else w.x, w.y, w.z = w.x + (g.x - w.x) / d * step, w.y + (g.y - w.y) / d * step, w.z + (g.z - w.z) / d * step end
    end
    if w.z < -2 then w.breath = w.breath - 0.25 else w.breath = w.full end
    w.least = math.min(w.least or 999, w.breath)
    w.deepest = math.min(w.deepest, w.z)
    local o = obs()
    if f then f(o) elseif not artisan.air(o) then artisan.step(o, {}, 1500) end
  end
end
local function said(what) for _, t in ipairs(w.said) do if string.find(t, what, 1, true) then return true end end return false end
local function log() return table.concat(w.said, "; ") end

-- Both kinds of plant are wished for, and one on land is always nearer.
for _, o in ipairs({ { true, "who dives goes for the kelp first" }, { false, "who does not dive goes to the leaf" } }) do
  world({ leaf = { x = -160, y = 0, z = 1 }, on = o[1] })
  include("artisan_work").asked_for = function() return { Stranglekelp = true, Silverleaf = true } end
  run(3)
  local p = memory.artisan.place or memory.artisan.dive and memory.artisan.dive.place
  expect(p and p.name == (o[1] and "Stranglekelp" or "Silverleaf"), "both wished for: " .. o[2], p and p.name)
end

-- The best potion wished for comes before the least, though its plant is farther; not where one of its plants is out of reach.
for _, o in ipairs({ { { Stranglekelp = true }, "Stranglekelp", "the best potion's plant, though farther" },
                     { { Stranglekelp = true, Goldthorn = true }, "Silverleaf", "one of its two grows nowhere near: the next potion" } }) do
  world({ leaf = { x = -100, y = 0, z = 1 }, sea = function() end, plant = { x = 200, y = 0, z = 1 }, on = false })
  include("artisan_work").asked_for = function() return { Stranglekelp = true, Silverleaf = true, Goldthorn = o[1].Goldthorn }, { { lacks = o[1], level = 31 }, { lacks = { Silverleaf = true }, level = 5 } } end
  run(3)
  local p = memory.artisan.place
  expect(p and p.name == o[2], "wished for: " .. o[3], p and p.name)
end

world()
run(500)
expect(w.picks == 1 and said("taken=2") and said(": picked"), "the plant is dived for and picked", log())
expect(w.z > -2 and w.x < 12, "and it is back at the shore", w.x .. " " .. w.z)
expect(w.least > 90, "with more than half the breath left all along", w.least)

expect(w.tries == 1 and w.deepest < -12, "it is opened from beside it, not from the surface above it", (w.tries or 0) .. " " .. w.deepest)

world({ beach = 5, z = 5 })
run(500)
expect(w.picks == 1 and not said("refused"), "from a beach five yards above the water: in at the shore first, then out", log())

world({ on = false })
run(500)
expect(w.deepest > -1 and w.picks == 0, "not switched on: nobody goes in", w.deepest)

world({ plant = { x = 100, y = 0, z = -40 }, sea = function(x) return x > 0 and math.min(x / 2, 45) or nil end })
run(500)
expect(w.deepest > -1, "forty yards down: left alone", w.deepest)

world({ enemy = 45 })
run(500)
expect(w.deepest > -3 and w.picks == 0 and said("an enemy by it"), "an enemy by the plant: not down", w.deepest .. " " .. log())

world({ enemy = 45, enemy_level = 16 })
run(500)
expect(w.picks == 1, "a creature 27 levels under ours is none", log())
for _, o in ipairs({ { enemy_level = 24 }, { enemy_level = 16, elite = true }, { enemy_level = 16, player = true }, { enemy_level = -1 }, { enemy_level = 16, unlisted = true } }) do
  o.enemy = 45
  world(o)
  run(400)
  expect(w.deepest > -3 and w.picks == 0, "but one nearer our level, an elite, a player and one not known are", w.deepest)
end

world()
run(500, function(o) o.in_combat = w.x > 0 if not artisan.air(o) then artisan.step(o, {}, 1500) end end)
expect(w.deepest > -3 and w.picks == 0 and said("in a fight"), "in a fight: not down", w.deepest .. " " .. log())

world({ up = false })
run(500)
expect(w.deepest > -3 and said("not grown back") and w.x < 12, "nothing there: back from the surface", log())

world({ full = 24, breath = 24 })
run(500)
expect(w.least > 6 and w.z > -2, "little breath: up at half of it", w.least)
-- The server's reading stays at full while the air goes: our own count turns us back.
world({ full = 24, breath = 24, shown = 24, stubborn = true })
run(700)
expect(w.least > 0 and said("half the breath gone"), "a reading that stays at full is not believed", w.least .. " " .. log())

-- The half hour ends under water: the policy calls only artisan.air.
world()
run(500, function(o) if not w.cut then if w.z < -10 then w.cut = true end end if not artisan.air(o) and not w.cut then artisan.step(o, {}, 1500) end end)
expect(w.cut and w.z > -2 and w.x < 12 and said("broken off"), "the work ends under water: up, and to the shore", w.x .. " " .. w.z .. " " .. log())

-- Up to five yards inland the shore's point: close to it before the swim, for the client swims over ten dry yards at most.
world({ plant = { x = 41, y = 0, z = -18 } })
run(500)
expect(w.picks == 1, "from a shore point inland: gone close to the water first", log())

-- An empty place in sight of the shore is not swum to; from one farther out it goes on to the next.
world({ up = false, plant = { x = 40, y = 0, z = -18 } })
run(400)
expect((w.swims or 0) == 0 and said("seen from the shore"), "in sight and empty: nobody goes in", log())
world({ plant = { x = 90, y = 110, z = -20 }, empty = { { x = 90, y = 0, z = -20 } } })
run(900)
expect(w.picks == 1 and said("2 places looked at") and w.x < 12 and w.z > -2, "from an empty place on to the next, and home from there", log())
world({ plant = { x = 90, y = 110, z = -20 }, empty = { { x = 90, y = 0, z = -20 } }, sea = function(x, y) if (y or 0) > 40 and (y or 0) < 60 then return nil end return depth_at(x) end })
run(300)
expect(not said("2 places looked at") and said("not grown back"), "land between: not on from there", log())

-- Summoned away while under water: nothing of the old map is steered for.
world()
local swims = 0
run(400, function(o)
  if w.z < -8 and not w.gone then
    w.gone, w.goal = true, nil
    local swim = wb.swim_to
    wb.swim_to = function(...) swims = swims + 1 return swim(...) end
    wb.breath = function() return 20, 180 end                -- in water there too, and short of air
    wb.water = function() return nil end
  end
  if w.gone then o.map = 1 end
  if not artisan.air(o) and not w.gone then artisan.step(o, {}, 1500) end
end)
expect(w.gone and swims == 0 and memory.artisan.dive == nil and said("on another map"), "taken to another map: the dive is dropped", swims .. " " .. log())

-- A fight under water: fought while there is air, then up.
world({ full = 40, breath = 40 })
run(700, function(o) if w.z < -10 then w.fight = true o.in_combat = true end if not artisan.air(o) and not w.fight then artisan.step(o, {}, 1500) end end)
expect(w.least > 8 and w.z > -2, "a fight under water: up when half the breath is gone", w.least .. " " .. w.z)

world({ no_way = true })
run(500)
expect(w.deepest > -1 and w.x == -60 and said("no way to a shore"), "no way to the shore: given up", log())
world({ refuse = true })
run(500)
expect(w.deepest > -1 and w.picks == 0 and said("refused"), "the client refuses the swim: given up", log())

-- Two deaths at it: switched off, and that is kept.
world()
for _ = 1, 2 do
  w.x, w.z, w.goal, w.up, w.dead = -60, 1, nil, true, false
  memory.artisan.visited = {}
  run(400, function(o) if w.z < -8 then w.dead = true o.dead = true end if not artisan.air(o) and not w.dead then artisan.step(o, {}, 1500) end end)
end
expect(memory.artisan.dives == nil and said("switched off after 2 deaths"), "two deaths: switched off", log())
-- A store from before this file.
world()
memory.artisan = { on = true, dives = true, tried = {}, visited = {}, gain = {}, stat = { nodes = 0, xp = 0, fights = 0 }, made = {}, failed = {}, later = {} }
run(500)
expect(w.picks == 1, "an older store: works", log())
if bad > 0 then error(bad .. " wrong") end
