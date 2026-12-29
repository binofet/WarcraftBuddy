-- Before a run, a banker in view: a raid's five puts away all that
-- may go (dungeon/bank_trip.lua; Thrall, 2026-12-28). The bank's answers as the
-- client gives them (obs.errands: id, kind, stage, code), from Uther's visits by hand.
local inc, bad = {}, 0
function include(n)
  if n == "bank_bag" then
    if not BAG then error("no such file") end
    return { step = function(o, may, go)
      if BAG.over or may.spend ~= o.money then return false end
      if go(o, { x = o.x, y = o.y + 40, z = o.z }, 3) == nil then BAG.over = true return false end
      BAG.steps = BAG.steps + 1
      if BAG.steps >= 20 and not BAG.no_way then BAG.over, BAG.opened = true, true end
      return not BAG.over
    end }
  end
  if n == "raid/to_bank" then
    if NO_LIST then error("no such file") end
    return { allows = function(o, it, tank)
      if type(o.free_slots) ~= "number" or tank ~= TANK then return false, "asked wrongly" end
      if it.entry == 3 then if LATE > 0 then LATE = LATE - 1 return false, "not known in full yet" end return true end
      if it.entry == 1 or it.entry == 9 then return true end return false, "kept" end }
  end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said, told, put, opened, moved
