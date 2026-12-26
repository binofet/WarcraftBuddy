-- A healing priest at the creature whose death ends the match (memory.decider):
-- it casts with the mana it can spare, where it saves it at any other creature.
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local NAMES = { "Smite", "Mind Blast", "Shadow Word: Pain", "Flash Heal", "Renew", "Inner Fire", "Power Word: Fortitude" }
local HEAL = { [4] = 900, [5] = 500 }
local log
wb = setmetatable({ spell_count = function() return #NAMES end,
  spellbook = function() local t = {} for i, n in ipairs(NAMES) do t[i] = { id = i, name = n, level = 1 } end return t end,
  spell = function(i) return NAMES[i] and { name = NAMES[i], cost = 0, cost_percent = 5, power_type = 0, cast_time = 0, cooldown = 0, range_min = 0, range = 30, range_friend = 40, radius = 0,
    points = { HEAL[i] or 50, 0, 0 }, auras = { 0, 0, 0 }, effects = { HEAL[i] and 10 or 2, 0, 0 }, targets = { 0, 0, 0 } } end,
  cooldown = function() return 0 end, mounted = function() return false end, channeling = function() return nil end, sight = function() return true end,
  auras = function(g) return g == "me" and { { spell = 6, mine = true }, { spell = 7, mine = true } } or {} end,
  cast = function(i, g) log[#log + 1] = NAMES[i] .. " " .. tostring(g) return #log end, log = function() end }, { __index = function() return function() end end })
local bad = 0
local function T(title, s, want)
  inc, memory, log = { bars = false }, { decider = s.decider }, {}
  local foe = { guid = "general", hostile = true, is_player = false, health = 90000, max_health = 100000, distance = 20, x = 20, y = 0, z = 0, bearing = 0, target = "p1", entry = 7, level = 61 }
  local units = { foe }
  for i = 1, 3 do units[#units + 1] = { guid = "p" .. i, hostile = false, is_player = true, in_party = true, health = (i == 1 and s.hurt or 1) * 5000, max_health = 5000, distance = 10, x = 10, y = 0, z = 0, bearing = 0, entry = 0, level = 60, power_type = 1, class = 1 } end
  include("class").fight({ guid = "me", class = 5, tick = 1000, time = 250, level = 60, map = 30, health = 4000, max_health = 4000, power = s.mana * 4000, max_power = 4000, power_type = 0,
    base_mana = 1000, x = 0, y = 0, z = 0, facing = 0, moving = false, in_combat = true, move_remaining = 0, units = units, auras = {}, items = {}, presses = {}, free_slots = 5, party = {} }, foe)
  local got = table.concat(log, ", ")
  local ok = want(got)
  if not ok then bad = bad + 1 end
  print((ok and "ok   " or "WRONG") .. " " .. title .. " -> " .. got)
end
local harm = function(g) return g:find("general", 1, true) ~= nil end
local none = function(g) return g == "" end
T("any other creature at half mana: saved", { mana = 0.5 }, none)
T("the decider at half mana: cast", { mana = 0.5, decider = "general" }, harm)
T("a decider set, but this is not it: saved", { mana = 0.5, decider = "another" }, none)
T("the decider, one of ours at half health: the heal", { mana = 0.5, decider = "general", hurt = 0.5 }, function(g) return g ~= "" and not harm(g) end)
if bad > 0 then error("failed: " .. bad) end
