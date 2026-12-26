-- combat.gear_up looks through the bags when something changed, not every tick:
-- and what is looted in a fight, comes with a level, was refused or is described
-- later is still put on. wb.items as the client gives it: a new list each time,
-- the same item tables while nothing held has changed, all new ones when it has.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local held, tables, facts, worn, looks = {}, nil, {}, nil, 0
local function change(list) held, tables = list, nil end
wb = setmetatable({
  items = function()
    if not tables then
      tables = {}
      for i, one in ipairs(held) do tables[i] = {} for k, v in pairs(one) do tables[i][k] = v end end
    end
    local out = {}
    for i, one in ipairs(tables) do out[i] = one end
    return out
  end,
  item = function(e) return facts[e] end,
  equip = function(guid) worn = guid end,
}, { __index = function() return function() end end })
memory = {}
local combat = include("combat")
local judge = combat.upgrade
combat.upgrade = function(...) looks = looks + 1 return judge(...) end
local function piece(guid, entry, over)
  facts[entry] = facts[entry] or { entry = entry, class = 4, subclass = 1, inventory_type = 5, required_level = 1, item_level = entry, armor = entry, quality = 2, sell_price = 1, classes = 2047, stats = {} }
  local i = { guid = guid, entry = entry, bag = 255, slot = 23, worn = false, quality = 2, inventory_type = 5, count = 1, required_level = 1, item_level = entry, durability = 10, max_durability = 10 }
  for k, v in pairs(over or {}) do i[k] = v end
  return i
end
local tick = 1000
local function step(n, over)
  worn, looks = nil, 0
  for _ = 1, n do
    tick = tick + 1
    local o = { tick = tick, class = 8, level = 20, in_combat = false, dead = false, ghost = false, presses = {}, auras = {}, party = {}, units = {} }
    for k, v in pairs(over or {}) do o[k] = v end
    o.items = wb.items()
    combat.gear_up(o)
    if worn then return worn end
  end
end
local on, poor = piece("on", 30, { worn = true, slot = 4 }), piece("poor", 10)
change({ on, poor })
expect(step(400) == nil and looks <= 11, "a hundred seconds with nothing new: ten looks, not four hundred", looks)
change({ on, poor, piece("won", 60, { slot = 24 }) })
expect(step(40, { in_combat = true }) == nil, "a better one looted in a fight: not put on in the fight")
expect(step(1) == "won", "and at once when it is over", worn)
expect(step(50) == nil, "refused: not asked again at once", worn)
expect(step(240) == "won", "but after a minute or so", worn)
change({ piece("won", 60, { worn = true, slot = 4 }), piece("on", 30) })
step(50)
expect(step(300) == nil, "it is on: nothing more to do", worn)
-- Described later: the same tables, the facts come after the look.
local later = piece("later", 90, { slot = 25 })
local known = facts[90]
facts[90] = nil
change({ piece("won", 60, { worn = true, slot = 4 }), later })
local before = step(30)
facts[90] = known
expect(before == "later" or step(45) == "later", "described by the server later: put on within ten seconds", worn)
-- Two things at once: one a call, the second straight after.
memory = {}
change({ piece("a", 50), piece("b", 50, { slot = 24, inventory_type = 8 }) })
facts[50] = nil
piece("x", 50)
expect(step(1) == "a" and step(1) == "b", "two empty places: one piece a tick, no wait between", worn)
if bad > 0 then error(bad .. " wrong") end
