-- What is held and what an item is, asked of the client once (Thrall's
-- profile, 24 Dec: a quiet character's cost was wb.items four times a tick
-- at 100 us and wb.item 155 times a tick). The list is left on the
-- observation as obs.held, for every file to take; errands.lua remembers an
-- entry's facts once the server has described it in full.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local lists, asks, full = 0, {}, true
local function bags()
  local out = {}
  for i = 1, 40 do out[i] = { entry = 700 + i, count = 1, guid = "i" .. i, worn = false, bag = 0, slot = i, quality = 1, sell_price = 5 } end
  return out
end
wb = setmetatable({ log = function() end, name = "Mangor",
  items = function() lists = lists + 1 return bags() end,
  item = function(e)
    asks[e] = (asks[e] or 0) + 1
    return { name = "Thing " .. e, class = 15, subclass = 0, quality = 1, sell_price = full and 5 or nil, item_level = 10, required_level = 1, inventory_type = 0 }
  end,
  services = function() return {} end },
  { __index = function() return function() end end })
local errands = include("errands")
local water = include("water")
local travel = include("travel")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function look(o) for _, it in ipairs(o.items) do errands.junk(o, it, {}) end end
local function obs(tick)
  return { guid = "0000000000000001", map = 0, x = 0, y = 0, z = 0, tick = tick, time = 90000 + tick / 4, level = 17, class = 7, race = 3, money = 5000,
           objects = {}, items = bags(), units = {}, quests = {}, party = {}, auras = {}, errands = {}, presses = {}, free_slots = 10,
           health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0, in_combat = false, moving = false }
end
-- One tick through three files: the list asked once, and left on the observation.
local o = obs(1000)
errands.needs(o, {})
water.stock(o)
look(o)
expect(lists == 1, "errands and water in one tick: wb.items asked once", lists)
expect(type(o.held) == "table" and #o.held == 40, "the list left on the observation for the others", o.held and #o.held)
-- Another file's list, already there, is taken as it is.
lists = 0
o = obs(1004)
o.held = bags()
errands.needs(o, {})
water.stock(o)
expect(lists == 0, "a list already on the observation: wb.items not asked", lists)
-- Facts: forty things held, looked at over a hundred ticks more.
for t = 1, 100 do
  o = obs(2000 + t * 4)
  errands.needs(o, {})
  look(o)
end
local most = 0
for _, n in pairs(asks) do most = math.max(most, n) end
-- (Twice in all: water.lua keeps its own note of which entries are drinks.)
expect(most >= 1 and most <= 2, "a hundred and one looks at forty things: each entry's facts asked once by errands, once by water", most)
-- Facts not yet whole (no sell_price): asked again until they are.
full, asks = false, {}
local held = bags
bags = function() local out = held() out[1].entry = 999 return out end
for t = 1, 3 do o = obs(3000 + t * 4) look(o) end
expect((asks[999] or 0) >= 3, "an entry the server has not described in full: asked again each look", asks[999])
full = true
for t = 4, 9 do o = obs(3000 + t * 4) look(o) end
expect(asks[999] <= 4 + 3, "described in full: asked no more", asks[999])
if bad > 0 then error(bad .. " wrong") end
