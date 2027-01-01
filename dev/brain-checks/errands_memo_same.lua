-- The decisions the worn and stock counts feed, pinned: the same held list tick
-- after tick, a piece of food added and a piece broken (a new list), the level
-- changed, the list returned to the first. Every line below was recorded from the
-- code as it stood on 28 Dec (the profiles' code); the counted code must decide
-- the same, tick for tick. A count that went stale would show here: the T6-T15
-- lines differ from T1-T5 precisely because the held list changed, and T16-T20
-- return to the first because the list returned to it.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local WEAPON, ARMOR, FOOD, DRINK, JUNK = 101, 102, 103, 104, 105
local FACTS = {
  [WEAPON] = { name = "Test Axe", class = 2, subclass = 0, inventory_type = 17, required_level = 1,
               sell_price = 10, item_level = 20, quality = 1, dps = 30 },
  [ARMOR] = { name = "Test Plate", class = 4, subclass = 4, inventory_type = 13, required_level = 1,
               sell_price = 10, item_level = 20, quality = 1, armor = 100 },
  [FOOD] = { name = "Test Food", class = 0, subclass = 5, required_level = 1, sell_price = 5,
             item_level = 20, use_spell = 1 },
  [DRINK] = { name = "Test Drink", class = 0, subclass = 5, required_level = 1, sell_price = 5,
              item_level = 20, use_spell = 2 },
  [JUNK] = { name = "Test Junk", class = 0, subclass = 0, required_level = 1, sell_price = 1, item_level = 1 },
}
local SPELLS = { [1] = { auras = { 84 }, points = { 20 } }, [2] = { auras = { 85 }, points = { 20 } } }
local SKILLBOOK = { { name = "One-Handed Axes", id = 1 }, { name = "Plate Mail", id = 2 } }
wb = setmetatable({
  log = function() end, name = "Fixture",
  item = function(e) return FACTS[e] end,
  spell = function(id) return SPELLS[id] end,
  spell_count = function() return 2 end,
  spellbook = function() return SKILLBOOK end,
}, { __index = function() return function() end end })
local errands = include("errands")

local held_array = nil
local function build_held(spec)
  local out = {}
  for i, s in ipairs(spec) do
    out[i] = { entry = s[1], worn = s[2], slot = s[3], bag = s[4] or 0, count = s[5] or 1,
               durability = s[6], max_durability = s[7], required_level = 1, quality = 1,
               inventory_type = s[8], sell_price = 5, item_level = 20 }
  end
  held_array = out
  return out
end
local function obs_of(t, level)
  return { guid = "me", map = 0, x = 0, y = 0, z = 0, tick = t, level = level or 30, class = 1,
           money = 100000, health = 100, max_health = 100, power = 100, max_power = 100, power_type = 0,
           units = {}, objects = {}, auras = {}, quests = {}, items = held_array,
           free_slots = 30, party = {}, presses = {}, in_combat = false, moving = false }
end
local function decisions(t, level)
  local obs = obs_of(t, level)
  local n = errands.needs(obs, {})
  local u = errands.uses(obs)
  local keys = {}
  for _, e in ipairs(u) do keys[#keys + 1] = e.key end
  table.sort(keys)
  return string.format("score W=%s A=%s needs food=%s drink=%s sell=%s uses=%s",
    tostring(errands.score(WEAPON, obs)), tostring(errands.score(ARMOR, obs)),
    tostring(n.food), tostring(n.drink), tostring(n.sell), table.concat(keys, ","))
end

local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- 1-5: the same held list, five ticks.
local FIRST_SPEC = {
  { FOOD, false, 0, 0, 3, nil, nil, nil },
  { DRINK, false, 0, 0, 2, nil, nil, nil },
  { JUNK, false, 0, 0, 5, nil, nil, nil },
  { WEAPON, false, 0, 0, 1, nil, nil, 17 },
  { ARMOR, false, 0, 0, 1, nil, nil, 13 },
  { WEAPON, true, 15, 255, 1, 60, 65, 17 },
  { WEAPON, true, 16, 255, 1, 60, 65, 17 },
  { ARMOR, true, 5, 255, 1, 60, 65, 13 },
  { ARMOR, true, 6, 255, 1, 60, 65, 13 },
}
build_held(FIRST_SPEC)
local WANT_FIRST = "score W=10 A=10 needs food=strong drink=nil sell=nil uses=bag"
for t = 1, 5 do expect(decisions(t) == WANT_FIRST, "T" .. t .. " the same list, the same decision", decisions(t)) end
-- 6-15: nine food, the worn weapon broken, and the level above what the food
-- asks for: a new list, and the decisions follow it.
build_held({
  { FOOD, false, 0, 0, 9, nil, nil, nil },
  { DRINK, false, 0, 0, 2, nil, nil, nil },
  { JUNK, false, 0, 0, 5, nil, nil, nil },
  { WEAPON, false, 0, 0, 1, nil, nil, 17 },
  { ARMOR, false, 0, 0, 1, nil, nil, 13 },
  { WEAPON, true, 15, 255, 1, 0, 65, 17 },
  { WEAPON, true, 16, 255, 1, 60, 65, 17 },
  { ARMOR, true, 5, 255, 1, 60, 65, 13 },
  { ARMOR, true, 6, 255, 1, 60, 65, 13 },
})
local WANT_CHANGED = "score W=10 A=110610 needs food=nil drink=nil sell=strong uses=bag"
for t = 6, 15 do expect(decisions(t, t <= 10 and 30 or 5) == WANT_CHANGED, "T" .. t .. " the list changed, the decision followed", decisions(t, t <= 10 and 30 or 5)) end
expect(WANT_CHANGED ~= WANT_FIRST, "the changed list is not the first list", WANT_CHANGED)
-- 16-20: back to the first list and the first level: the decisions return, and
-- nothing stale remains.
build_held(FIRST_SPEC)
for t = 16, 20 do expect(decisions(t) == WANT_FIRST, "T" .. t .. " the list returned, the decision returned", decisions(t)) end
if bad > 0 then error(bad .. " wrong") end