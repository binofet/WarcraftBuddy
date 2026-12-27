-- With no free place and nothing to sell nobody walks to a trader for food (errands.lua, needs); scrolls, which
-- nobody reads, are sold when the bags are nearly full. (Rexxar, 27 Dec: 82 newcomers, 504 walks for nothing in an hour.)
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
memory = {}
local SCROLL, DEAR, LETTER, GREY, FOOD = 1181, 955, 23910, 7, 4
local ITEMS = { [SCROLL] = { name = "Scroll of Spirit", class = 0, subclass = 4, sell_price = 25 }, [DEAR] = { name = "Scroll of Intellect", class = 0, subclass = 4, sell_price = 37 },
                [LETTER] = { name = "Letter", class = 12, subclass = 0, sell_price = 0 }, [GREY] = { name = "Rag", class = 15, subclass = 0, sell_price = 2 },
                [FOOD] = { name = "Bread", class = 0, subclass = 5, sell_price = 5, use_spell = 1 } }
local said, held = {}, {}
wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Buxgor", item = function(e) return ITEMS[e] end,
                    spell = function(id) return id == 1 and { auras = { 84 }, points = { 20 } } or nil end, items = function() return held end },
                  { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function needs(t, free, entries, keep, more)
  held = {}
  for i, e in ipairs(entries) do
    held[i] = { entry = e, count = 1, guid = "i" .. i, worn = false, bag = 0, slot = 22 + i, quality = e == GREY and 0 or 1, sell_price = ITEMS[e].sell_price }
  end
  local o = { guid = "me", map = 0, x = 0, y = 0, z = 0, tick = t, time = t / 4, level = 28, class = 1, money = 2070, health = 100, max_health = 100, power = 0, max_power = 100,
              power_type = 1, units = {}, objects = {}, auras = {}, quests = {}, items = held, free_slots = free, party = {}, presses = {}, in_combat = false, moving = false }
  for k, v in pairs(more or {}) do o[k] = v end
  return errands.needs(o, keep or {})
end
local function lines() local n = 0 for _, l in ipairs(said) do if l:find("no free place", 1, true) then n = n + 1 end end return n end

local n = needs(100, 0, { LETTER })
expect(n.food == nil and n.sell == nil and lines() == 1, "no place free, nothing to sell: no errand, and said", tostring(n.food) .. " " .. lines())
needs(500, 0, { LETTER })
expect(lines() == 1, "said once an hour", lines())
needs(14600, 0, { LETTER })
expect(lines() == 2, "and again after it", lines())
expect(needs(14700, 1, { LETTER }).food == "urgent", "one place free: food, as before")
memory = {}
expect(needs(100, 0, { GREY }).food == "urgent", "something to sell: it makes the place, food as before")
memory = {}
n = needs(100, 0, { LETTER, SCROLL })
expect(n.sell == "urgent" and n.food == "urgent", "a scroll makes the place: sell, and food", tostring(n.sell) .. " " .. tostring(n.food))
memory = {}
expect(needs(100, 8, { SCROLL, SCROLL, SCROLL, SCROLL }).sell == nil, "with room enough scrolls stay")
memory = {}
expect(needs(100, 0, { SCROLL }, { [SCROLL] = true }).sell == nil, "one a quest wants stays")
memory = { artisan = { on = true, keep = { [SCROLL] = true } } }
expect(needs(100, 0, { SCROLL }).sell == nil, "one an artisan keeps stays")
memory = { errands = { no_room = "x" } }
expect(pcall(needs, 100, 0, { LETTER }), "a kept value of another shape: no fault")
if bad > 0 then error(bad .. " wrong") end
