-- The healer four yards from the tank and refused for line of sight goes to the tank's own place and
-- heals from there (the Library before Loksey, 2026-12-27 03:50:51 to 03:51:20: half a minute of
-- refused heals 3.9 yards off, the tank dead, the healer at full mana).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local blocked, to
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
  move_to = function(x, y) if blocked then return false end to = { x = x, y = y } return true end,
  cast = function() pressed = pressed + 1 return true end, press = function() pressed = pressed + 1 return true end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside = "used", true
local LEAD, FOE = "000000000000015B", "F130000600000031"

-- Refused as long as we stand more than a yard from him. Our body walks 1.75 yards a tick.
local function run(shut)
  blocked, to, said, pressed = shut, nil, {}, 0
  memory.sight_until, memory.sight_at = nil, nil
  local x, refused, healed, first = 10, -1, 0, nil
  for tick = 1, 60 do
    local t = tick + (shut and 7000 or 5000)
    if to then local d = to.x - x x = math.abs(d) <= 1.75 and to.x or x + (d > 0 and 1.75 or -1.75) if x == to.x then to = nil end end
    local o = { tick = t, time = t / 4, guid = "000000000000015C", map = 189, x = x, y = 0, z = 0, facing = 0,
                health = 800, max_health = 800, power = 1500, max_power = 1600, power_type = 0, base_mana = 400, level = 25, class = 5,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = to ~= nil, move_remaining = 0, dead = false, ghost = false }
    if refused >= 0 then o.presses[1] = { spell = 2054, stage = "failed", reason = 47, age = (tick - refused) / 4 } end
    o.units[1] = { guid = FOE, entry = 1707, name = "Defias Inmate", hostile = true, dead = false, is_player = false, health = 1400, max_health = 1400,
                   x = 15, y = 0, z = 0, distance = 15 - x, unit_flags = 0, target = LEAD }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 14, y = 0, z = 0, distance = 14 - x,
                   health = 400, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 14 - x, x = 14, y = 0, z = 0,
                   health = 400, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 189 14.0 0.0 0.0 %s 14.0 0.0 0.0 none 0 0", FOE))
    local p = pressed
    decide(o)
    if pressed > p then if 14 - x > 1 then refused = tick else healed, first, refused = healed + 1, first or tick, -1 end end
  end
  return healed, first, x
end
local healed, first, x = run(false)
expect(healed > 0 and first <= 12 and 14 - x <= 1, "to his own place, and the heal lands within three seconds", healed .. " first " .. tostring(first) .. " at " .. x)
local p
healed, first, x = run(true)
p = pressed
expect(healed == 0 and x == 10 and p > 1, "no step to be had: the heals are tried on, as before", p .. " at " .. x)
if bad > 0 then error("failed: " .. bad) end
