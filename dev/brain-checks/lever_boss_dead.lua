-- A lever's wait for its door ends when the boss behind the door is dead
-- (dungeon/lever.lua; Degdan, Uldaman, 2026-12-27 01:32 to 01:40).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL = "0000000000000300", "0000000000000401"
local KEY = { guid = "k", entry = 124371, name = "Keystone", type = 0, ready = false, flags = 0, distance = 10.9, x = -234.7, y = 239.6, z = -49.9 }
local SEAL = { guid = "s", entry = 124372, name = "Seal of Khaz'Mul", type = 0, ready = false, flags = 0, distance = 60, x = -235, y = 290, z = -48 }
local said, went
local function has(t, list) for _, s in ipairs(list or said) do if string.find(s, t, 1, true) then return true end end return false end
local function run(opt)
  said, went = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = none, keep = function() return true end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 6, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    foes = function() return {} end,
    path = function(x, y, z) if opt.planning then return nil, "planning" end return { length = 90, partial = opt.partial or false, points = { { x, y, z } } } end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ulda")
  memory.woke, memory.inside, memory.on_map, memory.arrived, memory.shop = "used", true, 70, 0, false
  local stops = include("instances").instances.ulda.stops
  for i, s in ipairs(stops) do if s.click == 124371 then memory.stop = i end end
  local gong = stops[memory.stop]
  memory.phase = "ready"
  local index = memory.stop
  memory.chore = { name = gong.name, begun = 49000, tries = 1, walk = 0, first = opt.pressed ~= false and 49900 or nil, at = opt.pressed ~= false and 49900 or nil, last = 50000 }
  memory.run = { n = 5, at = 1, last_fight = 0, pulls = 4, down = opt.down or {}, passed = {} }
  for t = 50001, 50016 do
    local o = { tick = t, time = t / 4, guid = LEAD, map = 70, x = -239.7, y = 230.1, z = -49.1, facing = 0, health = 2135, max_health = 2135, power = 0, max_power = 1000, power_type = 1,
      base_mana = 300, level = 37, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
      objects = opt.seal and { KEY, SEAL } or { KEY },
      moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = HEAL, name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = -237.0, y = 233.4, z = -50.1, distance = 2, health = 1268, max_health = 1268, unit_flags = 0 }
    o.party[1] = { name = "Degmir", guid = HEAL, unit = 1, in_view = true, online = true, distance = 2, x = -237.0, y = 233.4, z = -50.1, health = 1268, max_health = 1268, power = 2700, max_power = 2700,
      power_type = 0, level = 37, dead = false }
    memory.now = o.time
    on_message("Degmir", "hi 70 healer 0 0 0 1 0 0 - 0")
    decide(o)
  end
  return memory.stop > index
end
local function all() return table.concat(went, " ") .. " | " .. table.concat(said, " | ") end
expect(run({ down = { [7228] = true } }) and has("done: the Keystone (Ironaya, who stood behind it, is dead)"), "the Seal in no list, Ironaya dead: done with the keystone", all())
expect(not run({}), "Ironaya not dead, the Seal in no list: waited for, as before", all())
expect(not run({ down = { [6910] = true } }), "only the boss before it dead: waited for", all())
expect(run({ seal = true }) and has("done: the Keystone") and not has("stood behind"), "the Seal seen open: done, as before", all())
for _, d in ipairs({ "x" }) do expect(not run({ down = d }), "what is down remembered in another shape: no error", all()) end
if bad > 0 then error("failed: " .. bad) end
