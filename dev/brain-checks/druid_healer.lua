-- A druid named as the healer is waited for like a priest: at 60% mana the
-- leader rests, at 75% it walks on; beside a boss it waits for 90%.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local function scene(mana, boss)
  local moves, pulled = 0, false
  wb = setmetatable({ name = "Gardan", move_to = function() moves = moves + 1 return true end, approach = function() pulled = true return true end }, { __index = function() return none end })
  for _, n in ipairs({ "spellbook", "services", "sellers", "spawns", "uses", "auras", "skills", "items" }) do wb[n] = function() return {} end end
  for _, n in ipairs({ "spell_count", "combo_points", "cooldown", "talent_points" }) do wb[n] = function() return 0 end end
  memory = { shop = false, inside = true, woke = "used", phase = "ready", since = 1, stop = 1, run = { n = 1, at = 1, down = {}, pulls = 1 }, heard = {} }
  for k in pairs(inc) do inc[k] = nil end
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  local strat = include("instances").instances.strat
  local party = {}
  for i, n in ipairs({ "Garmir", "Gartok", "Garsyn", "Garbel" }) do
    party[i] = { name = n, guid = "000000000000068" .. i, online = true, in_view = true, dead = false, health = 900, max_health = 900, distance = 5, x = 3400, y = -3380, z = 143,
      power = i == 1 and mana or 1000, max_power = 1000, power_type = 0 }
  end
  local units = {}
  if boss then units[1] = { guid = "f130000000000001", entry = strat.stops[1].boss, name = "boss", hostile = true, dead = false, health = 9000, max_health = 9000, distance = 60, bearing = 0,
    x = 3460, y = -3380, z = 143, unit_flags = 0, power_type = 1, power = 0, max_power = 0, level = 57, class = 0, moving = false } end
  for tick = 2, 40 do
    memory.now = tick / 4
    for i, n in ipairs({ "garmir", "gartok", "garsyn", "garbel" }) do
      memory.heard[n] = { time = tick / 4, map = 329, role = i == 1 and "healer" or "damage", close = true, x = 3400, y = -3380, z = 143 }
    end
    decide({ tick = tick, time = tick / 4, guid = "000000000000068a", map = 329, x = 3400, y = -3380, z = 143, facing = 0, class = 1, level = 60, health = 900, max_health = 900, power = 0, max_power = 100,
      power_type = 1, base_mana = 0, money = 0, free_slots = 9, items = {}, units = units, party = party, objects = {}, errands = {}, presses = {}, auras = {}, bar = {},
      in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  return moves
end
expect(scene(600) == 0, "at 60% mana the druid healer is waited for", scene(600))
expect(scene(750) > 0, "at 75% the leader walks on", scene(750))
expect(scene(850, true) == 0, "beside a boss 85% is too little", scene(850, true))
expect(scene(950, true) > 0, "and 95% is enough", scene(950, true))
if bad > 0 then error("failed: " .. bad) end
