-- class.burn(obs, seconds): while a burn is on, every damage cooldown the
-- spellbook has is pressed as it comes ready, with the racials, both trinkets
-- that have a use, one damage elixir and, under 30% mana, a mana potion.
-- Outside a burn nothing is pressed. Against a stand-in.
local inc
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

-- how: class, book (names), items, mana (0..1), pet, auras (names on us), friends (units),
-- power (rage or energy as the client gives it), combo (points on the enemy)
local function world(how)
  inc, memory = { bars = false }, how.memory or {}
  local names, book, ids = {}, {}, {}
  local all = { "Fireball", "Auto Shot", "Shadow Bolt", "Smite", "Lightning Bolt", "Wrath" }
  for _, n in ipairs(how.book or {}) do all[#all + 1] = n end
  for i, n in ipairs(all) do names[500 + i] = n ids[n] = 500 + i book[i] = { id = 500 + i, name = n, level = 60, passive = n == "Stance Mastery" } end
  -- Use spells of items: 900.. trinkets and elixirs (an aura), 950.. give mana (effect 30).
  local USE = { [900] = "Mind Quickening", [901] = "Ephemeral Power", [902] = "PvP Trinket", [910] = "Greater Arcane Elixir", [911] = "Shadow Power", [912] = "Greater Agility",
                [950] = "Restore Mana", [951] = "Replenish Mana" }
  local KIND = { [13454] = { class = 0, subclass = 2, use_spell = 910 }, [13452] = { class = 0, subclass = 2, use_spell = 912 }, [9264] = { class = 0, subclass = 2, use_spell = 911 },
                 [13444] = { class = 0, subclass = 1, use_spell = 950 }, [8008] = { class = 0, subclass = 0, use_spell = 951 } }
  local pressed, used, logs, cool, presses = {}, {}, {}, {}, {}
  local now = 0
  local none = function() return nil end
  wb = setmetatable({
    spell_count = function() return #book end, spellbook = function() return book end,
    spell = function(i)
      local n = names[i] or USE[i]
      if not n then return nil end
      return { name = n, cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_friend = 40, range_min = 0,
               effects = { i >= 950 and 30 or 6, 0, 0 }, points = { i == 950 and 1800 or i == 951 and 1100 or 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } }
    end,
    creature = function() return { type = 7, rank = 0 } end, pet = function() return how.pet end, combo_points = function() return how.combo or 0 end,
    cooldown = function(id) return cool[id] and cool[id] > now and (cool[id] - now) / 4 or 0 end,
    mounted = function() return false end, channeling = none,
    auras = function(g) local t = {} if g == nil or g == "me" then for i, n in ipairs(how.auras or {}) do for id, name in pairs(names) do if name == n then t[#t + 1] = { spell = id, mine = true } end end end end return t end,
    item = function(e) local k = KIND[e] if not k then return nil end return { class = k.class, subclass = k.subclass, use_spell = k.use_spell, required_level = 1, sell_price = 1 } end,
    item_name = function(e) return "item " .. e end,
    items = function() return how.items or {} end,
    use_item = function(guid) used[#used + 1] = guid for _, it in ipairs(how.items or {}) do if it.guid == guid then local sp = it.use_spell or (KIND[it.entry] or {}).use_spell if sp then cool[sp] = now + 480 end end end return true end,
    cast = function(id, guid)
      pressed[#pressed + 1] = names[id] .. (guid and guid ~= "me" and guid ~= "foe" and " on " .. guid or "")
      if how.burns and how.burns[names[id]] then cool[id] = now + 720 end
      return #pressed
    end,
    log = function(t) logs[#logs + 1] = t end,
  }, { __index = function() return none end })
  local class = include("class")
  local foe = { guid = "foe", entry = 7, level = 60, hostile = true, dead = false, health = 90000, max_health = 100000, is_player = false, x = how.at or 20, y = 0, z = 0,
                distance = how.at or 20, bearing = 0, in_combat = true }
  local function o(t, mana)
    now = t
    local units = { foe }
    for _, f in ipairs(how.friends or {}) do units[#units + 1] = f end
    mana = mana or how.mana or 1
    return { guid = "me", class = how.class, tick = t, time = t / 4, level = 60, health = 3000, max_health = 3000, power = how.power or 4000 * mana, max_power = how.power and 1000 or 4000,
             power_type = how.class == 3 and 0 or 0, base_mana = 1000, x = 0, y = 0, z = 0, in_combat = true, units = units, auras = {}, presses = presses,
             items = {}, moving = false, party = {} }
  end
  return class, o, foe, pressed, used, logs
end
local function has(list, text) for _, v in ipairs(list) do if string.find(v, text, 1, true) then return true end end return false end
local function count(list, text) local n = 0 for _, v in ipairs(list) do if string.find(v, text, 1, true) then n = n + 1 end end return n end
local function burnt(logs) local t = {} for _, l in ipairs(logs) do local n = string.match(l, "^BURN: (.+)$") if n then t[#t + 1] = n end end return table.concat(t, ", ") end

-- A mage: what its book has, no more; nothing before the burn, nothing after.
do
  local cds = { ["Arcane Power"] = true, ["Combustion"] = true, ["Presence of Mind"] = true }
  local class, o, foe, pressed, used, logs = world({ class = 8, book = { "Arcane Power", "Combustion", "Presence of Mind" }, burns = cds })
  for t = 1, 20 do class.fight(o(t), foe) end
  expect(burnt(logs) == "" and not has(pressed, "Arcane Power"), "no burn: no cooldown pressed", table.concat(pressed, ", "))
  expect(class.burning(o(20)) == nil, "class.burning: nil outside one")
  class.burn(o(21), 15)
  expect(has(logs, "BURN on 15 s: pressing Arcane Power, Combustion, Presence of Mind"), "one line at the start, naming what will be pressed", logs[#logs])
  expect(class.burning(o(25)) == 14, "class.burning: the seconds left", class.burning(o(25)))
  for t = 22, 80 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Arcane Power, Combustion, Presence of Mind", "a mage in a burn: each cooldown it knows, once, in order", burnt(logs))
  expect(not has(pressed, "Icy Veins") and not has(pressed, "Mirror Image"), "what the book lacks is not pressed", table.concat(pressed, ", "))
  expect(has(pressed, "Fireball"), "and the rotation goes on between them", table.concat(pressed, ", "))
  -- Twelve minutes on: the cooldowns are back, the burn is long over.
  local before = #logs
  for t = 3000, 3040 do class.fight(o(t), foe) end
  expect(#logs == before, "the burn ended by time: ready again, not pressed", logs[#logs])
  -- A second call while one is on lengthens it and says nothing more.
  class.burn(o(4000), 10) class.burn(o(4004), 30)
  expect(count(logs, "BURN on") == 2 and class.burning(o(4004)) == 30, "called again while on: lengthened, no second line", count(logs, "BURN on"))
end
-- A mage with Icy Veins: Cold Snap after it, to have it again.
do
  local class, o, foe, pressed, used, logs = world({ class = 8, book = { "Icy Veins", "Cold Snap" }, burns = { ["Icy Veins"] = true, ["Cold Snap"] = true } })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Icy Veins, Cold Snap", "Icy Veins, then Cold Snap once it is cooling", burnt(logs))
end
-- A hunter: Rapid Fire and its racial; Bestial Wrath only with the pet out.
-- (The stand-in has no bow, so it fights in arm's reach: the enemy at 3 yards.)
do
  local cds = { ["Rapid Fire"] = true, ["Bestial Wrath"] = true, ["Berserking"] = true }
  local class, o, foe, pressed, used, logs = world({ class = 3, book = { "Rapid Fire", "Bestial Wrath", "Berserking" }, burns = cds, at = 3 })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Rapid Fire, Berserking", "a hunter with no pet out: Rapid Fire and the racial, no Bestial Wrath", burnt(logs))
  class, o, foe, pressed, used, logs = world({ class = 3, book = { "Rapid Fire", "Bestial Wrath", "Blood Fury" }, burns = { ["Rapid Fire"] = true, ["Bestial Wrath"] = true, ["Blood Fury"] = true }, pet = "pet", at = 3 })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Rapid Fire, Bestial Wrath, Blood Fury", "with its pet out: Bestial Wrath too", burnt(logs))
  -- Still walking up to the enemy: nothing is spent yet.
  class, o, foe, pressed, used, logs = world({ class = 3, book = { "Rapid Fire" }, burns = { ["Rapid Fire"] = true } })
  class.burn(o(1), 20)
  for t = 2, 30 do class.fight(o(t), foe) end
  expect(burnt(logs) == "", "the enemy not yet in reach: no cooldown spent on the walk", burnt(logs))
end
-- A warlock, a shaman, a druid.
do
  local class, o, foe, pressed, used, logs = world({ class = 9, book = { "Amplify Curse" }, burns = { ["Amplify Curse"] = true } })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Amplify Curse", "a warlock: Amplify Curse", burnt(logs))
  class, o, foe, pressed, used, logs = world({ class = 7, book = { "Elemental Mastery" }, burns = { ["Elemental Mastery"] = true } })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Elemental Mastery", "a shaman: Elemental Mastery", burnt(logs))
  class, o, foe, pressed, used, logs = world({ class = 11, book = {} })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(has(logs, "BURN on 20 s: pressing nothing we have") and burnt(logs) == "", "a druid with nothing new: says so, presses its rotation", logs[1])
end
-- A priest: Power Infusion on the party's caster with the most mana, ourselves with none; Inner Focus.
do
  local friends = { { guid = "lock", class = 9, is_player = true, hostile = false, dead = false, distance = 12, in_party = true, max_power = 5000, health = 1, max_health = 1, x = 0, y = 12, z = 0 },
                    { guid = "mage", class = 8, is_player = true, hostile = false, dead = false, distance = 15, in_party = true, max_power = 7000, health = 1, max_health = 1, x = 0, y = 15, z = 0 },
                    { guid = "rogue", class = 4, is_player = true, hostile = false, dead = false, distance = 5, in_party = true, max_power = 100, health = 1, max_health = 1, x = 5, y = 0, z = 0 } }
  local cds = { ["Power Infusion"] = true, ["Inner Focus"] = true }
  local class, o, foe, pressed, used, logs = world({ class = 5, book = { "Power Infusion", "Inner Focus" }, burns = cds, friends = friends })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(has(pressed, "Power Infusion on mage") and count(pressed, "Power Infusion") == 1 and has(pressed, "Inner Focus"), "a priest: Power Infusion on the mage, Inner Focus", table.concat(pressed, ", "))
  class, o, foe, pressed, used, logs = world({ class = 5, book = { "Power Infusion" }, burns = cds })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(count(pressed, "Power Infusion") == 1 and not has(pressed, "Power Infusion on"), "no caster of ours near: on ourselves", table.concat(pressed, ", "))
end
-- Four raid priests: each gives Power Infusion to a caster of its own group,
-- and the same one each time.
do
  local function unit(guid, class, party, mana, d) return { guid = guid, class = class, is_player = true, hostile = false, dead = false, distance = d or 12,
                                                             in_party = party, in_raid = true, max_power = mana, health = 1, max_health = 1, x = 0, y = d or 12, z = 0 } end
  local friends = { unit("other-mage", 8, false, 9000), unit("our-lock", 9, true, 5000), unit("our-mage", 8, true, 6000) }
  local class, o, foe, pressed, used, logs = world({ class = 5, book = { "Power Infusion" }, burns = {}, friends = friends })
  class.burn(o(1), 60)
  for t = 2, 30 do class.fight(o(t), foe) end
  expect(has(pressed, "Power Infusion on our-mage") and not has(pressed, "on other-mage"), "a caster of our own group before a richer one of another", table.concat(pressed, ", "))
  friends[3].max_power, friends[2].max_power = 100, 8000   -- the mage has spent its mana since
  local n = #pressed
  for t = 31, 60 do class.fight(o(t), foe) end
  local later = table.concat(pressed, ", ", n + 1)
  expect(later:find("Power Infusion on our-mage", 1, true) ~= nil and not later:find("on our-lock", 1, true), "the same one each time", later)
end
-- A class file's own M.burn is asked before the rows, and takes the tick when it presses.
do
  local class, o, foe, pressed, used, logs = world({ class = 8, book = { "Arcane Power" }, burns = { ["Arcane Power"] = true } })
  local mage = include("classes/mage")
  local asked, n = 0, 0
  mage.burn = function(c, e) asked = asked + 1 if asked <= 2 then return true end return false end
  for t = 1, 5 do class.fight(o(t), foe) end
  expect(asked == 0, "no burn: the class file's M.burn is not asked", asked)
  class.burn(o(6), 20)
  class.fight(o(7), foe) class.fight(o(8), foe)
  expect(asked == 2 and burnt(logs) == "", "a burn: asked first, and its press takes the tick", asked .. " / " .. burnt(logs))
  for t = 9, 20 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Arcane Power", "it has none: the rows after it", burnt(logs))
  mage.burn = nil
end
-- Called on every tick with the seconds left (a raid does): one line, one burn.
do
  local class, o, foe, pressed, used, logs = world({ class = 8, book = { "Arcane Power" }, burns = { ["Arcane Power"] = true } })
  for t = 1, 40 do class.burn(o(t), (41 - t) / 4) class.fight(o(t), foe) end
  expect(count(logs, "BURN on") == 1 and burnt(logs) == "Arcane Power", "called every tick: one line, each cooldown once", count(logs, "BURN on") .. " / " .. burnt(logs))
  for t = 41, 60 do class.fight(o(t), foe) end
  expect(class.burning(o(41)) == nil, "and it ends when the caller's seconds do", tostring(class.burning(o(41))))
end
-- Trinkets, the elixir, and mana.
do
  local items = { { guid = "t1", entry = 1, worn = true, inventory_type = 12, use_spell = 900 }, { guid = "t2", entry = 2, worn = true, inventory_type = 12, use_spell = 901 },
                  { guid = "ring", entry = 3, worn = true, inventory_type = 11, use_spell = 901 }, { guid = "e1", entry = 13454 }, { guid = "p1", entry = 13444 }, { guid = "gem", entry = 8008 } }
  local class, o, foe, pressed, used, logs = world({ class = 8, items = items })
  for t = 1, 10 do class.fight(o(t), foe) end
  expect(#used == 0, "no burn: no trinket, elixir or potion", table.concat(used, " "))
  class.burn(o(11), 30)
  for t = 12, 100 do class.fight(o(t), foe) end
  expect(table.concat(used, " ") == "t1 t2 e1", "a burn: both trinkets, then the elixir, each once; not the ring, no potion at full mana", table.concat(used, " "))
  for t = 101, 110 do class.fight(o(t, 0.25), foe) end
  expect(table.concat(used, " ") == "t1 t2 e1 p1", "mana at 25%: the potion that gives most", table.concat(used, " "))
  for t = 111, 125 do class.fight(o(t, 0.2), foe) end
  expect(table.concat(used, " ") == "t1 t2 e1 p1 gem", "still low and the potion cooling: the gem", table.concat(used, " "))
  expect(has(logs, "BURN: mana at 25%: item 13444"), "each said as pressed", logs[#logs])
  -- A way-out trinket is left alone.
  class, o, foe, pressed, used, logs = world({ class = 8, items = { { guid = "pvp", entry = 4, worn = true, inventory_type = 12, use_spell = 902 } } })
  class.burn(o(1), 20)
  for t = 2, 60 do class.fight(o(t), foe) end
  expect(#used == 0, "a trinket whose use is a way out: not spent on a burn", table.concat(used, " "))
  -- Low on mana outside a burn: nothing here drinks.
  class, o, foe, pressed, used, logs = world({ class = 8, items = items })
  for t = 1, 40 do class.fight(o(t, 0.2), foe) end
  expect(#used == 0, "mana at 20% outside a burn: no potion from this", table.concat(used, " "))
end
-- A memory of another shape, and calls with nothing: no burn, no error.
do
  local class, o, foe, pressed, used, logs = world({ class = 8, book = { "Arcane Power" }, burns = { ["Arcane Power"] = true }, memory = { burn = 7 } })
  for t = 1, 20 do class.fight(o(t), foe) end
  expect(burnt(logs) == "", "memory.burn a number: no burn, no error", burnt(logs))
  memory.burn = { on = "x" }
  for t = 21, 40 do class.fight(o(t), foe) end
  expect(burnt(logs) == "" and class.burning(o(40)) == nil, "memory.burn of another shape: no burn, no error", burnt(logs))
  expect(class.burn(nil, 10) == false and class.burn(o(41)) == false and class.burn(o(41), 0) == false, "no observation or no seconds: nothing started")
  -- One begun before a restart of the clock (the tick is lower now) is over.
  memory.burn = { on = 5000, till = 5400 }
  for t = 50, 70 do class.fight(o(t), foe) end
  expect(burnt(logs) == "", "a burn from a later tick than now: over", burnt(logs))
end
-- A shadow priest in a party casts through a burn; one that heals keeps its mana rule.
do
  local friends = { { guid = "tank", class = 1, is_player = true, hostile = false, dead = false, distance = 10, in_party = true, max_power = 100, health = 5000, max_health = 5000, x = 0, y = 10, z = 0 } }
  local class, o, foe, pressed, used, logs = world({ class = 5, book = { "Shadowform", "Mind Blast" }, friends = friends, mana = 0.5 })
  for t = 1, 40 do class.fight(o(t), foe) end
  expect(not has(pressed, "Mind Blast") and not has(pressed, "Smite"), "a priest in a party at half mana, no burn: no damage spell, as before", table.concat(pressed, ", "))
  class.burn(o(41), 20)
  for t = 42, 80 do class.fight(o(t), foe) end
  expect(has(pressed, "Mind Blast"), "a shadow priest in a burn: casts through it", table.concat(pressed, ", "))
  class, o, foe, pressed, used, logs = world({ class = 5, book = { "Mind Blast" }, friends = friends, mana = 0.5 })
  class.burn(o(1), 20)
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(not has(pressed, "Mind Blast") and not has(pressed, "Smite"), "a priest without Shadowform in a burn: its mana is still for heals", table.concat(pressed, ", "))
end
-- The melee classes: the enemy at 3 yards.
do
  -- A warrior in Battle Stance with Stance Mastery: Berserker Stance, then Recklessness, then the rows.
  local cds = { ["Recklessness"] = true, ["Death Wish"] = true, ["Bloodrage"] = true, ["Berserker Rage"] = true }
  local book = { "Recklessness", "Death Wish", "Bloodrage", "Berserker Rage", "Battle Stance", "Berserker Stance", "Defensive Stance", "Stance Mastery", "Heroic Strike" }
  local class, o, foe, pressed, used, logs = world({ class = 1, book = book, burns = cds, at = 3, power = 300, auras = { "Battle Stance" } })
  class.burn(o(1), 20)
  expect(has(logs, "Bloodrage, Berserker Rage, Death Wish"), "a warrior: the first line names its rows", logs[#logs])
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(has(pressed, "Berserker Stance") and not has(pressed, "Recklessness"), "Recklessness wants Berserker Stance: the stance is pressed first", table.concat(pressed, ", "))
  expect(has(pressed, "Death Wish") and has(pressed, "Bloodrage") and has(pressed, "Berserker Rage"), "and Death Wish, Bloodrage and Berserker Rage from the rows", burnt(logs))
  -- In the stance already: Recklessness itself.
  class, o, foe, pressed, used, logs = world({ class = 1, book = book, burns = cds, at = 3, power = 300, auras = { "Berserker Stance" } })
  class.burn(o(1), 20)
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(count(pressed, "Recklessness") == 1 and has(logs, "BURN: Recklessness"), "in Berserker Stance: Recklessness, once", table.concat(pressed, ", "))
  -- Tanking: no Death Wish, no Recklessness, no leaving the stance.
  class, o, foe, pressed, used, logs = world({ class = 1, book = book, burns = cds, at = 3, power = 300, auras = { "Defensive Stance" },
    friends = { { guid = "heal", class = 5, is_player = true, hostile = false, dead = false, distance = 12, in_party = true, max_power = 5000, health = 1, max_health = 1, x = 0, y = 12, z = 0 } } })
  class.burn(o(1), 20)
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(not has(pressed, "Death Wish") and not has(pressed, "Recklessness") and not has(pressed, "Berserker Stance"), "a warrior tanking: neither Death Wish nor Recklessness, and its stance kept", table.concat(pressed, ", "))
  expect(has(pressed, "Bloodrage") and has(pressed, "Berserker Rage"), "but Bloodrage and Berserker Rage, which cost it no armour", table.concat(pressed, ", "))
  -- A rogue: the rows; Cold Blood only with the points of a full Eviscerate.
  local rb = { "Adrenaline Rush", "Blade Flurry", "Cold Blood", "Sinister Strike", "Eviscerate" }
  local rc = { ["Adrenaline Rush"] = true, ["Blade Flurry"] = true, ["Cold Blood"] = true }
  class, o, foe, pressed, used, logs = world({ class = 4, book = rb, burns = rc, at = 3, power = 30, combo = 1 })
  class.burn(o(1), 20)
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(has(pressed, "Adrenaline Rush") and has(pressed, "Blade Flurry") and not has(pressed, "Cold Blood"), "a rogue at one point: Adrenaline Rush and Blade Flurry, Cold Blood kept", table.concat(pressed, ", "))
  class, o, foe, pressed, used, logs = world({ class = 4, book = rb, burns = rc, at = 3, power = 90, combo = 5 })
  class.burn(o(1), 20)
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(count(pressed, "Cold Blood") == 1 and has(pressed, "Eviscerate"), "at five points: Cold Blood, once, and the Eviscerate it is for", table.concat(pressed, ", "))
  expect(not has(pressed, "Adrenaline Rush"), "with energy to spare: no Adrenaline Rush yet", table.concat(pressed, ", "))
  class, o, foe, pressed, used, logs = world({ class = 4, book = rb, burns = rc, at = 3, power = 90, combo = 5 })
  for t = 1, 40 do class.fight(o(t), foe) end
  expect(not has(pressed, "Cold Blood"), "no burn: Cold Blood is not pressed", table.concat(pressed, ", "))
  -- A paladin.
  class, o, foe, pressed, used, logs = world({ class = 2, book = { "Avenging Wrath", "Righteous Fury" }, burns = { ["Avenging Wrath"] = true }, at = 3, auras = { "Righteous Fury" } })
  class.burn(o(1), 20)
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(burnt(logs) == "Avenging Wrath", "a paladin, tanking or not: Avenging Wrath", burnt(logs))
  -- A melee elixir.
  class, o, foe, pressed, used, logs = world({ class = 4, at = 3, power = 90, items = { { guid = "m1", entry = 13452 } } })
  class.burn(o(1), 20)
  for t = 2, 40 do class.fight(o(t), foe) end
  expect(table.concat(used, " ") == "m1", "a rogue carrying Elixir of the Mongoose drinks it, once", table.concat(used, " "))
end
if bad > 0 then error(bad .. " wrong") end
