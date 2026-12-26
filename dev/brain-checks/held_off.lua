-- A foe held in its place by its own strike on all about it: the tank steps
-- out too, stays out until it ends, and goes back in. (Hungarfen's Foul
-- Spores, the Underbog, 2026-12-26 16:39:39: eleven strikes of some 450 on a
-- tank 7 to 9 yards off him, dead.) One that is not held keeps its tank.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ME, HEAL, FOE, TWO = "00000000000008ab", "00000000000008ac", "f13000456a0000d1", "f13000456b0000d2"
local FACTS = {
  [31673] = { name = "Foul Spores", cast_time = 0, radius = 0, duration = 11, effects = { 6, 6, 35 }, auras = { 23, 26, 4 }, triggers = { 31697, 0, 0 }, points = { 1, 1, 1 } },
  [31697] = { name = "Foul Spores", cast_time = 0, radius = 15, effects = { 9, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 600, 0, 0 } },
  [8989] = { name = "Whirlwind", cast_time = 0, radius = 0, duration = 10, effects = { 6, 6, 0 }, auras = { 23, 39, 0 }, triggers = { 15578, 0, 0 }, points = { 0, 1, 0 } },
  [15578] = { name = "Whirlwind", cast_time = 0, radius = 8, effects = { 58, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 100, 0, 0 } },
}
-- The tank at x (it walks where it is sent, seven yards a second), the held one
-- at 0 0, the healer at 24 0. The aura is on it from tick 5 to `till`.
local function scene(opt)
  local said, x, y, fought, goal = {}, opt.x or 5, 0, {}, nil
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = "Degdan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = none,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, spell = function(id) return FACTS[id] end,
    auras = function(g) return g == FOE and opt.on and { { spell = opt.aura } } or {} end,
    approach = function() goal = { x = 0, y = 0 } return true end, stop = function() goal = nil end,
    move_to = function(gx, gy) goal = { x = gx, y = gy } return true end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke, memory.inside = "used", true
  memory.phase, memory.stop, memory.since, memory.on_map, memory.arrived = "fight", 1, 5900, 90, 0
  memory.run = { n = 16, at = 1, last_fight = 0, pulls = 29, down = {} }
  memory.plan, memory.anchor, memory.expect = "hold", { x = opt.x or 5, y = 0, z = 0 }, 2
  memory.fighting, memory.fought, memory.seen = 1490, { [FOE] = true, [TWO] = true }, {}
  memory.heard = { degmir = { role = "healer" } }
  local now = 0
  include("raid/tank").fight = function(_, target) fought[#fought + 1] = now .. ":" .. target.guid return true end
  local least, most = 99, 0
  for tick = 1, opt.ticks or 40 do
    now = tick
    opt.on = tick >= 5 and tick <= (opt.till or 99)
    if goal and not opt.rooted then
      local d = math.sqrt((goal.x - x) ^ 2 + (goal.y - y) ^ 2)
      if d > 0.1 then local s = math.min(1.75, d) x, y = x + (goal.x - x) / d * s, y + (goal.y - y) / d * s end
    end
    local gap = math.sqrt(x * x + y * y)
    if tick >= 20 and tick <= (opt.till or 99) then least = math.min(least, gap) end
    local t = tick + 6000
    local function foe(g, name, fx, target)
      return { guid = g, entry = 17770, name = name, hostile = true, dead = false, is_player = false, health = 4000, max_health = 9000, level = 65,
               x = fx, y = 0, z = 0, distance = math.sqrt((x - fx) ^ 2 + y * y), unit_flags = 0x80000, target = target, targeting_me = target == ME, moving = false, auras = {} }
    end
    local o = { tick = t, time = t / 4, guid = ME, map = 90, x = x, y = y, z = 0, facing = 0, health = opt.health or 3734, max_health = 6493, power = 20, max_power = 100,
                power_type = 1, level = 65, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = goal ~= nil, move_remaining = 0, dead = false, ghost = false, rooted = opt.rooted }
    o.units[1] = foe(FOE, "Hungarfen", 0, ME)
    o.units[2] = { guid = HEAL, name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = 24, y = 0, z = 0, distance = math.sqrt((x - 24) ^ 2 + y * y),
                   health = 5000, max_health = 5000, unit_flags = 0 }
    if opt.two then o.units[3] = foe(TWO, "Underbog Lord", 22, ME) end
    o.party[1] = { name = "Degmir", guid = HEAL, unit = 2, in_view = true, online = true, distance = o.units[2].distance, x = 24, y = 0, z = 0,
                   health = 5000, max_health = 5000, power = 3000, max_power = 6000, power_type = 0, level = 65, dead = false }
    memory.now = o.time
    memory.heard = { degmir = { role = "healer", at = o.time, tick = t, time = o.time, x = 24, y = 0, z = 0, map = 90 } }
    decide(o)
  end
  local n = 0
  for _, s in ipairs(said) do if string.find(s, "the tank too", 1, true) then n = n + 1 end end
  return { x = x, y = y, gap = math.sqrt(x * x + y * y), least = least, said = n, fought = fought, all = table.concat(said, " | ") }
end
local function show(r) return string.format("at %.0f %.0f, least %.0f, said %d, fought %s | %s", r.x, r.y, r.least, r.said, table.concat(r.fought, " "), string.sub(r.all, 1, 900)) end
local function after(r, tick, guid) for _, f in ipairs(r.fought) do local t, g = string.match(f, "(%d+):(.*)") if tonumber(t) > tick and (not guid or g == guid) then return true end end return false end
local r = scene({ aura = 31673 })
expect(r.least > 15 and r.said == 1, "the tank steps out of a held one's strike and stays out, said once", show(r))
expect(r.x > 0, "toward the healer's side, not away from them", show(r))
r = scene({ aura = 31673, x = -5 })
expect(r.least > 15 and r.said == 1, "from its far side: out as well", show(r))
r = scene({ aura = 31673, till = 24, ticks = 80 })
expect(r.gap < 15 or after(r, 25, FOE), "it ends: back to it", show(r))
r = scene({ aura = 31673, two = true })
expect(r.least > 15 and after(r, 20, TWO) and not after(r, 20, FOE), "another on us meanwhile: that one is fought, not the held one", show(r))
r = scene({ aura = 8989, health = 900 })
expect(r.said == 0 and after(r, 5, FOE), "one that spins and is not held: the tank stays on it", show(r))
r = scene({ aura = 31673, health = 9000 })
expect(r.said == 0 and after(r, 5, FOE), "one that cannot take all we have: the tank stays on it", show(r))
r = scene({ aura = 31673, rooted = true })
expect(r.said == 0 and after(r, 5, FOE), "rooted ourselves: we fight on", show(r))
if bad > 0 then error("failed: " .. bad) end
