-- Waiting for a pull, the ranged and the healer stand on the near side of the
-- anchor, away from what is not yet fighting us; the melee keep their old spot.
-- (dga in the Stockade, 09:28 and 10:15: Kam Deepfury's room came in on the
-- mage, standing toward it at the mouth of his block. Two wipes.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local moves, kept = {}, nil
local none = function() end
local function waiting(name, class, guid)
  moves, kept = {}, nil
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({
    name = name,
    move_to = function(x, y, z) moves[#moves + 1] = { x = x, y = y, z = z } return true end,
    approach = function() return true end,
    keep = function(t) kept = t return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    path = function(x, y, z) return { length = math.sqrt(x * x + y * y), partial = false, points = {} } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
  local LEAD, PULLED = "0000000000000401", "F130000600000021"
  for tick = 1, 30 do
    local t = tick + 3000
    local o = { tick = t, time = t / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
                health = 700, max_health = 700, power = 600, max_power = 800, power_type = 0, base_mana = 400, level = 25, class = class,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    -- The tank is off pulling one 25 yards west; Kam's room stands 20 yards east of the anchor.
    o.units[1] = { guid = "F130000600000020", entry = 1666, name = "Kam Deepfury", hostile = true, dead = false, is_player = false,
                   health = 1500, max_health = 1500, x = 20, y = 0, z = 0, distance = 20, moving = false, unit_flags = 0 }
    o.units[2] = { guid = PULLED, entry = 1707, name = "Defias Captive", hostile = true, dead = false, is_player = false,
                   health = 1400, max_health = 1400, x = -25, y = 2, z = 0, distance = 25, moving = false, unit_flags = 0, target = LEAD }
    o.units[3] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = -24, y = 0, z = 0, distance = 24,
                   health = 900, max_health = 900 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 3, in_view = true, online = true, distance = 24, x = -24, y = 0, z = 0,
                   health = 900, max_health = 900, power = 300, max_power = 1000, power_type = 1, level = 25, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st pull 34 -24.0 0.0 0.0 %s 0.0 0.0 0.0 none 0 0", PULLED))
    decide(o)
  end
  return moves[#moves]
end
local to = waiting("Degzan", 8, "0000000000000403")
expect(to and to.x < -4.5 and math.abs(to.y) <= 3.5, "the mage waits on the near side, six yards from the anchor away from Kam",
       to and string.format("%.1f %.1f", to.x, to.y) or "no move")
to = waiting("Degmir", 5, "0000000000000402")
expect(to and to.x < -4.5, "the healer too", to and string.format("%.1f %.1f", to.x, to.y) or "no move")
to = waiting("Degbel", 4, "0000000000000405")
expect(to == nil or math.sqrt(to.x ^ 2 + to.y ^ 2) <= 4.1, "the rogue keeps its old spot within four yards of the anchor",
       to and string.format("%.1f %.1f", to.x, to.y) or "no move")

if bad > 0 then error("failed: " .. bad) end
