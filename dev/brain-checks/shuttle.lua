-- A leader sent to and fro between the same places is told and put right in
-- little over a minute (Shadowfang Keep before Razorclaw, 2026-12-25).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local S = include("shuttle")
-- asks: what is asked at a tick; opt.grow: yards walked on a second; opt.sig, opt.wait, opt.fight
local function run(asks, ticks, opt)
  opt = opt or {}
  memory = opt.mem or {}
  local hits, first, text = 0, nil, nil
  for t = 1, ticks do
    memory.asked = asks(t)
    if opt.wait then memory.waited = t end
    local out = S.seen({ tick = t, time = t / 4, x = (opt.grow or 0) * t / 4 + (t % 28 < 14 and 0 or 10), y = 0, in_combat = opt.fight == true,
                         units = { { guid = "F130000F0D00003D", name = "Shadowfang Moonwalker" } } }, opt.sig and opt.sig(t) or "a")
    if out then hits, first, text = hits + 1, first or t / 4, text or out.where end
  end
  return hits, first, text
end
local function two(t) return t % 28 < 14 and "go to -203 2258, by before following" or string.format("approach F130000F0D00003D, in view at %d 2242, by before following", -209 - t % 5) end
local n, at, text = run(two, 340)
expect(n == 1 and at >= 75 and at < 80, "two places turn about: told once, at 75 seconds", n .. " at " .. tostring(at))
expect(text and string.find(text, "go to -203 2258", 1, true) and string.find(text, "approach Shadowfang Moonwalker", 1, true), "both places are named, the walking one once", text)
n = run(two, 4 * 900)
expect(n == 3, "three times at one stop at most", n)
expect(run(function() return "go to -203 2258, by before following" end, 1200) == 0, "one place asked for all the while: no", "told")
expect(run(two, 1200, { grow = 2 }) == 0, "getting on over the ground: no", "told")
expect(run(two, 1200, { wait = true }) == 0, "a wait: no", "told")
expect(run(two, 1200, { fight = true }) == 0, "in a fight: no", "told")
expect(run(two, 1200, { sig = function(t) return tostring(math.floor(t / 200)) end }) == 0, "a pull, kill or stop in between: no", "told")
expect(run(function(t) return "go to " .. t .. " 0, by x" end, 1200) == 0, "ever another place: no", "told")
local ok, err = pcall(run, two, 340, { mem = { shuttle = "x" } })
expect(ok, "memory of another shape: no error", err)
ok, err = pcall(run, two, 340, { mem = { shuttle = { sig = "a", asks = 3, time = "x" }, waited = "x", busy_at = "y" } })
expect(ok, "memory of another shape inside: no error", err)
-- The leader itself: what it was going for is left alone, and it plans afresh; the stop is kept.
do
  local none, said = function() end, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
  memory.woke, memory.inside, memory.phase, memory.on_map, memory.arrived = "used", true, "walk", 33, 0
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, kills = 3, down = {} }
  memory.stop, memory.since = 3, 1000
  include("shuttle").seen = none
  memory.pulling = "F130000600000001"
  local o = { tick = 1001, time = 250.25, guid = "0000000000000300", map = 33, x = -188, y = 2220, z = 80, facing = 0, health = 900, max_health = 900, power = 0, max_power = 1000,
              power_type = 1, base_mana = 0, level = 24, class = 1, money = 10000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
              in_combat = false, moving = true, move_remaining = 30, dead = false, ghost = false,
              units = { { guid = "F130000600000001", entry = 3853, name = "Moonwalker", hostile = true, dead = false, is_player = false, health = 900, max_health = 900, x = -209, y = 2242,
                          z = 80, distance = 36, moving = false, unit_flags = 0 } } }
  decide(o)
  o.tick, o.time = 1002, 250.5
  include("shuttle").seen = function() return { time = 75, where = "A (6 times), B (6 times)" } end
  decide(o)
  local line
  for _, t in ipairs(said) do if string.find(t, "to and fro for 75 s: A (6 times), B (6 times)", 1, true) then line = t end end
  local s = memory.skip and memory.skip["F130000600000001"]
  expect(line and s and s.long and memory.stop == 3, "the leader: said, what it went for left alone, the stop kept", tostring(line) .. " " .. tostring(s) .. " stop " .. tostring(memory.stop) .. " | " .. table.concat(said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
