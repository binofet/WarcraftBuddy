-- The next pack behind a shut door any hand opens: opened first, then back and
-- judged anew (dungeon/open_gate.lua; Hoxdan's five, Scholomance, 2026-12-28 00:51:38).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [6770] = "Sap", [355] = "Taunt", [1161] = "Challenging Shout",
                 [100] = "Charge", [1784] = "Stealth" }
local moved   -- the last place walked to
local function base(name, extra)
  said, kept, told, used, cast, moved = {}, nil, {}, {}, {}, nil
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() if KEPT_BEATS then kept = kept or {} kept.beats = KEPT_BEATS end return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end, approach = function(g) moved = { guid = g } return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance scholo")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function sap_said() for _, s in ipairs(said) do if string.match(s, "^DG [%d.]+ sap: ") then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 289, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local ME, GATE = "0000000000000300", "F1100002ADEE0001"
local LOCKS = { free = { id = 0 }, key = { id = 1159, ways = { { item = 13704 } } } }
-- The tank at 260 127, the four behind the gate at 260.8 137. `opt.after`: the click that opens it.
local function scene(ticks, opt)
  opt = opt or {}
  local clicks, x, y, done, target, first = 0, 260, 127, false, nil, nil
  base("Degdan", {
    lock = function() return LOCKS[opt.lock or "free"] end,
    path = function(px, py, pz) return { points = py > 137 and y < 137 and { { x, y, 110 }, { 260.8, 134, 110 }, { 260.8, 140, 110 }, { px, py, pz } } or { { x, y, 110 }, { px, py, pz } }, length = math.sqrt((px - x) ^ 2 + (py - y) ^ 2) + (math.abs(py - 137) < 1 and opt.round or 0), partial = false } end,
    approach = function(g) target = g if g == GATE then y = math.min(y + 1.5, 134) end return true end,
    move_to = function(mx, my) local d = math.sqrt((mx - x) ^ 2 + (my - y) ^ 2) if d > 0.1 then local s = math.min(1.7, d) x, y = x + (mx - x) * s / d, y + (my - y) * s / d end return true end,
    use_object = function(g) if g == GATE then clicks = clicks + 1 first = first or #said if clicks >= (opt.after or 1) then done = true end end return true end,
    sight = function() return true end,
  })
  memory.phase, memory.stop, memory.since = "ready", 1, 50000
  memory.on_map, memory.arrived, memory.arrived_time = 289, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {}, gates = opt.gates }
  memory.open_gate = opt.memory
  for t = 1, ticks do
    local o = obs_of(50000 + t, ME, 1, { x = x, y = y, z = 110, in_combat = false, power = 0, level = 60, money = 0 })
    for i, p in ipairs({ { 277, 144 }, { 279, 146 }, { 279, 150 }, { 281, 147 } }) do
      o.units[i] = { guid = "F1300028E900001" .. i, entry = 10469, name = "Scholomance Adept", x = p[1], y = p[2], z = 110, distance = math.sqrt((p[1] - x) ^ 2 + (p[2] - y) ^ 2), level = 58,
                     health = 4000, max_health = 4000, hostile = true, unit_flags = 0, in_view = true, reach = 1.5, facing = 0, moving = false, casting_spell = 0 }
    end
    o.objects[1] = { guid = GATE, entry = 175614, name = "Iron Gate", type = 0, ready = not done, flags = 32, x = 260.8, y = 137, z = 110, distance = math.sqrt((260.8 - x) ^ 2 + (137 - y) ^ 2) }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = x - 2, y = y - 2, z = 110,
                     health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 60, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 289 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "damage"))
    end
    decide(o)
  end
  return clicks, x, y, done
end
local all = function() return table.concat(said, " | ") end
local n, x, y, done = scene(60)
expect(n == 1 and done, "the gate is opened, one click", n .. " " .. all())
expect(has("Iron Gate stands shut before Scholomance Adept") and has("back to where we stood"), "and said", all())
expect(not has("behind a door"), "nobody left alone for it", all())
n, x, y, done = scene(60, { after = 2 })
expect(n == 2 and done, "a click that did not take: once more", n)
n = scene(80, { after = 99 })
expect(n == 3 and has("stays shut after three clicks"), "three clicks at most", n .. " " .. all())
n = scene(60, { round = 40 })
expect(n == 0 and has("no way up to it"), "no near way up to it: left", n .. " " .. all())
n = scene(60, { lock = "key" })
expect(n == 0 and not has("opened first"), "a locked one: as before", n .. " " .. all())
n = scene(60, { gates = { [GATE] = true } })
expect(n == 0 and not has("opened first"), "left before in this run: as before", n)
n = scene(60, { memory = "x" })
expect(n == 1, "memory of another shape: no error", n)
n = scene(60, { gates = "x" })
expect(n == 1, "nor of the run's list", n)
if bad > 0 then error("failed: " .. bad) end
