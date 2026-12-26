-- Asked to be placed only with all five fit to go in, and no hearthstone for
-- the shops just after being set down at the door (dungeon/ask.lua; Husdan's
-- five, 2026-12-26 01:43 to 01:50).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local said, told = {}, {}
local function has(t) for i, s in ipairs(said) do if string.find(s, t, 1, true) then return i end end end
local function all() return table.concat(said, " | ") end
local door, clock
-- `short`: what Ragsyn says of itself; smith: where one stands, or nil.
local function start(kept_shop)
  said, told, clock = {}, {}, 40000
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  wb = setmetatable({ name = "Ragdan", log = function(t) said[#said + 1] = t end, kept = function() return nil end, keep = function() return true end,
    tell = function(who, t) told[#told + 1] = t return true end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return { smith } end, sellers = function() return {} end, spawns = function() return {} end, items = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, home = function() return 1, -450, -2650 end, move_to = function() return true end, approach = function() return true end,
    path = function(x, y, z) return { points = { { x, y, z } }, length = 500, partial = false } end }, { __index = function() return none end })
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bfd")
  memory.woke, memory.run, memory.start_shop, memory.shop = "used", { n = 1, at = 1, done = true, down = {}, back = {} }, 1, kept_shop
  door = include("instances").instances.bfd.outside.door
  memory.unreachable = string.format("%d:%d", math.floor(door.x), math.floor(door.y))
end
local function run(at, seconds, short)
  for _ = 1, seconds * 4 do
    clock = clock + 1
    local o = { tick = clock, time = clock / 4, guid = "0000000000000156", map = at.map, x = at.x, y = at.y, z = at.z, facing = 0, health = 900, max_health = 900,
                power = 100, max_power = 100, power_type = 1, base_mana = 0, level = 24, race = 2, class = 1, money = 10000, free_slots = 20, items = { { entry = 6948, count = 1, name = "Hearthstone" } },
                units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    for i, n in ipairs({ "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), in_view = true, online = true, distance = 3, x = at.x + 2, y = at.y, z = at.z, health = 900,
                     max_health = 900, power = 100, max_power = 100, power_type = 1, level = 24, dead = false }
      local a = n == "Ragsyn" and short
      memory.heard[string.lower(n)] = { time = o.time, map = at.map, role = n == "Ragmir" and "healer" or "dps", close = true, unfit = a or nil,
                                        needs = a and true or nil, short = a or nil }
    end
    decide(o)
  end
end
local TOWN = { map = 0, x = -450, y = 1500, z = 20 }
smith = { x = -440, y = 1500, z = 20, name = "Smith" }
start(false) run(TOWN, 20)
expect(has("PLACE US ragdan bfd"), "all fit, the shops done: asked at once", all())
start({ x = -100, y = 1500, z = 20, map = 0, made_gap = 1000 }) run(TOWN, 5)
expect(not has("PLACE US ragdan bfd"), "in the middle of the shop round: not asked", all())
start(false) run(TOWN, 20, "a")
expect(not has("PLACE US ragdan bfd") and has("SHORT ragdan bfd: ragsyn:a"), "a hunter without an arrow: SHORT, not asked", all())
expect(has("once more by the hearthstone") and has("home by the hearthstone to shop"), "and home by the stone for them, together", all())
start(false) wb.home = function() return 0, TOWN.x, TOWN.y end run(TOWN, 20, "a")
expect(has("SHORT") and not has("once more by the hearthstone"), "bound in this very town: no stone", all())
run(TOWN, 5)
expect(has("PLACE US ragdan bfd"), "the arrows bought: asked", all())
start(false) wb.home = function() return 0, TOWN.x, TOWN.y end run(TOWN, 590, "a")
expect(not has("PLACE US ragdan bfd"), "ten minutes short: not yet", all())
run(TOWN, 30, "a")
expect(has("PLACE US ragdan bfd"), "and then asked all the same", all())
start(false) memory.ask_hold = "x" run(TOWN, 5, "a")
expect(has("SHORT"), "memory of another shape: no error", all())
-- Set down at the door, one of us short, the nearest smith 1,440 yards off.
local DOOR = { map = 1, x = door.x + 5, y = door.y, z = door.z }
smith = { x = door.x + 1440, y = door.y, z = 20, name = "Smith" }
start(nil) wb.path = function() return nil end run(TOWN, 1, "a") said = {} memory.shop, memory.shop_far, memory.shop_home, memory.home_by = nil, nil, nil, nil
run(DOOR, 1, "a") memory.set_down = memory.now
run(DOOR, 170, "a")
expect(not has("home by the hearthstone"), "just set down at the door: no hearthstone", all())
run(DOOR, 30, "a")
expect(has("home by the hearthstone"), "after three minutes, all there: as before", all())
-- One of us with no spell to raise the dead: held as for arrows. Any rank will do.
do
  start(false) wb.home = function() return 0, TOWN.x, TOWN.y end
  local ask = include("ask")
  local o = { guid = "me", time = 10, x = 0, y = 0, party = { { name = "Ragmir", guid = "g", dead = false } } }
  memory.heard = { ragmir = { time = 9, start = "tv" } }
  expect(table.concat(ask.unfit(o, { "ragdan", "ragmir" }, "ragdan", "-", "-"), " ") == "ragmir:v", "a healer without the raise: listed", table.concat(ask.unfit(o, { "ragdan", "ragmir" }, "ragdan", "-", "-"), " "))
  local list = ask.unfit(o, { "ragdan", "ragmir" }, "ragdan", "-", "-", function(g) return g == "g" end)
  smith = nil
  expect(ask.town(o, list) == true, "one sick from the spirit healer and no smith about: a town is asked for", table.concat(list, " "))
  smith = { x = 50, y = 0, z = 0 }
  expect(ask.town(o, list) == false, "in a town already: not another", table.concat(list, " "))
  expect(ask.town(o, { "ragmir:v" }) == false, "nobody sick: no town for that")
  -- The walk tried first.
  local fa, t = {}, 0
  local function go(seconds, gap) local r for _ = 1, seconds * 2 do t = t + 2 o.tick = t r = ask.stopped(o, fa, gap(t)) end return r end
  expect(not go(300, function(n) return 2000 - n end), "five minutes getting nearer: not stopped", fa.still)
  expect(not go(50, function() return 800 end) and go(20, function() return 800 end), "no nearer for a minute: stopped", fa.still)
  t = t + 2400
  expect(not go(5, function() return 800 end), "ten minutes on: tried again", fa.still)
  fa = {} go(30, function() return 700 end) t = t + 2000
  expect(not go(5, function() return 700 end), "a long fight or rest between: not counted", fa.still)
end
if bad > 0 then error("failed: " .. bad) end
