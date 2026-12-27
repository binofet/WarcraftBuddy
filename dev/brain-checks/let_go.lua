-- Fish under a walkway let go of us as soon as we strike them: after the first
-- none of the kind is pulled from dry ground, nor are they a reason to fall
-- back and rest; and the walk to a leap starts its count afresh after a fight.
-- (Ghaz'an's walkway, the Underbog, 2026-12-26 20:55 to 21:15.)
local inc, bad = {}, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none, said = function() end, {}
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(said, " | ") end
local ME, FISH = "0000000000000156", 20465
local me, to, wet_us, sea
-- Four of a kind about the walkway, z 47, the first one in the fight until tick `till`.
local function run(ticks, till, prepare, later)
  said, to = {}, nil
  for k in pairs(inc) do inc[k] = nil end
  me = { x = 208, y = -482, z = 55 }
  wb = setmetatable({ name = "Tibdan", log = function(t) said[#said + 1] = t end, keep = function() return true end, kept = function() return nil end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, uses = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end,
    water = function(_, _, z) if sea and (z < 50 or wet_us) then return 30, 50, 20 end end,
    move_to = function(x, y, z) to = { x = x, y = y, z = z } return true end,
    stop = function() to = nil end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance ubog")
  memory.woke, memory.inside, memory.shop, memory.phase = "used", true, false, "walk"
  memory.run = { n = 5, at = 0, last_fight = 0, pulls = 35, kills = 30, down = { [17770] = true, [18105] = true } }
  memory.stop, memory.on_map, memory.arrived = 4, 546, 0
  if prepare then prepare() end
  for tick = 1, ticks do
    if to then
      local dx, dy = to.x - me.x, to.y - me.y
      local d = math.sqrt(dx * dx + dy * dy)
      if d < 1.75 then me.x, me.y, to = to.x, to.y, nil else me.x, me.y = me.x + dx / d * 1.75, me.y + dy / d * 1.75 end
    end
    local t = 30000 + tick
    local o = { tick = t, time = t / 4, guid = ME, map = 546, x = me.x, y = me.y, z = me.z, facing = 0, health = 7000, max_health = 7000, power = 300, max_power = 1000, power_type = 1,
                base_mana = 300, level = 65, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = tick <= till, moving = to ~= nil, move_remaining = to and 20 or 0, dead = false, ghost = false }
    memory.now = o.time
    if later and tick == ticks - 6 then later(t) end
    for i = 1, till > 0 and 4 or 0 do
      local on = i == 1 and tick <= till
      local x, y = me.x + 10 + 4 * i, -470
      o.units[i] = { guid = string.format("f130004ff10000%02x", 0x80 + i), entry = FISH, name = "Underbog Frenzy", hostile = true, attackable = true, dead = false, is_player = false,
                     health = 19000, max_health = 19422, level = 65, x = x, y = y, z = 47, distance = math.sqrt((x - me.x) ^ 2 + (y - me.y) ^ 2 + 64),
                     unit_flags = on and 0x80000 or 0, target = on and ME or nil, moving = false, facing = 0 }
    end
    for i, n in ipairs({ "Tibmir", "Tibtok", "Tibsyn", "Tibbel" }) do
      o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3, x = me.x - 2, y = me.y, z = me.z, health = 4000, max_health = 4000,
                     power = 3000, max_power = 3000, power_type = 0, level = 65, dead = false }
      on_message(n, string.format("hi 546 %s 0 0 0 1 0 0 - 0", i == 1 and "healer" or "dps"))
    end
    decide(o)
  end
end

sea, wet_us = true, false
run(60, 6)
expect(has("fight 3") and has("over seconds"), "the fight with the fish begins and ends", all())
expect(has("Underbog Frenzy let go of us"), "alive, in no fight, in the water: it let go", all())
expect(memory.settle == nil and not has("back"), "nobody to rest from: no falling back", all())
run(400, 6)
expect(not has("plan=far") and not has("size=1 of 4") and memory.pulling == nil and memory.phase ~= "pull", "none of its kind pulled from the walkway", all() .. " phase " .. tostring(memory.phase))
wet_us = true
run(60, 6)
expect(not has("let go of us"), "in the water ourselves: they are foes like others", all())
sea, wet_us = false, false
run(60, 6)
expect(not has("let go of us"), "one that let go on dry land says nothing of its kind", all())
sea = true
run(60, 6, function() memory.run.let_go = "old" end)
expect(has("Underbog Frenzy let go of us"), "another shape in memory: begun afresh", all())

-- Six ticks before the end: 119 ticks no nearer, last counted `ago` ticks before.
local function counted(ago)
  return function(t) memory.nearing = { stop = 4, still = 119, best_gap = 5, best_left = 5, last = t - ago, trail = { { x = me.x, y = me.y, z = me.z } } } end
end
run(30, 0, nil, counted(400))
expect(not has("no jump at"), "a count from before a fight is no reason to give up the leap", all())
run(30, 0, nil, counted(1))
expect(has("no jump at the leap through the crack"), "one that ran on without a break is", all())
if bad > 0 then error("failed: " .. bad) end
