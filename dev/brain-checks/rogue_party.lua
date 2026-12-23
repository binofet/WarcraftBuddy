-- A rogue in a group does not creep or sprint off to open alone on a creature
-- nobody is fighting yet (dgh Wailing Caverns, 23 Dec: Ragbol in stealth 90
-- yards from his leader, on a Deviate Shambler). Alone, on a player, or on a
-- creature already in a fight, it still opens from stealth.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local SPELLS = { ["Stealth"] = { 0, 0, 3, 0, 10 }, ["Sprint"] = { 0, 0, 3, 0, 300 }, ["Sinister Strike"] = { 5, 0, 3, 40 },
                 ["Ambush"] = { 5, 0, 3, 60 } }

-- how: player (enemy is a player), busy (enemy already fighting), party (list of party entries)
local function scene(how)
  inc, memory = { bars = false }, {}
  local names, book, pressed = {}, {}, {}
  local id = 100
  for name in pairs(SPELLS) do id = id + 1; names[id] = name; book[#book + 1] = { id = id, name = name, level = 10 } end
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) local f = names[i] and SPELLS[names[i]]
      return f and { name = names[i], cost = f[4] or 0, cost_percent = 0, power_type = f[3] or 0, cooldown = f[5] or 0, cast_time = 0, range = f[1], range_friend = f[1],
                     range_min = f[2] or 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end, combo_points = function() return 0 end,
    pet = function() return nil end, item = function() return nil end,
    cast = function(i) pressed[#pressed + 1] = names[i] return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local e = { guid = "foe", hostile = true, dead = false, health = 1000, max_health = 1000, x = 30, y = 0, z = 0, distance = 30, bearing = 0,
              moving = false, targeting_me = false, is_player = how.player or false, class = how.player and 1 or nil, entry = 1234, level = 25,
              unit_flags = how.busy and 0x80000 or 0 }
  local o = { guid = "me", class = 4, tick = 100, time = 25, level = 25, health = 1000, max_health = 1000, power = 100, max_power = 100, moving = false,
              power_type = 3, base_mana = 0, x = 0, y = 0, z = 0, in_combat = false, units = { e }, items = {}, auras = {}, presses = {},
              party = how.party or {} }
  class.fight(o, e)
  local n = {}
  for _, name in ipairs(pressed) do n[name] = (n[name] or 0) + 1 end
  return n
end

local MATE = { { name = "Ragdan", guid = "tank", in_view = true, online = true, dead = false, distance = 40 } }
local GONE = { { name = "Ragdan", guid = "tank", in_view = false, online = true, dead = false, distance = 200 } }

local n = scene{ party = MATE }
expect(not n["Stealth"] and not n["Sprint"], "grouped, a fresh creature 30 yd off: no Stealth, no Sprint", (n["Stealth"] or 0) .. "/" .. (n["Sprint"] or 0))
n = scene{ party = MATE, busy = true }
expect(n["Stealth"] == 1, "grouped, a creature already fighting: opens from stealth", n["Stealth"])
n = scene{}
expect(n["Stealth"] == 1, "alone, a fresh creature: opens from stealth", n["Stealth"])
n = scene{ party = MATE, player = true }
expect(n["Stealth"] == 1, "grouped, a fresh enemy player: opens from stealth", n["Stealth"])
n = scene{ party = GONE }
expect(n["Stealth"] == 1, "the group out of sight: as alone, opens from stealth", n["Stealth"])

if bad > 0 then error(bad .. " wrong") end
