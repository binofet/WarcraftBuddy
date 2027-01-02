-- A second enemy banished, by a warlock's own spell: through the same place as the charmed
-- one (charm.lua), for demons and elementals. The scene is Archaedas's (Uldaman, dga-ulda-pk4,
-- 27 Dec 2026, a wipe with him at 8%): two Vault Warders of 5,836 health join the small ones.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local NAMES = { [118] = "Polymorph", [6358] = "Seduction", [686] = "Shadow Bolt", [348] = "Immolate", [710] = "Banish", [2061] = "Flash Heal" }
local HEALTH = {}
local kind, held, book, cast, petcast, bar, PET = 4, {}, {}, {}, {}, nil, "F140000000000009"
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
  return { guid = "F130001CB700000" .. i, entry = 7351, name = "Cultist", hostile = true, dead = false, is_player = false, health = HEALTH[i] or 3700, max_health = HEALTH[i] or 3700,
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
      if held[id(i)] == 6358 or held[id(i)] == 118 or held[id(i)] == 710 then o.units[i].target, o.units[i].unit_flags = nil, 0xC0000 end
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
local A, B = nil, nil
local r, seen, last = leader(4, 0, 4)
expect(r.charmed and r.charmed ~= r.target and last == r.charmed, "four elementals, a warlock who can banish: one named, not the one we strike, and told", r.charmed)
r = leader(4, 0, 3)
expect(not r.charmed, "only a Succubus: no elemental named", r.charmed)
r = leader(2, 0, 4)
expect(not r.charmed, "two: nobody", r.charmed)
HEALTH = { 349, 349, 5836, 349, 5836 }
r = leader(5, 0, 5)
expect(r.charmed and (r.charmed == id(3) or r.charmed == id(5)) and r.charmed ~= r.target, "among small ones: a Vault Warder", r.charmed)
HEALTH = { 349, 349, 349, 349 }
r = leader(4, 0, 4)
expect(not r.charmed, "small ones only: nobody", r.charmed)
HEALTH = {}
kind = 7
r = leader(4, 0, 4)
expect(not r.charmed, "humanoids, only a Banish: nobody", r.charmed)
r = leader(4, 0, 5)
expect(r.charmed, "humanoids, a Succubus too: charmed", r.charmed)
kind = 4
-- Between two Banishes: a heavier one has come.
HEALTH = { [3] = 3000, [4] = 3000, [5] = 5836, [2] = 3000, [1] = 3000 }
local first
r, seen = leader(5, 0, 4, { before = function(o, tick)
  if tick < 10 then table.remove(o.units, 5) end
  first = first or memory.charmed
  if first then held[first] = tick < 20 and 710 or nil end
end }, 40)
expect(first and seen[18].charmed == first and r.charmed == id(5), "the first runs out and a heavier one is there: that one now", tostring(seen[18].charmed) .. " " .. tostring(r.charmed))
r, seen = leader(4, 0, 4, { before = function(o, tick) if memory.charmed then held[memory.charmed] = tick % 20 < 14 and 710 or nil end end }, 60)
expect(seen[8].charmed and r.charmed == seen[8].charmed, "nobody heavier: the same again", tostring(r.charmed))
HEALTH = {}

-- Never struck while it lasts, by the leader; and never the target.
r, seen = leader(4, 0, 4, { before = function(o, tick) if memory.charmed then held[memory.charmed] = 710 end end }, 80)
local clean = r.charmed ~= nil and not FOUGHT[r.charmed]
for _, s in ipairs(seen) do if s.charmed and s.target == s.charmed then clean = false end end
expect(clean, "banished for twenty seconds beside three others: never the target, never struck", r.charmed)

-- Learned from the warlock's own casts: twice nothing on one kind. He strikes the first one the
-- while, so his own target says nothing of whom he banishes.
local KEEP, LAUNCHED, FIRST
local LOCK = "0000000000000403"
local function casts(how, ticks)
  KEEP, LAUNCHED, FIRST = nil, nil, nil
  local at, now
  local r2 = leader(4, 0, 4, { before = function(o, tick)
    wb.kept = function() return KEEP end
    wb.keep = function(k) KEEP = k return true end
    local ch = memory.charmed
    if not ch then at = nil return end
    if ch ~= now then now, at = ch, tick end
    FIRST = FIRST or ch
    local n = (tick - at) % 12
    local he = { guid = LOCK, name = "Degvar", class = 9, is_player = true, hostile = false, dead = false, x = -5, y = 0, z = 0, distance = 5, health = 900, max_health = 900, unit_flags = 0x8, target = memory.target }
    if n < (how == "stopped" and 3 or 6) and not held[ch] then he.casting_spell, he.cast_remaining = 710, 1.5 - n * 0.25 end
    if n == 6 and how == "lands" then held[ch] = 710 end
    if how == "once" then if tick - at == 6 then held[ch] = 710 elseif tick - at == 24 then held[ch] = nil end end
    if n == 6 and how ~= "stopped" then LAUNCHED = o.time end
    wb.casts = function(g, seconds)
      local ago = LAUNCHED and o.time - LAUNCHED
      return g == LOCK and ago and ago <= seconds and { { spell = 710, name = "Banish", went = true, cast_time = 1.5, ago = ago } } or {}
    end
    o.units[#o.units + 1] = he
  end }, ticks or 60)
  return r2, KEEP and KEEP.uncharmed and KEEP.uncharmed["7351"]
end
local kept
r, kept = casts(nil)
expect(not r.charmed and kept == "Cultist", "nothing came of it, twice: its kind is not named again, and kept", tostring(r.charmed) .. " " .. tostring(kept))
r, kept = casts(nil, 14)
expect(r.charmed and not kept, "once: still named", tostring(kept))
-- Held once, and then nothing comes of the next: that one is given up at once, its kind is not.
r, kept = casts("once", 64)
expect(r.charmed ~= FIRST and FIRST and not kept, "held before, then one for nothing: given up, nothing learned of its kind", tostring(r.charmed) .. " " .. tostring(kept))
for _, how in ipairs({ "lands", "stopped" }) do
  r, kept = casts(how)
  expect(not kept, "his cast " .. how .. ": nothing learned", kept)
end

-- Given up after its eight seconds: said once for each (Archaedas, dga-ulda-pk5, 27 Dec 2026, 05:24:33).
local lines = {}
SAY = function(t) if string.find(t, "given up holding Cultist", 1, true) then lines[#lines + 1] = t end end
leader(4, 0, 4, nil, 30)
expect(#lines == 0, "within the eight seconds: nothing given up", lines[1])
leader(4, 0, 4, nil, 60)
local twice, had = false, {}
for _, t in ipairs(lines) do twice = twice or had[t] had[t] = true end
expect(#lines >= 1 and not twice, "never banished: given up, and said once for that one", table.concat(lines, " | "))
SAY = nil

-- The others gone, one banished: waited for, not fought; back: fought. The healer dry: held on.
local KEPT
local function last_one(ends, mana, word)
  KEPT = nil
  return leader(4, 0, 4, { word = function(tick) return word and tick >= word and 0 or 4 end, before = function(o, tick)
    KEPT = memory.charmed or KEPT
    if KEPT then held[KEPT] = tick < ends and 710 or nil end
    if tick >= 20 then
      o.party[1].power = mana
      for i = #o.units, 1, -1 do if o.units[i].guid ~= KEPT then table.remove(o.units, i) end end
      for _, u in ipairs(o.units) do if held[u.guid] then u.target, u.unit_flags = nil, 0xC0000 else u.target, u.unit_flags = "0000000000000300", 0x80000 end end
    end
  end }, 70)
end
r, seen = last_one(999, 900)
expect(memory.fighting and not FOUGHT[KEPT], "banished and the last: waited for, the fight not over", tostring(memory.fighting))
r, seen = last_one(50, 900)
expect(memory.target == KEPT and FOUGHT[KEPT] and not r.charmed, "back again: fought", tostring(memory.target))
r, seen = last_one(50, 90)
expect(seen[70].charmed == KEPT and FOUGHT[KEPT], "back again, the healer dry: to be banished again, and struck until it is", tostring(seen[70].charmed) .. " " .. tostring(FOUGHT[KEPT]))
r, seen = last_one(999, 90)
expect(seen[70].charmed == KEPT and not FOUGHT[KEPT], "banished and the healer dry: not struck", tostring(FOUGHT[KEPT]))
r, seen = last_one(999, 900, 30)
expect(memory.fighting and not FOUGHT[KEPT], "the warlock dead meanwhile: waited for all the same", tostring(memory.fighting))

-- The warlock: strikes the first, banishes the one named.
local function warlock(charmed, on, alone, mana, knows)
  book = { { id = 686, name = "Shadow Bolt", level = 1 } }
  if knows ~= false then book[2] = { id = 710, name = "Banish", level = 28 } end
  bar = nil
  fresh("Degvar")
  held[id(2)] = on
  local LEAD, word = "0000000000000401", nil
  for tick = 1, 12 do
    local t = tick + 2000
    local o = { tick = t, time = t / 4, guid = "0000000000000403", map = 129, x = 0, y = 0, z = 0, facing = 0, health = 1178, max_health = 1178, power = 2500, max_power = 2824,
      power_type = 0, base_mana = 800, level = 39, class = 9, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {},
      objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    if not alone then o.units[1] = foe(1, 14, LEAD) end
    o.units[#o.units + 1] = foe(2, 15, LEAD)
    if on then o.units[#o.units].target, o.units[#o.units].unit_flags = nil, 0xC0000 end
    o.units[#o.units + 1] = { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = 13, y = 1, z = 0, distance = 13, health = 1845, max_health = 1845 }
    o.party[1] = { name = "Degdan", guid = LEAD, unit = #o.units, in_view = true, online = true, distance = 13, x = 13, y = 1, z = 0, health = 1845, max_health = 1845,
      power = 300, max_power = 1000, power_type = 1, level = 39, dead = false }
    o.party[2] = { name = "Degmir", guid = "0000000000000402", unit = 99, in_view = true, online = true, distance = 5, x = 5, y = 1, z = 0, health = 900, max_health = 900,
      power = mana or 900, max_power = 900, power_type = 0, level = 39, dead = false }
    memory.now = o.time
    on_message("Degmir", "hi 129 healer 0 0 0 1 0 0 - 0")
    on_message("Degdan", string.format("st fight 129 13.0 1.0 0.0 %s 13.0 0.0 0.0 none 0 0 0 %s", id(1), charmed))
    decide(o)
    word = include("hold").word(o)
  end
  local n = { banish = 0, on = 0 }
  for _, c in ipairs(cast) do if c.id == 710 then n.banish = n.banish + 1 n.at = c.on elseif c.on == id(2) then n.on = n.on + 1 end end
  return n, word, include("hold").word({ class = 9, units = {} }, true)
end
local n, word, raid = warlock(id(2))
expect(n.banish > 0 and n.at == id(2) and n.on == 0 and word == 4 and raid == 0, "the warlock banishes the one named, strikes it not, and says 4; in a raid 0", n.banish .. " " .. tostring(word) .. " " .. tostring(raid))
n = warlock(id(2), 710)
expect(n.banish == 0 and n.on == 0, "banished already: not again, not struck", n.banish .. " " .. n.on)
n = warlock("none")
expect(n.banish == 0, "nobody named: no Banish", n.banish)
n = warlock(id(2), nil, true, 900)
expect(n.banish == 0, "the last one, the healer has mana: not again", n.banish)
n = warlock(id(2), nil, true, 90)
expect(n.banish > 0, "the last one, the healer dry: again", n.banish)
n, word = warlock(id(2), nil, false, 900, false)
expect(n.banish == 0 and word == 0, "not learned: neither pressed nor said", tostring(word))
if bad > 0 then error("failed: " .. bad) end
