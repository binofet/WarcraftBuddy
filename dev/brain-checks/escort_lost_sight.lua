-- A companion of the owner's (escort.lua) with an enemy on it behind a thin wall, every spell refused for sight (47) and
-- the map none the wiser: out of the party, and in it with the leader out of view, it walks off to where the enemy must
-- come round. Held by hand it does not walk, and with the leader in view neither. The same scene as
-- artisan_lost_sight.lua, with the real combat.lua, class.lua and field.lua.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local SPELLS = { [686] = { "Shadow Bolt", 30, 2500 }, [172] = { "Corruption", 30, 0 } }

-- open(x, y): whether the server lets a spell go from there. shut: the directions with no ground. Returns what came of `ticks`.
local function run(ticks, open, others, party, input)
  local inc, me, foe = { bars = false }, { x = 0, y = 0 }, { guid = "foe", name = "Twilight Geomancer", target = "me", hostile = true, unit_flags = 0x80000, dynamic_flags = 0, dead = false, health = 1000,
    max_health = 1000, x = 1.8, y = 0, z = 0, distance = 1.8, bearing = 0, moving = false, targeting_me = true, level = 48, class = 8 }
  function include(n)
    if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"), n)() end
    return inc[n]
  end
  memory = {}
  local r = { pressed = 0, landed = 0, far = 0, asked = 0, on = {} }
  local goal, presses, book = nil, {}, {}
  for id, s in pairs(SPELLS) do book[#book + 1] = { id = id, name = s[1], level = 60 } end
  local none = function() return nil end
  local function walk(x, y) goal = { x = x, y = y } return true, 1 end
  wb = setmetatable({ name = "Nixwick",
    log = function() end, spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      local s = SPELLS[i]
      return s and { name = s[1], cost = 10, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = s[3], range = s[2], range_friend = 0,
                     range_min = 0, effects = { 2, 0, 0 }, points = { 100, 0, 0 }, auras = { 0, 0, 0 }, targets = { 6, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return 0 end, auras = function() return {} end,
    cast = function(i, on)
      r.pressed = r.pressed + 1
      on = on or "foe"
      local ok = on ~= "foe" or open(me.x, me.y)
      if ok then r.landed = r.landed + 1 r.on[on] = (r.on[on] or 0) + 1 end
      presses = { { id = r.pressed, spell = i, stage = ok and "launched" or "failed", reason = not ok and 47 or nil } }
      return r.pressed end,
    path = function(x, y) r.asked = r.asked + 1 return { points = {}, length = 10, partial = false } end,
    move_to = walk, approach = function(g) if g == "foe" and foe.distance > 2.5 then return walk(foe.x, foe.y) end return true, 1 end,
  }, { __index = function() return none end })
  assert(loadfile(BRAINS .. "/dungeon/escort.lua"))()
  on_input("leader Leader")
  if input then on_input(input) end
  for tick = 100, 100 + ticks do
    if goal then
      local dx, dy = goal.x - me.x, goal.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, goal = goal.x, goal.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    foe.distance = math.sqrt((foe.x - me.x) ^ 2 + (foe.y - me.y) ^ 2)
    local units = { foe, others }
    if party and party.near then units[#units + 1] = party.near end
    local o = { guid = "me", class = 9, race = 7, tick = tick, time = tick / 4, level = 56, health = 29, max_health = 2358, power = 4000, max_power = 4000, power_type = 0,
                base_mana = 1000, moving = goal ~= nil, move_remaining = 0, x = me.x, y = me.y, z = 0, in_combat = true, map = 0, units = units, items = {}, auras = {},
                presses = presses, party = party or {}, bar = {}, objects = {}, money = 83, free_slots = 10 }
    presses = {}
    decide(o)
    r.far = math.max(r.far, math.sqrt(me.x ^ 2 + me.y ^ 2))
  end
  return r
end

local function wall(x, y) return x ^ 2 + y ^ 2 >= 36 end                 -- sight again six yards off
local function second() return { guid = "second", name = "Second", target = "me", hostile = true, unit_flags = 0x80000, dynamic_flags = 0, dead = false, health = 500, max_health = 500, x = 0, y = 3, z = 0,
  distance = 3, bearing = 0, moving = false, targeting_me = true, level = 48, class = 8 } end
local function led(near)
  local p = { { guid = "lead", name = "Leader", is_leader = true, online = true, health = 100, max_health = 100 } }
  if near then p.near = { guid = "lead", name = "Leader", is_player = true, hostile = false, unit_flags = 0, dynamic_flags = 0, dead = false, health = 100, max_health = 100, x = -6, y = 0, z = 0, distance = 6,
    bearing = 0, moving = false, level = 56, class = 1 } end
  return p
end
local r = run(480, wall)
expect(r.far >= 6 and r.landed > 0, "out of the party: walked off, and fought from there", r.landed .. " of " .. r.pressed .. ", " .. r.far)
r = run(480, wall, nil, led())
expect(r.far >= 6 and r.landed > 0, "in the party, the leader out of view: the same", r.landed .. " of " .. r.pressed .. ", " .. r.far)
r = run(480, wall, nil, led(true))
expect(r.far < 1, "the leader in view: it stays with him", r.far)
r = run(480, wall, nil, nil, "hold 600")
expect(r.far < 1 and r.pressed > 0, "held by hand: it fights back and does not walk", r.pressed .. ", " .. r.far)
r = run(480, function() return true end)
expect(r.far == 0 and r.landed > 0, "one in sight is fought where we stand", r.far)
for _, how in ipairs({ "out of the party", "held" }) do
  r = run(480, function() return false end, second(), nil, how == "held" and "hold 600" or nil)
  expect((r.on.second or 0) > 0 and r.far < 1, how .. ", another on us and in sight: that one is fought, from where we stand", tostring(r.on.second) .. ", " .. r.far)
end
if bad > 0 then error("failed: " .. bad) end
