-- An artisan with an enemy on it behind a thin wall, every spell refused for sight (47) and the map none the wiser: it
-- walks off to where the enemy must come round, and fights it there (Nixwick, Searing Gorge, 31 Dec: an hour and a half
-- on one spot). With the real combat.lua and class.lua.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local SPELLS = { [686] = { "Shadow Bolt", 30, 2500 }, [172] = { "Corruption", 30, 0 } }

-- open(x, y): whether the server lets a spell go from there. shut: the directions with no ground. Returns what came of `ticks`.
local function run(ticks, open, shut, others)
  local inc, me, foe = { bars = false }, { x = 0, y = 0 }, { guid = "foe", name = "Twilight Geomancer", target = "me", hostile = true, dead = false, health = 1000,
    max_health = 1000, x = 1.8, y = 0, z = 0, distance = 1.8, bearing = 0, moving = false, targeting_me = true, level = 48, class = 8 }
  function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
  memory = {}
  local r = { pressed = 0, landed = 0, far = 0, asked = 0, on = {} }
  local goal, presses, book = nil, {}, {}
  for id, s in pairs(SPELLS) do book[#book + 1] = { id = id, name = s[1], level = 60 } end
  local none = function() return nil end
  local function walk(x, y) goal = { x = x, y = y } return true, 1 end
  wb = setmetatable({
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
    path = function(x, y) r.asked = r.asked + 1 return { points = {}, length = 10, partial = shut ~= nil and shut(x, y) } end,
    move_to = walk, approach = function(g) if g == "foe" and foe.distance > 2.5 then return walk(foe.x, foe.y) end return true, 1 end,
  }, { __index = function() return none end })
  local artisan = include("artisan")
  artisan.input("artisan on")
  for tick = 100, 100 + ticks do
    if goal then
      local dx, dy = goal.x - me.x, goal.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, goal = goal.x, goal.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    foe.distance = math.sqrt((foe.x - me.x) ^ 2 + (foe.y - me.y) ^ 2)
    local foes = { foe }
    if others then foes[2] = others end
    local units = { foe, others }
    local o = { guid = "me", class = 9, race = 7, tick = tick, time = tick / 4, level = 56, health = 29, max_health = 2358, power = 4000, max_power = 4000, power_type = 0,
                base_mana = 1000, moving = goal ~= nil, move_remaining = 0, x = me.x, y = me.y, z = 0, in_combat = true, map = 0, units = units, items = {}, auras = {},
                presses = presses, party = {}, bar = {}, objects = {}, money = 83, free_slots = 10 }
    presses = {}
    artisan.step(o, foes)
    r.far = math.max(r.far, math.sqrt(me.x ^ 2 + me.y ^ 2))
  end
  return r
end

local function wall(x, y) return x ^ 2 + y ^ 2 >= 36 end                 -- sight again six yards off
local r = run(480, wall)
expect(r.far >= 6, "refused for sight by one that has us: walked off within two minutes", r.far)
expect(r.landed > 0, "and fought from there", r.landed .. " of " .. r.pressed)
r = run(480, wall, function(x) return x < 5 end)                         -- the wall goes on: only round its end is there ground
expect(r.landed > 0, "no ground straight away from it: another way is taken", r.landed .. ", " .. r.far)
r = run(1200, function(x, y) return x ^ 2 + y ^ 2 >= 15 ^ 2 end)
expect(r.landed > 0, "refused there too: on from there", r.landed .. ", " .. r.far)
r = run(480, function() return true end)
expect(r.far == 0 and r.landed > 0, "one in sight is fought where we stand", r.far)
r = run(480, function() return false end, nil, { guid = "second", name = "Second", target = "me", hostile = true, dead = false, health = 500, max_health = 500, x = 0, y = 3, z = 0,
  distance = 3, bearing = 0, moving = false, targeting_me = true, level = 48, class = 8 })
expect((r.on.second or 0) > 0 and r.far < 1, "another on us and in sight: that one is fought first, from where we stand", tostring(r.on.second) .. ", " .. r.far)
if bad > 0 then error("failed: " .. bad) end
