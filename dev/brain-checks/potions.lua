-- The party's healer carries mana potions, bought on the way like water
-- (dga, 2026-12-23: Degmir dry three times, "no mana potion to drink").
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal" }
local function base(name, extra)
  said, kept, told, used, cast = {}, nil, {}, {}, {}
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end,
    tell = function(to, s) told[#told + 1] = to .. ": " .. s end,
    use_item = function(g) used[#used + 1] = g end,
    cast = function(id, g) cast[#cast + 1] = SPELLS[id] or id end,
    spell = function(id)
      return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0,
                              range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
  }
  for k, v in pairs(extra or {}) do t[k] = v end
  wb = setmetatable(t, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside = "used", true
end
local function has(text) for _, s in ipairs(said) do if string.find(s, text, 1, true) then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end


local POTION = { [3827] = { class = 0, subclass = 1, use_spell = 2023, required_level = 22 } }
local function healer(money, items, sellers)
  base("Degmir", {
    item = function(e) return POTION[e] end,
    spell = function(id) return id == 2023 and { name = "Restore Mana", effects = { 30, 0, 0 }, points = { 280, 0, 0 }, auras = { 0, 0, 0 } } or nil end,
    sellers = function(item) return sellers and sellers[item] or {} end,
    items = function() return items end,
  })
  local camp = include("camp")
  camp.potions = 3
  local o = obs_of(50000, "0000000000000401", 5, { money = money, power_type = 0 })
  return camp, o
end
local function kinds(camp, o) local s = "" for _, n in ipairs(camp.short(o)) do s = s .. n.kind end return s end

-- 1. The healer with none, a purse that bears it: short of potions.
local camp, o = healer(20000, {})
expect(string.find(kinds(camp, o), "p", 1, true), "the healer with no mana potion: short of them", kinds(camp, o))
-- 2. One in the bags: not short.
camp, o = healer(20000, { { entry = 3827, count = 1, use_spell = 2023, required_level = 22, guid = "1" } })
expect(not string.find(kinds(camp, o), "p", 1, true), "one in the bags: not short", kinds(camp, o))
-- 3. A thin purse: not short.
camp, o = healer(1000, {})
expect(not string.find(kinds(camp, o), "p", 1, true), "a thin purse: none bought", kinds(camp, o))
-- 4. Not the healer: none.
camp, o = healer(20000, {})
camp.potions = nil
expect(not string.find(kinds(camp, o), "p", 1, true), "not the healer: none", kinds(camp, o))
-- 5. Who sells them near the smith: the best the level allows.
camp, o = healer(20000, {}, { [3827] = { { entry = 2812, x = 100, y = 0, z = 0 } }, [3385] = { { entry = 1307, x = 50, y = 0, z = 0 } } })
local p, item = camp.shop_for_potions(o, { x = 0, y = 0, z = 0 }, 600)
expect(p and p.entry == 2812 and item == 3827, "the seller of the best potion for level 25 near the smith", tostring(item))
if bad > 0 then error("failed: " .. bad) end
