-- The Grim Guzzler's back door (round_of_ale.lua): six mugs from the barkeeper, two at a
-- time to Private Rocknot, the wait by the door, and Phalanx fought on the ramp behind it.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local PLUGGER, ROCKNOT, PHALANX = "F13000251B000001", "F13000251F000002", "F13000251E000003"
local said, w
wb = setmetatable({
  name = "Ragdan",
  log = function(t) said[#said + 1] = t end,
  keep = function() return true end, kept = function() return nil end,
  spellbook = function() return {} end, spell_count = function() return 0 end, uses = function() return {} end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  move_to = function(x, y, z)   -- `bar`: the door is shut, no step onto the ramp
    if not (w.bar and x > 874 and y < -227.5) then w.x, w.y, w.z = x + w.off, y, z end
    w.went[#w.went + 1] = string.format("%.0f %.0f", x, y) return true end,
  raw_move_to = function(x, y, z) if not (w.bar and x > 874 and y < -227.5) then w.x, w.y, w.z = x, y, z end return true end,
  approach = function(g) for _, u in ipairs(w.units) do if u.guid == g then w.x, w.y, w.z = u.x + 1, u.y, u.z end end return true end,
  path = function(x, y, z) return { length = 5, partial = false, points = { { x, y, z } } } end,
  vendor = function(g) w.list = { npc = g, items = { { entry = 11325, price = 600, stack = 1, available = 10 } } } return true end,
  vendor_items = function() return w.list end,
  buy = function(e, n) w.buys = w.buys + 1 if e == 11325 and not w.sold_out then w.mugs, w.money = w.mugs + n, w.money - 600 end return true end,
  quest_turn_in = function(g, q) w.given = w.given + 1 if g == ROCKNOT and q == 4295 and w.mugs >= 2 and not w.deaf then w.mugs = w.mugs - 2 end return true end,
  friendly = function() return false end, creature = function() return { type = 9 } end,   -- a golem: no totem, no trap
  attack = function(g) w.struck[#w.struck + 1] = g return true end,
  use_object = function(g) w.used[#w.used + 1] = g return true end,
}, { __index = function() return none end })

local function scene(opt)
  said = {}
  w = { x = 890, y = -197, z = -43.6, mugs = opt.mugs or 0, money = opt.money or 100000, buys = 0, given = 0, went = {}, used = {}, struck = {}, off = opt.off or 0, bar = opt.on, units = {},
        sold_out = opt.sold_out, deaf = opt.deaf }
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance brd")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  local at
  for i, s in ipairs(include("instances").instances.brd.stops) do if s.opens == 170571 then at = i end end
  if not at then return nil end
  memory.stop, memory.since = at, 1000
  local open
  for tick = 1, opt.ticks or 300 do
    local t = tick + 4000
    if w.given >= 3 and w.mugs == 0 and opt.opens and not open then open = tick + opt.opens end
    w.units = { { guid = PLUGGER, entry = 9499, name = "Plugger Spazzring", x = 888, y = -178, z = -43 },
                { guid = ROCKNOT, entry = 9503, name = "Private Rocknot", x = 891, y = -198, z = -44 },
                { guid = PHALANX, entry = 9502, name = "Phalanx", x = 869, y = -225, z = -44 } }
    local units = {}
    for _, u in ipairs(w.units) do
      u.faction = 734
      u.hostile, u.dead, u.is_player, u.health, u.max_health, u.unit_flags, u.level = false, false, false, 5000, 5000, 0, 55
      u.distance = math.sqrt((u.x - w.x) ^ 2 + (u.y - w.y) ^ 2)
      if u.distance < 12 then units[#units + 1] = u end      -- a full bar: only the nearest are in view
    end
    if opt.hostile and open and tick >= open then
      for _, u in ipairs(units) do if u.entry == 9502 then u.hostile, u.target, u.unit_flags = true, "0000000000000342", 0x80000 end end
    end
    local o = { tick = t, time = t / 4, guid = "0000000000000342", map = 230, x = w.x, y = w.y, z = w.z, facing = 0,
                health = 5000, max_health = 5000, power = 0, max_power = 1000, power_type = 1, level = 58, class = 1,
                money = w.money, free_slots = 20, items = {}, units = units, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = opt.hostile and open and tick >= open or false, moving = false, move_remaining = 0, dead = false, ghost = false }
    if w.mugs > 0 then o.items[1] = { guid = "4000000000000001", entry = 11325, count = w.mugs, name = "Dark Iron Ale Mug", slot = 23, bag = 255 } end
    o.objects[1] = { guid = "F110000000004F2F", entry = 170571, name = "Bar Door", type = 0, x = 870.7, y = -228.9, z = -43.8,
                     distance = 5, ready = not (open and tick >= open + (opt.late or 0)) }
    o.objects[2] = { guid = "F110000000004F30", entry = 165738, name = "Dark Iron Ale Mug", type = 3, x = 892, y = -181.8, z = -42.8, distance = 3, ready = true }
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      local c = ({ 5, 8, 3, 4 })[i]
      o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = o.x - 3, y = o.y, z = o.z, health = 3000, max_health = 3000, power = opt.dry and open and tick >= open and 600 or 3000, max_power = 3000,
                     power_type = c == 4 and 3 or 0, level = 58, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 230 %s 0 0 0 1 0 0 - 0", n == "Ragmir" and "healer" or "dps"))
    end
    decide(o)
    if opt.hostile and open and tick > open + 3 + (opt.late or 0) then return tick, at end
    if memory.stop ~= at and not opt.on then return tick, at end
  end
  return nil, at
end
local function told(text) return table.concat(said, "|"):find(text, 1, true) ~= nil end

local done, at = scene({ opens = 40 })
expect(at ~= nil, "Blackrock Depths has the stop that opens the bar's back door", at)
if not at then error("failed: " .. bad) end
expect(done and w.buys == 6 and w.given == 3 and w.mugs == 0, "six mugs bought, given two at a time, and on when the door is open",
       string.format("%s buys %d given %d mugs %d | %s", tostring(done), w.buys, w.given, w.mugs, table.concat(said, " | ")))
expect(told("done: a round for Private Rocknot"), "and said", table.concat(said, " | "))
expect(#w.used == 0, "no mug is taken from a table", table.concat(w.used, ","))
expect(memory.stop == at + 1 and include("instances").instances.brd.stops[at + 1].boss == 9502, "Phalanx is next", memory.stop)

done = scene({ mugs = 6, opens = 40 })
expect(done and w.buys == 0 and w.given == 3, "six already in the bags: none bought", w.buys .. " " .. w.given)
done = scene({ money = 1000 })
expect(done and w.buys == 0 and told("copper wanted"), "too poor for six: said, none bought, on without", table.concat(said, " | "))
done = scene({ sold_out = true })
expect(done and w.buys <= 8 and told("he does not sell us any"), "he sells none: not asked for ever", w.buys .. " " .. table.concat(said, " | "))
done = scene({ mugs = 6, deaf = true })
expect(done and w.given <= 8 and told("he does not take it"), "he takes none: not asked for ever", w.given .. " " .. table.concat(said, " | "))
done = scene({ ticks = 1200 })
expect(done and w.buys == 12 and w.given == 6 and told("the door stays shut after two rounds"), "the door stays shut: one more round, then on without",
       tostring(done) .. " " .. w.buys .. " " .. w.given)

scene({ opens = 40, hostile = true })
local a = memory.anchor
expect(type(a) == "table" and math.abs(a.x - 880) < 1 and math.abs(a.y + 228.5) < 1 and told("not here: fought at 880"), "Phalanx turns on us by the door: fought on the ramp behind it",
       (a and string.format("%.0f %.0f", a.x, a.y) or "no anchor") .. " " .. table.concat(said, " | "))
-- The door bursts a second after he turns on us, or the healer is at a fifth: the ramp all the same.
for _, c in ipairs({ { "the door bursts after he turns", { opens = 40, hostile = true, late = 4 } }, { "the healer is low", { opens = 40, hostile = true, dry = true } } }) do
  scene(c[2])
  a = memory.anchor
  expect(type(a) == "table" and math.abs(a.x - 880) < 1 and math.abs(a.y + 228.5) < 1, c[1] .. ": the ramp all the same", a and string.format("%.0f %.0f", a.x, a.y) or "no anchor")
end
-- The round comes to nothing: Phalanx, neutral among the guests, is left in peace. (Uther's scene.)
for _, off in ipairs({ 0, 1, 2, 2.9 }) do
  for _, c in ipairs({ { "shut after two rounds", { ticks = 2600, on = true } }, { "too poor", { ticks = 1500, on = true, money = 1000 } } }) do
    c[2].off = off
    scene(c[2])
    expect(#w.struck == 0 and told("Phalanx left in peace") and not told("back for Phalanx") and not told("Phalanx seen in passing") and not told("seeking Phalanx"),
           string.format("%s, %.1f yards off: Phalanx is not struck, sought or gone back for", c[1], off), #w.struck .. " " .. table.concat(said, " | "))
    expect(memory.stop ~= at + 1, "and the run goes on past him", memory.stop)
  end
end
if bad > 0 then error("failed: " .. bad) end
