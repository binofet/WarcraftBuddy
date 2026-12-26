-- One that sprays a cone (Quagmirran's Acid Spray 38153, which triggers 38163,
-- by the server's table 82 degrees wide): who stands in it goes out of it by
-- the shortest way; the one he sprays at stands still, for he turns to that one
-- (dg5h, 2026-12-26 07:06:19, and dg5a, 11:40:07; both times all five dead).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local TANK, ME, OTHER, BOSS = "00000000000008b0", "00000000000008b1", "00000000000008b2", "f130004616000028"
local SPELLS = { [38153] = { name = "Acid Spray", targets = { 6, 1, 0 }, triggers = { 0, 38163, 0 } }, [38163] = { name = "Acid Spray", targets = { 0, 24, 0 }, triggers = { 0, 0, 0 } },
                 [900] = { name = "Drain Life", targets = { 6, 0, 0 }, triggers = { 0, 0, 0 } } }
local moved, said, channel, walls
local none = function() end
local function base(name)
  moved, said, channel, walls = {}, {}, 38153, nil
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(s) said[#said + 1] = s end, spellbook = function() return {} end, spell_count = function() return 0 end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, sight = function() return true end,
    creature = function() return { type = 4, rank = 1 } end, channeling = function(g) return g == BOSS and channel or nil end,
    spell = function(id) local s = SPELLS[id] return s and { name = s.name, targets = s.targets, triggers = s.triggers, effects = { 6, 6, 0 }, auras = { 0, 0, 0 }, points = { 0, 0, 0 },
      cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range = 30, range_min = 0, range_friend = 0 } end,
    path = function(x, y) if walls and walls(x, y) then return { partial = true, length = 9, points = {} } end return { partial = false, length = 4, points = {} } end,
    move_to = function(x, y) moved[#moved + 1] = { x = x, y = y } return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance slave")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 547, 0
end
-- The boss at 0 0, the tank at -4 0, we at x y, he sprays at `at`.
local function tick(t, x, y, at, class)
  local function mate(n, g, mx, my) return { name = n, guid = g, unit = g == TANK and 2 or 3, online = true, in_view = true, x = mx, y = my, z = 0, distance = math.sqrt((mx - x) ^ 2 + (my - y) ^ 2),
    health = 4000, max_health = 4000, power = 0, max_power = 100, power_type = 1, level = 64, dead = false } end
  local o = { tick = 1000 + t, time = 250 + t / 4, guid = ME, map = 547, x = x, y = y, z = 0, facing = 0, health = 4000, max_health = 4000, power = 4000, max_power = 4000, power_type = 0,
              base_mana = 2000, level = 64, class = class or 5, money = 0, free_slots = 9, errands = {}, auras = {}, objects = {}, presses = {}, items = {},
              in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false,
              units = { { guid = BOSS, entry = 17942, name = "Quagmirran", hostile = true, dead = false, health = 50000, max_health = 90000, x = 0, y = 0, z = 0, distance = math.sqrt(x * x + y * y),
                          target = at, targeting_me = at == ME, unit_flags = 0x80000, level = 64, facing = 3.14, reach = 3, power = 0, max_power = 0, power_type = 1, moving = false },
                        { guid = TANK, name = "Ourdan", class = 1, is_player = true, in_party = true, hostile = false, dead = false, x = -4, y = 0, z = 0, distance = 18, health = 4000, max_health = 4000, unit_flags = 0 },
                        { guid = OTHER, name = "Ourbel", class = 9, is_player = true, in_party = true, hostile = false, dead = false, x = 14, y = 0, z = 0, distance = 1, health = 4000, max_health = 4000, unit_flags = 0 } },
              party = { mate("Ourdan", TANK, -4, 0), mate("Ourbel", OTHER, 14, 0) } }
  memory.now = o.time
  on_message("Ourdan", "st fight 547 -4.0 0.0 0.0 " .. BOSS .. " -4.0 0.0 0.0 none 0 0 0")
  decide(o)
end
local function aside() local m = moved[1] return m and math.abs(m.y) or 0 end
for _, c in ipairs({ { "Ourmir", 5 }, { "Oursyn", 3 } }) do
  base(c[1]) for t = 1, 4 do tick(t, 14, 1, OTHER, c[2]) end
  local m = moved[1]
  expect(string.find(table.concat(said, "|"), "out of Quagmirran's Acid Spray", 1, true) and m and math.deg(math.atan2(m.y, m.x)) > 41 and math.sqrt((m.x - 14) ^ 2 + (m.y - 1) ^ 2) < 13,
         c[1] .. ", 14 yards off beside whom he sprays: aside, to the nearer side", (m and m.x .. " " .. m.y or "nil") .. " " .. table.concat(said, " | "))
end
base("Ourmir") for t = 1, 4 do tick(t, 14, 1, ME) end
expect(aside() == 0 and string.find(table.concat(said, "|"), "at us: standing still", 1, true), "sprayed at oneself: stands still, for he turns along", aside() .. table.concat(said, "|"))
base("Ourmir") walls = function(_, y) return y > 0 end for t = 1, 4 do tick(t, 14, 1, OTHER) end
expect(moved[1] and moved[1].y < -3, "a wall on that side: to the other", moved[1] and moved[1].y)
local function quiet() return not string.find(table.concat(said, "|"), "out of Quagmirran", 1, true) end
base("Ourmir") for t = 1, 4 do tick(t, 9, 12, OTHER) end
expect(quiet(), "fifty-three degrees beside the line: stays", table.concat(said, "|"))
base("Ourmir") for t = 1, 4 do tick(t, 14, 1, TANK) end
expect(quiet(), "he sprays the other way, at the tank: stays", table.concat(said, "|"))
base("Ourmir") channel = 900 for t = 1, 4 do tick(t, 14, 1, OTHER) end
expect(quiet(), "a channel that is no cone: stays", table.concat(said, "|"))
base("Ourmir") channel = nil for t = 1, 4 do tick(t, 14, 1, OTHER) end
expect(quiet() and memory.cone == nil, "none cast: stays", table.concat(said, "|"))
-- The spray of 11:40:32, the four at one spot 21 yards off: walked at the game's
-- seven yards a second, struck each 0.8 s, ten times, while in the 82 degrees.
local function spray(name, class, x, y, target)
  base(name)
  local hits, due, m = 0, 3.2, nil
  wb.stop = function() m = nil return true end
  for t = 1, 32 do
    moved = {}
    tick(t, x, y, target, class)
    m = moved[1] or m
    if m then local d = math.sqrt((m.x - x) ^ 2 + (m.y - y) ^ 2) local k = math.min(1, 1.75 / math.max(d, 0.01)) x, y = x + (m.x - x) * k, y + (m.y - y) * k end
    if t >= due then due = due + 3.2 if math.abs(math.deg(math.atan2(y, x))) <= 41 then hits = hits + 1 end end
  end
  return hits, x, y
end
local hits, x, y = spray("Ourmir", 5, 21, 0.4, OTHER)
expect(hits <= 2, "21 yards off in one lot with the one he sprays at: out of it in time", hits .. " of 10 strikes, at " .. x .. " " .. y)
hits, x, y = spray("Ourmir", 5, 21, 0.4, ME)
expect(x == 21 and y == 0.4, "and the one he sprays at has not moved", x .. " " .. y)
hits = spray("Ourdan", 1, 5, -0.5, OTHER)
expect(hits <= 1, "the tank five yards before him, another sprayed at: beside him", hits .. " of 10 strikes")
-- He sprays at another than before: judged anew.
base("Ourmir") tick(1, 14, 1, OTHER) tick(2, 9, 12, TANK)
expect(moved[1] and not (memory.cone or {}).to, "he turns to another: no longer on the way out", memory.cone and memory.cone.to and "still going")
base("Ourmir")
local gone
include("cone").step({ tick = 1, guid = ME, x = -14, y = 1, z = 0, party = {}, units = {}, moving = false },
  { { guid = BOSS, name = "Quagmirran", x = 0, y = 0, z = 0, facing = math.pi, target = "f1400000000000aa" } }, function(_, p) gone = p end, function() end)
expect(gone and gone.y > 5, "at one we do not see: by the way he faces", gone and gone.y)
base("Ourmir") memory.cone = "x"
expect(pcall(tick, 1, 14, 1, OTHER), "memory.cone of another shape: no error", "")
if bad > 0 then error("failed: " .. bad) end
