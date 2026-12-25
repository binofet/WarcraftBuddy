-- water.lua, M.spill: a mage whose bags are full of its own conjured water throws away what is over 300, until
-- there is room (Mira, 25 Dec: 640 of it, two slots free, gathering nothing). Never below 300, never with room,
-- never in a fight, never another class. Against a stand-in.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local bag, gone, tick = {}, {}, 0
wb = setmetatable({
  items = function() return bag end,
  item = function(e) return { class = 0, subclass = 5, use_spell = 430, required_level = e == 8079 and 55 or 1 } end,
  spell = function() return { name = "Drink", auras = { 0, 85, 0 } } end,
  trade = function() return nil end, log = none,
  destroy = function(g) for i, it in ipairs(bag) do if it.guid == g then gone[#gone + 1] = it.entry table.remove(bag, i) break end end return true end,
}, { __index = function() return none end })
memory = {}
local water = include("water")
local function fill(stacks, low, other)
  bag, gone = {}, {}
  for i = 1, stacks do bag[i] = { guid = "w" .. i, entry = i <= low and 5350 or 8079, count = 20 } end
  for i = 1, other do bag[#bag + 1] = { guid = "o" .. i, entry = 8766, count = 20 } end
end
local SLOTS = 40
local function run(n, class, fight)
  for _ = 1, n do
    tick = tick + 1
    water.spill({ tick = tick, class = class or 8, level = 60, map = 0, free_slots = SLOTS - #bag, in_combat = fight or false, party = {}, units = {}, presses = {} })
  end
end
fill(32, 2, 6) run(200)
expect(#gone == 10 and #bag == 28, "full: thrown away until twelve slots are free", #gone .. " " .. #bag)
expect(gone[1] == 5350 and gone[2] == 5350 and gone[3] == 8079, "the lowest rank first", table.concat(gone, " "))
fill(16, 0, 22) run(200)
expect(#gone == 1, "never below 300", #gone)
fill(32, 0, 2) run(200)
expect(#gone == 0, "with room: none", #gone)
fill(32, 0, 6) run(200, 8, true)
expect(#gone == 0, "in a fight: none", #gone)
fill(32, 0, 6) run(200, 5)
expect(#gone == 0, "a priest: none", #gone)
if bad > 0 then error(bad .. " wrong") end
