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
if bad > 0 then error(bad .. " wrong") end
