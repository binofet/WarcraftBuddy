-- The dungeon's door far off, the planner's way ending over it: walked (the
-- Deadmines' chance five, 2026-12-25 18:39:18).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
    if not f then error("include: cannot read " .. n) end
    inc[n] = f() or true
  end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local function scene(ends, level)
  for k in pairs(inc) do inc[k] = nil end
  local said, went, store = {}, {}, {}
  wb = setmetatable({ name = "Tanko", log = function(t) said[#said + 1] = t end, kept = function() return store end, keep = function(k) store = k end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end, move_to = function(x, y) went[#went + 1] = { x, y } return true end,
    ground_levels = function() return 5, level or 12 end,
    path = function() return { length = 3750, partial = true, points = { { -9759, -1550, 46 }, { -10650, 1165, 34 }, ends } } end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("party Tanko Healo Mago Lokko Roga dm")
  memory.shop = false
  for t = 1, 40 do
    local o = { tick = 4000 + t, time = 1000 + t / 4, guid = "0000000000000300", map = 0, x = -9759.6, y = -1550, z = 46.6, facing = 0, health = 900, max_health = 900,
      power = 0, max_power = 1000, power_type = 1, base_mana = 0, level = 20, class = 1, money = 100, free_slots = 20, items = {}, units = {}, party = {}, quests = {},
      errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.shop, memory.trained_at = false, 20
    decide(o)
  end
  local there = false
  for _, p in ipairs(went) do there = there or math.abs(p[1] + 11208) < 5 end
  return there, table.concat(said, " | ")
end
local there, t = scene({ -11208, 1688, 46.2 })
expect(there and not string.find(t, "no way on foot", 1, true), "the way ends over the door: walked", t)
there, t = scene({ -10650, 1165, 34 })
expect(not there and string.find(t, "no way on foot", 1, true), "it ends 760 yards short: asked for, as before", t)
there, t = scene({ -11208, 1688, 46.2 }, 51)
expect(not there and string.find(t, "far above our", 1, true), "over the door, by ground far above us: not walked", t)
there, t = scene({})
expect(not there, "a way without points we can read: as before", t)
if bad > 0 then error("failed: " .. bad) end
