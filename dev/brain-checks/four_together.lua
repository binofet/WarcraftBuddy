-- The tank comes back alone by the entrance: the four gather and go to him in
-- one body (dungeon/fetch.lua, together; dg4a, Gnomeregan, 2026-12-26 01:54).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, to = {}, nil
local none = function() end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
-- The tank at 0 0; `at`: where the others stand; opt: name, ticks, hurt, fell (false: never), memory.
local function run(opt)
  said, to = {}, nil
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = opt.name, log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, uses = function() return {} end,
    move_to = function(x, y, z) to = { x = x, y = y, z = z } return true end, stop = function() to = nil end,
    approach = function(g) if g == "0000000000000401" then to = { x = 0, y = 0, z = 10 } end return true end,
    path = function() return { length = 400, partial = opt.cut or false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance bf")
  memory.woke, memory.inside, memory.shop = "used", true, false
  for k, v in pairs(opt.memory or {}) do memory[k] = v end
  local at = { Ourdan = { x = 0, y = 0 }, Ourmir = { x = 400, y = 0 }, Ourtok = { x = 400, y = 0 }, Oursyn = { x = 405, y = 0 }, Ourbel = { x = 400, y = 5 } }
  for k, v in pairs(opt.at or {}) do at[k] = v end
  local me, names = at[opt.name], { "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }
  local class = { Ourdan = 1, Ourmir = 5, Ourtok = 8, Oursyn = 3, Ourbel = 9 }
  for tick = 1, opt.ticks or 40 do
    if to then
      local dx, dy = to.x - me.x, to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, to = to.x, to.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    local t = 8000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 542, x = me.x, y = me.y, z = 10, facing = 0, health = 5000, max_health = 5000, power = 3000, max_power = 3000,
                power_type = 0, level = 63, class = class[opt.name], race = 2, money = 100000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = to ~= nil, move_remaining = to and 20 or 0, dead = false, ghost = false }
    memory.now = o.time
    for i, n in ipairs(names) do
      if n ~= opt.name then
        local p = at[n]
        local d = math.sqrt((p.x - me.x) ^ 2 + (p.y - me.y) ^ 2)
        local fallen = n == "Ourdan" and tick <= 4 and opt.fell ~= false
        o.party[#o.party + 1] = { name = n, guid = string.format("%016x", 0x400 + i), in_view = d < 100, online = true, distance = d, x = p.x, y = p.y, z = 10,
                                  health = opt.hurt == n and 1500 or 5000, max_health = 5000, power = 3000, max_power = 3000, power_type = 0, level = 63, dead = fallen }
        on_message(n, string.format("hi 542 %s %d 0 0 1 0 0 - 0", n == "Ourmir" and "healer" or n == "Ourdan" and "tank" or "dps", fallen and 1 or 0))
      end
    end
    memory.orders = { time = memory.now, phase = opt.phase or "ready", map = 542, x = 0, y = 0, z = 10 }
    decide(o)
  end
  return me
end
local p = run({ name = "Oursyn", at = { Oursyn = { x = 330, y = 0 } }, ticks = 90 })
expect(p.x > 385 and has("gather by ourtok"), "ahead of the rest: back to the one who goes first", p.x .. " " .. table.concat(said, " | "))
p = run({ name = "Ourtok", at = { Ourmir = { x = 440, y = 0 } } })
expect(p.x > 395, "the first waits for one forty yards behind", p.x)
p = run({ name = "Ourtok", hurt = "Ourmir" })
expect(p.x > 395, "and for one who is hurt", p.x)
p = run({ name = "Ourtok" })
expect(p.x < 390, "all by, all well: on to the tank, no farther than twenty yards from the rest", p.x)
p = run({ name = "Ourtok", at = { Ourmir = { x = 440, y = 0 } }, ticks = 260 })
expect(p.x < 380, "forty-five seconds of waiting at most", p.x)
p = run({ name = "Oursyn", at = { Oursyn = { x = 330, y = 0 } }, fell = false })
expect(p.x < 320, "the tank did not fall: after him as ever", p.x)
local beside = { Ourmir = { x = 2, y = 0 }, Ourtok = { x = 0, y = 2 }, Oursyn = { x = 330, y = 0 }, Ourbel = { x = 1, y = 1 } }
p = run({ name = "Oursyn", at = beside })
expect(p.x < 320 and not has("gather by"), "the others up again beside the tank: nobody to gather by, on to them", p.x .. " " .. table.concat(said, " | "))
p = run({ name = "Oursyn", at = { Oursyn = { x = 330, y = 0 } }, memory = { lead_fell = "x", go_together = 5 }, ticks = 90 })
expect(p.x > 385, "memory of another shape: no error", p.x)
-- No whole way back (past the leap in the Slave Pens, 2026-12-26 14:16:57): they stay.
for _, n in ipairs({ "Ourtok", "Ourmir" }) do
  p = run({ name = n, cut = true, ticks = 200 })
  expect(p.x > 395 and has("no whole way back to the tank"), n .. ", no whole way back: stays", p.x .. " " .. table.concat(said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
