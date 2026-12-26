-- A fishing pole is a weak weapon, and so was junk: Merbel and Barmir sold theirs to the trader they had it from and
-- bought it again, 60 and 68 times (26 Dec). While the pole is in hand, the weapon in the bags is no junk either.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local ITEMS = { [6256] = { name = "Fishing Pole", class = 2, subclass = 20, quality = 1, item_level = 1, required_level = 0, sell_price = 4, inventory_type = 17 },
                [7] = { name = "Old Club", class = 2, subclass = 4, quality = 1, item_level = 5, required_level = 1, sell_price = 9, inventory_type = 21 } }
local pole = { guid = "p", entry = 6256, count = 1, worn = false, bag = 1, slot = 1, sell_price = 4, quality = 1 }
local club = { guid = "c", entry = 7, count = 1, worn = false, bag = 1, slot = 2, sell_price = 9, quality = 1 }
wb = setmetatable({ log = function() end, name = "Merbel", item = function(e) return ITEMS[e] end, items = function() return { pole, club } end },
  { __index = function() return function() end end })
local errands, keep = include("errands"), include("keep")
local bad = 0
local function expect(ok, what) print(ok and "ok   " or "WRONG", what) if not ok then bad = bad + 1 end end
local obs = { tick = 100, map = 0, x = 0, y = 0, z = 0, level = 36, class = 8, money = 300, items = { pole, club }, units = {}, objects = {},
              quests = {}, party = {}, auras = {}, presses = {}, errands = {}, free_slots = 1 }
expect(not errands.junk(obs, pole), "the pole is no junk")
expect((keep.keep(obs, pole)), "nor given away by any other rule")
expect(errands.junk(obs, club) and not keep.keep(obs, club), "an old club is, as before")
memory.fishing = { held = true, hand = "c" }
expect(not errands.junk(obs, club) and (keep.keep(obs, club)), "unless the pole took its place in the hand")
if bad > 0 then error(bad .. " wrong", 0) end
