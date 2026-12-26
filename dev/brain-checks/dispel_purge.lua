-- Dispel Magic for one of ours held by magic; Dispel Magic and Purge for what
-- shelters an enemy (Thrall, 26 Dec). Classes under test: priest, shaman.
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
-- id -> name, dispel, mechanic, auras
local AURA = { [101] = { "Fear", 1, 5, { 7, 0, 0 } }, [102] = { "Frost Nova", 1, 0, { 26, 0, 0 } }, [103] = { "Frostbolt", 1, 0, { 33, 0, 0 } }, [104] = { "Cheap Shot", 0, 12, { 12, 0, 0 } },
  [105] = { "Unstable Affliction", 1, 0, { 3, 0, 0 } }, [106] = { "Silence", 1, 9, { 27, 0, 0 } }, [107] = { "Hammer of Justice", 1, 12, { 12, 0, 0 } },
  [201] = { "Power Word: Shield", 1, 19, { 69, 0, 0 } }, [202] = { "Arcane Intellect", 1, 0, { 29, 0, 0 } }, [203] = { "Divine Shield", 1, 29, { 79, 39, 39 } }, [204] = { "Renew", 1, 0, { 8, 0, 0 } },
  [205] = { "Hand of Protection", 1, 29, { 39, 25, 0 } } }
