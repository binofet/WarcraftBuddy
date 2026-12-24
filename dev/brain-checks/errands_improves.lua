-- errands.improves(obs, entry) -> slot, gain: the betterment alone, without
-- the sell price errands.score counts (Malfurion, #474: an ordered piece
-- weighed against what is worn).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local ITEMS = {
  [100] = { class = 4, subclass = 1, inventory_type = 5, item_level = 10, quality = 1, armor = 20, sell_price = 50 },
  [101] = { class = 4, subclass = 1, inventory_type = 5, item_level = 20, quality = 2, armor = 40, sell_price = 900 },
  [102] = { class = 4, subclass = 1, inventory_type = 5, item_level = 5, quality = 1, armor = 10, sell_price = 5 },
}
wb = setmetatable({ log = function() end, item = function(e) return ITEMS[e] end,
  spell_count = function() return 1 end, spellbook = function() return { { name = "Cloth" } } end },
  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local obs = { level = 30, class = 8, items = { { entry = 100, worn = true, slot = 4, bag = 255 } } }
local slot, gain = errands.improves(obs, 101)
expect(slot == 4 and gain and math.abs(gain - 32) < 0.01, "a better robe: the chest, by 32", tostring(slot) .. " " .. tostring(gain))
expect(errands.score(101, obs) == 900 + 100000 + gain * 100, "the gain is score's without the sell price", errands.score(101, obs))
expect(errands.improves(obs, 102) == nil, "a worse robe: nil", errands.improves(obs, 102))
if bad > 0 then error(bad .. " wrong", 0) end
