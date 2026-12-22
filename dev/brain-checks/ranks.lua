-- A new rank replaces the old one without changing the book's size: the next
-- presses go to the new rank, not to the one the server no longer answers.
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
memory = {}
local rank = 2098
local pressed = {}
local none = function() return true end
wb = setmetatable({
  spell_count = function() return 2 end,
  spellbook = function() return { { id = 1757, name = "Sinister Strike", level = 6 }, { id = rank, name = "Eviscerate", level = rank == 2098 and 1 or 8 } } end,
  spell = function(i) return { name = i == 1757 and "Sinister Strike" or "Eviscerate", cost = 35, cost_percent = 0, power_type = 3, cooldown = 0, cast_time = 0, range = 5, range_min = 0,
                               effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
  combo_points = function() return 5 end, cooldown = function() return 0 end, mounted = function() return false end, pet = function() return nil end,
  auras = function() return {} end,
  cast = function(id) pressed[#pressed + 1] = id return #pressed end }, { __index = function() return none end })
local class = include("class")
local function tick(t)
  local e = { guid = "foe", hostile = true, dead = false, health = 90, max_health = 90, x = 2, y = 0, z = 0, distance = 2, bearing = 0, targeting_me = true }
  class.fight({ guid = "me", class = 4, tick = t, time = t / 4, level = 8, health = 160, max_health = 160, power = 100, max_power = 100, power_type = 3, base_mana = 0,
                x = 0, y = 0, z = 0, in_combat = true, units = { e }, items = {}, auras = {}, presses = {} }, e)
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function evis() for i = #pressed, 1, -1 do if pressed[i] == 2098 or pressed[i] == 6760 then return pressed[i] end end end
for t = 1, 20 do tick(t) end
expect(evis() == 2098, "Eviscerate rank 1 to begin with", evis())
rank = 6760
for t = 21, 160 do tick(t) end
expect(evis() == 6760, "rank 2 within half a minute, with the book the same size", evis())
if bad > 0 then error("failed: " .. bad) end
