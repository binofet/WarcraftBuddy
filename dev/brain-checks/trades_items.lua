-- The skinning knife among more than obs.items' 64 things (Malfurion, 24
-- Dec): trades.lua reads wb.items(), which has no limit, so the knife is seen
-- and skinning wanted; with no wb.items, obs.items as before.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local all
wb = setmetatable({ log = function() end, spell_count = function() return 1 end,
  spellbook = function() return { { name = "Skinning" } } end,
  items = function() return all end, services = function() return {} end, sellers = function() return {} end },
  { __index = function() return function() end end })
local trades = include("trades")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local seen, held = {}, {}
for i = 1, 64 do seen[i] = { entry = 2589, count = 1 } held[i] = seen[i] end
held[65] = { entry = 7005, count = 1 }
local function obs(t) return { tick = t, level = 20, money = 1000, free_slots = 0, items = seen, map = 0, x = 0, y = 0, z = 0 } end
all = held
trades.step(obs(1), 900)
expect(memory.trades.want[393], "the knife 65th in the bags: skinning wanted", memory.trades.want[393])
memory, all = {}, nil
seen[64] = { entry = 7005, count = 1 }
trades.step(obs(1), 900)
expect(memory.trades.want[393], "no wb.items: obs.items read as before", memory.trades.want[393])
if bad > 0 then error(bad .. " wrong", 0) end
