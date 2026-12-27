-- A door that a stop of the row opens with a thing we carry is not opened by
-- hand (Degdan's five, Uldaman, 2026-12-27 06:17:14: the Seal of Khaz'Mul by
-- hand, and Ironaya came out as nobody they could strike; all five dead).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, clicked
local none = function() end
local function walk(key, entry, name)
  said, clicked = {}, {}
  wb = setmetatable({ name = "Degdan", log = function(s) said[#said + 1] = s end, use_object = function(g) clicked[#clicked + 1] = g return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, move_to = function() return true end, approach = function() return true end },
    { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. key)
  memory.woke, memory.inside = "used", true
  local row = include("instances").instances[key]
  local at
  for i, s in ipairs(row.stops) do if s.boss == 7228 then at = i end end
  local x, y, z = -240, 280, -49.4
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 20, kills = 40, down = {} }
  memory.stop, memory.phase, memory.on_map, memory.arrived = at, "walk", row.map, 0
  for tick = 1, 24 do
    local o = { tick = 20000 + tick, time = 5000 + tick / 4, guid = "000000000000015B", map = row.map, x = x, y = y, z = z, facing = 1.57,
                health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, base_mana = 300, level = 40, class = 1, money = 10000,
                free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = false,
                moving = tick ~= 6 and tick ~= 7 and tick ~= 8, move_remaining = 30, dead = false, ghost = false }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = x - 2, y = y, z = z, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 40, dead = false }
    end
    o.objects = { { guid = "F11001E5D4000027", entry = entry, name = name, type = 0, ready = true, x = x, y = y + 3.5, z = z, distance = 3.5 } }
    decide(o)
  end
  return at
end
local at = walk("ulda", 124372, "Seal of Khaz'Mul")
expect(#clicked == 0, "the Seal of Khaz'Mul: not by hand", table.concat(said, " | "))
expect(memory.stop ~= at, "and on past Ironaya, said why", memory.stop)
walk("ulda", 999, "some door")
expect(#clicked > 0, "a door no stop opens: tried by hand, as before", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
