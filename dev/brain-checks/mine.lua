-- Mining in the field (world/mine.lua, called by world/gather.lua): what is gone to, what is left alone, the camera, the sale.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local w, inc
local function begin(o)
  w = { x = 0, y = 0, tick = 0, value = o.value or 1, veins = o.veins or {}, spawns = o.spawns or {}, units = o.units or {}, said = {}, shows = {}, used = {}, ores = 0, free = 9, party = o.party }
  memory = { trades = { want = { [186] = true } } }
  inc = {
    travel = { distance = function(_, p) return math.sqrt((p.x - w.x) ^ 2 + (p.y - w.y) ^ 2) end, hot = function() return false end, side = function() return "horde" end,
      to = function(_, p, within)
        if o.stuck then return "stuck" end
        local d = math.sqrt((p.x - w.x) ^ 2 + (p.y - w.y) ^ 2)
        if d <= within then return "there" end
        local n = math.min(1.75, d)
        w.x, w.y = w.x + (p.x - w.x) / d * n, w.y + (p.y - w.y) / d * n
        return "going"
      end },
    quest = { deadly = function() return false end, keep = function() return {} end }, company = { on = function() return o.company or false end },
    errands = { repair_estimate = function() return 500 end, junk = function(_, i) return i.entry == 2318 and not w.no_junk end },
    artisan_work = { in_form = function() if w.cat then w.cat = w.cat > 1 and w.cat - 1 or nil return true end return false end },
    supply = { collect = function() w.collects = (w.collects or 0) + 1 return false end },
    market = { news = function() end, stand = function(_, s) w.stand = s return false end },
  }
  function include(n)
    if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
    return inc[n]
  end
  wb = { log = function(t) w.said[#w.said + 1] = t end, stop = function() end, mounted = function() return false end,
    skills = function() return w.skills or { { id = 186, value = w.value } } end, ground_levels = function() return 5, o.ground or 10 end,
    lock = function(e) w.locks = (w.locks or 0) + 1 return ({ [1731] = { ways = { { lock_type = 3, skill = 1 } } }, [1732] = { ways = { { item = 5 }, { lock_type = 3, skill = 65 } } },
      [1617] = { ways = { { lock_type = 2, skill = 1 } } }, [181555] = { ways = { { lock_type = 3, skill = 300 } } }, [9] = { ways = {} } })[e] end,
    object_spawns = function(e) return e == 1731 and w.spawns or {} end,
    item = function(e) return e == 2770 and { class = 7, subclass = 7 } or { class = 7, subclass = 6 } end,
    show = function(what) w.shows[#w.shows + 1] = what or "off" end,
    use_object = function(g) w.used[#w.used + 1] = g w.loot = { id = #w.used, stage = "opening", at = w.tick } end }
end
local gather, errors = nil, 0
local function run(n, change)
  gather = gather or assert(loadfile(BRAINS .. "/world/gather.lua"))()
  local busy = 0
  for _ = 1, n do
    w.tick = w.tick + 1
    if w.loot and w.loot.stage == "opening" and w.tick - w.loot.at > 14 then
      w.loot = { id = w.loot.id, stage = "done", taken = w.empty and 0 or 1 }
      for _, v in ipairs(w.veins) do if v.guid == w.used[#w.used] then v.gone = true end end
      w.ores = w.ores + 1
    end
    local objects = {}
    for _, v in ipairs(w.veins) do
      local d = math.sqrt((v.x - w.x) ^ 2 + (v.y - w.y) ^ 2)
      if not v.gone and d < 100 then objects[#objects + 1] = { guid = v.guid, name = v.name or "Copper Vein", entry = v.entry or 1731, x = v.x, y = v.y, z = 0, distance = d, ready = true } end
    end
    local obs = { tick = w.tick, time = w.tick / 4, x = w.x, y = w.y, z = 0, map = 0, level = 20, health = 100, max_health = 100, auras = {}, party = w.party or {}, presses = {},
      objects = objects, units = w.units, loot = w.loot, free_slots = w.free, items = { { entry = 2770, count = 9 }, { entry = 2318, count = 5 } } }
    if change then change(obs) end
    local ok, used = pcall(gather.step, obs)
    if not ok then errors = errors + 1 print(used) elseif used then
      busy = busy + 1
      if not (memory.gather and memory.gather.why) then errors = errors + 1 end         -- life.lua: "skin-" .. (memory.gather.why or "?")
    end
  end
  return busy
end
local function said(text) for _, t in ipairs(w.said) do if string.find(t, text, 1, true) then return t end end end
local function fresh(o) gather = nil begin(o) end

fresh({ veins = { { guid = "a", x = 60, y = 0 } } })
local busy = run(300)
expect(w.used[1] == "a" and #w.used == 1 and said("mined, 1 so far"), "a vein in sight is gone to and mined, by one who never skinned", table.concat(w.said, "; "))
expect(errors == 0, "and no error where life.lua reads the reason", errors)
expect(said("Copper Vein, 60 yd off"), "how far aside is told", w.said[1])
expect(busy < 100 and w.shows[1] == "mining" and w.shows[#w.shows] == "off", "then it goes back to its day, the camera sent away", busy .. " " .. table.concat(w.shows, " "))
fresh({ veins = { { guid = "a", x = 60, y = 0 }, { guid = "b", x = 220, y = 0 }, { guid = "c", x = 900, y = 0 } },
        spawns = { { x = 60, y = 0, z = 0 }, { x = 220, y = 0, z = 0 }, { x = 900, y = 0, z = 0 } } })
run(900)
expect(#w.used == 2 and w.used[2] == "b", "from a vein on to where the next grows, not to one far off", #w.used .. " " .. table.concat(w.said, "; "))
fresh({ veins = { { guid = "a", x = 60, y = 0 } }, spawns = { { x = 61, y = 0, z = 0 } } })
w.cat = 3
run(300)
expect(#w.used == 1 and not w.cat and said("mined, 1 so far"), "a druid or a shaman leaves its shape first", table.concat(w.said, "; "))
expect(not said("to where it grows"), "where the vein stood is not looked at once more", table.concat(w.said, "; "))
fresh({ veins = { { guid = "a", x = 80, y = 0 } } })
run(8)
w.x = -30                                                  -- the way led back a little: 110 yd, out of its sight
run(300)
expect(w.used[1] == "a", "out of sight on the way: gone on to all the same", table.concat(w.said, "; "))
fresh({ veins = { { guid = "a", x = 80, y = 0 } } })
run(8)
w.veins = {}
run(200)
expect(said("gone") and #w.used == 0, "taken by another: seen from nearer by, and given up", table.concat(w.said, "; "))
fresh({ spawns = { { x = 60, y = 0, z = 0 } } })
expect(run(300) == 0, "no vein in sight: no round is begun", w.said[1])
fresh({ veins = { { guid = "a", x = 60, y = 0, name = "Tin Vein", entry = 1732 } } })
expect(run(100) == 0, "more than the skill bears: left alone", w.said[1])
w.value = 65
expect(run(100) > 0, "and with the skill: taken", w.said[1])
fresh({ value = 299, veins = { { guid = "a", x = 60, y = 0, name = "Fel Iron Deposit", entry = 181555 } } })
expect(run(100) == 0, "Outland's ore: left alone below what its lock asks", w.said[1])
w.value = 300
expect(run(300) > 0 and w.used[1] == "a", "and mined from there on, though no list names it", w.said[1])
fresh({ veins = { { guid = "a", x = 30, y = 0, name = "Silverleaf", entry = 1617 }, { guid = "b", x = 20, y = 0, name = "Chest", entry = 9 }, { guid = "c", x = 20, y = 5, name = "?", entry = 77 } } })
expect(run(100) == 0, "a plant, a chest, a thing not told of yet: left alone", w.said[1])
expect(w.locks < 40, "and what is known is asked once", w.locks)
local near = { { guid = "a", x = 30, y = 0 } }
for _, c in ipairs({ { "a company waits", { company = true } }, { "in a party", { party = { {} } } }, { "ground above us", { ground = 21 } },
                     { "an enemy beside it", { units = { { hostile = true, x = 40, y = 0, distance = 40 } } } } }) do
  c[2].veins = near
  fresh(c[2])
  expect(run(100) == 0 and #w.shows == 0, c[1] .. ": left alone", w.said[1])
end
-- How near an enemy may stand goes by its level: we are 20.
for _, c in ipairs({ { 5, 10, true, "one of 5, ten yards from the vein: mined" }, { 5, 3, false, "one of 5 right beside it: left" }, { 20, 15, false, "one of our level, fifteen yards: left" },
                     { 30, 28, false, "one of 30, 28 yards: left" }, { 30, 33, true, "one of 30, 33 yards: mined" } }) do
  fresh({ veins = { { guid = "a", x = 30, y = 0 } }, units = { { hostile = true, level = c[1], x = 30, y = c[2], distance = 40 } } })
  run(200)
  expect((#w.used == 1) == c[3], c[4], w.said[1])
end
for _, c in ipairs({ { "sick", function(o) o.auras = { { spell = 15007 } } end }, { "half dead", function(o) o.health = 40 end },
                     { "in a fight", function(o) o.in_combat = true end }, { "full bags", function(o) o.free_slots = 0 end } }) do
  fresh({ veins = { { guid = "a", x = 30, y = 0 } } })
  expect(run(100, c[2]) == 0, c[1] .. ": left alone", w.said[1])
end
for _, c in ipairs({ { "gear to mend", { errands = { broken = true } } }, { "leaving ground that keeps killing it", { life = { leave = { x = 1, y = 1 } } } }, { "on the way to a mount", { mount = { trip = {} } } } }) do
  fresh({ veins = { { guid = "a", x = 30, y = 0 } } })
  for k, v in pairs(c[2]) do memory[k] = v end
  expect(run(100) == 0, c[1] .. ": left alone", w.said[1])
end
fresh({ veins = { { guid = "a", x = 30, y = 0 } }, stuck = true })
run(400)
expect(said("no way there") and #w.said == 1, "no way there: not tried again for a while", #w.said)
fresh({ veins = { { guid = "a", x = 5, y = 0 } } })
w.empty = true
run(400)
expect(#w.used == 1 and said("nothing came of it"), "nothing in it: once", #w.used)
expect(memory.trades.keep[2770] and not memory.trades.keep[2318], "ore is kept from the vendor, hides are not", "")
expect(w.stand and w.stand.keep == 500 and not w.stand.junk() and w.collects > 0, "and put up at the auction house we come by, the repair money kept back", "")
local asked, item = 0, wb.item
wb.item = function(e) asked = asked + 1 return item(e) end
run(80)
expect(asked == 0, "what a thing is, is asked once", asked)
do
  local n = 0
  inc.market.stand = function() n = n + 1 w.x = w.x + 3 return n < 40 end
  run(60)
  expect(said("to the auction house or the post: 117 yd off"), "the walk to the auction house is told too", w.said[#w.said])
  inc.market.stand = function() return false end
end
do
  fresh({})
  local ore, bars, casts, refuse = 7, 0, 0, false
  wb.recipes = function() return { { spell = 1, skill = 164, makes = 5, reagents = { { item = 2770, count = 1 } } },
    { spell = 2657, skill = 186, makes = 2840, reagents = { { item = 2770, count = 2 } } } } end
  wb.cast = function(id) casts = casts + 1 if id == 2657 and not refuse then ore, bars = ore - 2, bars + 1 end end
  local function forge(o)
    o.items = {}
    if ore > 0 then o.items[1] = { entry = 2770, count = ore } end
    if bars > 0 then o.items[#o.items + 1] = { entry = 2840, count = bars } end
    o.objects = { { guid = "anvil", type = 8, name = "Anvil", x = 5, y = 0, z = 0, distance = 5 },
                  { guid = "forge", type = 8, name = "Forge", x = 40, y = 0, z = 0, distance = math.abs(40 - w.x) } }
  end
  run(100, forge)
  expect(bars == 3 and ore == 1 and casts == 3 and math.abs(w.x - 40) < 5, "ore is smelted at the forge in sight, as far as it goes", bars .. " " .. casts .. " " .. w.x)
  expect(said("smelted 3 at a forge 40 yd off"), "and told", table.concat(w.said, "; "))
  fresh({})
  ore, bars, casts, refuse = 7, 0, 0, true
  wb.recipes = function() return { { spell = 2657, skill = 186, makes = 2840, reagents = { { item = 2770, count = 2 } } } } end
  wb.cast = function() casts = casts + 1 end
  run(600, forge)
  expect(casts == 3 and said("it would not take it"), "a forge that is none: three tries, then left", casts)
  fresh({ veins = { { guid = "a", x = 5, y = 0 } } })
  w.empty = true
  run(400)
end
run(8, function(o) o.free_slots = 2 end)
expect(memory.trades.keep[2770], "full bags: other things go to the vendor first", "")
w.no_junk = true
run(8, function(o) o.free_slots = 2 end)
expect(not memory.trades.keep[2770], "full bags and nothing else he would take: the vendor gets it after all", "")
memory.mine = { mined = 3 }
run(20)
expect(errors == 0, "a store from before: no error", errors)
memory.trades.want = {}
w.veins = { { guid = "z", x = 5, y = 0 } }
expect(run(50) == 0, "who has no pick or never learnt it: nothing", "")
-- One who took up Herbalism: plants in sight, no veins, no round to where the next grows.
fresh({ veins = { { guid = "p", x = 40, y = 0, name = "Silverleaf", entry = 1617 }, { guid = "q", x = 300, y = 0, name = "Silverleaf", entry = 1617 }, { guid = "a", x = 20, y = 0 } },
        spawns = { { x = 20, y = 0, z = 0 } } })
wb.object_spawns = function() return { { x = 200, y = 0, z = 0 } } end
wb.item = function(e) return e == 765 and { class = 7, subclass = 9 } or e == 2770 and { class = 7, subclass = 7 } or { class = 7, subclass = 6 } end
memory = { trades = { want = { [182] = true } }, mine = { mined = 3, tried = {}, kinds = {} } }       -- a store from before
w.skills = { { id = 182, value = 1 } }
local errors_before = errors
run(400, function(o) o.items[3] = { entry = 765, count = 2 } end)
expect(#w.used == 1 and w.used[1] == "p" and said("Silverleaf, 40 yd off") and said("picked, 1 so far, skill 1"), "a plant in sight is picked, the vein and the far plant left", #w.used .. " " .. table.concat(w.said, "; "))
expect(w.shows[1] == "herbs" and w.shows[#w.shows] == "off", "the camera is told of herbs, and sent away", table.concat(w.shows, " "))
expect(memory.trades.keep[765] and not memory.trades.keep[2770] and memory.mine.mined == 3 and errors == errors_before, "plants are kept from the vendor, ore that is not ours to work is not", memory.mine.mined)
w.skills = { { id = 186, value = 1 } }
memory.trades.want = { [182] = true }
w.veins = { { guid = "h", x = w.x + 5, y = 0, name = "Tin", entry = 1732 } }
expect(run(50) == 0, "a skill it has not: nothing", w.said[#w.said])
-- A beginner in Herbalism goes on to where the next one grows, and begins without seeing one; with its first rank full it does not.
do
  local plants = {}
  for i = 1, 4 do plants[i] = { guid = "p" .. i, x = 150 * i, y = 0, name = "Peacebloom", entry = 1618 } end
  local function beginner(value, max)
    local v = {}
    for i, p in ipairs(plants) do v[i] = { guid = p.guid, x = p.x, y = p.y, name = p.name, entry = p.entry } end
    fresh({ veins = v })
    local lock = wb.lock
    wb.lock = function(e) return e == 1618 and { ways = { { lock_type = 2, skill = 1 } } } or lock(e) end
    wb.object_spawns = function(e) return e == 1618 and plants or e == 1731 and { { x = 60, y = 0, z = 0 } } or {} end
    memory = { trades = { want = { [182] = true } }, mine = { mined = 0, tried = {}, kinds = { [1731] = "Copper Vein" } } }
    w.skills = { { id = 182, value = value, max = max } }
    run(2400)
    return #w.used
  end
  expect(beginner(1, 75) == 4 and said("picked, 4 so far") and not said("Copper"), "a beginner: from plant to plant, the first not in sight; no vein, which it cannot work", #w.used .. " " .. table.concat(w.said, "; "))
  expect(beginner(75, 75) == 0, "its first rank full: only what is in sight", #w.used)
  expect(beginner(80, 150) == 0, "and so with the second", #w.used)
  expect(errors == errors_before, "no error", errors)
end
if bad > 0 then error(bad .. " wrong") end
