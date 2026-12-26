-- The leader dead, one of theirs left and that one our sleeper: asleep until
-- we who live have our mana back, then fought (dungeon/asleep.lua, `over`;
-- dg5h, the Slave Pens, 2026-12-26 04:56-05:00).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local FOE, OTHER = "f13000462a0000b0", "f13000462a0000b1"
local NAMES = { [118] = "Polymorph" }
local said, slept, fought, last   -- `last`: seconds at which Polymorph was cast last
-- opt: healer (his share of mana), seconds, two (another foe awake), phase, memory
local function run(opt)
  said, slept, fought, last = {}, 0, nil, 0
  for k in pairs(inc) do inc[k] = nil end
  local now = 0
  wb = setmetatable({ name = "Ourtok", log = function(t) said[#said + 1] = t end, kept = function() return nil end, keep = function() return true end, tell = function() return true end,
    spellbook = function() return { { id = 118, name = "Polymorph", level = 8 } } end, spell_count = function() return 1 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end,
    auras = function() return {} end, uses = function() return {} end, button = function() return 0, 0 end, move_to = function() return true end,
    path = function() return { length = 10, partial = false, points = {} } end, cast = function(id) if id == 118 then slept, last = slept + 1, now end return true end,
    spell = function(id) return NAMES[id] and { name = NAMES[id], cost = 25, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
      range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  include("combat").fight = function(_, e) if e.guid == FOE then fought = fought or now end end
  on_input("instance slave")
  memory.woke, memory.inside, memory.shop = "used", true, false
  for k, v in pairs(opt.memory or {}) do memory[k] = v end
  for tick = 1, opt.seconds * 4 do
    local t = 8000 + tick
    now = tick / 4
    local o = { tick = t, time = t / 4, guid = "00000000000008b2", map = 547, x = 80, y = -402, z = 3, facing = 0, health = 4000, max_health = 4000, power = 5800, max_power = 5800,
                power_type = 0, base_mana = 2000, level = 63, race = 8, class = 8, money = 1000, free_slots = 20, items = {}, units = {}, party = {}, errands = {},
                presses = {}, auras = {}, objects = {}, bar = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    for i, g in ipairs({ FOE, opt.two and OTHER or nil }) do
      o.units[i] = { guid = g, entry = 17962, name = "Coilfang Collaborator", hostile = true, dead = false, health = 14959, max_health = 14959, level = 61, x = 84 + i, y = -402, z = 3,
                     distance = 4 + i, target = o.guid, targeting_me = true, power = 0, max_power = 0, power_type = 1, moving = false, unit_flags = 0x80000, reach = 1.5 }
    end
    local dead = opt.phase == nil
    o.party[1] = { name = "Ourdan", guid = "00000000000008b0", in_view = true, online = true, distance = 41, x = 75, y = -354, z = 3, health = dead and 0 or 5000, max_health = 5177,
                   power = 0, max_power = 1000, power_type = 1, level = 63, class = 1, dead = dead, is_leader = true }
    o.party[2] = { name = "Ourmir", guid = "00000000000008b1", in_view = true, online = true, distance = 7, x = 78, y = -395, z = 3, health = 4400, max_health = 4406,
                   power = 6704 * opt.healer, max_power = 6704, power_type = 0, level = 63, class = 5, dead = false }
    o.party_leader = "00000000000008b0"
    if tick % 4 == 1 then on_message("Ourdan", "st " .. (opt.phase or "down") .. " 547 75 -354 3 " .. OTHER .. " 75 -354 3 " .. FOE .. " 0 0 0") end
    decide(o)
  end
end
local function all() return slept .. " casts, last at " .. last .. ", fought " .. tostring(fought) .. ": " .. table.concat(said, " | ") end
run({ healer = 0.9, seconds = 10 })
expect(slept == 0 and fought and fought < 2, "mana back: fought at once, not put to sleep", all())
run({ healer = 0.3, seconds = 60 })
expect(last > 50, "the healer at 30%: kept asleep", all())
run({ healer = 0.3, seconds = 200 })
expect(last > 170 and last <= 181, "three minutes at most", all())
run({ healer = 0.9, seconds = 10, two = true })
expect(slept > 0, "another one of them awake: this one sleeps, as before", all())
run({ healer = 0.9, seconds = 10, phase = "fight" })
expect(slept > 0, "the leader alive: his word stands", all())
run({ healer = 0.9, seconds = 10, memory = { sleeper_over = "x" } })
expect(slept == 0 and fought, "memory of another shape: no error", all())
if bad > 0 then error("failed: " .. bad) end
