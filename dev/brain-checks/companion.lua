-- The vanity companion: summoned out of a fight, once a minute at most, and
-- never with a foe about, even when the server has not flagged the fight
-- (a warrior summoned Netherwhelp four times while a whelp killed it, 22 Dec).
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local function world()
  inc, memory = { bars = false }, {}
  -- Two book entries share the name, as a learned companion and its item's teaching spell can.
  local book = { { id = 101, name = "Heroic Strike", level = 10 }, { id = 102, name = "Netherwhelp", level = 1 }, { id = 103, name = "Netherwhelp", level = 1 } }
  local names = { [101] = "Heroic Strike", [102] = "Netherwhelp", [103] = "Netherwhelp" }
  local pressed = {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = i == 101 and 15 or 0, cost_percent = 0, power_type = i == 101 and 1 or 0, cooldown = 0,
                                              cast_time = 0, range = i == 101 and 5 or 0, range_friend = 0, range_min = 0, companion = i ~= 101,
                                              effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, auras = function() return {} end, combo_points = function() return 0 end,
    companion = function() return nil end, pet = function() return nil end, item = function() return nil end,
    attack = function(g) pressed[#pressed + 1] = "attack " .. g end,
    cast = function(id, g) pressed[#pressed + 1] = names[id] return #pressed end }, { __index = function() return none end })
  local class = include("class")
  local function o(t, foe)
    local units = {}
    if foe then units[1] = { guid = "whelp", hostile = true, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0,
                             targeting_me = true, is_player = false, level = 17 } end
    return { guid = "me", class = 1, tick = t, time = t / 4, level = 17, health = 300, max_health = 300, power = 0, max_power = 100, power_type = 1, base_mana = 0,
             x = 0, y = 0, z = 0, in_combat = false, attacking = false, units = units, items = {}, auras = {}, presses = {} }, units[1]
  end
  return class, o, pressed
end

do
  local class, o, pressed = world()
  for t = 1, 400 do class.rest(o(t)) end
  local n = select(2, table.concat(pressed, ","):gsub("Netherwhelp", ""))
  expect(n >= 1 and n <= 2, "alone and at rest: the companion, once a minute at most", table.concat(pressed, ","))
end
do
  local class, o, pressed = world()
  for t = 1, 80 do
    local w, whelp = o(t, true)
    if not class.rest(w) then class.fight(w, whelp) end
  end
  local all = table.concat(pressed, ",")
  expect(not all:find("Netherwhelp", 1, true), "a whelp on it, no combat flag: no companion", all)
  expect(all:find("attack whelp", 1, true) ~= nil, "and the warrior swings at the whelp", all)
end
if bad > 0 then error("failed: " .. bad) end
