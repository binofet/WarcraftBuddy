-- quest.lua reads what we hold through wb.items(), not obs.items, which stops
-- at 64: a quest item 65th in the bags is still kept from the vendor.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = { quest = {} }
local held = {}
for i = 1, 64 do held[i] = { entry = 1000 + i, count = 1, bag = 0, slot = i } end
local all = {}
for i, it in ipairs(held) do all[i] = it end
all[65] = { entry = 5555, count = 1, bag = 1, slot = 1 }
wb = setmetatable({ name = "Gromtok", log = function() end,
  items = function() return all end,
  item = function(e) return e == 5555 and { class = 12 } or { class = 0 } end },
  { __index = function() return function() end end })
local quest = include("quest")
local obs = { tick = 1, map = 1, x = 0, y = 0, z = 0, level = 20, quests = {}, units = {}, objects = {}, items = held }
local keep = quest.keep(obs)
expect(keep and keep[5555], "a quest item 65th in the bags: kept", keep and keep[5555])
-- No wb.items (an old build): obs.items as before.
inc, memory = {}, { quest = {} }
held[64] = { entry = 5555, count = 1, bag = 0, slot = 64 }
wb.items = nil
quest = include("quest")
keep = quest.keep(obs)
expect(keep and keep[5555], "no wb.items: obs.items read as before", keep and keep[5555])
if bad > 0 then error(bad .. " wrong") end
