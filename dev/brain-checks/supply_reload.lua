-- A reload keeps memory: a supply store made before lots and purchases existed must be completed, not crash (24 Dec).
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
wb = setmetatable({ log = function() end }, { __index = function() return nil end })
memory = { supply = { orders = {}, jobs = {}, asked = {}, refused = {}, sent = {} } }
local supply = include("supply")
local ok, err = pcall(supply.open, "mana")
local s = memory.supply
if not ok or not s.lots or not s.bought then print("WRONG an old store is completed", err) error("failed") end
print("ok    an old store is completed")

-- The whole artisan, and a customer who wants gear, over stores of any earlier shape: empty ones too.
local none = function() end
local clock = 1000
local PIECE = { class = 4, subclass = 2, inventory_type = 9, sell_price = 9, buy_price = 45, quality = 1 }
wb = setmetatable({ name = "Tanner", log = none, items = function() return { { guid = "p", entry = 7277, count = 1, quality = 1, inventory_type = 9, sell_price = 9 } } end,
  item = function() return PIECE end, item_name = function(i) return "Item" .. i end, kept = function() return {} end, keep = function() return true end,
  recipes = function() return { { spell = 9059, makes = 7277, reagents = { { item = 2318, count = 2 } } } } end,
  skills = function() return { { id = 393, value = 75, max = 150 }, { id = 197, value = 150, max = 225 } } end,
  posters = function() return { "smith" } end, posted = function() return { side = "alliance", at = clock, goods = { { entry = 9999, price = 50, stock = 1, lot = 1 } } } end,
  post = none, xp = function() return 0, 1000 end, auction_sell = none, mail_waiting = function() return true end }, { __index = function() return none end })
local function obs()
  clock = clock + 61
  return { tick = clock * 4, time = clock, guid = "1", race = 1, level = 56, map = 0, x = 0, y = 0, z = 0, free_slots = 30, health = 100, max_health = 100, power_type = 3,
           objects = {}, units = {}, party = {}, items = {}, errands = {}, presses = {}, money = 250000 }
end
local artisan = include("artisan")
local SHAPES = {
  ["from before crafting"] = { artisan = { on = true, tried = {}, visited = {}, gain = {}, stat = { nodes = 0, xp = 0, fights = 0 } }, supply = { orders = {}, jobs = {} } },
  ["from before the auction house"] = { artisan = { on = true, tried = {}, visited = {}, gain = {}, stat = { nodes = 1, xp = 0, fights = 0 }, made = { [7277] = 1 }, failed = {}, later = {}, hunt = { tried = {}, looted = {}, kills = 3 } },
    supply = { orders = { { kind = "mana", entry = 3385, count = 5, price = 150, seller = "smith", at = 1000, stage = "sent" } }, jobs = {}, asked = {}, refused = {}, sent = { { to = "a", entry = 3385, count = 5, cod = 750, subject = "x" } }, box = { x = 0, y = 0, z = 0, map = 0, key = "0:1" } } },
  ["with nothing in them"] = { artisan = { on = true, market = true, hunt = {} }, supply = {} },
}
local bad = 0
for name, shape in pairs(SHAPES) do
  memory = shape
  local fine, why = pcall(function()
    for _ = 1, 40 do
      artisan.step(obs(), {})
      supply.want(obs(), { heal = 5, mana = 5, gear = function(e) return e == 9999 and 3 or nil end })
      supply.collect(obs())
      supply.hand(obs())
    end
  end)
  print(fine and "ok   " or "WRONG", "stores " .. name .. ": artisan and customer go on", fine and "" or why)
  if not fine then bad = bad + 1 end
end
-- The machine was restarted: its uptime, our clock, starts over, and kept times lie ahead.
do
  local kept = { supply = { orders = { { kind = "mana", entry = 3385, count = 5, price = 150, seller = "smith", at = 145000, stage = "sent" }, { kind = "heal", entry = 929, count = 5, price = 300, seller = "smith", at = 900, stage = "sent" } },
    lots = { { id = 1, entry = 2455, count = 5, price = 350, at = 136000 } }, sent = { { to = "a", entry = 929, count = 1, cod = 300, subject = "x" } } } }
  wb.kept = function() return kept end
  memory, clock = {}, 1000
  for _ = 1, 2 do supply.want(obs(), { heal = 5, mana = 5 }) end
  local o, l = memory.supply.orders, memory.supply.lots
  local fine = o[1] and o[1].at <= clock and o[1].at > 1000 and o[2] and o[2].at == 900 and l[1].at <= clock
  print(fine and "ok   " or "WRONG", "after a restart of the machine: times ahead count from now, older ones stay", fine and "" or tostring(o[1] and o[1].at))
  if not fine then bad = bad + 1 end
  clock = clock + 25 * 3600
  supply.want(obs(), { heal = 5, mana = 5 })
  local open = false
  for _, x in ipairs(memory.supply.orders) do if x.stage == "sent" and x.at < 5000 then open = true end end
  print(open and "WRONG" or "ok   ", "and an order whose parcel never comes ends as usual")
  if open then bad = bad + 1 end
end
if bad > 0 then error(bad .. " wrong") end
