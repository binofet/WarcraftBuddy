-- One of ours dead and released comes back in alone: the others go to the
-- entrance to meet them (dungeon/fetch.lua; dg5h, the Blood Furnace,
-- 2026-12-26 01:24-01:26: the priest killed on the way by a rogue left
-- standing, the four waiting 336 yards off).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, moves = {}, {}
local none = function() end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
-- The leader walks as told, seven yards a second. opt: route (yards), partial,
-- pulls, alive, back (tick the healer is inside), memory.
local function run(ticks, opt)
  opt = opt or {}
  said, moves = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local me, to = { x = 436, y = 60, z = 10 }, nil
  wb = setmetatable({ name = "Ourdan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y } to = { x = x, y = y, z = z } return true end, stop = function() to = nil end,
    approach = function() return true end,
    path = function() return { length = opt.route or 480, partial = opt.partial or false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bf")
  memory.woke, memory.inside, memory.phase, memory.shop = "used", true, "ready", false
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = opt.pulls or 39, down = {} }
  memory.stop, memory.since, memory.on_map, memory.arrived = 3, 1000, 542, 0
  memory.came_in = { map = 542, x = 0, y = 14, z = 10 }
  for k, v in pairs(opt.memory or {}) do memory[k] = v end
  for tick = 1, ticks do
    if to then
      local dx, dy = to.x - me.x, to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, to = to.x, to.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    local t = 8000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 542, x = me.x, y = me.y, z = me.z, facing = 0, health = 5000, max_health = 5000,
                power = 0, max_power = 1000, power_type = 1, level = 63, class = 1, money = 100000, free_slots = 20, items = {}, units = {}, party = {}, errands = {},
                presses = {}, auras = {}, objects = {}, in_combat = false, moving = to ~= nil, move_remaining = to and 20 or 0, dead = false, ghost = false }
    memory.now = o.time
    for i, n in ipairs({ "Ourmir", "Ourtok", "Oursyn", "Ourbel" }) do
      local healer = n == "Ourmir"
      local inside = opt.back and tick >= opt.back
      local with = not healer or inside and math.sqrt((me.x - 0) ^ 2 + (me.y - 14) ^ 2) < 40
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = with, online = true, distance = with and 3 or 400, x = me.x - 3, y = me.y, z = me.z,
                     health = 4000, max_health = 4000, power = 3000, max_power = 3000, power_type = 0, level = 63, dead = not healer and i > (opt.alive or 4) }
      on_message(n, string.format("hi %d %s 0 0 0 1 0 0 - 0", healer and not inside and 530 or 542, healer and "healer" or "dps"))
    end
    decide(o)
  end
  return me
end
local function gap(p) return math.sqrt(p.x ^ 2 + (p.y - 14) ^ 2) end
local p = run(400)
expect(gap(p) < 30 and has("comes back in alone: the 4 of us to the entrance"), "the healer comes back alone: we walk to the entrance", gap(p) .. " " .. table.concat(said, " | "))
expect(has("at the entrance: waiting here for ourmir"), "there, we wait", table.concat(said, " | "))
run(500, { back = 450 })
expect(memory.meet_back == nil, "with us again: done", type(memory.meet_back))
p = run(200, { partial = true })
expect(gap(p) > 400, "no whole way back: we wait as before", gap(p))
p = run(200, { pulls = 0 })
expect(gap(p) > 400, "nothing pulled yet: as before", gap(p))
p = run(200, { memory = { came_in = 5, meet_back = "x" } })
expect(gap(p) < 420, "memory of another shape: the row's door, no error", gap(p))
p = run(200, { memory = { resupply = true, resupply_why = "x" } })
expect(not has("comes back in alone"), "on a supply trip: not that", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
