-- A companion's free time outside the party (dungeon/escort.lua with artisan.lua): its price list asks world/stuff.lua what
-- a plant is worth. Files are looked for as the client does it (LuaBrain::l_include): beside the policy, one folder up, two
-- up, and nowhere else. On 31 Dec three companions stood on "include: cannot read dungeon/workshop.lua", once a minute.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local function world(home)
  local inc, posts = {}, {}
  function include(n)
    if inc[n] == nil then
      local f = loadfile(BRAINS .. "/" .. home .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/../" .. n .. ".lua")
      if not f then error("include: cannot read " .. home .. "/" .. n .. ".lua") end
      local m = f()
      inc[n] = m == nil and true or m
    end
    return inc[n]
  end
  memory = {}
  wb = setmetatable({ name = "Mira", log = none, kept = function() return {} end, keep = none, split = none,
    items = function() return { { guid = "a", entry = 2449, count = 40 } } end,
    item = function(e) return e == 2449 and { class = 7, subclass = 9, sell_price = 20, buy_price = 80 } or nil end,
    item_name = function() return "Earthroot" end, recipes = function() return {} end, recipe = function() return { reagents = { { item = 765, count = 1 } } } end, sellers = function() return {} end,
    post = function(board, note) posts[board] = note end, posted = none, posters = function() return {} end,
  }, { __index = function() return none end })
  return posts
end
for _, home in ipairs({ "dungeon", "world" }) do
  local posts = world(home)
  local supply = include("supply")
  local obs = { tick = 1000, time = 250, guid = "00000000000000a7", map = 0, x = 0, y = 0, z = 0, race = 1, class = 8, level = 30, money = 500, units = {}, items = wb.items(), auras = {}, quests = {}, party = {} }
  local ok, why = pcall(supply.shop, obs, { made = {} })
  expect(ok, "from " .. home .. "/: the price list is made", why)
  local goods
  for _, note in pairs(posts) do goods = type(note) == "table" and note.goods or goods end
  expect(goods and goods[1] and goods[1].entry == 2449 and goods[1].price == 50, "with the plant on it, half way between the vendor's two prices", goods and goods[1] and goods[1].price)
end
if bad > 0 then error(bad .. " wrong") end
