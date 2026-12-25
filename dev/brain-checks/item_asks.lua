-- The gear rules ask the client what an item is once per entry, not for every
-- piece on every tick, and take the held list another file left on the
-- observation (Thrall's profile, 24 Dec: wb.item 40 to 155 calls a tick).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local asked, listed, whole = 0, 0, true
local function bags()
  local out = {}
  for i = 1, 30 do out[i] = { guid = "i" .. i, entry = 700 + i, count = 1, worn = i <= 10, bag = i <= 10 and 255 or 0, slot = i <= 10 and i - 1 or 30 + i, quality = 1, inventory_type = (i - 1) % 10 + 1 } end
  return out
end
wb = setmetatable({
  item = function(e) asked = asked + 1 return { class = 4, subclass = 1, inventory_type = (e - 701) % 10 + 1, item_level = 10, quality = 1, stats = {}, sell_price = whole and 5 or nil } end,
  items = function() listed = listed + 1 return bags() end, equip = function() return true end, log = function() end,
}, { __index = function() return function() end end })
memory = {}
local combat = include("combat")
local function tick(t, held)
  local o = { tick = t, class = 8, level = 20, items = bags(), in_combat = false, held = held }
  combat.gear_up(o)
  return o
end
whole = false
for t = 1, 5 do tick(t) end
local before = asked
expect(before > 0, "facts not yet whole (no sell_price): asked again each tick", before)
whole = true
tick(6)
asked = 0
for t = 7, 106 do tick(t) end
expect(asked == 0, "facts whole: a hundred ticks more ask the client nothing", asked)
local o = tick(107)
expect(type(o.held) == "table" and #o.held == 30, "the held list is left on the observation", o.held and #o.held)
listed = 0
tick(108, bags())
expect(listed == 0, "a list another file left there is taken, not asked for again", listed)
if bad > 0 then error(bad .. " wrong") end
