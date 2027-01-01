-- Zul'Farrak whole: a cage whose key another of us holds (lever.lua, key_holder.lua), and the End Door,
-- which has no lock and is Weegli's to open, never our own hand's (shut_doors.lua, party.lua).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local KEY, CAGE, END = 8444, "C3", "ED"
local zf = include("instances").instances.zf
local at = {}
for i, s in ipairs(zf.stops) do at[s.boss or s.talk or s.click] = i end
expect(not zf.without and at[7273] == at[141832] + 1 and at[7274] < at[141073] and at[141073] < at[7275] and at[7275] < at[7796] and at[7796] < at[7607] and at[7607] < at[7267],
       "the row: nobody left out; gong, hydra, Executioner, cage, the two of the stair, Weegli, Ukorz", tostring(zf.without))

-- The five cages where they stand, we to the right of them: the way to the middle one leads through a neighbour's door.
-- (Huldan's five, 30 Dec 2026, 01:07:34: given up, "going on past stop 8", nobody asked.)
local FIVE = { { "C0", 141070, 1891.0, 1294.5 }, { "C1", 141071, 1881.3, 1297.5 }, { "C2", 141072, 1889.8, 1297.7 }, { "C4", 141074, 1883.3, 1299.0 } }
local said, told, used, chosen, dialog
local function all() return table.concat(said, " | ") end
local function has(t) return string.find(all(), t, 1, true) ~= nil end
local function scene(opt)
  said, told, used, chosen, dialog = {}, {}, {}, 0, nil
  for k in pairs(inc) do inc[k] = nil end
  local kept, open, blown = nil, false, opt.blown
  local x, y, z = opt.x, opt.y, opt.z
  wb = setmetatable({
    name = "Degdan", log = function(t) said[#said + 1] = t end, keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end, uses = function() return {} end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, foes = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, on_mount = function() return false end, sight = function() return true end,
    lock = function(e) if e == 146084 then return { id = 0, ways = {} } end if e >= 141070 and e <= 141074 then return { id = 420, ways = { { item = KEY } } } end end,
    items = function() return opt.key and { { guid = "K", entry = KEY, count = 1, bag = 0, slot = 65 } } or {} end,
    path = function(px, py, pz) return { length = 60, partial = false, points = { { x, y, z }, { px, py, pz } } } end,
    path_from = function() return { length = 9, partial = false, points = { { 0, 0, 0 } } } end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_object = function(g) used[g] = (used[g] or 0) + 1 if g == CAGE then open = true end if g == END then blown = true end return true end,
    quest_hello = function(g) dialog = { npc = g, options = { { index = 0, text = "Will you blow up that door now?" } } } return true end,
    dialog = function() return dialog end,
    gossip_select = function(g) chosen = chosen + 1 dialog = { npc = g, closed = true, options = {} } return true end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance zf")
  memory.woke, memory.inside, memory.phase, memory.on_map, memory.arrived = "used", true, "ready", 209, 0
  memory.run = { n = 1, at = 1, last_fight = 0, pulls = 5, down = opt.down or {}, passed = {} }
  memory.stop = opt.stop
  for n = 1, opt.ticks do
    local t = 50000 + n
    if opt.opened_at and n >= opt.opened_at then open = true end
    if chosen > 0 and opt.goes and n > opt.goes then blown = true end
    local function off(ox, oy) return math.sqrt((ox - x) ^ 2 + (oy - y) ^ 2) end
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 209, x = x, y = y, z = z, facing = opt.facing or 0, health = 2135, max_health = 2135, power = 0, max_power = 1000,
      power_type = 1, base_mana = 300, level = 47, class = 1, race = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
      in_combat = false, moving = opt.moving and n <= (opt.halt or 1e9) or false, move_remaining = 0, dead = false, ghost = false,
      objects = { { guid = CAGE, entry = 141073, name = "Troll Cage", type = 0, ready = not open, flags = 32, x = 1886.9, y = 1298.9, z = 48.2, distance = opt.stop == at[141073] and 3 or off(1886.9, 1298.9) },
                  { guid = END, entry = 146084, name = "End Door", type = 0, ready = not blown, flags = 32, x = 1854.5, y = 1142.9, z = 16.1, distance = off(1854.5, 1142.9) } } }
    for _, c in ipairs(opt.five and FIVE or {}) do
      if used[c[1]] then open = true end
      o.objects[#o.objects + 1] = { guid = c[1], entry = c[2], name = "Troll Cage", type = 0, ready = not (used[c[1]] or c[1] == opt.falls and open), flags = 32, x = c[3], y = c[4], z = 48.2, distance = off(c[3], c[4]) }
    end
    if opt.five then o.objects[1].distance = off(1886.9, 1298.9) end
    for _, u in ipairs(opt.units and opt.units(n) or {}) do
      u.distance, u.hostile, u.dead = math.sqrt((u.x - x) ^ 2 + (u.y - y) ^ 2 + (u.z - z) ^ 2), u.hostile or false, u.dead or false
      u.is_player, u.max_health, u.health, u.level, u.auras = false, 5000, u.dead and 0 or 5000, 45, {}
      o.units[#o.units + 1] = u
    end
    if opt.weegli then
      o.units[1] = { guid = "W", entry = 7607, name = "Weegli Blastfuse", hostile = false, dead = false, is_player = false, health = 500, max_health = 500, x = x, y = y + 2, z = z, distance = 2, unit_flags = 0 }
    end
    for i, name in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = name, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = x - 3, y = y, z = z, health = 1268, max_health = 1268,
        power = 2700, max_power = 2700, power_type = 0, level = 46, dead = false }
      memory.now = o.time
      on_message(name, "hi 209 " .. (i == 1 and "healer" or "dps") .. " 0 0 0 1 0 0 - 0")
    end
    decide(o)
    if memory.stop ~= opt.stop then return n end
  end
end
local function asked() local n = 0 for _, s in ipairs(told) do if string.find(s, "unlock " .. CAGE, 1, true) then n = n + 1 end end return n end

local TOP = { x = 1886.8, y = 1296.0, z = 48.0 }
local function cage(o) o.stop, o.x, o.y, o.z = at[141073], TOP.x, TOP.y, TOP.z return scene(o) end
cage({ key = true, ticks = 200 })
expect(used[CAGE] == 1 and asked() == 0 and has("done: a cage"), "the leader holds the key: one click, nobody asked", all())
local n = cage({ ticks = 300, opened_at = 100 })
expect(n and n <= 102 and not used[CAGE] and asked() >= 4 and has("done: a cage") and not has("cannot do"), "another holds it: the party is asked, and on once the cage is open", tostring(n) .. " " .. asked() .. " " .. all())
n = cage({ ticks = 700 })
expect(n and n > 480 and n < 620 and has("cannot do a cage") and not used[CAGE], "nobody has it: two minutes, said, and on without a click", tostring(n) .. " " .. all())

local RIGHT = { stop = at[141073], x = 1893.1, y = 1296.5, z = 46.5, five = true, facing = math.atan2(1294.5 - 1296.5, 1891.0 - 1893.1), moving = true }
RIGHT.ticks, RIGHT.key, RIGHT.halt = 200, true, 8
scene(RIGHT)
local clicks = 0
for _, k in pairs(used) do clicks = clicks + k end
expect(clicks == 1 and has("done: a cage") and not has("going on past"), "five cages, we right of them with the key: one opened, whichever is at hand", clicks .. " " .. all())
RIGHT.key, RIGHT.ticks, RIGHT.facing = nil, 60, 3.0   -- as he came round to the middle one
n = scene(RIGHT)
local words = 0
for _, s in ipairs(told) do if string.find(s, "unlock C", 1, true) then words = words + 1 end end
expect(not n and words >= 4 and not has("going on past"), "and without it: whoever has the key is asked, the stop not given up", tostring(n) .. " " .. words .. " " .. all())

-- The captives out of their cages and fighting twenty yards down the stair (Ragdan's five, 30 Dec 2026, 01:53 to 01:58).
local function band(troll, bly)
  return function(n)
    local b = n <= 4 and { x = 1882.9, y = 1299.3, z = 48.4 } or bly or { x = 1884.0, y = 1268.0, z = 40.5 }
    return { { guid = "B", entry = 7604, name = "Sergeant Bly", x = b.x, y = b.y, z = b.z, dead = b.dead, unit_flags = n > 4 and 0x80000 or 0 },
             troll and { guid = "T", entry = 7788, name = "Sandfury Drudge", x = 1885.0, y = 1265.0, z = 39.8, hostile = true, target = "B", unit_flags = n > 4 and 0x80000 or 0 } or nil }
  end
end
local HOLD = { stop = at[7275], x = 1886.8, y = 1289.9, z = 46.0, ticks = 60 }
HOLD.units = band(true)
scene(HOLD)
expect(has("first=Sandfury Drudge") and has("Sergeant Bly stands at 1884 1268: we hold beside him"), "a troll on Bly is our fight, though none of us is its target", all())
HOLD.units = band(false)
scene(HOLD)
local s9 = include("instances").instances.zf.stops[at[7275]]
expect(s9.y == 1268.0 and not has("first=") and has("comes to us after his waves"), "no troll there: held beside him, not at the cages", tostring(s9.y) .. " " .. all())
HOLD.units = function(n) return n <= 30 and band(false)(n) or band(false, { x = 1884.0, y = 1268.0, z = 40.5, dead = true })(n) end
scene(HOLD)
expect(has("Sergeant Bly has fallen beside us, at 1884 1268"), "his death is said, once", all())
HOLD.units = function() return { { guid = "T", entry = 7788, name = "Sandfury Drudge", x = 1885.0, y = 1225.0, z = 9, hostile = true, target = "someone", unit_flags = 0x80000 } } end
scene(HOLD)
s9 = include("instances").instances.zf.stops[at[7275]]
expect(s9.y == 1289.9 and not has("first="), "none of them about: the place of the row, and a stranger's fight is not ours", tostring(s9.y) .. " " .. all())

local ask = zf.stops[at[7607]]
expect(math.sqrt((ask.x - 1878) ^ 2 + (ask.y - 1200) ^ 2) < 20 and math.sqrt((ask.x - 1877) ^ 2 + (ask.y - 1230.5) ^ 2) > 10,
       "Weegli is asked from beside where he stands, not from the spot of two floors", ask.x .. " " .. ask.y)
local FOOT = { x = ask.x, y = ask.y, z = ask.z }
n = scene({ stop = at[7607], x = FOOT.x, y = FOOT.y, z = FOOT.z, weegli = true, goes = 60, ticks = 300 })
expect(n and chosen == 1 and not used[END] and has("done: Weegli"), "Weegli is asked once, and we go on when his door is open", tostring(n) .. " " .. all())
-- Before the End Door, still shut, Ukorz behind it: three yards from it and walking at it. (Without the rule: "opening End Door, shut across our way".)
local HERE = { x = 1857.1, y = 1145.1, z = 14.8, facing = math.atan2(1142.9 - 1145.1, 1854.5 - 1857.1) }
scene({ stop = at[7267], x = HERE.x, y = HERE.y, z = HERE.z, facing = HERE.facing, moving = true, ticks = 120 })
expect(not used[END] and has("End Door"), "the End Door shut before us: no hand of ours on it", tostring(used[END]) .. " " .. all())
local S = include("shut_doors")
expect(S.asked(zf, 146084) and not S.asked(zf, 141073) and not S.asked(nil, 146084) and not S.asked({ stops = { { talk = 5 } } }, nil), "asked: the End Door alone")
if bad > 0 then error("failed: " .. bad) end
