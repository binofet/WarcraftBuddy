-- Undressed on purpose over enemy ground, nothing of ours dresses us again
-- (camp.lua M.dress; Bexhil on the way to Ragefire, 2026-12-26 20:18-20:20:
-- seven of ten pieces back on among the guards, a tenth lost at each death).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local put
local gear = { { guid = "C", entry = 1, worn = false, slot = 25, bag = 255, inventory_type = 5, required_level = 1 } }
wb = setmetatable({ name = "Ann", log = function() end, items = function() return gear end,
  item = function() return { item_level = 20, armor = 50, class = 4, dps = 0 } end,
  equip = function(g) put = g return true end }, { __index = function() return function() end end })
memory = {}
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua")
    inc[n] = f and f() or {}
  end
  return inc[n]
end
local camp = include("camp")
local function dressed(ground)
  put, memory = nil, { enemy_ground = ground }
  camp.dress({ tick = 8, time = 2, level = 29, class = 3, in_combat = false, items = gear, units = {}, party = {} })
  return put
end
expect(dressed(nil) == "C", "no such way: an empty place is filled", put)
expect(dressed({ stage = "dressed" }) == "C", "still before the place to undress: as ever", put)
expect(dressed({ stage = "bare" }) == nil, "undressed on purpose: left off", put)
expect(dressed({ stage = "last" }) == nil, "dressing by its own list: not by this one", put)
expect(dressed("x") == "C", "another shape in memory: as ever", put)
if bad > 0 then error("failed: " .. bad) end
