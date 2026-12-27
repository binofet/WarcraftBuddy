-- The tank swims in alone for a boss that cannot leave the water, and brings
-- it up to the others on the shelf (dungeon/lure.lua; Old Serra'kis).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local said, told, swims, walks = {}, {}, {}, {}
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local SERRA, FISH = "f13000012de00001", "f13000012db00002"
local FIGHT = { x = -810, y = -106 }
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
-- opt: name, x, y, z; boss = where he is (tick) or nil; fish = where the fish is; air (seconds left); mem; each(tick, me); stand
local function run(opt)
  said, told, swims, walks = {}, {}, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local lead = opt.name == "Ragdan"
  local me = { x = opt.x or -812, y = opt.y or -102, z = opt.z or -31.4 }
  local to, on = nil, {}
  local far = { x = me.x, y = me.y, z = me.z }
  wb = setmetatable({ name = opt.name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, keep = function() return true end,
    tell = function(who, t) told[#told + 1] = who .. " " .. t return true end,
    spellbook = function() return opt.taunt and { { id = 355, name = "Taunt", level = 10, passive = false } } or {} end, spell_count = function() return opt.taunt and 1 or 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, auras = function() return {} end, spell = function(id) return opt.taunt and id == 355 and { name = "Taunt", cost = 0, cost_percent = 0, power_type = 1, cooldown = 8, cast_time = 0, range = opt.taunt, range_min = 0,
      range_friend = 0, effects = { 114, 6, 0 }, points = { 1, 1, 0 }, auras = { 0, 11, 0 }, targets = { 0, 0, 0 } } or nil end,
    cast = function(id, g) if id == 355 then on[g] = true end return 1 end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, breath = function() if opt.breath then return opt.breath(memory.now or 0, me) end if me.z < -33.9 then return opt.air or 170, 180 end end,
    water = function(_, _, z) if z < -31.8 then return 15, -31.8, -50 end end,
    swim_to = function(x, y, z) if opt.wall and opt.wall(me, x, y) then return nil, "not swimming: a wall is in the way" end swims[#swims + 1] = { x = x, y = y, z = z } to = { x = x, y = y, z = z } return true end,
    move_to = function(x, y, z) walks[#walks + 1] = { x = x, y = y } to = { x = x, y = y, z = z } return true end, stop = function() to = nil end,
    approach = function() return true end, sight = function() return true end,
    path = function(x, y) return { length = 10, partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bfd")
  local n
  for i, s in ipairs(include("instances").instances and include("instances").instances.bfd.stops or {}) do if s.boss == 4830 then n = i end end
  if not n then return nil end
  memory.woke, memory.inside, memory.phase, memory.shop = "used", true, "ready", false
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, down = {} }
  memory.stop, memory.since, memory.on_map, memory.arrived = n, 1000, 48, 0
  for k, v in pairs(opt.mem or {}) do memory[k] = v end
  for tick = 1, opt.ticks or 400 do
    if to then
      local d = dist(me, to)
      local s = 1.2
      if d <= s then me.x, me.y, me.z, to = to.x, to.y, to.z, nil else for _, k in ipairs({ "x", "y", "z" }) do me[k] = me[k] + (to[k] - me[k]) / d * s end end
    end
    if dist(me, { x = -812, y = -102, z = -31.4 }) > dist(far, { x = -812, y = -102, z = -31.4 }) then far = { x = me.x, y = me.y, z = me.z } end
    local t = 8000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 48, x = me.x, y = me.y, z = me.z, facing = 0, health = opt.hurt and tick > 30 and me.z < -33.9 and 400 or 900, max_health = 900,
                power = 900, max_power = 900, base_mana = 0, power_type = lead and 1 or 0, level = 26, class = lead and 1 or 5, money = 100000, free_slots = 20, items = {}, units = {},
                party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = to ~= nil, move_remaining = to and 9 or 0, dead = false, ghost = false }
    for _, f in ipairs({ { SERRA, 4830, "Old Serra'kis", opt.boss }, { FISH, 4827, "Deep Pool Threshfin", opt.fish } }) do
      local p = f[4]
      if p then
        if dist(me, p) < (opt.notice or 20) and lead then on[f[1]] = true end
        local at = on[f[1]] and dist(me, p) > 4 and { x = me.x + 2, y = me.y - 2, z = me.z } or p
        o.units[#o.units + 1] = { guid = f[1], entry = f[2], name = f[3], hostile = true, dead = false, health = 1500, max_health = 1500, level = 24, x = at.x, y = at.y, z = at.z,
                                  distance = dist(me, at), target = on[f[1]] and o.guid or nil, targeting_me = on[f[1]] or false, unit_flags = on[f[1]] and 0x80000 or 0,
                                  moving = false, facing = 0, reach = 1.5 }
        if on[f[1]] then o.in_combat = true end
      end
    end
    memory.now = o.time
    for i, m in ipairs({ "Ragdan", "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }) do
      if m ~= opt.name then
        local at = m == "Ragdan" and opt.leader or { x = -814, y = -101, z = -31.4 }
        o.party[#o.party + 1] = { name = m, guid = string.format("%016x", 0x400 + i), in_view = true, online = true, distance = dist(me, at), x = at.x, y = at.y, z = at.z,
                                  health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 26, dead = false }
        on_message(m, string.format("hi 48 %s 0 0 0 1 0 0 - 0", m == "Ragmir" and "healer" or m == "Ragdan" and "tank" or "dps"))
      end
    end
    if opt.each then opt.each(tick, me) end
    decide(o)
  end
  return me, far
end
local ROUND = { x = -791.5, y = -170.2, z = -39 }
local me, far = run({ name = "Ragdan", boss = ROUND, ticks = 300 })
if not me then expect(false, "the row has a stop for Old Serra'kis") error("failed") end
expect(far.y < -150, "the tank swims in to where he comes by", far.x .. " " .. far.y .. " " .. table.concat(said, " | "))
expect(has("Old Serra'kis is on us: back up"), "woken: back at once", table.concat(said, " | "))
expect(dist(me, { x = -810, y = -106, z = me.z }) < 5, "and fights him by the shelf", me.x .. " " .. me.y .. " " .. me.z)
expect(type(memory.anchor) == "table" and memory.anchor.z > -31.8, "the place held is dry", memory.anchor and memory.anchor.z)
expect(memory.fighting ~= nil, "there it is a fight like any other", tostring(memory.phase))
me, far = run({ name = "Ragdan", boss = ROUND, fish = { x = -798, y = -130, z = -37 }, ticks = 120 })
expect(far.y > -140 and has("Deep Pool Threshfin is on us"), "a fish on the way: up with that first", far.y .. " " .. table.concat(said, " | "))
me = run({ name = "Ragdan", ticks = 420 })
expect(has("nothing came by") and dist(me, { x = -810, y = -106, z = me.z }) < 60, "nobody there: up again after a minute", table.concat(said, " | "))
run({ name = "Ragdan", ticks = 200, air = 60 })
expect(has("60 s of breath left"), "short of breath: up", table.concat(said, " | "))
me, far = run({ name = "Ragdan", ticks = 75, hurt = true })
expect(has("44% health: back up") and far.y > -160, "under half its health, nothing seen: up", far.y .. " " .. table.concat(said, " | "))
run({ name = "Ragdan", ticks = 40, mem = { lure = 5 } })
expect(has("swims in alone (1)"), "memory of another shape: no error", table.concat(said, " | "))
run({ name = "Ragdan", ticks = 40, mem = { lure = { stop = 5, run = 1, tries = 8, since = 8000 } } })
expect(has("going on without it") and memory.stop == 6, "eight swims for nothing: on to the next", tostring(memory.stop) .. table.concat(said, " | "))
-- Blackfathom, 2026-12-26 04:51: afloat at the shelf's east end, its corner before the opening.
me, far = run({ name = "Ragdan", x = -810.45, y = -103.3, z = -33.1, boss = ROUND, ticks = 300, wall = function(m, _, y) return m.y > -106 and y < -130 end })
expect(far.y < -150 and has("Old Serra'kis is on us: back up"), "round the shelf's corner, and he is brought up", far.x .. " " .. far.y .. " " .. table.concat(said, " | "))
run({ name = "Ragdan", x = -812, y = -102, z = -33.1, ticks = 160, wall = function() return true end })
expect(has("no swim from here") and has("swims in alone (2)"), "every way refused: asked twice from one place and tried anew, not two minutes afloat", table.concat(said, " | "))
-- He passes sixteen yards off and notices one of our level at fifteen only
-- (Guxdan's five, 2026-12-26 16:18 to 16:46: sixteen swims for nothing).
me, far = run({ name = "Ragdan", boss = ROUND, notice = 13, taunt = 30, ticks = 300 })
expect(has("does not notice us: called") and has("Old Serra'kis is on us: back up"), "he passes and does not notice us: called, and up with him", table.concat(said, " | "))
run({ name = "Ragdan", boss = ROUND, notice = 13, taunt = 10, ticks = 300 })
expect(not has("called") and has("nothing came by"), "beyond the Taunt's reach: not called", table.concat(said, " | "))
run({ name = "Ragdan", boss = ROUND, notice = 13, ticks = 300 })
expect(not has("called") and has("nothing came by"), "no Taunt: as before", table.concat(said, " | "))
-- The breath not back yet: no swim until it is.
local early
run({ name = "Ragdan", boss = ROUND, ticks = 100, breath = function(now) if now < 2010 then return 97, 180 end end, each = function(tick) if tick == 38 then early = has("swims in alone") end end })
expect(not early and has("swims in alone (1)"), "a swim begins on a full breath", tostring(early) .. " " .. table.concat(said, " | "))
-- A member on the shelf, the leader in the water.
local deep = { x = -802, y = -158, z = -39.5 }
local function order(p) return function() on_message("Ragdan", p) end end
local swam
for _, phase in ipairs({ "pull", "ready" }) do
  run({ name = "Ragmir", leader = deep, ticks = 60, each = function() memory.orders = { time = memory.now, phase = phase, map = 48, x = deep.x, y = deep.y, z = deep.z,
    anchor = { x = -812, y = -102, z = -31.4 } } end })
  if phase == "pull" then expect(#swims == 0, "the others stay dry", #swims) else expect(#swims > 0, "another time they swim after him, as before", #swims) end
end
-- And the leader tells them while it swims (silent, they kept "ready" and followed it in).
local heard, quiet, worst = {}, 0, 0
run({ name = "Ragdan", ticks = 200, each = function(_, at)
  local word
  for _, m in ipairs(told) do word = string.match(m, "^ragmir (st .*)") or word end
  told = {}
  if at.y > -112 then return end
  quiet = word and 0 or quiet + 1
  worst = math.max(worst, quiet)
  if word then heard[#heard + 1] = word end
end })
local right = #heard > 0
for _, w in ipairs(heard) do if not string.find(w, "^st pull 48 .* %-812.0 %-102.0 %-31.4 none") then right = w end end
expect(right == true, "the tank in the water: the others hear pull, and the shelf to stand on", tostring(right))
expect(worst < 24, "and never six seconds without a word", worst)
-- Come back for him at the end of the run: the first visit's clock does not
-- count (Guxdan's five, 2026-12-26 14:51:42), nor do its swims.
local function visit(back) return function(tick)
  if tick ~= 1 then return end
  memory.lure = { stop = memory.stop, run = 1, tries = 4, since = 1000 }
  if back then memory.run.back, memory.run.backing = { [memory.stop] = true }, memory.stop end
end end
run({ name = "Ragdan", x = -812, y = -80, z = -31.4, ticks = 160, each = visit(true) })
expect(has("swims in alone (1)") and not has("going on without it"), "gone back for: a visit of its own, from its first swim", table.concat(said, " | "))
-- The same visit still, the way to the shelf long: walked as long as he comes nearer.
run({ name = "Ragdan", x = -812, y = -80, z = -31.4, ticks = 160, each = visit(false) })
expect(has("swims in alone (5)") and not has("going on without it"), "a long way back to the shelf: not given up while he comes nearer", table.concat(said, " | "))
-- No nearer at all: the stalled rule gives it up.
run({ name = "Ragdan", x = -812, y = -80, z = -31.4, ticks = 1500, each = function(_, at) at.x, at.y, at.z = -812, -80, -31.4 end })
expect(has("giving up Old Serra'kis"), "no nearer to the shelf at all: given up as any stop is", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
