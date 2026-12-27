-- A hunter that knows Tame Beast and has no pet: calls, tries reviving, then
-- tames a beast alone, normal, no higher than itself; and does nothing that
-- would break the channel while the beast hits it.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS.."/"..n..".lua"))() end return inc[n] end
-- The foods below are made up: 11 and up are meat, which every pet here may eat.
do local plain = include
function include(n) local m = plain(n) if n == "petfood" then for e = 11, 19 do m.KIND[e] = 1 end end return m end end
local NAMES = { "Call Pet", "Revive Pet", "Tame Beast", "Mend Pet", "Auto Shot", "Arcane Shot", "Raptor Strike", "Serpent Sting" }
local KINDS = { [1] = { tameable = true, type = 1, rank = 0 }, [2] = { tameable = true, type = 1, rank = 1 }, [3] = { tameable = false, type = 7, rank = 0 },
                [4] = { tameable = true, type = 1, rank = 0, family = 42 } }
local BEASTS = {
  { guid = "high", entry = 1, level = 14, x = 15, y = 0 },        -- higher than us
  { guid = "elite", entry = 2, level = 10, x = 0, y = 15 },       -- elite
  { guid = "pair1", entry = 1, level = 11, x = -20, y = 0 },      -- two together
  { guid = "pair2", entry = 1, level = 11, x = -24, y = 2 },
  { guid = "kobold", entry = 3, level = 12, x = 0, y = -12 },     -- not a beast
  { guid = "worm", entry = 4, level = 12, x = 10, y = 40 },       -- exotic: for no hunter of ours
  { guid = "lone", entry = 1, level = 10, x = 18, y = 14 },       -- the one
  { guid = "small", entry = 1, level = 6, x = 5, y = -30 },       -- alone but lower
}
local function world(casting, moving, refuse)
  inc, memory = { bars = false }, {}   -- action bars are for a watching game client, not this check
  local names, book, pressed, moved, presses = {}, {}, {}, {}, {}
  for i, name in ipairs(NAMES) do names[200 + i] = name; book[i] = { id = 200 + i, name = name, level = 10 } end
  names[19674] = "Tame Large Crag Boar"   -- a quest's Taming Rod, used from the bags
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0,   -- Tame Beast is a channel: no cast time
                                              range = 30, range_friend = 40, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    creature = function(e) return KINDS[e] end, pet = function() return nil end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, item = function() return nil end, spawns = function() return nil end,
    cast = function(id, guid)
      pressed[#pressed + 1] = names[id] .. (guid and guid ~= "me" and " on " .. guid or "")
      if refuse then table.insert(presses, 1, { id = #pressed, spell = id, stage = "failed", reason = names[id] == "Call Pet" and 6 or 27, age = 0 }) end
      return #pressed
    end,
    attack = function(g) moved[#moved + 1] = "attack " .. g end, face_unit = function(g) moved[#moved + 1] = "face " .. g end,
    approach = function(g) moved[#moved + 1] = "approach " .. g end, move_to = function() moved[#moved + 1] = "move" end,
    stop = function() moved[#moved + 1] = "stop" end,
    channeling = function() return casting == "rod" and 19674 or casting and 203 or nil end,   -- a channel shows here, not in obs.casting_spell
  }, { __index = function() return none end })
  local class = include("class")
  local function units()
    local list = {}
    for _, b in ipairs(BEASTS) do
      list[#list + 1] = { guid = b.guid, entry = b.entry, level = b.level, hostile = true, dead = false, health = 100, max_health = 100, is_player = false,
                          x = b.x, y = b.y, z = 0, distance = math.sqrt(b.x ^ 2 + b.y ^ 2), bearing = 0, targeting_me = casting and b.guid == "lone" }
    end
    return list
  end
  local function o(t, fight)
    return { guid = "me", class = 3, tick = t, time = t / 4, level = 12, health = 250, max_health = 250, power = 300, max_power = 300, power_type = 0, base_mana = 200,
             x = 0, y = 0, z = 0, in_combat = fight or false, units = units(), auras = {}, presses = presses, items = {},
             moving = moving or false }
  end
  return class, o, pressed, moved
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local class, o, pressed = world(false)
for t = 1, 100 do class.pet_errand(o(t)) end
local all = table.concat(pressed, ", ")
expect(pressed[1] == "Call Pet", "first calls its pet", all)
expect(all:find("Revive Pet", 1, true) ~= nil, "then tries reviving it", all)
expect(all:find("Tame Beast on lone", 1, true) ~= nil and not all:find("Tame Beast on [^l]"), "then tames the lone normal beast of the highest level allowed", all)

local moved
class, o, pressed, moved = world(true)
local e
for t = 1, 20 do
  local obs = o(t, true)
  for _, u in ipairs(obs.units) do if u.guid == "lone" then e = u end end
  class.fight(obs, e)
end
expect(#pressed == 0 and #moved == 0, "while taming, in a fight with that beast: no press, turn, swing or step", table.concat(pressed, ", ") .. " / " .. table.concat(moved, ", "))
expect(class.taming(o(21, true)) == true, "class.taming(obs) says so, for the policy")
local rod
rod, o, pressed, moved = world("rod")
for t = 1, 20 do
  local obs = o(t, true)
  for _, u in ipairs(obs.units) do if u.guid == "lone" then e = u end end
  rod.fight(obs, e)
end
expect(rod.taming(o(21, true)) == true and #pressed == 0 and #moved == 0, "a Taming Rod's channel counts too: nothing pressed or moved",
       table.concat(pressed, ", ") .. " / " .. table.concat(moved, ", "))
class, o, pressed, moved = world(true)
local held = 0
class, o, pressed, moved = world(true)
for t = 1, 20 do if class.rest(o(t)) then held = held + 1 end; if class.pet_errand(o(t)) then held = held + 1 end end
expect(#pressed == 0 and held == 40, "while taming, rest and the pet errand press nothing and hold the policy", held .. " / " .. table.concat(pressed, ", "))
class, o, pressed, moved = world(false, true)
for t = 1, 100 do class.pet_errand(o(t)) end
expect(table.concat(moved, ","):find("stop", 1, true) ~= nil and table.concat(pressed, ", "):find("Tame Beast", 1, true) == nil,
       "on the move: stops for Tame Beast rather than pressing it moving", table.concat(moved, ",") .. " / " .. table.concat(pressed, ", "))
-- With a pet, hurt from the last fight: Mend Pet on it, out of the fight.
class, o, pressed = world(false)
wb.pet = function() return "wolf" end
for t = 1, 12 do
  local obs = o(t)
  obs.units[#obs.units + 1] = { guid = "wolf", hostile = false, dead = false, health = 40, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0 }
  class.rest(obs)
end
expect(table.concat(pressed, ", "):find("Mend Pet on wolf", 1, true) ~= nil, "a hurt pet gets Mend Pet between fights", table.concat(pressed, ", "))
-- Feeding, until happiness can be read: out of a fight, at most every five
-- minutes; the best food first; one refused is not offered to that pet again.
do
  inc, memory = { bars = false }, {}
  local FOOD = { [11] = { class = 0, subclass = 5, item_level = 15 }, [12] = { class = 0, subclass = 5, item_level = 5 },
                 [13] = { class = 0, subclass = 1, item_level = 30 } }   -- 11 meat it will not eat, 12 bread, 13 a potion
  local presses, fed = {}, {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 6991, name = "Feed Pet", level = 10 } } end,
    spell = function(i) return i == 6991 and { name = "Feed Pet", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0,
                                               range_friend = 0, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    item = function(e) return FOOD[e] end, pet = function() return "wolf" end, cooldown = function() return 0 end, mounted = function() return false end,
    auras = function() return {} end, combo_points = function() return 0 end,
    cast = function(id, guid)
      local entry = tonumber(guid)
      fed[#fed + 1] = entry
      table.insert(presses, 1, { id = #fed, spell = id, stage = entry == 11 and "failed" or "launched", reason = entry == 11 and 136 or nil })
      return #fed
    end }, { __index = function() return none end })
  local class = include("class")
  for t = 1, 1400 do
    class.pet_errand({ guid = "me", class = 3, tick = t, time = t / 4, level = 12, health = 250, max_health = 250, power = 300, max_power = 300, power_type = 0,
                       base_mana = 200, x = 0, y = 0, z = 0, in_combat = t > 600 and t < 700, moving = false, presses = presses, auras = {},
                       units = { { guid = "wolf", hostile = false, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0 } },
                       items = { { guid = "11", entry = 11 }, { guid = "12", entry = 12 }, { guid = "13", entry = 13 } } })
  end
  local got = table.concat(fed, " ")
  expect(fed[1] == 11 and fed[2] == 12, "the best food first; refused, so the next", got)
  expect(got:find("11", 3, true) == nil and got:find("13", 1, true) == nil, "the refused food is not offered again, a potion never", got)
  expect(#fed == 3 and fed[3] == 12, "fed again only after five minutes", got)
end
-- The meal: after a food is eaten, twenty seconds in which nothing is begun
-- (Zishil's pet gained one tick of ten before the next fight, 24 Dec);
-- a fight that comes to us ends the hold at once; class.feed is the one
-- call for any policy.
do
  inc, memory = { bars = false }, {}
  local FOOD = { [12] = { class = 0, subclass = 5, item_level = 12 } }
  local presses, fed = {}, {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 6991, name = "Feed Pet", level = 10 } } end,
    spell = function(i) return i == 6991 and { name = "Feed Pet", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0,
                                               range_friend = 0, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    item = function(e) return FOOD[e] end, pet = function() return "wolf", 1 end, cooldown = function() return 0 end, mounted = function() return false end,
    auras = function() return {} end, combo_points = function() return 0 end,
    cast = function(id, g)
      fed[#fed + 1] = tonumber(g)
      table.insert(presses, 1, { id = #fed, spell = id, stage = "launched" })
      return #fed
    end }, { __index = function() return none end })
  local class = include("class")
  local function ob(t, fight)
    return { guid = "me", class = 3, tick = t, time = t / 4, level = 12, health = 250, max_health = 250, power = 300, max_power = 300, power_type = 0,
             base_mana = 200, x = 0, y = 0, z = 0, in_combat = fight or false, moving = false, presses = presses, auras = {},
             units = { { guid = "wolf", entry = 99, level = 12, hostile = false, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0 } },
             items = { { guid = "12", entry = 12 } } }
  end
  local first
  for t = 1, 40 do
    if class.feed(ob(t)) then first = first or t end
  end
  expect(#fed == 1 and first ~= nil, "class.feed: feeds, then says true", #fed)
  expect(class.rest(ob(41)) == true, "rest holds the policy during the meal")
  expect(class.feed(ob(42, true)) == false, "a fight that comes to us: no hold")
  local held = 0
  for t = 43, 120 do if class.feed(ob(t)) then held = t end end
  expect(#fed == 1 and held >= first + 44 and held <= first + 50, "true for twelve seconds from the meal, then free", tostring(held) .. " from " .. tostring(first))
  local war = ob(1) war.class = 1
  expect(class.feed(war) == false, "not a hunter: nothing")
end
-- The pet called again comes back with a new guid: food it refused stays refused.
do
  inc, memory = { bars = false }, {}
  local FOOD = { [11] = { class = 0, subclass = 5, item_level = 15 }, [12] = { class = 0, subclass = 5, item_level = 5 } }
  local presses, fed = {}, {}
  local guid = "wolf"
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 6991, name = "Feed Pet", level = 10 } } end,
    spell = function(i) return i == 6991 and { name = "Feed Pet", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0,
                                               range_friend = 0, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    item = function(e) return FOOD[e] end, pet = function() return guid, 1 end, cooldown = function() return 0 end, mounted = function() return false end,
    auras = function() return {} end, combo_points = function() return 0 end,
    cast = function(id, g)
      local entry = tonumber(g)
      fed[#fed + 1] = entry
      table.insert(presses, 1, { id = #fed, spell = id, stage = entry == 11 and "failed" or "launched", reason = entry == 11 and 135 or nil })
      return #fed
    end }, { __index = function() return none end })
  local class = include("class")
  for t = 1, 600 do
    if t == 200 then guid = "wolf2" end
    class.pet_errand({ guid = "me", class = 3, tick = t, time = t / 4, level = 12, health = 250, max_health = 250, power = 300, max_power = 300, power_type = 0,
                       base_mana = 200, x = 0, y = 0, z = 0, in_combat = false, moving = false, presses = presses, auras = {},
                       units = { { guid = guid, entry = 3125, hostile = false, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0 } },
                       items = { { guid = "11", entry = 11 }, { guid = "12", entry = 12 } } })
  end
  local got = table.concat(fed, " ")
  expect(select(2, got:gsub("11", "")) == 1, "a refused food is not offered again when the pet comes back with a new guid", got)
end
-- With happiness known: none while happy; while content, fed half a minute
-- apart, the hunter's best food kept back; unhappy, the best food too.
local function moody(mood, ticks)
  inc, memory = { bars = false }, {}
  local FOOD = { [11] = { class = 0, subclass = 5, item_level = 15 }, [12] = { class = 0, subclass = 5, item_level = 5 } }
  local presses, fed = {}, {}
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return 1 end, spellbook = function() return { { id = 6991, name = "Feed Pet", level = 10 } } end,
    spell = function(i) return i == 6991 and { name = "Feed Pet", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0,
                                               range_friend = 0, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    item = function(e) return FOOD[e] end, pet = function() return "wolf", mood end, cooldown = function() return 0 end, mounted = function() return false end,
    auras = function() return {} end, combo_points = function() return 0 end,
    cast = function(id, guid)
      fed[#fed + 1] = tonumber(guid)
      table.insert(presses, 1, { id = #fed, spell = id, stage = "launched" })
      return #fed
    end }, { __index = function() return none end })
  local class = include("class")
  for t = 1, ticks do
    class.pet_errand({ guid = "me", class = 3, tick = t, time = t / 4, level = 12, health = 250, max_health = 250, power = 300, max_power = 300, power_type = 0,
                       base_mana = 200, x = 0, y = 0, z = 0, in_combat = false, moving = false, presses = presses, auras = {},
                       units = { { guid = "wolf", hostile = false, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0 } },
                       items = { { guid = "11", entry = 11 }, { guid = "12", entry = 12 } } })
  end
  return fed
end
expect(#moody(3, 400) == 0, "happy: not fed")
local fed = moody(2, 400)
expect(#fed >= 3 and #fed <= 4 and table.concat(fed, " "):find("11", 1, true) == nil, "content: fed half a minute apart, the hunter's best food kept back", table.concat(fed, " "))
fed = moody(1, 10)
expect(fed[1] == 11, "unhappy: the best food too", table.concat(fed, " "))
-- The server refuses every call and every taming: one Call Pet, a beast
-- refused is not tried again, and after six refusals the errand stops holding.
do
  local class, o, pressed = world(false, false, true)
  local held_at = 0
  for t = 1, 3000 do if class.pet_errand(o(t)) then held_at = t end end
  local all = table.concat(pressed, ", ")
  local calls, tames = select(2, all:gsub("Call Pet", "")), select(2, all:gsub("Tame Beast", ""))
  local twice = false
  for _, g in ipairs({ "lone", "small", "high", "elite", "pair1", "pair2" }) do
    if select(2, all:gsub("Tame Beast on " .. g, "")) > 1 then twice = true end
  end
  expect(calls == 1, "a refused Call Pet is not pressed again", all)
  expect(not twice, "a beast whose taming was refused is not tried again", all)
  expect(held_at > 0 and held_at < 3000 and #pressed <= 8, "after six refusals the errand lets the policy go, and stays quiet", held_at .. " / " .. all)
end
-- Thrall, 2026-12-24 11:58: Ragsyn, level 27, Tame Beast known, petless all
-- day; Call and Revive refused for "no pet" (84) six at a time, ten minutes'
-- rest, 106 times. A world where the server says 84 to Call and Revive.
local function world84(beasts, path)
  inc, memory = { bars = false }, {}
  local names, book, pressed, moved, presses, mode = {}, {}, {}, {}, {}, nil
  for i, name in ipairs(NAMES) do names[200 + i] = name; book[i] = { id = 200 + i, name = name, level = 10 } end
  local none = function() return nil end
  local pet = nil
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i) return names[i] and { name = names[i], cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0,
                                              range = 30, range_friend = 40, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    creature = function(e) return KINDS[e] end, pet = function() return pet end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function() return {} end, item = function() return nil end, spawns = function() return nil end,
    pet_mode = function(m) mode = m end,
    path = path,
    cast = function(id, guid)
      pressed[#pressed + 1] = names[id] .. (guid and guid ~= "me" and " on " .. guid or "")
      if names[id] ~= "Tame Beast" then table.insert(presses, 1, { id = #pressed, spell = id, stage = "failed", reason = 84, age = 0 }) end
      return #pressed
    end,
    approach = function(g) moved[#moved + 1] = "approach " .. g end, move_to = function() moved[#moved + 1] = "move" end,
    stop = function() moved[#moved + 1] = "stop" end,
    log = function(t) moved[#moved + 1] = "log " .. t end,
  }, { __index = function() return none end })
  local class = include("class")
  local function o(t)
    local list = {}
    for _, b in ipairs(type(beasts) == "function" and beasts(t) or beasts) do
      list[#list + 1] = { guid = b.guid, entry = b.entry, level = b.level, hostile = true, dead = false, health = 100, max_health = 100, is_player = false,
                          x = b.x, y = b.y, z = 0, distance = math.sqrt(b.x ^ 2 + b.y ^ 2), bearing = 0 }
    end
    return { guid = "me", class = 3, tick = t, time = t / 4, level = 27, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0,
             base_mana = 600, x = 0, y = 0, z = 0, in_combat = false, units = list, auras = {}, presses = presses, items = {}, moving = false }
  end
  return class, o, pressed, moved, function(p) pet = p end, function() return mode end
end
do
  -- No beast in sight for the first 2000 ticks (the party inside), one after.
  local LONE = { { guid = "crab", entry = 1, level = 24, x = 0, y = 20 } }
  local class, o, pressed, moved = world84(function(t) return t > 2000 and LONE or {} end)
  local before
  for t = 1, 3000 do class[t > 2000 and "pet_errand" or "rest"](o(t)) if t == 2000 then before = #pressed end end
  local all = table.concat(pressed, ", ")
  local log = table.concat(moved, " | ")
  local after = table.concat(pressed, ", ", before + 1)
  expect(log:find("there is none; taming one", 1, true) ~= nil and not log:find("resting the errand", 1, true),
         "six refusals for no pet (84): none, straight to taming, no ten minutes' rest", log)
  -- One refusal for no pet is enough (25 Dec: six were pressed after every
  -- restart, and the ten minutes' rest fell on the leader's wait at the door).
  local calls = select(2, all:gsub("Call Pet", "")) + select(2, all:gsub("Revive Pet", ""))
  expect(calls == 1, "Call Pet refused once for no pet: no second call, no Revive Pet", all)
  expect(all:find("Tame Beast on crab", 1, true) ~= nil and not after:find("Call Pet", 1, true) and not after:find("Revive Pet", 1, true),
         "no calling or reviving once there is none", all)
end
do
  -- A lone beast 120 yards off, reachable: gone to. One 7 below: not taken.
  local class, o, pressed, moved = world84({ { guid = "far", entry = 1, level = 25, x = 120, y = 0 }, { guid = "low", entry = 1, level = 20, x = 0, y = 15 } },
                                          function() return { points = {}, length = 125, partial = false } end)
  memory.no_pet, memory.no_call, memory.petless = true, true, 1
  for t = 2, 20 do class.pet_errand(o(t)) end
  local mv = table.concat(moved, ",")
  expect(mv:find("approach far", 1, true) ~= nil and not table.concat(pressed, ","):find("on low", 1, true),
         "a lone beast 120 yards off, reachable: gone to; one seven levels below: not taken", mv .. " / " .. table.concat(pressed, ","))
end
do
  -- Level 40, only a level 3 boar near: tamed (a poor pet beats none).
  local class, o, pressed, moved = world84({ { guid = "boar", entry = 1, level = 3, x = 15, y = 0 } })
  memory.no_pet, memory.no_call, memory.petless = true, true, 1
  for t = 2, 20 do local ob = o(t) ob.level = 40 class.pet_errand(ob) end
  expect(table.concat(pressed, ","):find("Tame Beast on boar", 1, true) ~= nil and not table.concat(moved, ","):find("move", 1, true),
         "level 40, only a level 3 boar near: tamed, no walk to the starting zones", table.concat(pressed, ",") .. " / " .. table.concat(moved, ","))
end
do
  -- The way still planning: waits, does not set off to the starting zones.
  local class, o, pressed, moved = world84({ { guid = "far", entry = 1, level = 25, x = 100, y = 0 } }, function() return nil, "planning" end)
  memory.no_pet, memory.no_call, memory.petless = true, true, 1
  wb.spawns = function() return { { x = 300, y = 0, z = 0, distance = 300 } } end
  for t = 2, 20 do class.pet_errand(o(t)) end
  expect(#moved == 0 and #pressed == 0, "the way to a beast still planning: waits, no walk elsewhere", table.concat(moved, ",") .. " / " .. table.concat(pressed, ","))
end
do
  -- The way to it partial: left alone.
  local class, o, pressed, moved = world84({ { guid = "ledge", entry = 1, level = 25, x = 80, y = 0 } },
                                          function() return { points = {}, length = 60, partial = true } end)
  memory.no_pet, memory.no_call, memory.petless = true, true, 1
  for t = 2, 20 do class.pet_errand(o(t)) end
  expect(not table.concat(moved, ","):find("approach ledge", 1, true) and memory.tame_skip and memory.tame_skip.ledge,
         "a beast with no whole way to it: left alone", table.concat(moved, ","))
end
do
  -- No beast in sight, at a dungeon's door: where tameable beasts stand, from
  -- the spawn data, within 250 yards on foot. The nearest of our level or up
  -- to five below; a place past a wall or too long a way round is set aside.
  local function far(places, path, level, ask)
    local class, o, pressed, moved = world84({}, path)
    memory.no_pet, memory.no_call, memory.petless = true, true, 1
    local went, asked = {}, 0
    wb.tameable = function(yards, max) asked = asked + 1 return type(places) == "function" and places() or places end
    wb.move_to = function(x, y) went[#went + 1] = x .. " " .. y end
    for t = 2, 400 do local ob = o(t) ob.level = level or 30 class[ask or "pet_errand"](ob) end
    return went, asked, pressed
  end
  local whole = function(x) return { points = {}, length = math.abs(x) + 10, partial = false } end
  local went, asked = far({ { entry = 1, x = 90, y = 0, z = 0, distance = 90, level = 20, min_level = 19 },
                            { entry = 1, x = 0, y = 180, z = 0, distance = 180, level = 28, min_level = 27 },
                            { entry = 1, x = -60, y = 0, z = 0, distance = 60, level = 33, min_level = 32 } }, whole)
  expect(went[1] == "0 180", "no beast in sight: the place of beasts within five levels, past a nearer low one and a higher one", went[1])
  expect(#went >= 2 and #went <= 5 and asked <= 6, "asked and walked once in twenty seconds, not every tick", #went .. " / " .. asked)
  -- The upkeep between fights never sets off there: only the errand does, which
  -- a policy asks for (Sevsyn and Paxsyn, home from a dungeon, 26 Dec 04:00:42
  -- and 04:04:06: off alone to beasts 206 and 208 yards away).
  local idle, looked = far({ { entry = 1, x = 0, y = 180, z = 0, distance = 180, level = 28, min_level = 27 } }, whole, nil, "rest")
  expect(#idle == 0 and looked == 0, "the upkeep between fights: no walk to far beasts, nor a look for them", #idle .. " / " .. looked)
  -- Nor at one in sight (Uther, 26 Dec: four hunters leaving a raid on the road).
  do
    local class, o, pressed, moved = world84({ { guid = "crab", entry = 1, level = 26, x = 20, y = 0 } }, whole)
    memory.no_pet, memory.no_call, memory.petless = true, true, 1
    for t = 2, 200 do class.rest(o(t)) end
    expect(#pressed == 0 and #moved == 0, "the upkeep, a beast in sight: neither tamed nor walked to", table.concat(pressed, ",") .. " / " .. table.concat(moved, ","))
    for t = 201, 210 do class.pet_errand(o(t)) end
    expect(table.concat(pressed, ","):find("Tame Beast on crab", 1, true) ~= nil, "the errand asked for: tamed", table.concat(pressed, ","))
  end
  -- Asked whether it is busy getting a pet (a party's door, a quiet moment):
  -- yes while there is a beast to walk to, no with none near.
  local function busy(places)
    local class, o = world84({}, whole)
    memory.no_pet, memory.no_call, memory.petless = true, true, 1
    local n = 0
    wb.tameable = function() return places end
    wb.move_to = function() end
    for t = 2, 200 do if class.pet_errand(o(t)) then n = n + 1 end end
    return n
  end
  expect(busy({}) == 0, "no pet and no beasts near: not busy", busy({}))
  expect(busy({ { entry = 1, x = 90, y = 0, z = 0, distance = 90, level = 28, min_level = 27 } }) == 199, "one to walk to: busy every tick", busy({ { entry = 1, x = 90, y = 0, z = 0, distance = 90, level = 28, min_level = 27 } }))
  went = far({ { entry = 1, x = 90, y = 0, z = 0, distance = 90, level = 20, min_level = 19 } }, whole)
  expect(went[1] == "90 0", "only lower ones near: those (a poor pet beats none)", went[1])
  went = far({ { entry = 1, x = 90, y = 0, z = 0, distance = 90, level = 33, min_level = 32 } }, whole)
  expect(#went == 0, "only higher ones: no walk", went[1])
  went = far({ { entry = 1, x = 200, y = 0, z = 0, distance = 200, level = 28, min_level = 27 }, { entry = 1, x = 0, y = 230, z = 0, distance = 230, level = 28, min_level = 27 } },
             function(x) return x == 200 and { points = {}, length = 400, partial = false } or { points = {}, length = 240, partial = false } end)
  expect(went[1] == "0 230" and memory.tame_far and memory.tame_far["20:0"], "a way round of 400 yards: that place set aside, the next taken", went[1])
  went = far({ { entry = 1, x = 200, y = 0, z = 0, distance = 200, level = 28, min_level = 27 } }, function() return { points = {}, length = 150, partial = true } end)
  expect(#went == 0, "no whole way: no walk", went[1])
  local went2, _, pressed = far({ { entry = 1, x = 200, y = 0, z = 0, distance = 200, level = 28, min_level = 27 } }, function() return nil, "planning" end)
  expect(#went2 == 0 and #pressed == 0, "the way still planning: waits", #went2)
  went = far({ { entry = 1, x = 8, y = 0, z = 0, distance = 8, level = 28, min_level = 27 }, { entry = 1, x = 0, y = 150, z = 0, distance = 150, level = 28, min_level = 27 } }, whole)
  expect(went[1] == "0 150", "standing on a place with no beast at it: on to the next", went[1])
  -- None near: said, and once in ten minutes; not said while one is walked to.
  local function told(places)
    local class, o = world84({}, whole)
    memory.no_pet, memory.no_call, memory.petless = true, true, 1
    local n = 0
    wb.tameable = function() return places end
    wb.move_to = function() end
    wb.log = function(t) if t:find("nothing to tame in sight", 1, true) then n = n + 1 end end
    for t = 2, 400 do class.pet_errand(o(t)) end
    return n
  end
  expect(told({}) == 1, "no beasts near at all: said once", told({}))
  expect(told({ { entry = 1, x = 90, y = 0, z = 0, distance = 90, level = 28, min_level = 27 } }) == 0, "one to walk to: not said")
  -- A client without the call, or an answer of another shape: as before.
  went = far(nil, whole)
  expect(#went == 0, "no answer: no walk, no error", went[1])
  went = far({ 5, { x = "a" }, { entry = 1, x = 90, y = 0, z = 0, distance = 90 } }, whole)
  expect(#went == 0, "an answer of another shape: no walk, no error", went[1])
  local class, o = world84({}, whole)
  memory.no_pet, memory.no_call, memory.petless, memory.tame_far = true, true, 1, 7
  local n = 0
  wb.tameable = function() return { { entry = 1, x = 90, y = 0, z = 0, distance = 90, level = 28, min_level = 27 } } end
  wb.move_to = function() n = n + 1 end
  for t = 2, 40 do local ob = o(t) ob.level = 30 class.pet_errand(ob) end
  expect(n == 1, "a memory of another shape for the places set aside: walks, no error", n)
end
do
  -- class.beasts_near: the same pick, for a leader asking for a hunter by
  -- level; three places at most, one herd one place.
  local class, o = world84({})
  local asked
  wb.tameable = function(yards) asked = yards return { { entry = 1, x = -100, y = 0, z = 0, distance = 100, level = 45, min_level = 44 },
                                                       { entry = 1, x = 300, y = 0, z = 5, distance = 300, level = 12, min_level = 11 },
                                                       { entry = 1, x = 0, y = 600, z = 7, distance = 600, level = 28, min_level = 27 },
                                                       { entry = 1, x = 20, y = 610, z = 7, distance = 611, level = 28, min_level = 27 },
                                                       { entry = 1, x = 0, y = -700, z = 9, distance = 700, level = 26, min_level = 25 },
                                                       { entry = 1, x = 750, y = 0, z = 1, distance = 750, level = 27, min_level = 26 } } end
  local function says(l) local t = {} for _, at in ipairs(l or {}) do t[#t + 1] = at.x .. " " .. at.y end return table.concat(t, ", ") end
  local got = class.beasts_near(o(5), 800, 30)
  expect(says(got) == "0 600, 0 -700, 750 0" and asked == 800,
         "a hunter of 30: three places within five levels, nearest first, one herd once, past nearer low and higher ones", says(got))
  expect(got[1].z == 7 and got[1].level == 28 and got[1].distance == 600, "each with its height, level and distance", got[1].z)
  got = class.beasts_near(o(5), 800, 14)
  expect(says(got) == "300 0", "a hunter of 14: the 11-12 ones only", says(got))
  got = class.beasts_near(o(5), 800)
  expect(got and got[1].y == 600, "no level given: ours (27)", says(got))
  got = class.beasts_near(o(5), 650, 30)
  expect(says(got) == "0 600, 300 0", "within 650 yards: the fitting place, then the lower ones", says(got))
  expect(class.beasts_near(o(5), 800, 8) == nil, "a hunter of 8: none he may tame", "a place")
  expect(memory.tame_far == nil, "nothing set aside by asking", tostring(memory.tame_far))
  wb.tameable = function() return nil end
  expect(class.beasts_near(o(5), 800, 30) == nil, "the client cannot say: nothing", "a place")
  wb.tameable = nil
  expect(class.beasts_near(o(5), 800, 30) == nil and class.beasts_near(o(5)) == nil and class.beasts_near(nil, 800) == nil, "no call, no yards, no observation: nothing, no error", "a place")
end
do
  -- Tamed: the new pet put on defensive.
  local class, o, pressed, moved, set_pet, mode = world84({})
  memory.no_pet, memory.no_call, memory.petless = true, true, 1
  set_pet("crab")
  for t = 2, 6 do class.rest(o(t)) end
  expect(mode() == "defensive" and memory.no_pet == nil, "tamed: the pet on defensive, calling allowed again", tostring(mode()))
end
-- The food by its item level against the pet's own level (petfood.benefit).
do
  local function meal(pet_level, mood, levels)
    inc, memory = { bars = false }, {}
    local presses, fed, items = {}, {}, {}
    for e, l in pairs(levels) do items[#items + 1] = { guid = tostring(e), entry = e } end
    table.sort(items, function(a, b) return a.entry < b.entry end)
    local none = function() return nil end
    wb = setmetatable({
      spell_count = function() return 1 end, spellbook = function() return { { id = 6991, name = "Feed Pet", level = 10 } } end,
      spell = function(i) return i == 6991 and { name = "Feed Pet", cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 0,
                                                 range_friend = 0, range_min = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
      item = function(e) return levels[e] and { class = 0, subclass = 5, item_level = levels[e] } end,
      pet = function() return "wolf", mood end, cooldown = function() return 0 end, mounted = function() return false end,
      auras = function() return {} end, combo_points = function() return 0 end,
      cast = function(id, g) fed[#fed + 1] = tonumber(g) table.insert(presses, 1, { id = #fed, spell = id, stage = "launched" }) return #fed end },
      { __index = function() return none end })
    local class = include("class")
    for t = 1, 12 do
      class.feed({ guid = "me", class = 3, tick = t, time = t / 4, level = pet_level, health = 250, max_health = 250, power = 300, max_power = 300,
                   power_type = 0, base_mana = 200, x = 0, y = 0, z = 0, in_combat = false, moving = false, presses = presses, auras = {},
                   units = { { guid = "wolf", entry = 99, level = pet_level, hostile = false, dead = false, health = 100, max_health = 100, x = 2, y = 0, z = 0, distance = 2, bearing = 0 } },
                   items = items })
    end
    return fed[1]
  end
  local petfood = include("petfood")
  expect(petfood.benefit(11, 5) == 17000 and petfood.benefit(10, 5) == 35000 and petfood.benefit(19, 5) == 8000 and petfood.benefit(20, 5) == 0,
         "a tick of the meal: whole within 5 levels, half within 10, a quarter within 14, then nothing")
  expect(meal(20, 1, { [12] = 5, [13] = 8, [14] = 15, [15] = 12 }) == 14, "a pet of 20: the food of item level 15, not 5, 8 or 12")
  expect(meal(20, 1, { [12] = 5 }) == nil, "a pet of 20 with only item level 5: nothing pressed, it gives nothing")
  expect(meal(20, 2, { [14] = 15, [16] = 16 }) == 14, "content: the hunter's best stays where another gives as much")
  expect(meal(20, 2, { [13] = 8, [16] = 16 }) == 16, "content, the other gives a quarter: the best is fed")
end
-- Inside a dungeon or a raid no beast is tamed or walked to, in sight or by
-- the spawn data; outside it is, and so on a client that cannot tell.
for _, k in ipairs({ { "dungeon", false }, { "raid", false }, { "world", true }, { nil, true } }) do
  for _, sight in ipairs({ true, false }) do
    local class, o, pressed, moved = world(false)
    memory.no_pet, memory.no_call, memory.petless = true, true, 1
    if k[1] then wb.map_kind = function() return k[1] end end
    local walks = 0
    wb.move_to = function() walks = walks + 1 end
    wb.tameable = function() return { { entry = 1, x = 29, y = 0, z = 0, distance = 29, level = 11, min_level = 10 } } end
    for t = 2, 60 do
      local ob = o(t) ob.map = 543
      if not sight then ob.units = {} end
      class.pet_errand(ob)
    end
    local did = #pressed + #moved + walks > 0
    expect(did == k[2], tostring(k[1]) .. (sight and ", a beast in sight: " or ", beasts by the spawn data: ") .. (k[2] and "goes for it" or "left alone"),
           table.concat(pressed, ", ") .. " | " .. table.concat(moved, ", ") .. " | " .. walks)
  end
end
-- A beast that attacks on sight is tamed from outside its notice (some twenty
-- yards at our level): never sent nearer than that, and pressed from there.
do
  local class, o, pressed = world(false)
  memory.no_pet, memory.no_call, memory.petless = true, true, 1
  local stop
  wb.approach = function(_, d) stop = d end
  local ob = o(2)
  local beast
  for _, u in ipairs(ob.units) do if u.guid == "lone" then beast = u end end
  ob.units = { beast }
  beast.x, beast.y, beast.z, beast.distance = 40, 0, 0, 40
  class.pet_errand(ob)
  expect(stop and stop > 20 and stop < 28, "the walk to a beast ends outside its notice, inside Tame Beast's reach", stop)
  ob = o(40) ob.units = { beast }
  beast.x, beast.distance = 26, 26
  class.pet_errand(ob)
  expect(table.concat(pressed, ","):find("Tame Beast", 1, true), "at 26 yards: Tame Beast is pressed", table.concat(pressed, ","))
end
-- A hunter made at its level, the level 10 quests never done: no Tame Beast.
-- It holds nobody up, and says so once.
do
  local keep = NAMES
  NAMES = { "Mend Pet", "Auto Shot", "Arcane Shot" }
  local class, o, pressed = world(false)
  NAMES = keep
  local said, held = {}, false
  wb.log = function(t) said[#said + 1] = t end
  for t = 1, 40 do held = class.pet_errand(o(t)) or held end
  expect(not held and #pressed == 0, "no Tame Beast in the book: no errand, nothing pressed", tostring(held) .. " " .. table.concat(pressed, ", "))
  expect(#said == 1 and said[1]:find("Tame Beast is not known", 1, true) ~= nil, "and said once", table.concat(said, " | "))
end
if bad > 0 then error("failed: " .. bad) end
