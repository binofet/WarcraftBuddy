-- Inside with the healer, or most of us, alive outside and far: the leader waits
-- (dungeon/whole.lua; the Alliance 61s in the Blood Furnace, 2026-12-25 17:55:
-- the tank off to the next stop by himself, four in the town).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said = {}
local none = function() end
local function base(name, path)
  said = {}
  wb = setmetatable({
    name = name, log = function(s) said[#said + 1] = s end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, move_to = function() return true end, approach = function() return true end,
    path = path or function() return { length = 10, points = 2 } end, sight = function() return true end, spell = function() return nil end,
  }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, map, x, y, z)
  return { tick = tick, time = tick / 4, guid = guid, map = map, x = x, y = y, z = z, facing = 0, health = 900, max_health = 900, power = 0,
           max_power = 100, power_type = 1, base_mana = 0, level = 26, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
end


local NAMES = { "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }
-- `out` = how many of the four are outside, from the healer on (or from the last when `last`).
local function scene(out, ticks, opt)
  opt = opt or {}
  base("Ragdan")
  local went = 0
  wb.move_to = function() went = went + 1 return true end
  memory.woke, memory.inside, memory.phase, memory.stop = "used", true, "walk", 3
  memory.on_map, memory.arrived = 33, 0
  memory.run = { n = 1, at = 1, last_fight = 0, pulls = opt.pulls or 10, down = {} }
  if opt.shape then memory.outside_wait = opt.shape end
  local first
  for t = 1, ticks do
    local o = obs_of(40000 + t, "0000000000000156", 33, -240, 2160, 100)
    o.is_leader, o.party_leader = true, "0000000000000156"
    memory.now = o.time
    for i, n in ipairs(NAMES) do
      local far = opt.last and i > 4 - out or not opt.last and i <= out
      o.party[i] = { name = n, guid = string.format("%016X", 0x156 + i), unit = far and 255 or i, in_view = not far, online = true, distance = far and 0 or 3,
                     x = -241, y = 2160, z = 100, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 26, dead = false }
      memory.heard[string.lower(n)] = { time = o.time, map = far and 0 or 33, role = i == 1 and "healer" or "dps", close = not far }
    end
    decide(o)
    if went > 0 and not first then first = t end
  end
  return first
end
expect(scene(4, 400) == nil and has("we wait for them, fifteen minutes at most"), "all four alive in the town: he waits, said", table.concat(said, " | "))
expect(scene(1, 400) == nil, "the healer alone outside: he waits", table.concat(said, " | "))
expect(scene(3, 400, { last = true }) == nil, "three outside, the healer in: he waits", table.concat(said, " | "))
expect(scene(1, 400, { last = true }) ~= nil, "one damage dealer outside: on, as before", table.concat(said, " | "))
expect(scene(0, 400) ~= nil, "all inside: on", table.concat(said, " | "))
local first = scene(4, 4200)
expect(first and first >= 3600 and has("we come out"), "fifteen minutes, the healer among them: out to it, said", tostring(first) .. " " .. table.concat(said, " | "))
-- (No boss tried or gone back for without it, by party.lua.)
expect(memory.phase == "leave" and not has("back for "), "on the way out, no boss gone back for", tostring(memory.phase) .. " " .. table.concat(said, " | "))
local ok, err = pcall(scene, 4, 40, { shape = { since = "x" } })
expect(ok, "memory of another shape: no error", err)
-- The wait is no lack of progress: two alarms in it gave up the stop.
scene(4, 3400)
expect(memory.stop == 3 and not has("no progress for"), "fourteen minutes of waiting: the stop is kept", table.concat(said, " | "))
memory.progress = { sig = "x", time = 1, n = 1 }
on_input("rest") on_input("go")
expect(memory.progress == nil, "rest, then go: the clock begins afresh")
if bad > 0 then error("failed: " .. bad) end
