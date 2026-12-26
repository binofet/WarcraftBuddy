-- artisan.lua tells the stream's camera of a plant ahead of time, and takes it back when there is none, or a fight.
local inc = {}
inc.combat = { fight = function() end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local calls, now, places, x, tick, artisan
local function world(o)
  for k in pairs(inc) do if k ~= "combat" then inc[k] = nil end end
  memory, calls, now, x, tick = {}, {}, nil, 0, 1000
  places = o.places
  inc["world/travel"] = { distance = function(ob, p) return math.abs(ob.x - p.x) end, to = function() return "going" end }
  wb = setmetatable({ log = none, items = function() return {} end, recipes = function() return {} end, services = function() return {} end, sellers = function() return {} end,
    skills = function() return { { id = 182, name = "Herbalism", category = 11, value = 1, max = 75 } } end,
    object = function(e) return e == 1618 and { name = "Peacebloom" } or nil end,
    object_spawns = function(e) if e ~= 1618 then return {} end
      local l = {} for _, p in ipairs(places) do l[#l + 1] = { x = p, y = 0, z = 0, distance = math.abs(p - x) } end return l end,
    use_object = function() return true, 1 end, ground_levels = function() return 1, 5 end, xp = function() return 0, 1000 end,
    show = function(what, n) calls[#calls + 1] = what or "back" now = what end }, { __index = function() return none end })
  if o.old then wb.show = nil end
  artisan = include("artisan")
  artisan.input("artisan on")
end
local function step(n, extra, skip)
  for _ = 1, n do
    tick = tick + 1
    local o = { tick = tick, time = tick / 4, guid = "1", race = 1, class = 1, level = 40, map = 0, x = x, y = 0, z = 0, free_slots = 30, money = 0, objects = {}, units = {}, party = {}, items = {}, errands = {}, presses = {}, health = 1, max_health = 1 }
    for k, v in pairs(extra or {}) do o[k] = v end
    artisan.guard(o)
    if not skip then artisan.step(o, {}, 1500) end
  end
end
local list = function() return table.concat(calls, " ") end
world({ places = { 900, 910, 920 } })
step(20)
expect(#calls == 0, "nine hundred yards off: nothing said yet", list())
x = 550
step(40)
expect(now == "herbs" and #calls == 1, "a minute off, where three grow close by: said, once", list())
x = 885
step(20)
expect(now == nil, "all bare: taken back", list())
world({ places = { 300 } })
step(40)
expect(#calls == 0, "one alone is bare more often than not: nothing is said", list())
local plant = { objects = { { guid = "n", name = "Peacebloom", ready = true, distance = 40, x = 40, y = 0, z = 0 } } }
step(20, plant)
expect(now == "herbs" and #calls == 1, "a plant in sight: said, once", list())
step(1, { in_combat = true }, true)
expect(now == nil, "a fight: taken back", list())
world({ places = { 300 } })
step(20, plant)
step(60, nil, true)
expect(now == nil, "the tick goes to something else: taken back", list())
world({ places = { 300, 310, 320 }, old = true })
step(20, plant)
expect(#calls == 0, "a client without the call: nothing, and no error", list())
world({ places = { 300 } })
memory.artisan.shown, memory.artisan.shown_at = nil, nil
step(20, plant)
expect(now == "herbs", "a store from before these fields: said all the same", list())
memory.artisan.shown_at = tick + 5000                    -- the count of ticks began anew
step(1, plant)
expect(memory.artisan.shown_at == nil, "a mark from before a restart is dropped", memory.artisan.shown_at)

-- The way to a plant in sight is asked for once, not every tick: each new route took the place of the last (Gilnus, 26 Dec).
do
  world({ places = { 300 } })
  local asked = 0
  wb.move_to = function() asked = asked + 1 return true, 1 end
  local way = { moving = true, objects = plant.objects }
  step(40, way)
  expect(asked == 1, "a route under way is not asked for again", asked)
  step(30, way)
  expect(asked == 2, "after fifteen seconds it is", asked)
  step(3, { moving = true, objects = { { guid = "m", name = "Peacebloom", ready = true, distance = 30, x = 30, y = 0, z = 0 } } })
  expect(asked == 3, "another plant: at once", asked)
  tick = tick + 20
  step(1, { moving = true, objects = { { guid = "m", name = "Peacebloom", ready = true, distance = 30, x = 30, y = 0, z = 0 } } })
  expect(asked == 4, "something else had the body in between: at once", asked)
  step(9, { moving = false, objects = { { guid = "m", name = "Peacebloom", ready = true, distance = 30, x = 30, y = 0, z = 0 } } })
  expect(asked >= 5 and asked <= 7, "standing still: again each second", asked)
end

-- Crafting: ten in a row, a camera called first, and picking goes on until it is there.
do
  world({ places = { 5000 } })
  local work, herbs, camera, casts = include("artisan_work"), 3, nil, 0
  local LMP, made = 3385, 0
  wb.recipes = function() return { { spell = 3173, name = "Lesser Mana Potion", makes = LMP, reagents = { { item = 785, count = 1 } } } } end
  wb.watched = function() return camera end
  wb.item_name = function(i) return "thing " .. i end
  wb.mounted = function() return false end
  wb.cast = function() casts, herbs, made = casts + 1, herbs - 1, made + 1 end
  local s
  local shelf = { entry = LMP, stock = 2 }                 -- what another of our side has on the board
  wb.posters = function() return { "other" } end
  wb.posted = function() return { side = "horde", at = tick / 4, goods = { shelf } } end
  local function craft(n, left, free)
    local busy = 0
    for _ = 1, n do
      tick = tick + 12
      local bag = { { guid = "h", entry = 785, count = herbs } }
      if herbs == 0 then bag = {} end
      if made > 0 then bag[#bag + 1] = { guid = "p", entry = LMP, count = made } end
      wb.items = function() return bag end
      if work.craft({ tick = tick, time = tick / 4, money = 0, free_slots = free or 20, x = 0, y = 0, z = 0, map = 0, units = {}, items = bag }, s, left) then busy = busy + 1 end
    end
    return busy
  end
  local function fresh(h) s, herbs, made, casts, calls, now, camera = { made = {}, failed = {}, later = {}, stat = {} }, h, 0, 0, {}, nil, nil end
  fresh(3)
  craft(10)
  expect(casts == 0 and #calls == 0, "three could be made: kept for later, nobody called", casts .. " " .. list())
  craft(10, 100)
  expect(casts == 3, "the working time ends: they are made", casts)
  fresh(3) craft(10, nil, 4)
  expect(casts == 3, "or the bags are nearly full", casts)
  fresh(3) craft(620)
  expect(casts == 3 and #calls == 0, "or they have waited half an hour; nobody is called for three", casts .. " " .. list())
  fresh(12) craft(5)
  expect(casts == 0 and calls[1] == "crafting", "twelve: a camera is called, and we go on picking till it comes", casts .. " " .. list())
  camera = 1 craft(20)
  expect(casts == 12, "it is here: all twelve in a row", casts)
  fresh(12) craft(10)
  local early = casts
  craft(40)
  expect(early == 0 and casts == 12, "none comes: made all the same after a minute", early .. " " .. casts)
  shelf.stock = 0
  fresh(3) craft(20)
  expect(casts == 3 and #calls == 0, "nobody of our side has one for sale: the three are made at once", casts .. " " .. list())
  shelf.stock, shelf.entry = 2, 929                        -- only healing potions on the board
  fresh(3) craft(20)
  expect(casts == 3, "another kind on the board does not count", casts)
  shelf.entry = LMP
  fresh(12) s = { made = {}, failed = {}, stat = {}, later = {}, hold = tick + 9999, called = tick + 9999 } craft(60)
  expect(casts == 12, "marks from before a restart do not hold it up", casts)
end
if bad > 0 then error(bad .. " wrong") end