local SPELLS = { [5] = { "Dispel Magic", "Flash Heal", "Smite", "Inner Fire", "Power Word: Fortitude" }, [7] = { "Purge", "Lightning Bolt", "Lightning Shield" } }
local log, on, said, names, unknown
wb = setmetatable({ spell_count = function() return #names end,
  spellbook = function() local t = {} for i, n in ipairs(names) do if n ~= unknown then t[#t + 1] = { id = i, name = n, level = 1 } end end return t end,
  spell = function(i)
    local a = AURA[i]
    if a then return { name = a[1], dispel = a[2], mechanic = a[3], auras = a[4], effects = { 6, 0, 0 }, points = { 0, 0, 0 }, targets = { 0, 0, 0 }, cost = 0, cost_percent = 0, power_type = 0, cast_time = 0, cooldown = 0, range_min = 0, range = 30, range_friend = 30, duration = 10 } end
    return names[i] and { name = names[i], dispel = 0, mechanic = 0, cost = 0, cost_percent = 10, power_type = 0, cast_time = 0, cooldown = 0, range_min = 0, range = 30, range_friend = 30, duration = 0,
      radius = 0, points = { 100, 0, 0 }, auras = { 0, 0, 0 }, effects = { names[i] == "Flash Heal" and 10 or 38, 0, 0 }, targets = { 25, 0, 0 } } end,
  cooldown = function() return 0 end, mounted = function() return false end, channeling = function() return nil end, sight = function() return true end,
  auras = function(g) return on[g] or {} end, cast = function(i, g) log[#log + 1] = names[i] .. " " .. tostring(g) end,
  log = function(t) said[#said + 1] = t end, uses = function() return {} end, group = function() return {} end }, { __index = function() return function() end end })
local bad = 0
local function A(id, left, harmful) return { spell = id, remaining = left or 8, harmful = harmful ~= false, stacks = 1 } end
local function B(id, left) return A(id, left, false) end
local function T(title, s, want)
  inc, log, said = {}, {}, {}
  if not s.keep then memory = {} end
  names, unknown, on = SPELLS[s.class or 5], s.unknown, s.on or {}
  on.me = on.me or {}
  for i, n in ipairs(names) do      -- our own buffs are up
    if n == "Inner Fire" or n == "Lightning Shield" or n == "Power Word: Fortitude" then on.me[#on.me + 1] = { spell = i, remaining = 600, harmful = false, mine = true, stacks = 3 } end
  end
  local units = {}
  for i, h in ipairs(s.hp or { 1, 1 }) do
    units[i] = { guid = "p" .. i, hostile = false, is_player = true, in_party = true, health = h * 5000, max_health = 5000, distance = (s.far and i == 1) and s.far or 10 + i, x = 10 + i, y = 0, z = 0, bearing = 0, entry = 0, level = 60, power_type = 0, class = 8 }
  end
  local foe = { guid = "foe", hostile = true, is_player = true, health = 4000, max_health = 5000, distance = 15, x = 15, y = 0, z = 0, bearing = 0, target = "p1", entry = 0, level = 60, power_type = 0, class = 8 }
  units[#units + 1] = foe
  local o = { guid = "me", class = s.class or 5, tick = s.tick or 1000, time = 250, level = 60, map = 489, health = 5000, max_health = 5000, power = 5000, max_power = 5000, power_type = 0,
    base_mana = 1000, x = 0, y = 0, z = 0, facing = 0, moving = false, in_combat = true, move_remaining = 0, units = units, auras = {}, items = {}, presses = {}, free_slots = 5 }
  local cls = include("class")
  if s.fight then cls.fight(o, foe) else cls.support(o) end
  local got = table.concat(log, ", ")
  local ok = want(got)
  if not ok then bad = bad + 1 end
  print((ok and "ok   " or "WRONG") .. " " .. title .. " -> " .. got)
end
local function has(t) return function(g) return g:find(t, 1, true) ~= nil end end
local function no(t) return function(g) return g:find(t, 1, true) == nil end end
T("a friend feared", { on = { p1 = { A(101) } } }, has("Dispel Magic p1"))
if not (said[1] and said[1]:find("Fear", 1, true)) then bad = bad + 1 print("WRONG no log line") end
T("a friend rooted", { on = { p2 = { A(102) } } }, has("Dispel Magic p2"))
T("a friend silenced", { on = { p2 = { A(106) } } }, has("Dispel Magic p2"))
T("a friend stunned by magic", { on = { p1 = { A(107) } } }, has("Dispel Magic p1"))
T("a friend only slowed", { on = { p1 = { A(103) } } }, no("Dispel"))
T("a friend stunned by a rogue: no magic", { on = { p1 = { A(104) } } }, no("Dispel"))
T("a fear with one second left", { on = { p1 = { A(101, 1) } } }, no("Dispel"))
T("a fear beside Unstable Affliction", { on = { p1 = { A(101), A(105) } } }, no("Dispel"))
T("feared, but beyond the spell's reach", { on = { p1 = { A(101) } }, far = 35 }, no("Dispel"))
T("one feared, another nearly dead: the heal first", { on = { p1 = { A(101) } }, hp = { 1, 0.2 } }, function(g) return g:find("Flash Heal p2", 1, true) and not g:find("Dispel", 1, true) end)
T("ourselves rooted", { on = { me = { A(102) } } }, has("Dispel Magic me"))
T("not learned", { on = { p1 = { A(101) } }, unknown = "Dispel Magic" }, no("Dispel"))
T("priest: a shield on the enemy", { fight = true, on = { foe = { B(202), B(201) } } }, has("Dispel Magic foe"))
T("shaman: a shield on the enemy", { class = 7, fight = true, on = { foe = { B(201) } } }, has("Purge foe"))
T("shaman: a heal over time", { class = 7, fight = true, on = { foe = { B(204) } } }, has("Purge foe"))
T("shaman: Hand of Protection", { class = 7, fight = true, on = { foe = { B(205) } } }, has("Purge foe"))
T("shaman: only Arcane Intellect", { class = 7, fight = true, on = { foe = { B(202) } } }, no("Purge"))
T("shaman: Divine Shield", { class = 7, fight = true, on = { foe = { B(203), B(201) } } }, no("Purge"))
T("shaman: a heal over time, twelve seconds left", { class = 7, fight = true, on = { foe = { B(204, 12) } } }, has("Purge foe"))
T("the same one two seconds later: not again", { class = 7, fight = true, keep = true, tick = 1008, on = { foe = { B(204, 10) } } }, no("Purge"))
T("put up anew: again", { class = 7, fight = true, keep = true, tick = 1016, on = { foe = { B(204, 15) } } }, has("Purge foe"))
T("another shelter beside it: that one", { class = 7, fight = true, keep = true, tick = 1024, on = { foe = { B(204, 13), B(201, 20) } } }, has("Purge foe"))
T("both pressed at: neither again", { class = 7, fight = true, keep = true, tick = 1032, on = { foe = { B(204, 11), B(201, 18) } } }, no("Purge"))
T("shaman: nothing on the enemy", { class = 7, fight = true }, no("Purge"))
if bad > 0 then error("failed: " .. bad .. " wrong") end
