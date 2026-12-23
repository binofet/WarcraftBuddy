-- A melee member does not follow its enemy more than 25 yards from the tank;
-- it goes back to him, and says so. Near the tank it fights as before.
-- (Degbel in the Stockade, 2026-12-23 11:08: 30 yards ahead after a running
-- Prisoner, three more joined, and the tank died running after them.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, toward = {}, nil, {}
local none = function() end
local LEAD, FOE = "000000000000015B", "F130000600000041"
local function scene(foe_x)
  said, kept, toward = {}, nil, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = "Degbel",
    log = function(t) said[#said + 1] = t end,
    keep = function(t) kept = t return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
    approach = function(g) toward[#toward + 1] = g return true end, move_to = function() return true end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
  for tick = 1, 30 do
    local t = tick + 6000
    local o = { tick = t, time = t / 4, guid = "0000000000000162", map = 36, x = foe_x - 2, y = 0, z = 0, facing = 0,
                health = 900, max_health = 900, power = 60, max_power = 100, power_type = 3, level = 25, class = 4,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = { guid = FOE, entry = 1707, name = "Defias Prisoner", hostile = true, dead = false, is_player = false, health = 1000, max_health = 1400,
                   x = foe_x, y = 0, z = 0, distance = 2, unit_flags = 0, target = o.guid, targeting_me = true, moving = true }
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 0, y = 0, z = 0, distance = foe_x - 2,
                   health = 900, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = foe_x - 2, x = 0, y = 0, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 36 0.0 0.0 0.0 %s 0.0 0.0 0.0 none 0 0", FOE))
    decide(o)
  end
end
local function said_has(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return t end end end
scene(32)
expect(said_has("not following Defias Prisoner") and toward[1] == LEAD, "32 yards from the tank: back to him, said",
       table.concat(said, " | ") .. " | toward " .. tostring(toward[1]))
scene(10)
expect(not said_has("not following"), "10 yards from the tank: fights it", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
