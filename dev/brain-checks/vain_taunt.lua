-- A tank does not taunt what has healed itself whole and cannot be walked to (dungeon/taunts.lua, vain):
-- the whole tank plays Kuldan's place through the ten minutes of the recording.
local ROWS = assert(loadfile(BRAINS .. "/../../dev/brain-checks/data/pirate_below_deck.lua") or loadfile("dev/brain-checks/data/pirate_below_deck.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local ME, P = "00000000000005c7", "f130000291000048"
local WHO = { kuldan = ME, voxsyn = "00000000000004f8", taxzin = "0000000000000237", hexsyn = "00000000000002a1" }
-- The names of a five the policy knows, in their places.
local CALLED = { kuldan = "Degdan", voxsyn = "Degbel", taxzin = "Degzan", hexsyn = "Degvar" }
local said, taunts, tick, open, last
local function f(name, more)
  local t = { name = name, cost = 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = 30, range_min = 0, range_friend = 0,
              effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } }
  for k, v in pairs(more or {}) do t[k] = v end
  return t
end
local FACTS = { [355] = f("Taunt", { cooldown = 8 }), [71] = f("Defensive Stance") }
local function play(rows, from, to)
  local r = 0
  for i = from, to do
    while rows[r + 1] and rows[r + 1][1] <= i do r = r + 1 end
    local w = rows[math.max(r, 1)]
    tick = 50000 + i
    local dx, dy, dz = w[4] - w[7], w[5] - w[8], w[6] - w[9]
    local far = math.sqrt(dx * dx + dy * dy + dz * dz)
    local o = { tick = tick, time = tick / 4, guid = ME, map = 36, x = w[7], y = w[8], z = w[9], facing = 0, health = 1100, max_health = 1146, power = 0, max_power = 1000,
                power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units = { { guid = P, entry = 657, name = "Defias Pirate", hostile = true, dead = false, is_player = false, health = w[2], max_health = ROWS.most, x = w[4], y = w[5], z = w[6],
                  distance = far, bearing = 0, moving = false, power_type = 0, max_power = 0, power = 0, level = 20, unit_flags = 0x80000, target = WHO[w[3]] or WHO.voxsyn } }
    for name, g in pairs(WHO) do
      if g ~= ME then
        o.party[#o.party + 1] = { name = CALLED[name], guid = g, unit = 1 + #o.party, in_view = true, online = true, distance = 8, x = -98, y = -790, z = 17, health = 450,
                                  max_health = 456, power = 100, max_power = 100, power_type = 3, level = 21, dead = false }
        o.units[#o.units + 1] = { guid = g, name = CALLED[name], is_player = true, hostile = false, dead = false, x = -98, y = -790, z = 17, distance = 8, health = 450, max_health = 456 }
      end
    end
    memory.now = o.time
    decide(o)
  end
end
local function anew()
  said, taunts, last, open = {}, {}, nil, false
  wb = setmetatable({
    name = "Degdan", log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = none, tell = none,
    cast = function(id) if id == 355 then taunts[#taunts + 1] = tick - 50000 last = tick end end,
    spellbook = function() return { { id = 355, name = "Taunt", level = 10 }, { id = 71, name = "Defensive Stance", level = 10 } } end, spell_count = function() return 2 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    auras = function(g) return g == ME and { { spell = 71 } } or {} end,
    creature = function() return { type = 7, rank = 0 } end, combo_points = function() return 0 end,
    cooldown = function(id) return id == 355 and last and math.max(0, 8 - (tick - last) / 4) or 0 end, mounted = function() return false end,
    spell = function(id) return FACTS[id] end, move_to = function() return true end,
    approach = function() return false, "cannot get closer: the closest reachable point is 5.4 yd from it" end, sight = function() return true end,
    path = function() return { partial = not open or nil, length = 5, points = { { 0, 0, 0 }, { 1, 0, 0 } } } end,
    casts = function() return {} end, blows = function() return {} end, threat = none,
  }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance dm")
  memory.woke, memory.inside = "used", true
  memory.on_map, memory.arrived, memory.arrived_time = 36, 0, 0
  memory.phase, memory.stop, memory.since, memory.fighting, memory.plan = "fight", 3, 49990, 50000, "hold"
  memory.anchor = { x = -96, y = -792.3, z = 21.5 }
  memory.run = { n = 1, at = 1, last_fight = 0, pulls = 4, down = {} }
end
local function said_it() local n = 0 for _, s in ipairs(said) do if string.find(s, "no Taunt on Defias Pirate", 1, true) then n = n + 1 end end return n end

anew()
play(ROWS.rows, 11, 2374)
local first = 67      -- the quarter second it was first whole again
local before, after = 0, 0
for _, t in ipairs(taunts) do if t <= first then before = before + 1 else after = after + 1 end end
print("Taunts to the first time whole / after it: " .. before .. " / " .. after .. "; in play: " .. #ROWS.taunts)
expect(after == 0, "none once it has been whole again, in ten minutes", after .. ": " .. table.concat(taunts, " ", 1, math.min(#taunts, 12)))
expect(said_it() == 1, "said once", said_it())
-- A way to it opens: the Taunt is back.
open = true
play({ { 2375, 900, "voxsyn", -94.2, -790.7, 18.2, -94, -794.4, 21.2 } }, 2375, 2395)
expect(#taunts > before + after, "a way leads to it: taunted again", #taunts)
-- One that never was whole again is taunted, way or none.
anew()
play({ { 0, 900, "voxsyn", -98.6, -788.9, 17.1, -96, -792.3, 21.5 } }, 0, 30)
expect(#taunts > 0, "no way, but it never healed itself: taunted", #taunts)
if bad > 0 then error("failed: " .. bad) end
