-- The leader is heard in every tick, whatever takes it (party.lua): one rule
-- after another is made to take the leader's tick for ten seconds, and the
-- party must hear a word with the phase and the place all the same. (dg4a,
-- Blackfathom, 2026-12-26 14:02:01: the tank's swim was silent, "ready" the
-- last the others had, and they swam in after it.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local told = {}
local MAP = include("instances").instances.smarm.map
-- The words heard in ten seconds with `module`'s `f` taking every tick.
local function heard(module, f, opt)
  told = {}
  opt = opt or {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = opt.name or "Degdan", log = none, tell = function(peer, text) told[#told + 1] = peer .. ": " .. text end,
    move_to = function() return true end, approach = function() return true end, path = function() return { length = 10, partial = false, points = {} } end,
    spellbook = function() return {} end, spell_count = function() return 5 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end, combo_points = function() return 0 end,
    mounted = function() return false end, sight = function() return true end, breath = opt.breath }, { __index = function() return none end })
  memory = { shop = false }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smarm")
  memory.woke, memory.on_map, memory.arrived, memory.phase, memory.since = "used", MAP, 0, "pull", 0
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.resting_order = opt.rest
  for k, v in pairs(opt.mem or {}) do memory[k] = v end
  local took = 0
  if module then include(module)[f] = function() took = took + 1 return true end end
  for tick = 1001, 1040 do
    memory.now = tick / 4
    decide({ tick = tick, time = tick / 4, guid = "000000000000015B", map = MAP, x = 0, y = 0, z = 0, facing = 0, health = 883, max_health = 883, power = 0, max_power = 100,
             power_type = 1, level = 32, class = 1, money = 1000, free_slots = 20, items = {}, units = {}, objects = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
             moving = false, move_remaining = 0, dead = false, ghost = false,
             party = { { name = "Degmir", guid = "000000000000015C", online = true, in_view = true, health = 883, max_health = 883, power = 900, max_power = 900, power_type = 0,
                         dead = false, distance = 3, x = 3, y = 0, z = 0, level = 32 } } })
  end
  local n = 0
  for _, t in ipairs(told) do if string.find(t, "^degmir: st ") then n = n + 1 end end
  return n, took
end
for _, c in ipairs({ { "fend", "step" }, { "blast", "step" }, { "summon", "step" }, { "dive", "step" }, { "lure", "swim", { mem = { lure = {} } } } }) do
  local n, took = heard(c[1], c[2], c[3])
  expect(took >= 30, c[1] .. "." .. c[2] .. " takes the ticks in this scene", took)
  expect(n >= 5, c[1] .. "." .. c[2] .. " takes the leader's ticks: the others hear all the same", n)
end
expect(heard(nil, nil, { rest = true }) == 0, "told to rest: silent, that holds the leader alone")
expect(heard(nil, nil, { name = "Degbel" }) == 0, "one who does not lead: says nothing of it")
if bad > 0 then error("failed: " .. bad) end
