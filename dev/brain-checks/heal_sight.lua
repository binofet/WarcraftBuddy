-- The healer whose heal failed for line of sight walks up to the tank and
-- keeps walking for four seconds before it heals again; said once. (Degmir in
-- the Stockade, 2026-12-23 10:43: four heals into a cell wall, the tank dead.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, approached, pressed = {}, nil, 0, 0
local none = function() end
wb = setmetatable({
  name = "Degmir",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  spellbook = function() return { { id = 2054, name = "Heal", level = 16 }, { id = 2053, name = "Lesser Heal", level = 10 } } end,
  spell_count = function() return 2 end,
  spell = function(id) return { name = id == 2054 and "Heal" or "Lesser Heal", cost = 50, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 2500,
                                range = 40, range_min = 0, range_friend = 40, effects = { 10, 0, 0 }, points = { 300, 0, 0 }, auras = { 0, 0, 0 }, targets = { 21, 0, 0 } } end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  approach = function() approached = approached + 1 return true end,
  move_to = function() return true end,
  cast = function() pressed = pressed + 1 return true end, press = function() pressed = pressed + 1 return true end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside = "used", true
local LEAD, FOE = "000000000000015B", "F130000600000031"
local steps = {}
for tick = 1, 40 do
  local t = tick + 5000
  local o = { tick = t, time = t / 4, guid = "000000000000015C", map = 36, x = 0, y = 0, z = 0, facing = 0,
              health = 800, max_health = 800, power = 1500, max_power = 1600, power_type = 0, base_mana = 400, level = 25, class = 5,
              money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
              in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  -- Tick 20: a heal on the tank failed, line of sight; it ages from there.
  if tick >= 20 then o.presses[1] = { spell = 2054, stage = "failed", reason = 47, age = (tick - 20) / 4, target = LEAD } end
  o.units[1] = { guid = FOE, entry = 1707, name = "Defias Inmate", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400,
                 x = 15, y = 0, z = 0, distance = 15, unit_flags = 0, target = LEAD }
  o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 14, y = 0, z = 0, distance = 14,
                 health = 400, max_health = 900 }
  o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 14, x = 14, y = 0, z = 0,
                 health = 400, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
  memory.now = o.time
  on_message("Degdan", string.format("st fight 36 14.0 0.0 0.0 %s 14.0 0.0 0.0 none 0 0", FOE))
  local a = approached
  decide(o)
  if tick >= 20 then steps[#steps + 1] = approached > a and "a" or "." end
end
local walk = table.concat(steps)
expect(string.sub(walk, 1, 16) == string.rep("a", 16), "after the failed heal, four seconds of walking up, nothing else", walk)
local n = 0
for _, t in ipairs(said) do if string.find(t, "out of sight of the tank", 1, true) then n = n + 1 end end
expect(n == 1, "said once", n)
if bad > 0 then error("failed: " .. bad) end
