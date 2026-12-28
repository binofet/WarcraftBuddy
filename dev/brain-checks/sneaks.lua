-- Those that sneak by our way (dungeon/sneaks.lua) and the one who waits at
-- the door (dungeon/fetch.lua, hold). dg5h, the Blood Furnace, 2026-12-26
-- 01:24-01:34: a rogue in stealth beside the way in killed the priest twice.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said, told, moves, kept = {}, {}, {}, nil
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
-- opt: name, x, y, units(tick, me), kept, ticks, alone, word (ticks at which the leader says atdoor), route
local function run(opt)
  said, told, moves, kept = {}, {}, {}, opt.kept
  for k in pairs(inc) do inc[k] = nil end
  local me, to = { x = opt.x or 131, y = opt.y or -81, z = -3 }, nil
  local leader = opt.name == "Ourdan"
  local names = { "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }
  wb = setmetatable({ name = opt.name, log = function(t) said[#said + 1] = t end, keep = function(t) kept = t return true end, kept = function() return kept end,
    tell = function(to_, t) told[#told + 1] = to_ .. " " .. t return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function(e) return e == 17491 and { { x = 107, y = -96.6, z = -14, distance = 29 }, { x = 480, y = 180, z = 9, distance = 400 } } or {} end,
    auras = function(g) return g == "f130004453000014" and opt.sneaking and { { spell = 30991 } } or {} end,
    spell = function(id) return id == 30991 and { name = "Stealth" } or nil end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } to = { x = x, y = y, z = z } return true end, stop = function() to = nil end,
    approach = function() return true end, path = function() return { length = opt.route or 34, partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bf")
  memory.woke, memory.inside, memory.phase, memory.shop = "used", true, "ready", false
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 9, down = {} }
  memory.stop, memory.since, memory.on_map, memory.arrived = 1, 1000, 542, 0
  memory.came_in = { map = 542, x = 0, y = 14, z = -3 }
  for k, v in pairs(opt.memory or {}) do memory[k] = v end
  for tick = 1, opt.ticks or 60 do
    if to then
      local dx, dy = to.x - me.x, to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, me.z, to = to.x, to.y, to.z or me.z, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    local t = 8000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 542, x = me.x, y = me.y, z = me.z, facing = 0, health = 5000, max_health = 5000,
                power = 3000, max_power = 3000, power_type = leader and 1 or 0, level = 63, class = leader and 1 or 5, money = 100000, free_slots = 20, items = {},
                units = opt.units and opt.units(tick, me) or {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false,
                moving = to ~= nil, move_remaining = to and 20 or 0, dead = false, ghost = false }
    memory.now = o.time
    for i, n in ipairs(names) do
      if n ~= opt.name then
        local with = not opt.alone
        o.party[#o.party + 1] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = with, online = true, distance = with and 3 or 400,
                       x = with and me.x - 3 or 436, y = with and me.y or 60, z = me.z, health = 4000, max_health = 4000, power = 3000, max_power = 3000,
                       power_type = 0, level = 63, dead = false }
        on_message(n, string.format("hi 542 %s 0 0 0 1 0 0 - 0", n == "Ourmir" and "healer" or n == "Ourdan" and "tank" or "dps"))
      end
    end
    if opt.word and opt.word(tick) then on_message("Ourdan", "atdoor") end
    if opt.each then opt.each(tick) end
    decide(o)
  end
  return me
end
local function went(x, y) for _, m in ipairs(moves) do if math.abs(m.x - x) < 1 and math.abs(m.y - y) < 1 then return true end end return false end
local KNOWN = { sneakers = { ["17491"] = "Laughing Skull Rogue" } }
local function rogue(x, y) return function() return { { guid = "f130004453000014", entry = 17491, name = "Laughing Skull Rogue", hostile = true, attackable = true, dead = false, health = 7000,
  max_health = 7000, level = 61, distance = 20, x = x, y = y, z = -3, facing = 0, moving = false, unit_flags = 0, flags = 0 } } end end

run({ name = "Ourmir", units = rogue(140, -99), sneaking = true })
expect(kept and kept.sneakers and kept.sneakers["17491"] == "Laughing Skull Rogue", "seen in stealth: its kind is kept", table.concat(said, " | "))
local word for _, t in ipairs(told) do if t == "ourdan sneaks 17491 Laughing Skull Rogue" then word = true end end
expect(word, "the leader is told", table.concat(told, " | "))
run({ name = "Ourmir", units = rogue(140, -99) })
expect(not (kept and kept.sneakers), "seen in the open: nothing learned")
run({ name = "Ourdan", each = function(t) if t == 5 then on_message("Ourmir", "sneaks 17491 Laughing Skull Rogue") end end })
expect(kept and kept.sneakers and kept.sneakers["17491"], "a member's word is kept by the leader")
run({ name = "Ourdan", kept = KNOWN, ticks = 160 })
expect(went(107, -96.6) and has("been there, on"), "the leader goes to where it stands, then on", table.concat(said, " | "))
run({ name = "Ourdan", ticks = 160 })
expect(not went(107, -96.6), "none known: the way as before")
run({ name = "Ourdan", kept = KNOWN, ticks = 160, route = 300 })
expect(not went(107, -96.6), "a long way round: not gone to")
run({ name = "Ourdan", kept = KNOWN, ticks = 60, memory = { sneak_hunt = 7, sneak_kinds = "x" } })
expect(went(107, -96.6), "memory of another shape: no error", table.concat(said, " | "))

-- One by that place, in view from here and not from a step on (Nordan's five, the Upper Spire, 28 Dec 2026).
local function chosen() local n = 0 for _, l in ipairs(said) do if l:find("may sneak at", 1, true) then n = n + 1 end end return n end
local function flicker(tick) return tick % 8 >= 4 and rogue(107, -92)() or {} end
local function by_module(fight_at)   -- the module alone: whoever is seen there is not pulled, as in the Spire
  run({ name = "Ourdan", kept = KNOWN, ticks = 1 })
  said = {}
  local walked = 0
  for t = 1, 400 do
    if t == fight_at then memory.run.pulls = memory.run.pulls + 1 end
    if include("sneaks").step({ tick = 9000 + t, map = 542, x = 131, y = -81, z = -3, units = flicker(t) }, { map = 542, stops = {} }, function() end, function(_, l) said[#said + 1] = l end) then walked = walked + 1 end
  end
  return chosen(), walked
end
local n, walked = by_module()
expect(n == 1, "somebody stands there, seen every other second: set out for once", n .. " times, " .. walked .. " ticks")
n = by_module(200)
expect(n == 2, "and once more after a fight", n)
memory.sneak_hunt = { run = memory.run.n, done = {}, left = 3 }
expect(pcall(include("sneaks").step, { tick = 9500, map = 542, x = 131, y = -81, z = -3, units = {} }, { map = 542, stops = {} }, function() end, function() end), "memory of another shape: no error")

local function word_at(t) return t % 40 == 1 end
local p = run({ name = "Ourmir", x = 2, y = 10, alone = true, word = word_at, ticks = 200, each = function() on_message("Ourdan", "st ready 542 436 60 10") end })
expect(math.abs(p.x) < 10 and has("alone at the entrance"), "in at the door, the others coming: stands there", p.x .. " " .. p.y .. " " .. table.concat(said, " | "))
p = run({ name = "Ourmir", x = 2, y = 10, alone = true, ticks = 200, each = function() on_message("Ourdan", "st ready 542 436 60 10") end, word = function(t) return t == 1 end, memory = { door_said = "x" } })
expect(math.abs(p.x) < 10, "said once: held", p.x .. " " .. table.concat(said, " | "))
p = run({ name = "Ourmir", x = 2, y = 10, alone = true, ticks = 200, each = function() on_message("Ourdan", "st ready 542 436 60 10") end })
expect(math.abs(p.x) > 40, "no word from the leader: to him, as before", p.x .. " " .. table.concat(said, " | "))
p = run({ name = "Ourmir", x = 100, y = -80, alone = true, word = word_at, ticks = 100 })
expect(not has("alone at the entrance"), "already well on the way: not called back")
if bad > 0 then error("failed: " .. bad) end
