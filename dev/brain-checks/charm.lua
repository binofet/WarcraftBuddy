-- A second enemy held, by a warlock's Succubus (dungeon/hold.lua, class.pet_hold):
-- Seduction by order, on a humanoid nobody strikes, beside the mage's sheep.
-- (Until 26 Dec 2026 she cast it by herself at whom all were striking: the held
-- one was struck after 0.43 s in the middle of 198.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { [118] = "Polymorph", [6358] = "Seduction", [686] = "Shadow Bolt", [348] = "Immolate" }
local kind, held, book, cast, petcast, bar, PET = 7, {}, {}, {}, {}, nil, "F140000000000009"
local function fresh(name)
  for k in pairs(inc) do inc[k] = nil end
  held, cast, petcast = {}, {}, {}
  wb = setmetatable({ name = name, log = function(t) if SAY then SAY(t) end end, keep = function() return true end, kept = none,
    spellbook = function() return book end, spell_count = function() return #book end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = kind, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, auras = function(g) return held[g] and { { spell = held[g] } } or {} end,
    spell = function(id)
      return NAMES[id] and { name = NAMES[id], cost = id == 6358 and 0 or 75, cost_percent = id == 6358 and 24 or 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
        range_friend = 40, effects = { id == 9474 and 10 or 6, 0, 0 }, points = { 400, 0, 0 }, auras = { id == 348 and 3 or 0, 0, 0 }, targets = { 0, 0, 0 } } or nil
    end,
    cast = function(id, g) cast[#cast + 1] = { id = id, on = g } return true end,
    pet = function() return bar and PET or nil end, pet_spells = function() return bar or {} end, pet_attack = function(g) petcast[#petcast + 1] = "attack " .. g end,
    pet_cast = function(id, g) petcast[#petcast + 1] = id .. " " .. g end, pet_autocast = none, pet_mode = none, pet_follow = none,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside = "used", true
end
local function foe(i, x, target)
  return { guid = "F130001CB700000" .. i, entry = 7351, name = "Cultist", hostile = true, dead = false, is_player = false, health = 3700, max_health = 3700,
    x = x, y = 0, z = 0, distance = x, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x80000, target = target }
end


local function id(i) return foe(i, 1).guid end
-- The leader: n on us; mage: 1 there, 0 none, "dead"; warlock: his word (3 a Succubus).
-- `at(o, tick)`: what changes on the way.
local function leader(n, mage, warlock, at, ticks)
  book, bar = {}, nil
  fresh("Degdan")
  on_input("instance rfd")
  memory.on_map, memory.arrived, memory.shop = 129, 0, false
  memory.woke, memory.inside = "used", true
  memory.phase, memory.stop, memory.since = "fight", 2, 1000
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  local ME, seen, last = "0000000000000300", {}, nil
  FOUGHT = {}
  wb.attack = function(g) FOUGHT[g] = true return true end
  wb.tell = function(_, t) if string.sub(t, 1, 3) == "st " then last = string.match(t, "(%S+)$") end end
  for tick = 1, ticks or 24 do
    local t = tick + 1000
    local o = { tick = t, time = t / 4, guid = ME, map = 129, x = 0, y = 0, z = 0, facing = 0, health = 1845, max_health = 1845, power = 300, max_power = 1000,
      power_type = 1, level = 37, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
      in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.fighting = memory.fighting or o.time - 5
    memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
    for i = 1, n do
      o.units[i] = foe(i, 2 + i, ME)
      if held[id(i)] == 6358 or held[id(i)] == 118 then o.units[i].target, o.units[i].unit_flags = nil, 0xC0000 end
    end
    memory.now = o.time
    for i, name in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      local dead = name == "Degzan" and mage == "dead"
      o.party[i] = { name = name, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5, x = -5, y = 0, z = 0,
        health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, level = 37, dead = false }
      on_message(name, string.format("hi 129 %s %d 0 %d 1 0 0 - 0", name == "Degmir" and "healer" or "dps", dead and 1 or 0,
        name == "Degzan" and mage ~= 0 and 1 or name == "Degvar" and (at and at.word and at.word(tick) or warlock) or 0))
    end
    if at and at.before then at.before(o, tick) end
    decide(o)
    seen[#seen + 1] = { charmed = memory.charmed, sleeper = memory.sleeper, target = memory.target }
    if memory.charmed and memory.charmed == memory.target then return { clash = true }, seen, last end
  end
  return { charmed = memory.charmed, sleeper = memory.sleeper, target = memory.target }, seen, last
end
local r, seen, last = leader(4, 1, 3)
expect(r.charmed and r.sleeper and r.charmed ~= r.sleeper and r.charmed ~= r.target and r.sleeper ~= r.target, "four, a mage and a Succubus: two different ones, neither the one we strike", tostring(r.charmed) .. " " .. tostring(r.sleeper))
expect(last == r.charmed, "told to the others at the end of st", last)
r = leader(3, 1, 3)
expect(r.sleeper and not r.charmed, "three: the mage's alone", r.charmed)
r = leader(3, "dead", 3)
expect(r.charmed and not r.sleeper, "three, the mage dead: the warlock's alone", tostring(r.charmed) .. " " .. tostring(r.sleeper))
r = leader(4, 1, 0)
expect(r.sleeper and not r.charmed, "no Succubus out: nobody charmed", r.charmed)
kind = 1
r = leader(4, 1, 3)
expect(r.sleeper and not r.charmed, "beasts: the mage's alone", r.charmed)
kind = 7
r = leader(4, 0, 3, { before = function() for i = 1, 4 do held[id(i)] = 348 end end })
expect(not r.charmed, "burning, all of them: nobody", r.charmed)
r, seen = leader(4, 1, 3, { word = function(tick) return tick < 12 and 3 or 0 end })
expect(seen[8].charmed and not r.charmed, "the Succubus dies: let go", r.charmed)
r, seen = leader(4, 0, 3, nil, 60)
local first = seen[8].charmed
expect(first and seen[60].charmed ~= first, "eight seconds without the hold: that one no more", tostring(seen[60].charmed))
r, seen = leader(4, 0, 3, { before = function(o) if memory.charmed then held[memory.charmed] = 6358 end end }, 60)
expect(seen[8].charmed and seen[60].charmed == seen[8].charmed, "held, and so out of the fight's list: kept", tostring(seen[60].charmed))
for _, odd in ipairs({ { 7, {} }, { {}, "x" } }) do
  local ok, err = pcall(leader, 4, 0, 3, { before = function(_, tick) if tick == 1 then memory.charmed, memory.charmed_at, memory.pet_holds = odd[1], odd[2], odd[2] end end })
  expect(ok, "remembered in another shape: no error", err)
end
-- The others gone, the charmed one held and in no list: fought at last.
r, seen = leader(4, 0, 3, { before = function(o, tick)
  if memory.charmed and tick < 20 then held[memory.charmed] = 6358 end
  if tick >= 20 then for i = #o.units, 1, -1 do if not held[o.units[i].guid] then table.remove(o.units, i) end end end
end }, 40)
expect(seen[15].charmed and memory.target == seen[15].charmed and not memory.charmed, "alone at the end, held: fought", tostring(memory.target))

-- The same, the healer dry: she holds it on; mana back, or no more of hers: fought.
local function dry(back, gone, gap)
  return leader(4, 0, 3, { word = function(tick) return gone and tick >= gone and 0 or 3 end, before = function(o, tick)
    local c = memory.charmed or KEPT
    KEPT = c
    if tick >= 20 then
      o.party[1].power = tick >= back and 900 or 90
      for i = #o.units, 1, -1 do if o.units[i].guid ~= c then table.remove(o.units, i) end end
    end
    if c then held[c] = not (gone and tick >= gone) and not (gap and tick >= gap[1] and tick < gap[2]) and 6358 or nil end
    for _, u in ipairs(o.units) do if u.guid == c and not held[c] then u.target, u.unit_flags = "0000000000000300", 0x80000 elseif u.guid == c then u.target, u.unit_flags = nil, 0xC0000 end end
  end }, 70)
end
r, seen = dry(999)
expect(seen[70].charmed and seen[70].charmed == seen[15].charmed and memory.fighting and not FOUGHT[KEPT], "the healer dry: held on, the fight not over", tostring(seen[70].charmed))
KEPT = nil
r, seen = dry(999, nil, { 40, 50 })
expect(seen[70].charmed and not FOUGHT[KEPT], "between two holds, awake for a moment: still hers", tostring(seen[70].charmed))
KEPT = nil
r, seen = dry(45)
expect(seen[40].charmed and not seen[60].charmed and memory.target == KEPT, "the healer has mana again: fought", tostring(memory.target))
KEPT = nil
r, seen = dry(999, 45)
expect(seen[40].charmed and not seen[60].charmed and FOUGHT[KEPT], "the Succubus can no more: fought, the healer dry or not", tostring(memory.target))
KEPT = nil
r, seen = dry(999, nil, { 25, 99 })
expect(seen[30].charmed and not seen[70].charmed and FOUGHT[KEPT], "eight seconds without the hold: fought", tostring(memory.target))

-- The trial: with the sheep asleep a second one at two others on us; "turns": every other fight.
local function trial(word, n, mage, pulls, run)
  return leader(n, mage, 3, { before = function(_, tick)
    if tick == 1 then on_input(word) memory.run.pulls, memory.run.n = pulls or 5, run or 1 end
    if memory.sleeper then held[memory.sleeper] = 118 end
  end })
end
r = trial("charm off", 3, 1)
expect(r.sleeper and not r.charmed and memory.charm_note.two > 0, "three with the sheep, no trial: the sheep alone, and counted", r.charmed)
r = trial("charm early", 3, 1)
expect(r.sleeper and r.charmed and r.charmed ~= r.sleeper and r.charmed ~= r.target, "the trial: one asleep, one charmed, one struck", r.charmed)
r = trial("charm early", 2, 0)
expect(not r.charmed, "the trial, two and no sheep: nobody", r.charmed)
local a, b2, c2 = trial("charm turns", 3, 1, 5, 1).charmed, trial("charm turns", 3, 1, 6, 1).charmed, trial("charm turns", 3, 1, 5, 2).charmed
expect(a and not b2 and not c2, "by turns: one fight, not the next, and the other way round in the next run", tostring(a) .. " " .. tostring(b2) .. " " .. tostring(c2))
-- A death in such a fight ends it, one in the other kind does not; and the run's line says it was on.
local function dies(pulls)
  leader(3, 1, 3, { before = function(_, tick)
    if tick == 1 then on_input("charm turns") memory.run.pulls, memory.run.n = pulls, 1 end
    if memory.sleeper then held[memory.sleeper] = 118 end
    if tick == 20 then on_message("Degbel", "hi 129 dps 1 0 0 1 0 0 - 0") end
  end })
  return memory.charm_trial, include("hold").run_word(memory.run), memory.run.deaths
end
local on, word2, deaths = dies(5)
expect(not on and word2 == " charm_trial=1" and deaths == 1, "a death in a fight of the trial: off, and the run's line keeps it", tostring(on) .. word2 .. " " .. tostring(deaths))
on, word2, deaths = dies(6)
expect(on == "turns" and word2 == " charm_trial=0" and deaths == 1, "a death in a fight played as before: goes on", tostring(on) .. word2 .. " " .. tostring(deaths))
leader(3, 1, 3)
expect(include("hold").run_word(memory.run) == "", "no trial: the run's line as it was", include("hold").run_word(memory.run))
expect(not include("hold").trial("charmed") and not include("hold").trial("charm x"), "another word: not ours")

-- Her cast runs to its end and nothing is on it: twice on one kind, and that kind is no more
-- named. `how`: "lands", "stopped", "failed" (at its very end), "struck" (its health falls as the cast ends), nil: nothing.
local KEEP
local function casts(how, ticks)
  KEEP, LAUNCHED = nil, nil
  local at
  local r, s, l = leader(4, 0, 3, { before = function(o, tick)
    wb.kept = function() return KEEP end
    wb.keep = function(k) KEEP = k return true end
    local c = memory.charmed
    if not c then at = nil return end
    at = at or tick
    local n = (tick - at) % 12                      -- 6 ticks of cast, then as long again before the next
    local pet = { guid = PET, entry = 1863, name = "Succubus", hostile = false, is_player = false, dead = false, health = 900, max_health = 900, power = 2000, max_power = 2738, power_type = 0,
      x = 2, y = 0, z = 0, distance = 2, unit_flags = 0x8 }
    if n < (how == "stopped" and 3 or 6) and not held[c] then pet.casting_spell, pet.cast_remaining, pet.target = 6358, 1.5 - n * 0.25, c end
    if n == 6 and how == "lands" then held[c] = 6358 end
    if n == (how == "late" and 7 or 6) and how ~= "failed" and how ~= "stopped" then LAUNCHED = o.time end
    wb.casts = function(g, seconds)
      local ago = LAUNCHED and o.time - LAUNCHED
      return g == PET and ago and ago <= seconds and { { spell = 6358, name = "Seduction", went = true, cast_time = 1.5, ago = ago } } or {}
    end
    if how == "struck" and n >= 6 then for _, u in ipairs(o.units) do if u.guid == c then u.health = 3600 end end end
    o.units[#o.units + 1] = pet
  end }, ticks or 60)
  return r, s, KEEP and KEEP.uncharmed and KEEP.uncharmed["7351"]
end
local kept
r, seen, kept = casts(nil)
expect(seen[8].charmed and not r.charmed and kept == "Cultist", "nothing came of it, twice: its kind is not named again, and kept", tostring(r.charmed) .. " " .. tostring(kept))
r, seen, kept = casts("late")
expect(kept == "Cultist", "the server's word a tick after the client's clock: counted all the same", kept)
r, seen, kept = casts(nil, 14)
expect(r.charmed and not kept, "once: may be a miss, still named", tostring(kept))
for _, how in ipairs({ "lands", "stopped", "failed", "struck" }) do
  r, seen, kept = casts(how)
  expect(not kept, "her cast " .. how .. ": nothing learned", kept)
end
for _, odd in ipairs({ 7, "x", { began = "x" } }) do
  local ok, err = pcall(leader, 4, 0, 3, { before = function(_, tick) if tick == 1 then memory.charm_cast, memory.uncharmed_missed, memory.uncharmed_kinds = odd, odd, 5 end end })
  expect(ok, "what it remembers in another shape: no error", err)
end

-- The warlock: the first is struck, the second for his Succubus.
local MANA
local function warlock(demon, name, charmed, ticks, on)
  book = { { id = 686, name = "Shadow Bolt", level = 1 } }
  bar = demon
  fresh("Degvar")
  held[id(2)] = on
  local LEAD = "0000000000000401"
  local words
  for tick = 1, ticks or 6 do
    local t = tick + 2000
    local o = { tick = t, time = t / 4, guid = "0000000000000403", map = 129, x = 0, y = 0, z = 0, facing = 0, health = 1178, max_health = 1178, power = 2500, max_power = 2824,
      power_type = 0, base_mana = 800, level = 37, class = 9, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
      objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1], o.units[2] = foe(1, 14, LEAD), foe(2, 15, LEAD)
    o.units[3] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 13, y = 1, z = 0, distance = 13, health = 1845, max_health = 1845 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 3, in_view = true, online = true, distance = 13, x = 13, y = 1, z = 0, health = 1845, max_health = 1845,
      power = 300, max_power = 1000, power_type = 1, level = 37, dead = false }
    if ONLY then table.remove(o.units, 1) o.party[1].unit = 2 end
    if MANA then o.units[4] = { guid = PET, entry = 1863, name = "Succubus", hostile = false, dead = false, health = 900, max_health = 900, power = tick == 1 and 2700 or MANA, max_power = 2738,
      power_type = 0, x = 2, y = 0, z = 0, distance = 2, unit_flags = 0x8, is_player = false } end
    memory.now = o.time
    on_message("Degdan", string.format("st fight 129 13.0 1.0 0.0 %s 13.0 0.0 0.0 none 0 0 0%s", id(1), charmed and " " .. charmed or ""))
    decide(o)
    words = include("hold").word(o)
  end
  local s = table.concat(petcast, ", ")
  local struck = {}
  for _, c in ipairs(cast) do struck[tostring(c.on)] = true end
  return s, words, struck[id(2)]
end
local SUCCUBUS = { { id = 6358, name = "Seduction", autocast = false }, { id = 7814, name = "Lash of Pain", autocast = true } }
local s, word, struck = warlock(SUCCUBUS, nil, id(2))
expect(s == "6358 " .. id(2) and word == 3 and not struck, "told once to seduce the one named, sent at nobody else", s .. " / " .. tostring(word))
s = warlock(SUCCUBUS, nil, id(2), 6, 6358)
expect(s == "", "held already: not again, and sent at nobody", s)
s = warlock(SUCCUBUS, nil, "none")
expect(string.find(s, "attack " .. id(1), 1, true) and not string.find(s, "6358", 1, true), "nobody named: she strikes what we strike", s)
s = warlock(SUCCUBUS, nil, nil)
expect(string.find(s, "attack " .. id(1), 1, true) ~= nil, "a leader who says no such word: the same", s)
s, word = warlock({ { id = 3110, name = "Firebolt", autocast = true } }, nil, id(2))
expect(string.find(s, "attack " .. id(1), 1, true) and word == 0, "an imp: he says 0, and it strikes", s .. " / " .. tostring(word))
ONLY = true
s, word, struck = warlock(SUCCUBUS, nil, id(2))
expect(s == "6358 " .. id(2) and not struck, "only the charmed one left, awake: told again, and not struck by us", s)
s, word, struck = warlock(SUCCUBUS, nil, "none")
expect(struck and string.find(s, "attack " .. id(2), 1, true), "only that one, and let go: struck", s)
ONLY = false
MANA = 300
local said = {}
SAY = function(t) said[#said + 1] = t end
s, word = warlock(SUCCUBUS, nil, id(2), 20)
expect(word == 0 and string.find(s, "attack " .. id(1), 1, true) and select(2, string.gsub(s, "6358", "")) == 1, "her mana gone: he says 0, and she strikes what we strike", s .. " / " .. tostring(word))
expect(string.find(table.concat(said, "|"), "Succubus: no Seduction to offer, 300 of 658 mana", 1, true), "and his log says why", table.concat(said, "|"))
said = {}
leader(2, 0, 3)
expect(memory.charm_note and memory.charm_note.offered > 0 and memory.charm_note.few > 0 and memory.charm_note.named == 0, "two on us: the leader counts why nobody is named", memory.charm_note and memory.charm_note.few)
include("hold").told({ time = 1, tick = 1 }, function(_, t) said[#said + 1] = t end)
expect(string.find(said[#said] or "", " ticks on offer, one named already in 0, asked in ", 1, true) and not memory.charm_note, "said once at the end of the fight", said[#said])
leader(4, 0, 3)
local n = memory.charm_note
expect(n and n.named == 1 and n.had > 0 and n.offered == n.had + n.asked, "one named early: the ticks after are counted as that", n and n.offered .. " " .. n.had .. " " .. n.asked)
s, word = warlock(SUCCUBUS, nil, id(2), 20, 6358)
expect(word == 3 and s == "", "her mana gone while she holds: still 3, and left at it", s .. " / " .. tostring(word))
-- The healer heals on while the last one is held (Bolvar's scene, reading PR 1649: it pressed nothing).
local function healer(what, mana, named)
  book = { { id = 2061, name = "Flash Heal", level = 20 }, { id = 2054, name = "Heal", level = 16 }, { id = 139, name = "Renew", level = 8 }, { id = 686, name = "Smite", level = 1 } }
  NAMES[2061], NAMES[2054], NAMES[139] = "Flash Heal", "Heal", "Renew"
  bar = nil
  fresh("Degmir")
  local sp = wb.spell
  wb.spell = function(id) local f = sp(id) if f and (id == 2061 or id == 2054) then f.effects = { 10, 0, 0 } end if f and id == 139 then f.auras = { 8, 0, 0 } end return f end
  local LEAD, ME = "0000000000000401", "0000000000000402"
  if what == "held" then held[id(2)] = 6358 end
  for tick = 1, 24 do
    local t = tick + 2000
    local o = { tick = t, time = t / 4, guid = ME, map = 129, x = 0, y = 0, z = 0, facing = 0, health = 500, max_health = 1178, power = mana, max_power = 2824,
      power_type = 0, base_mana = 800, level = 37, class = 5, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
      objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    o.units[1] = foe(2, 5, what ~= "held" and ME or nil)
    if what == "held" then o.units[1].unit_flags = 0xC0000 end
    o.units[2] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 13, y = 1, z = 0, distance = 13, health = 500, max_health = 1845 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = 2, in_view = true, online = true, distance = 13, x = 13, y = 1, z = 0, health = 500, max_health = 1845,
      power = 300, max_power = 1000, power_type = 1, level = 37, dead = false }
    memory.now = o.time
    on_message("Degdan", string.format("st fight 129 13.0 1.0 0.0 %s 13.0 0.0 0.0 none 0 0 0 %s", id(1), named and id(2) or "none"))
    decide(o)
  end
  local n = {}
  for _, c in ipairs(cast) do local k = (NAMES[c.id] or c.id) .. (c.on == LEAD and "@tank" or c.on == ME and "@me" or "@foe") n[k] = (n[k] or 0) + 1 end
  return n["Flash Heal@tank"] or 0
end
expect(healer("held", 800, true) > 0, "the last one held, the tank hurt: healed")
expect(healer("awake", 800, true) > 0, "the same, awake between two holds: healed")
expect(not include("hold").alone({}, "none") and include("hold").alone({}, id(2)), "the leader names nobody: no such fight")
if bad > 0 then error("failed: " .. bad) end
