-- What a gong called and a wipe left alive is sought where it went back to
-- (dungeon/lever.lua; Ragdan, Razorfen Downs, 2026-12-26 23:14 to 23:23).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL, REAVER = "0000000000000300", "0000000000000401", "f130001cb700011b"
local said, went
local function has(t, list) for _, s in ipairs(list or said) do if string.find(s, t, 1, true) then return true end end return false end
local function run(opt)
  said, went = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = none, keep = function() return true end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 6, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    foes = function() return { { guid = REAVER, entry = 7351, name = "Tomb Reaver", x = 2489, y = 806.6, z = 43, distance = 73, dead = opt.dead or false } } end,
    path = function(x, y, z) if opt.planning then return nil, "planning" end return { length = 90, partial = opt.partial or false, points = { { x, y, z } } } end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance rfd")
  memory.woke, memory.inside, memory.on_map, memory.arrived, memory.shop = "used", true, 129, 0, false
  local stops = include("instances").instances.rfd.stops
  for i, s in ipairs(stops) do if s.click == 148917 then memory.stop = i end end
  local gong = stops[memory.stop]
  memory.phase = "ready"
  memory.chore = { name = gong.name, begun = 49000, tries = 2, walk = 0, first = 48000, at = 49000, last = 50000 }
  memory.run = { n = 5, at = 1, last_fight = 0, pulls = 4, down = {}, passed = {}, called = opt.called }
  if opt.fight then include("lever").fight({ { guid = REAVER, entry = 7351, name = "Tomb Reaver" }, { guid = "p", is_player = true } }, gong) end
  if opt.anew then memory.chore = nil end
  for t = 50001, 50016 do
    local o = { tick = t, time = t / 4, guid = LEAD, map = 129, x = 2543, y = 878, z = 48, facing = 0, health = 2135, max_health = 2135, power = 0, max_power = 1000, power_type = 1,
      base_mana = 300, level = 37, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
      objects = { { guid = "g", entry = 148917, name = "Gong", type = 10, ready = true, flags = opt.rings and 0 or 16, distance = 19, x = 2550, y = 860, z = 51.4 } },
      moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = HEAL, name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = 2541, y = 878, z = 48, distance = 2, health = 1268, max_health = 1268, unit_flags = 0 }
    o.party[1] = { name = "Degmir", guid = HEAL, unit = 1, in_view = true, online = true, distance = 2, x = 2541, y = 878, z = 48, health = 1268, max_health = 1268, power = 2700, max_power = 2700,
      power_type = 0, level = 37, dead = false }
    memory.now = o.time
    on_message("Degmir", "hi 129 healer 0 0 0 1 0 0 - 0")
    decide(o)
  end
  return has("2489 807", went)
end
local function all() return table.concat(went, " ") .. " | " .. table.concat(said, " | ") end
expect(run({ fight = true }) and has("Tomb Reaver, called by the gong of Tuten'kash, is left alive, 73 yards off"), "fought since the gong, alive and at home again: sought there, and said", all())
expect(not run({}), "alive, and never fought since the gong: not", all())
expect(not run({ fight = true, dead = true }), "dead: not", all())
expect(not run({ fight = true, rings = true }), "the gong can be rung again: not", all())
expect(not run({ fight = true, partial = true }) and has("no way to it"), "no way there: said, and the wait as before", all())
expect(not run({ fight = true, planning = true }) and not has("no way to it"), "the way still being worked out: waited", all())
expect(run({ fight = true, anew = true }), "what was known of the gong begun anew after the wipe: sought all the same", all())
for _, x in ipairs({ "x", { ["the gong of Tuten'kash"] = 3 }, { ["the gong of Tuten'kash"] = { called = 3 } } }) do
  expect(not run({ called = x }), "what is remembered of another shape: no error", all())
end
if bad > 0 then error("failed: " .. bad) end
