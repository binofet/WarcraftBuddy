-- The healer is dry, and what killed the tank at this boss before has not come
-- yet: what he keeps waits for it (dungeon/worse.lua; Archaedas and his Vault
-- Warders, 2026-12-27 00:37 and 02:58).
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


local BOSS, ADD, OTHER = "F130000000000001", "F130000000000002", "F130000000000003"
local ENTRY, WARDER, SMALL = nil, 10076, 7309
local function unit(guid, entry, name) return { guid = guid, entry = entry, name = name, hostile = true, dead = false, is_player = false, health = 9000, max_health = 9000, level = 25,
  x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x80000, target = "0000000000000300" } end
-- plan(i): the units of tick i, the blows since the last one, and "oom" when the healer says so; dead at the last tick if `dies`
local function fight(before, plan, n, dies)
  local blows = {}
  base("Degdan", { blows = function() return blows end })
  kept = before
  for id, s in pairs(SPELLS) do if s == "Last Stand" then wb.spellbook = function() return { { id = id, name = s } } end end end
  ENTRY = nil
  for _, s in ipairs(include("instances").instances.stocks.stops) do if s.boss then ENTRY = ENTRY or s.boss end end
  memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since, memory.target = 2, 1000, BOSS
  local at
  for i = 1, n do
    local o = obs_of(4000 + i, "0000000000000300", 1)
    memory.fighting = memory.fighting or o.time
    memory.anchor = memory.anchor or { x = 0, y = 0, z = 0 }
    memory.now = o.time
    local units, hits, oom = plan(i)
    o.units, blows = units, {}
    for guid, amount in pairs(hits or {}) do blows[#blows + 1] = { by = guid, to = o.guid, kind = "spell", amount = amount, landed = true, age = 0.1 } end
    if oom then on_message("Degmir", "oom") end
    if dies and i == n then o.dead, o.health = true, 0 end
    decide(o)
    for _, s in ipairs(cast) do if s == "Last Stand" then at = at or i end end
  end
  return at
end
local function boss() return unit(BOSS, ENTRY, "The Boss") end
local function lost(add, his, its)
  return function(i)
    if i < 5 then return { boss() }, { [BOSS] = his } end
    return { boss(), unit(ADD, add, "Vault Warder") }, { [BOSS] = his, [ADD] = its }
  end
end

fight(nil, lost(WARDER, 25, 100), 20, true)
expect(has("worse than The Boss: Vault Warder") and kept and kept.worse and kept.worse[tostring(ENTRY)] == WARDER, "dead under one that came later and dealt more: remembered for this boss", table.concat(said, " | "))
fight({ shopped = 5 }, lost(WARDER, 25, 100), 20, true)
expect(kept.shopped == 5 and kept.worse, "beside what else is kept")
fight(nil, lost(SMALL, 100, 5), 20, true)
expect(not (kept and kept.worse), "one that came later and dealt less than the boss: nothing learned", table.concat(said, " | "))

local known = function() return { worse = { [tostring(ENTRY)] = WARDER } } end
fight(nil, lost(WARDER, 25, 100), 1)      -- for ENTRY
local at = fight(nil, function(i) return { boss() }, {}, i == 3 end, 12)
expect(at == 3, "nothing learned here: pressed when the healer is dry, as before", at)
at = fight(known(), function(i) return { boss() }, {}, i == 3 end, 12)
expect(at == nil and has("what is kept waits"), "the worst still to come: it waits", at)
at = fight(known(), function(i) return i < 8 and { boss() } or { boss(), unit(ADD, WARDER, "Vault Warder") }, i >= 10 and { [ADD] = 90 } or {}, i == 3 end, 14)
expect(at == 10, "pressed with its first blow, not when it is only in sight", at)
at = fight(known(), function(i) return i < 3 and { boss() } or { boss(), unit(ADD, WARDER, "Vault Warder") }, i >= 4 and { [ADD] = 90 } or {}, i == 7 end, 12)
expect(at == 7, "it has struck already: pressed when the healer is dry", at)
at = fight(known(), function(i) return (i < 3 or i > 5) and { boss() } or { boss(), unit(ADD, WARDER, "Vault Warder") }, i == 4 and { [ADD] = 90 } or {}, i == 8 end, 12)
expect(at == 8, "it came, struck and fell before the healer was dry: pressed", at)
at = fight(known(), function(i) return { boss(), i > 4 and unit(OTHER, SMALL, "Custodian") or nil }, i > 4 and { [OTHER] = 50 } or {}, i == 3 end, 12)
expect(at == nil, "another kind is not it", at)
at = fight({ worse = 7 }, function(i) return { boss() }, {}, i == 3 end, 6)
expect(at == 3, "another shape in what is kept: as before", at)
if bad > 0 then error(bad .. " wrong") end
