-- One of our own group turned against us (charmed) reads as a hostile player:
-- no class harms it, by a cast, a swing, a blow that lands all around or its
-- pet; what only holds it may be pressed. An enemy player is fought as ever.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function world(names, pet)
  inc, memory = { bars = false }, {}
  local did, book = {}, {}
  for i, n in ipairs(names) do book[i] = { id = 500 + i, name = n, level = 20 } end
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i - 500] and { name = names[i - 500], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_friend = 30, range_min = 0,
                                                    duration = 18, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
    creature = function() return { type = 7, rank = 0 } end, pet = function() return pet end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, map_kind = function() return "dungeon" end,
    cast = function(id, g) did[#did + 1] = names[id - 500] .. " " .. tostring(g) return #did end,
    pet_mode = function(m) did[#did + 1] = m end, pet_follow = function() did[#did + 1] = "follow" end, pet_attack = function(g) did[#did + 1] = "bite " .. g end,
    attack = function(g) did[#did + 1] = "swing " .. g end, stop_attack = function() did[#did + 1] = "stop" end,
  }, { __index = function() return none end })
  local class = include("class")
  local function unit(guid, player, ours, d)
    return { guid = guid, entry = player and 0 or 7, name = guid, level = 20, hostile = true, dead = false, health = 500, max_health = 500, is_player = player, in_party = ours,
             x = d, y = 0, z = 0, distance = d, bearing = 0, target = "me", targeting_me = true }
  end
  local function o(t, id, units, on)
    return { guid = "me", class = id, map = 33, tick = t, time = t / 4, level = 20, health = 900, max_health = 900, power = 900, max_power = 900, power_type = id == 1 and 1 or 0, base_mana = 500,
             x = 0, y = 0, z = 0, in_combat = true, attacking = on ~= nil, attack_target = on, units = units, auras = {}, presses = {}, items = {}, moving = false, party = { { guid = "bax", name = "Bax" } } }
  end
  local function all() local s = table.concat(did, ", ") for i = #did, 1, -1 do did[i] = nil end return s end
  return class, o, unit, all
end
local LOCK = { "Corruption", "Curse of Agony", "Immolate", "Shadow Bolt" }
local got
do
  local class, o, unit, all = world(LOCK, "imp")
  local mob, bax = unit("mob", false, false, 20), unit("bax", true, true, 8)
  for t = 1, 60 do class.fight(o(t, 9, { mob, bax }), mob) end
  got = all()
  expect(not got:find("bax", 1, true) and got:find("Corruption mob", 1, true), "a warlock's dots: on the enemy, none on the charmed one", got)
  expect(got:find("passive, follow", 1, true) and got:find("bite mob", 1, true) and not got:find("defensive", 1, true), "its demon: on passive, called, and sent at the enemy", got)
  bax.hostile = false
  for t = 61, 90 do class.fight(o(t, 9, { mob, bax }), mob) end
  got = all()
  expect(got:find("defensive", 1, true), "ours again: the demon on defensive", got)
end
do
  local class, o, unit, all = world(LOCK, nil)
  local mob, foe = unit("mob", false, false, 20), unit("foe", true, false, 8)
  for t = 1, 60 do class.fight(o(t, 9, { mob, foe }), mob) end
  got = all()
  expect(got:find("Corruption foe", 1, true), "an enemy player: the dots spread to it as ever", got)
end
do
  local class, o, unit, all = world({ "Thunder Clap", "Heroic Strike", "Battle Stance", "Rend" }, nil)
  local mob, bax = unit("mob", false, false, 3), unit("bax", true, true, 5)
  local other = unit("mob2", false, false, 4)
  for t = 1, 60 do class.fight(o(t, 1, { mob, other, bax }, "mob"), mob) end
  got = all() expect(not got:find("Thunder Clap", 1, true) and got ~= "", "a warrior beside it: no Thunder Clap", got)
  bax.hostile = false
  for t = 61, 120 do class.fight(o(t, 1, { mob, other, bax }, "mob"), mob) end
  got = all() expect(got:find("Thunder Clap", 1, true), "ours again: Thunder Clap", got)
  bax.hostile = true
  class.fight(o(121, 1, { bax }, "bax"), bax)
  got = all() expect(got == "stop", "made our target: the swing at it stops, nothing pressed", got)
  expect(class.avoided(o(122, 1, { mob, bax }), "bax") and not class.avoided(o(122, 1, { mob, bax }), "mob"), "passed over by a policy that asks, the enemy not")
  bax.hostile = false
  expect(not class.avoided(o(123, 1, { mob, bax }), "bax"), "ours again: no longer passed over")
end
if bad > 0 then error("failed: " .. bad) end