TANK, LATE = true, 0
local function all() return table.concat(said, " | ") end
local function has(t) return all():find(t, 1, true) ~= nil end
local FIVE = { "Vendan", "Venmir", "Ventok", "Vensyn", "Venbel" }
-- w: free, goods (how many may go), kept (how many may not), room (places in the bank), name, stage (of a deposit)
local function run(w)
  for k in pairs(inc) do inc[k] = nil end
  said, told, put, opened, moved, NO_LIST = {}, {}, {}, 0, 0, w.no_list
  local bags, errands, id, dist, room, t = {}, {}, 5, w.far or 20, w.room or 50, 0
  local function add(e) for i = 1, (w.goods or 0) + (w.kept or 0) do bags[i] = { guid = "g" .. i, entry = i <= (w.goods or 0) and 1 or 2, count = 1, inventory_type = 0, quality = 3 } end end
  add()
  for i, e in ipairs(w.also or {}) do bags[#bags + 1] = { guid = "e" .. e, entry = e, count = 1, inventory_type = 0, quality = 3 } end
  TANK, LATE = (w.name or "Vendan") == "Vendan", w.late or 0
  bags[#bags + 1] = { guid = "worn", entry = 1, count = 1, worn = true, inventory_type = 5, quality = 4 }
  bags[#bags + 1] = { guid = "bag", entry = 1, count = 1, inventory_type = 18, quality = 1 }
  local gone, walked = 0, 0
  BAG = w.bag
  local function errand(kind, stage, code) id = id + 1 errands = { { id = id, kind = kind, stage = "sent", code = 0, age = 0, till = t + 2, becomes = stage, with = code } } end
  wb = setmetatable({ name = w.name or "Vendan", log = function(s) said[#said + 1] = s end, kept = function() return {} end, keep = none,
    tell = function(n, s) if s == "atbank" then told[#told + 1] = n end end, items = function() return bags end,
    path = function(x, y, z) return { length = 20, points = { { x, y, z } }, partial = false } end, move_to = function(x) moved = moved + 1 if w.known and not w.stuck and math.abs(x + 4895) < 5 then walked = walked + 5 end return true end,
    approach = function(g) if g == "banker" and not w.stuck then if w.known then walked = math.min(w.known - 2, walked + 5) else dist = math.max(2, dist - 5) end end return true end,
    bank_items = function() return {}, room + (BAG and BAG.opened and 12 or 0), 1, 100000 end,
    bank = function() opened = opened + 1 errand("bank", w.shut and "failed" or "done", 0) return true end,
    deposit = function(g)
      put[#put + 1] = g
      if w.stage then return errand("deposit", w.stage, 0) end
      if room == 0 and BAG and BAG.opened then room, BAG.opened = 12, nil end
      if room == 0 then return errand("deposit", "failed", 51) end
      if g == w.odd then return errand("deposit", "failed", 17) end
      room, gone = room - 1, gone + 1
      for i, it in ipairs(bags) do if it.guid == g then table.remove(bags, i) break end end
      errand("deposit", "done", 0)
    end,
    item = function(e) return { class = e == 9 and 9 or e == 3 and 4 or 7, subclass = 0, quality = 3, inventory_type = 0 } end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function(f) return f == 0x20000 and w.known and { { entry = 2461, x = -4895, y = -1000 - w.known, z = 504 } } or {} end, sellers = function() return {} end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, spawns = function() return {} end, uses = function() return {} end, on_mount = function() return false end }, { __index = function() return none end })
  if w.old_client then rawset(wb, "bank", nil) end
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. (w.key or "scholo"))
  memory.woke, memory.phase, memory.since, memory.stop, memory.on_map, memory.arrived, memory.arrived_time = "used", "outside", 0, 1, 0, 0, 0
  memory.run = { n = 3, at = 1, done = true, down = {}, back = {}, last_fight = 0, pulls = 9 }
  memory.bank_trip = w.memory
  for tick = 20, 20 + (w.ticks or 300) do
    t = tick
    for _, e in ipairs(errands) do if t >= e.till then e.stage, e.code = e.becomes, e.with end end
    local o = { tick = t, time = t / 4, guid = "0000000000000400", map = 0, x = -4895, y = -1000, z = 504, facing = 0, health = 6000, max_health = 6000, power = 50, max_power = 100, power_type = 1,
                level = 60, race = 1, class = 1, money = 100000, free_slots = (w.free or 2) + gone, items = bags, quests = w.quests, objects = {}, party = {}, errands = errands, presses = {}, auras = {}, base_mana = 100,
                run_speed = 7, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false, casting_spell = 0, units = {} }
    if w.known then o.y, dist = -1000 - walked, w.known - walked end
    if not w.nobody and not (w.known and dist > 40) then
      o.units[1] = { guid = "banker", name = "Soleil Stonemantle", entry = 2461, x = -4895, y = -1000 - dist, z = 504, distance = dist, level = 30, health = 100, max_health = 100, hostile = false, dead = false,
                     npc_flags = 0x20001, unit_flags = 0, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
    end
    memory.now = o.time
    local n = 0
    for i, name in ipairs(FIVE) do
      if name ~= wb.name then
        n = n + 1
        o.party[n] = { name = name, guid = string.format("%016X", 0x3FF + i), online = true, in_view = true, distance = 3, x = -4895, y = -1000, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1, level = 60, dead = false }
      end
    end
    if w.word and tick <= w.word and tick % 4 == 0 then on_message("Venmir", "atbank") end
    if tick == w.rest then on_input("rest") elseif tick == w.go_on then on_input("go") end
    if w.each then w.each(o) end
    decide(o)
  end
end
local BOSSES = 12
run({ free = 2, goods = 20 })
expect(#put == 20 and opened == 1 and has("20 stacks put in") and not has("full"), "to the banker, opened once, and all that may go", #put .. " " .. opened .. " " .. all())
local clean = true for _, g in ipairs(put) do if g == "worn" or g == "bag" then clean = false end end
expect(clean, "nothing worn, no bag")
run({ free = 2, goods = 20, also = { 9, 3 } })
expect(put[1] == "e3" and put[2] == "e9" and put[3] == "g1", "gear first, then recipes, then goods", table.concat(put, " "))
run({ free = 2, also = { 3 }, late = 40 })
expect(put[1] == "e3", "gear whose facts come later: asked again, not given up", all())
run({ free = 2, goods = 20, quests = { { id = 1, objectives = { { kind = "item", id = 1, have = 2, need = 10 } } } } })
expect(#put == 0 and has("nothing that"), "what a quest in the log collects: stays", all())
run({ free = 30, goods = 5 })
expect(#put == 5, "with places enough too: trash fills them", all())
run({ free = 2, goods = 20, room = 3, bag = { steps = 0 } })
expect(#put == 17 and has("15 stacks put in") and has("the bank is full"), "full after three: a bag of twelve more, filled too, then full", #put .. " " .. all())
run({ free = 11, goods = 20, room = 1, bag = { steps = 0 } })
expect(#put == 2 and BAG.steps == 0 and has("the bank is full"), "full, and as many places as bosses: no bag bought", #put .. " steps " .. BAG.steps .. " " .. all())
run({ free = 9, goods = 20, room = 0, bag = { steps = 0 }, each = function(o) if BAG.steps > 5 and not BAG.over then o.free_slots = 13 end end })
expect(BAG.steps == 20 and has("12 stacks put in"), "a bag begun is seen through", "steps " .. BAG.steps .. " " .. all())
run({ free = 2, goods = 20, rest = 30 })
expect(#put > 0 and #put < 20 and not has("stacks put in"), "a hand's rest holds it, at once", #put .. " " .. all())
run({ free = 2, goods = 20, rest = 30, go_on = 150, ticks = 500 })
expect(#put == 20 and has("20 stacks put in"), "and after go it is done to its end", #put .. " " .. all())
run({ free = 2, goods = 20, room = 3, bag = { steps = 0, no_way = true }, ticks = 600 })
expect(#put == 4 and has("the bank is full"), "no way to the bag: ended", #put .. " " .. all())
run({ free = 2, kept = 20 })
expect(#put == 0 and opened == 0 and has("nothing that may go there"), "nothing allowed: said, and on", all())
run({ free = 2, goods = 20, room = 3 })
expect(#put == 4 and has("3 stacks put in") and has("the bank is full"), "the bank full after three: said, and on", #put .. " " .. all())
run({ free = 2, goods = 20, odd = "g1" })
expect(put[1] == "g1" and put[2] == "g2" and not has("full"), "one refused for itself: the next one", all())
run({ free = 2, goods = 20, stage = "unknown" })
expect(#put == 1 and has("no sure answer"), "no sure answer: never sent twice", #put .. " " .. all())
run({ free = 2, goods = 20, shut = true })
expect(#put == 0 and opened == 1 and has("not opened to us"), "not opened to us: on", all())
run({ free = 2, goods = 20, stuck = true })
expect(#put == 0 and has("no way to Soleil Stonemantle"), "no way to him: given up", all())
run({ free = 2, goods = 20, nobody = true })
expect(#put == 0 and not has("bank:"), "no banker in view: nothing")
run({ free = 2, goods = 20, known = 90 })
expect(#put == 20 and has("20 stacks put in"), "a banker of the town out of view: to where one stands", #put .. " " .. all())
run({ free = 2, goods = 20, known = 400 })
expect(#put == 0 and not has("bank:"), "none within this town: nothing", all())
run({ free = 2, kept = 20, known = 90 })
expect(#put == 0 and opened == 0 and has("0 stacks put in, 2 free places for 12 bosses: nothing that may go there"), "nothing allowed: nobody walks there for nothing", moved .. " " .. all())
run({ free = 2, goods = 20, known = 90, nobody = true })
expect(#put == 0 and has("no banker where one should stand"), "nobody there: said, and on", all())
run({ free = 2, goods = 20, known = 90, stuck = true })
expect(#put == 0 and has("no way to the banker"), "no way there: given up", all())
run({ free = 2, goods = 20, no_list = true })
expect(#put == 0, "no list of what may go: nothing", #put)
run({ free = 2, goods = 20, old_client = true })
expect(#put == 0, "a client without a bank: nothing", #put)
run({ name = "Ventok", free = 2, goods = 20 })
expect(#put > 0 and #told > 0 and told[1]:lower() == "vendan", "a member at it: the leader is told", #put .. " " .. #told)
run({ free = 2, goods = 20, memory = { run = 3, put = "x" } })
expect(#put > 0, "memory of another shape: no error", all())
local stood = true
run({ free = 30, word = 100, ticks = 80, each = function() if memory.branch and memory.branch ~= "bank: the others" and memory.now > 8 then stood = memory.branch end end })
expect(stood == true, "the leader stands while one of us is at it", stood)
run({ free = 30, word = 100, ticks = 200 })
expect(memory.branch ~= "bank: the others", "and goes on when the word ends", memory.branch)
if bad > 0 then error("failed: " .. bad) end
