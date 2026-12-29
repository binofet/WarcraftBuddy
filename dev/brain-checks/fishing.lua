-- fishing.lua against a small world: a teacher and a seller by a canal, water where x > 20, fish that bite.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local TEACHER, SELLER, STAFF, DAGGER, POLE = 5493, 5494, 1, 2, 6256
local w, fishing, store
local boards = {}                                          -- the shared fishing board, cleared with every world
local function bags()
  local l = {}
  for _, i in ipairs(w.items) do l[#l + 1] = i end
  return l
end
local function find(guid) for _, i in ipairs(w.items) do if i.guid == guid then return i end end end
local function world(o)
  boards = {}
  w = { tick = 1000, time = 7200, x = -100, y = 0, z = 3, money = 5000, free = 5, skill = nil, max = 75, said = {}, casts = 0, pulls = 0, facing = 3, bite_at = 40, equips = 0,
        items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15, quality = 2 }, { guid = "dagger", entry = DAGGER, count = 1, worn = true, slot = 16, quality = 2 } } }
  for k, v in pairs(o or {}) do w[k] = v end
  for k in pairs(inc) do inc[k] = nil end
  memory, store = {}, w.kept or {}
  inc["world/travel"] = { distance = function(ob, p) return math.sqrt((ob.x - p.x) ^ 2 + (ob.y - p.y) ^ 2) end,
    to = function(ob, p, within) if math.sqrt((ob.x - p.x) ^ 2 + (ob.y - p.y) ^ 2) <= within then w.goal = nil return "there" end w.goal = p return "going" end }
  wb = setmetatable({ name = "B",                                  -- "b" is 98: its hours are the even ones
    show = function(what, n) w.shows = (w.shows or 0) + 1 w.showing = what if what and not n then w.bad_show = true end end,
    watched = function() return w.camera end,
    log = function(t) w.said[#w.said + 1] = t end,
    kept = function() return store end, keep = function(k) store = k return true end,
    post = function(board, entry) boards[board] = boards[board] or {} boards[board][wb.name] = entry end,
    posters = function(board) local l = {} for name in pairs(boards[board] or {}) do l[#l + 1] = name end return l end,
    posted = function(board, name) return (boards[board] or {})[name] or {} end,
    items = bags, item_name = function(e) return e == 6291 and "Raw Brilliant Smallfish" or "thing " .. e end,
    item = function(e) return e == POLE and { class = 2, subclass = 20 } or e == 6291 and { class = 7, subclass = 8 } or { class = 2, subclass = 10 } end,
    skills = function() return w.skill and { { id = 356, value = w.skill, max = w.max } } or {} end,
    spell_count = function() return w.skill and 2 or 1 end,
    spellbook = function() return w.skill and { { id = w.rank or 7620, name = "Fishing" }, { id = 7738, name = "Fishing Poles" } } or {} end,
    creature = function(e) return { subname = e == TEACHER and "Fishing Trainer" or e == SELLER and "Fishing Supplies" or "Tailoring Trainer" } end,
    services = function() return { { entry = 77, x = -90, y = 0, z = 3, distance = 10 }, { entry = TEACHER, x = 0, y = 0, z = 3, distance = 100 } } end,
    sellers = function() return { { entry = SELLER, x = 2, y = 0, z = 3, distance = 102 } } end,
    spawns = function(e) return e == TEACHER and { { x = 0, y = 0, z = 3, distance = 100 } } or e == SELLER and { { x = 2, y = 0, z = 3, distance = 102 } } or {} end,
    trainer = function() w.shown = { npc = "t", spells = { { spell = 7733, name = "Apprentice Fishing", state = "available", cost = 100 } } } end,
    trainer_spells = function() return w.shown end,
    learn = function() w.skill, w.money = 1, w.money - 100 end,
    vendor = function() w.sold = { npc = "s", items = { { entry = POLE, price = 23 } } } end,
    vendor_items = function() return w.sold end,
    buy = function() w.money = w.money - 23 w.items[#w.items + 1] = { guid = "pole", entry = POLE, count = 1, quality = 1 } end,
    walkable = function(x, y) if x <= 20 then return x, y, 3 end end,
    water = function(x, y, z) if x > 20 and z < 2.5 then return 5, 1.5, -3.5 end end,       -- told only for a point near its surface
    face = function(a) w.facing = a end,
    stop = function() w.goal = nil end,
    equip = function(guid, slot)
      w.equips = w.equips + 1
      for _, i in ipairs(w.items) do if i.worn and i.slot == slot then i.worn, i.slot = nil, nil end end
      if guid == "pole" then for _, i in ipairs(w.items) do if i.worn and i.slot == 16 then i.worn, i.slot = nil, nil end end end
      local i = find(guid) i.worn, i.slot = true, slot
    end,
    cast = function(id)
      w.casts = w.casts + 1
      local ahead = w.x + math.cos(w.facing) * 15
      if id == (w.rank or 7620) and find("pole") and find("pole").worn and ahead > 20 and not w.refuse then w.line = { guid = "f" .. w.casts, at = w.tick } end
    end,
    bobber = function() if w.line then return { guid = w.line.guid, x = w.x + 15, y = 0, z = 1.5, bite = w.tick - w.line.at >= w.bite_at, bite_ago = 0.1 } end end,
    use_object = function(g)
      if w.line and g == w.line.guid and w.tick - w.line.at >= w.bite_at then
        w.pulls, w.line = w.pulls + 1, nil
        w.items[#w.items + 1] = { guid = "fish" .. w.pulls, entry = 6291, count = 1, quality = 1 }
        w.skill = w.skill + 1
      end
    end,
  }, { __index = function() return none end })
  fishing = include("fishing")
end
local function run(n, f, alone)
  for _ = 1, n do
    w.tick, w.time = w.tick + 1, w.time + 0.25
    if w.goal then
      local d = math.sqrt((w.goal.x - w.x) ^ 2 + (w.goal.y - w.y) ^ 2)
      if d < 2 then w.x, w.y = w.goal.x, w.goal.y else w.x, w.y = w.x + (w.goal.x - w.x) / d * 2, w.y + (w.goal.y - w.y) / d * 2 end
      if w.line then w.broken, w.line = true, nil end
    end
    if w.line and w.tick - w.line.at > 68 then w.line = nil end
    local units = {}
    local dt, ds = math.sqrt(w.x ^ 2 + w.y ^ 2), math.sqrt((w.x - 2) ^ 2 + w.y ^ 2)
    if dt < 60 then units = { { guid = "t", entry = TEACHER, x = 0, y = 0, z = 3, distance = dt }, { guid = "s", entry = SELLER, x = 2, y = 0, z = 3, distance = ds } } end
    local ob = { tick = w.tick, time = w.time, map = 0, x = w.x, y = w.y, z = 3, facing = w.facing, money = w.money, free_slots = w.free, moving = w.goal ~= nil, class = 9, level = 40,
                 units = units, items = {}, presses = {}, in_combat = w.fight or false, dead = false }
    if f then f(ob) end
    w.ob = ob
    fishing.guard(ob)
    if alone then return end
    local mine, left = fishing.time(ob)
    w.took = mine and not w.away and fishing.step(ob, { left = left }) or false
  end
end
local function said(what) for _, t in ipairs(w.said) do if string.find(t, what, 1, true) then return true end end return false end
local function log() return table.concat(w.said, "; ") end

world()
run(800)
expect(w.casts == 0 and w.x == -100 and w.equips == 0, "not switched on: nothing", w.casts)

world()
fishing.input("fish on")
run(1200)
expect(w.skill and said("learning Apprentice Fishing for 100c") and said("buying a pole for 23c"), "the lesson and the pole, from its own purse", log())
expect(w.pulls >= 5 and w.pulls >= w.casts - 1, "every bite is pulled in, one cast after the other", w.pulls .. " of " .. w.casts)
expect(said("caught 1 Raw Brilliant Smallfish"), "and what was caught is told", log())
expect(not w.broken, "nobody walks while the line is out", "broken")
expect(w.x <= 20 and store.fishing.held and store.fishing.hand == "staff" and store.fishing.off == "dagger", "the pole in hand; what it took the place of is kept", "")

expect(w.showing == "fishing" and w.shows >= 2 and w.shows <= 6, "the camera is told, once a minute", (w.shows or 0) .. " " .. tostring(w.showing))
-- A fight: pole away, both weapons back; after it the pole again.
w.fight, w.line = true, nil
run(20)
expect(find("staff").worn and find("staff").slot == 15 and find("dagger").worn and not find("pole").worn, "a fight: both weapons are back in hand", log())
expect(w.showing == nil, "and it is taken back", tostring(w.showing))
local before = w.pulls
w.fight = false
run(300)
expect(w.pulls > before and find("pole").worn, "after it the pole again", w.pulls)

-- Its hour is over, or another matter has the tick: the weapon too.
w.away, w.line = true, nil
run(40)
expect(find("staff").worn and find("dagger").worn and not store.fishing.held, "no longer asked: the weapon is back", log())
w.away = false
w.time = 3600 * 3 + 5
run(100)
expect(find("staff").worn and not w.took, "the other hour is free", "")
fishing.input("fish now")
run(100)
expect(find("pole").worn, "'fish now': whatever the clock says", log())

-- A restart with the pole in hand: memory is gone, the kept file is not.
local kept, items = store, w.items
world({ kept = kept, items = items, skill = 5, away = true })
run(30)
expect(find("staff").worn and find("dagger").worn, "after a restart it still knows its weapon", log())

-- No lack of an end: a place that takes no line is left, and so is one without room or money.
world({ skill = 5, refuse = true, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
fishing.input("fish on")
run(400)
expect(said("another place") and w.casts < 60, "three refusals: another place", w.casts .. " " .. log())
world({ skill = 5, free = 0, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
fishing.input("fish on")
run(100)
expect(w.casts == 0 and not w.took and find("staff").worn, "full bags: the tick goes to others, who sell", log())
-- The trader takes one thing after the other: nobody goes back to the lake before the last (Voktok, 26 Dec).
world({ skill = 5, free = 0, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
fishing.input("fish on")
run(10)
w.free = 1
run(40)
expect(w.casts == 0 and not w.took, "bags that were full: one free slot is no reason to go back", log())
memory.errands = { job = { entry = 1 } }
for _ = 1, 6 do w.free = w.free + 1 run(20) end
expect(w.casts == 0 and not w.took, "the walk to the trader is finished first", log())
memory.errands.job = nil
run(400)
expect(w.casts > 0, "and then it fishes on", log())
world({ money = 10 })
fishing.input("fish on")
run(100)
expect(not w.shows, "and no camera is called for nothing", w.shows)
expect(not w.took and w.x == -100, "no money for the lesson: nobody sets out", log())

-- The line comes in without a bite: cast again.
world({ skill = 5, bite_at = 999, x = 0, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
fishing.input("fish on")
run(400)
expect(said("without a bite") and w.casts >= 3, "no bite: the line goes out again", w.casts)

-- A hobby: nobody switched on. By the canal with the teacher and the seller near: learnt, bought, fished, and an end to it.
local function pass(n, o, f)
  for _ = 1, n do
    run(1, f, true)
    local ob = w.ob
    w.may = fishing.may(ob, o)
    w.used = w.may and fishing.hobby(ob, o) or false
  end
end
world({ x = 5 })
wb.services = function() return { { entry = TEACHER, x = 0, y = 0, z = 3, distance = 5 } } end
wb.sellers = function() return { { entry = SELLER, x = 2, y = 0, z = 3, distance = 3 } } end
pass(1600)
expect(w.skill and w.pulls >= 5 and find("pole").worn and not w.broken, "a hobby: learnt, a pole bought and fished, with nobody switched on", w.pulls .. " " .. log())
pass(1400)
expect(not w.used and find("staff").worn and said("enough for now"), "after ten minutes enough, and the weapon back", log())
local lines = w.casts
pass(2000)
expect(w.casts == lines, "and none for a while", w.casts - lines)
world({ x = 5, skill = 5, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
pass(300)
local casting = w.casts
fishing.stop(w.ob)
w.line = nil
run(30)
expect(casting > 0 and find("staff").worn, "stop: the weapon back at once", log())
-- The lesson and the pole beforehand (Muradin, 26 Dec): those who wait at a pier have neither, and no teacher near it.
local function fetch(n, o)
  local used = 0
  for _ = 1, n do run(1, nil, true) w.took = fishing.lesson(w.ob, o) if w.took then used = used + 1 end end
  return used
end
world()
expect(fetch(200, { near = 60 }) == 0 and w.x == -100, "lesson: nobody goes farther than told", w.x)
fetch(600, { near = 150 })
expect(w.skill and find("pole") and not w.took, "lesson: learnt and the pole bought", log())
expect(w.casts == 0 and w.equips == 0 and not (memory.fishing.hobby and (memory.fishing.hobby.till or memory.fishing.hobby.rest)), "and no fishing, no ten minutes begun", w.casts)
expect(fetch(200, { near = 150 }) == 0, "both had: the tick is not used", "")
world({ money = 150 })
expect(fetch(300, { near = 150, keep = 145 }) == 0 and w.money == 150, "lesson: savings are not touched", w.money)
world()
wb.services = function() return {} end
fetch(600, { near = 150 })
expect(not w.skill and find("pole") and not w.took, "no teacher in reach: the pole alone", log())
world()
wb.sellers = function() return {} end
fetch(600, { near = 150 })
expect(w.skill and not find("pole") and not w.took, "no seller in reach: the lesson alone", log())
world()
fetch(10, { near = 150 })
local going = w.took
fishing.stop(w.ob)
expect(going and not memory.fishing.job, "stop: the errand is dropped", "")
world()
memory.fishing = { on = nil, stat = nil }                                       -- a store from before
fetch(600, { near = 150 })
expect(w.skill and find("pole"), "an older store serves as well", log())
local function angler(o)
  o.items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } }
  o.skill = o.skill or 5
  world(o)
  fishing.input("fish on")
end
-- The camera: told when a line lies in the water, not before; the trip is not over before one has had it.
angler({ x = -100 })
local early, held
run(900, function() if w.line then held = true elseif w.showing and not held then early = w.x end end)
expect(held and not early and w.showing == "fishing", "the camera is told once a line holds, not on the way", early)
angler({ x = 5, refuse = true })
run(400)
expect(w.casts > 3 and not w.shows, "casts that are refused: no camera", w.shows)
w.refuse = false
run(400)
expect(w.showing == "fishing", "then one holds: told", w.showing)
w.refuse = true
run(100)
expect(w.showing == nil, "the place is given up: taken back", w.showing)
angler({ x = 0, time = 3600 * 3 - 300 })
run(1400)
local lines = w.casts
run(400)
expect(w.casts > lines and said("no camera has been here yet"), "its time is over, no camera came: it goes on", log())
w.camera = 1
run(200)
expect(said("a camera has had it") and not w.took and find("staff").worn and not w.showing, "one has had a catch from the cast on: then it is over", log())
angler({ x = 0, time = 3600 * 3 - 300, camera = 1 })
run(1500)
expect(not w.took and not said("no camera has been here"), "had it in time: over with the hour", log())
angler({ x = 0, time = 3600 * 3 - 300 })
run(1200 + 14160)
expect(said("no camera came in 3540 s"), "none in the whole hour after: no longer", log())
w.time = 3600 * 5 - 300
run(1500)
expect(not w.took and find("staff").worn, "and the next time it does not wait at all", log())
angler({ x = 0, time = 3600 * 3 - 300 })
wb.watched = nil
run(1500)
expect(not w.took and find("staff").worn, "a client that cannot tell: over with the hour", log())
-- Water well below, and no deeper than the server asks for (Dunzin by the pond in Orgrimmar, 26 Dec: "no place").
for _, pond in ipairs({ { 9, 2, true, "nine yards below us" }, { 1.5, 0.9, true, "not a yard deep" }, { 1.5, 0.6, false, "too shallow for the server" } }) do
  angler({ x = 5 })
  local top, depth = 3 - pond[1], pond[2]
  wb.water = function(x, y, z) if x > 20 and z < top + 1 and z > top - depth - 1 then return depth, top, top - depth end end
  run(400)
  expect((w.casts > 0) == pond[3], "water " .. pond[4] .. (pond[3] and ": fished" or ": not tried"), w.casts)
end
-- Where the line falls: a canal's own wall hides the water at its foot from some places, and a narrow one takes some lines only.
do
  angler({ x = 5 })
  wb.sight = function(x, y) return y > 6 end               -- only from further along the quay is the water seen
  run(600)
  expect(w.casts > 0 and w.y > 6, "water hidden by the wall: a place from which it is seen", w.casts .. " " .. string.format("%.0f", w.y))
  angler({ x = 5 })
  wb.water = function(x, y, z) if x > 20 and x < 28 and z < 2.5 then return 5, 1.5, -3.5 end end
  run(600)
  expect(w.casts > 0 and said("of 9 lines would lie in water") and not said("9 of 9"), "a narrow canal: the best place there is", log())
  angler({ x = 5 })
  local shape = true
  wb.spell = function(id) return id == 768 and { auras = { 36 } } or nil end
  wb.cancel_aura = function() shape = false end
  local while_cat = 0
  local cast = wb.cast
  wb.cast = function(id) if shape then while_cat = while_cat + 1 end cast(id) end
  run(600, function(ob) ob.class, ob.auras = 11, shape and { { spell = 768 } } or {} end)
  expect(w.casts > 0 and while_cat == 0, "a cat takes its own shape first", w.casts .. " " .. while_cat)
end
-- "fish look": what is found from where one stands, for one who does not fish; on the way as well as standing.
do
  local function look_round(x, water)
    angler({ x = x })
    fishing.input("fish off")
    w.said = {}
    if water then wb.water = water end
    expect(fishing.input("fish look") and not fishing.on(), "fish look: nobody becomes a fisherman by it", "on")
    run(200)
    return log()
  end
  local t = look_round(5)
  expect(string.find(t, "a place %d+ yd off") and string.find(t, "the nearest water %d+ yd off") and w.casts == 0, "it tells the place and the water", t)
  t = look_round(5, function(x, _, z) if x > 20 and z < -10 and z > -14 then return 0.5, -11, -11.5 end end)
  expect(string.find(t, "no place to fish from; the nearest water", 1, true) and string.find(t, "0.5 yd deep, 14.0 yd below", 1, true), "no place: how deep the water is and how far below", t)
  t = look_round(5, function() end)
  expect(string.find(t, "no water the client knows within 68 yd", 1, true) and select(2, string.gsub(t, "looked round", "")) == 1, "none at all: said, once", t)
end
-- The next rank, from the teacher of whom the client still has the list of the first lesson.
angler({ x = 5, skill = 73, camera = 1 })                              -- two fish with the old rank first
w.shown = { npc = "t", spells = { { spell = 7734, name = "Journeyman Fishing", state = "unavailable", cost = 500 } } }
wb.trainer = function() w.reply = w.tick + 3 end
wb.learn = function(id) if id == 7734 then w.max, w.rank, w.before = 150, 7731, w.pulls end end          -- in the place of 7620: as many spells as before
run(800, function() if w.reply and w.tick >= w.reply then w.shown = { npc = "t", spells = { { spell = 7734, name = "Journeyman Fishing", state = "available", cost = 500 } } } end end)
expect(w.max == 150 and said("learning Journeyman Fishing"), "the next rank: the old list is not believed", log())
run(400)
expect(w.before and w.pulls > w.before + 3 and not said("no line in the water"), "and it fishes on with the new rank (Voktok, Drahil, 26 Dec)", log())
-- The pole goes at once, whoever took it: not bought again and again (Merbel 60 times, Barmir 68, 26 Dec).
world({ x = 5 })
fishing.input("fish on")
local buys, buy = 0, wb.buy
wb.buy = function(...) buys = buys + 1 buy(...) table.remove(w.items) end
run(16000)
expect(buys == 1 and said("the one pole we bought is gone") and store.fishing.bought, "a pole that is gone at once is bought once, not again and again", buys)
wb.buy = buy
fishing.input("fish now")                                 -- its own hour is over by now
run(600)
expect(w.casts > 0, "until a person says so again", log())
-- No water of ours in reach: neither the lesson nor the pole.
world({ x = 5 })
fishing.input("fish on")
wb.water = function() end
run(1500)
expect(w.money == 5000 and not w.skill, "no water in reach: nothing is paid for", w.money)
-- A water remembered from another map is not this map's: the fisherman looks round again for one near by.
angler({ x = 0 })
memory.fishing = { on = true, water = { entry = 4574, x = -600, y = 0, z = 3, map = 1 } }
run(200)
expect(w.x >= 0 and w.casts > 0, "a water from another map is forgotten: the near one", w.x)

world({ x = -100, skill = 5, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
pass(400)
expect(not w.may and w.x == -100 and w.casts == 0, "no water near: no, and nobody walks", w.x)
world({ x = 5, money = 10 })
wb.services = function() return { { entry = TEACHER, x = 0, y = 0, z = 3, distance = 5 } } end
pass(400)
expect(not w.may and w.equips == 0, "no money for the lesson: no", log())
world({ x = 5, money = 5000 })
pass(400)
expect(not w.may and w.x == 5, "teacher and seller a hundred yards off: not for a hobby", w.x)
world({ x = 5, skill = 5, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
pass(300, nil, function(o) o.units[#o.units + 1] = { guid = "m", hostile = true, level = 39, distance = 20, x = 10, y = 10, z = 3 } end)
expect(not w.may and w.casts == 0, "an enemy near by: no", w.casts)

world({ x = 5, skill = 5, refuse = true, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
wb.walkable = function(x, y) if x > 10 and x <= 20 and math.abs(y) < 3 then return x, y, 3 end end      -- three places in all
pass(1500)
expect(not w.used and w.casts <= 12 and find("staff").worn, "every place refuses the line: the hobby ends, not only its ten minutes", w.casts .. " " .. log())

-- A store from before a field was added.
world({ skill = 5, x = 0, items = { { guid = "staff", entry = STAFF, count = 1, worn = true, slot = 15 }, { guid = "pole", entry = POLE, count = 1 } } })
memory.fishing = { on = true }
run(200)
expect(w.casts >= 4, "an older store: works", log())
-- A water another fisherman has already caught from is on the board: this one takes it and need not search.
angler({ x = -100 })
boards.fishing = { Muradin = { water = { x = 25, y = 0, z = 3, map = 0, key = "25 0" }, caught = "Raw Brilliant Smallfish" } }
run(200)
expect(said("at 25 0"), "the second one uses the first one's place", log())
-- A water the board knows of, but across the continent: the fisherman does not walk to it.
angler({ x = -100 })
boards.fishing = { Muradin = { water = { x = 5000, y = 0, z = 3, map = 0, key = "5000 0" }, caught = "Raw Brilliant Smallfish" } }
run(300)
expect(not said("5000 0") and said("found by looking round"), "a board water beyond the reach is not walked to", log())
-- No water at all: the search stops at the reach and the fisher waits, instead of growing rings for ever.
angler({ x = -100 })
wb.water = function() end
run(5000)
expect(said("water put off for 20 minutes"), "the search has an end and the fisher waits", log())
-- Two waters on the board, neither carrying an entry of its own: each is looked for under its own name, not the first one's answer over again.
angler({ x = -20 })
boards.fishing = {
  Muradin = { water = { x = 25, y = 0, z = 3, map = 0, key = "25 0" }, caught = "Raw Brilliant Smallfish" },
  Thrall = { water = { x = 27, y = 0, z = 3, map = 0, key = "27 0" }, caught = "Raw Brilliant Smallfish" },
}
run(1)
memory.fishing.later["water 25 0"] = w.tick + 1000          -- the first water is waited out
run(1)
expect(memory.fishing.look and memory.fishing.look.entry == "27 0", "the second water is looked for under its own name", tostring(memory.fishing.look and memory.fishing.look.entry))
-- Two waters on the board: one another fisherman is standing at now (he posted there a moment ago), and one he left a
-- long while ago. This one goes to the one not taken, so the two do not stand on one spot.
angler({ x = -100 })
boards.fishing = {
  Muradin = { water = { x = 25, y = 0, z = 3, map = 0, key = "25 0" }, caught = "Raw Brilliant Smallfish", at = w.time },
  Thrall = { water = { x = 30, y = 0, z = 3, map = 0, key = "30 0" }, caught = "Raw Brilliant Smallfish", at = w.time - 5000 },
}
run(20)
expect(said("at 30 0") and not said("at 25 0"), "two do not stand on one spot", log())
-- A place that gives nothing: the line is pulled in and nothing lands. The water is left alone for a while.
angler({ x = 5 })
wb.use_object = function(g)
  if w.line and g == w.line.guid and w.tick - w.line.at >= w.bite_at then w.pulls, w.line = w.pulls + 1, nil end   -- the pull, but nothing lands
end
run(400)
expect(said("nothing caught there"), "a dry place is left alone", log())
-- A water kept with a key and no entry (found by looking round, or read from the board) is fished like any other.
angler({ x = 0 })
memory.fishing = { on = true, water = { key = "25 0", x = 25, y = 0, z = 3, map = 0 } }
run(200)
expect(w.casts > 0, "a water with a key and no entry is fished", w.casts)
-- A kept water from before keys (memory survives a reload): dropped, and the round looks for one anew (Voktok, 29 Dec: 600 errors).
angler({ x = 5 })
memory.fishing = { on = true, wsearch = { map = 0, x = 5, y = 0, z = 3, i = 0, found = { x = 25, y = 0, z = 3, map = 0 } } }
run(200)
expect(w.casts > 0 and said("found by looking round") and not said("at 25 0"), "a kept water without a key is dropped and looked for anew", log())
-- The same old shape on the board: a note water without a key is not taken; the round looks for one anew.
angler({ x = -100 })
boards.fishing = { Muradin = { water = { x = 25, y = 0, z = 3, map = 0 }, caught = "Raw Brilliant Smallfish" } }
run(200)
expect(said("found by looking round") and not said("at 25 0"), "an old board water without a key is looked for anew", log())
if bad > 0 then error(bad .. " wrong") end
