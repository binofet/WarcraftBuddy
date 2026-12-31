-- What a fight planted is stepped off, and not walked over, once the fight is
-- over too. (Hungarfen's mushrooms, the Underbog, 2026-12-26 18:49:00 to
-- 18:49:16: he dead, all five at his body, one bursts six yards off, four dead.)
local bad, inc, said, moves = 0, {}, "", {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local BOSS, SHROOM = "f13000456a00001b", "f1300046460000e7"
-- `at`: where the mushroom stands. `late`: it comes into sight only after the fight.
local function scene(name, class, at, opt)
  opt = opt or {}
  said, moves = "", {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(s) said = said .. s .. "\n" end, kept = function() return nil end, keep = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    spell = function() return nil end, auras = function() return {} end, casts = function() return {} end,
    creature = function(e) return e == 17990 and { type = 10, rank = 0 } or { type = 7, rank = 3 } end,
    move_to = function(x, y) moves[#moves + 1] = { x = x, y = y, late = memory.late } return true end, approach = function() return true end,
    path = function(x, y) return { length = math.sqrt(x * x + y * y), partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  include("exit_reach").OUT = {}   -- the fight is played about 0 0, where the way out of the Underbog lies
  on_input("instance ubog")
  memory.woke, memory.inside, memory.shop = "used", true, false
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 9, down = {} }
  memory.on_map, memory.arrived, memory.stop, memory.anchor = 546, 0, 2, { x = 2, y = 0, z = 0 }
  local names = { "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }
  for tick = 1, opt.back and opt.back + 24 or 44 do
    local n = 8000 + tick
    local over = tick > 20
    memory.late = over
    if opt.back and tick == opt.back then memory.stepped = false end
    local o = { tick = n, time = n / 4, guid = "00000000000008b0", map = 546, x = 0, y = 0, z = 0, facing = 0, health = 5000, max_health = 5000, power = 500, max_power = 1000, base_mana = 2000,
                power_type = 1, level = 65, class = class, money = 100000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, units = {},
                in_combat = not over, moving = false, move_remaining = 0, dead = false, ghost = false }
    if not over then
      o.units[1] = { guid = BOSS, entry = 17770, name = "Hungarfen", hostile = true, dead = false, health = 40000, max_health = 60000, level = 65, x = 2, y = 0, z = 0, distance = 2,
                     target = name == "Ourdan" and o.guid or "0000000000000401", targeting_me = name == "Ourdan", unit_flags = 0x80000, moving = false, facing = 0, reach = 2 }
    end
    if tick > 12 and not (opt.late and not over) and not (opt.back and tick > 22 and tick < opt.back) then
      -- During the fight a little farther from us than after it: he fell beside it.
      local d = over and at or opt.first or 5
      o.units[#o.units + 1] = { guid = SHROOM, entry = 17990, name = "Underbog Mushroom", hostile = true, dead = false, health = 500, max_health = 500, level = 65, x = 0, y = d, z = 0, distance = d,
                                unit_flags = 0x20004, moving = false, facing = 0, reach = 1 }
    end
    memory.now = o.time
    for i, m in ipairs(names) do
      if m ~= name then
        o.party[#o.party + 1] = { name = m, guid = string.format("%016x", 0x400 + i), in_view = true, online = true, distance = 7, x = 7, y = 0, z = 0, health = 4000,
                                  max_health = 4000, power = 3000, max_power = 3000, power_type = 0, level = 65, dead = false }
        on_message(m, string.format("hi 546 %s 0 0 0 1 0 0 - 0", m == "Ourmir" and "healer" or m == "Ourdan" and "tank" or "dps"))
      end
    end
    decide(o)
    if memory.branch == "off what the fight planted" then memory.stepped = true end
    memory.branch = nil
  end
  local far, near = 0, 99
  for _, m in ipairs(moves) do
    if m.late then
      local d = math.sqrt(m.x ^ 2 + (m.y - at) ^ 2)
      far, near = math.max(far, d), math.min(near, d)
    end
  end
  return far, near
end
for _, c in ipairs({ { "Ourdan", 1, "the tank" }, { "Ourtok", 4, "one of the others" }, { "Ourmir", 5, "the healer" } }) do
  local far, near = scene(c[1], c[2], 6)
  expect(far >= 10 and near >= 8, "he is dead, his mushroom six yards off: " .. c[3] .. " steps off", far .. " " .. near .. " " .. said)
end
local far = scene("Ourtok", 4, 6, { late = true })
expect(not memory.stepped, "one that only came into sight after the fight: nothing new", memory.branch)
scene("Ourtok", 4, 25, { first = 5 })
expect(not memory.stepped and type(memory.mines) == "table" and memory.mines[SHROOM], "twenty-five yards off: no step, but no walk over it", memory.branch)
local m = include("mines")
m.at = { x = 0, y = 0, z = 0, time = memory.now, moving = false }
expect(m.over(0, 40) ~= nil and m.over(40, 0) == nil, "a way over it is seen, one beside it is free", "not seen")
-- Weegli's barrel stays by the End Door for good, and the only way out goes past it. (Zul'Farrak, 31 Dec 2026, 14:19:30 to 14:20:45.)
for _, c in ipairs({ { "Ourdan", 1, "the leader" }, { "Ourtok", 4, "one of the others" } }) do
  scene(c[1], c[2], 6, { back = 400 })
  expect(memory.stepped == false, "come back to one that has lain there for a minute and a half: a part of the place, no step off it, " .. c[3], tostring(memory.stepped))
end
scene("Ourtok", 4, 6, { back = 100 })
expect(memory.stepped == true, "come back to one after twenty seconds: still stepped off", tostring(memory.stepped))
if bad > 0 then error("failed: " .. bad) end
