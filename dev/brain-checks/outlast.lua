-- The healer dry: what the tank keeps for the worst stays with him when those on us fall
-- before he would (dungeon/outlast.lua; Shield Wall gone for one Bone Crawler on the road,
-- 2026-12-27 03:16:27, and missing at Pandemonius at 03:30).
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
local function fight(before, plan, n, dies, health)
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
    if health then o.health = health(i) end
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

local function foe(guid, health) local u = unit(guid, 999, "Bone Crawler") u.health = health return u end
local function run(plan, health) return fight(nil, plan, 24, false, health) end
-- 9,000 health, 200 lost a tick; 20 dealt us of 900: they need some 7 s at tick 16, we 11.
local at = run(function(i) return { foe(ADD, 9000 - 200 * i) }, { [ADD] = 20 }, i == 16 end, function() return 880 end)
expect(at == nil and has("nothing pressed for it"), "one beast, falling faster than we: nothing pressed, and said", tostring(at) .. " " .. table.concat(said, " | "))
at = run(function(i) return { foe(ADD, 9000 - 200 * i) }, { [ADD] = 60 }, i == 16 end, function() return 880 end)
expect(at == 16, "it deals three times that: pressed", at)
at = run(function(i) return { foe(ADD, 9000 - 20 * i) }, { [ADD] = 20 }, i == 16 end, function() return 880 end)
expect(at == 16, "it falls slowly, a boss: pressed", at)
at = run(function(i) return { foe(ADD, 9000 - 200 * i) }, { [ADD] = 20 }, i == 16 end, function(i) return i < 19 and 880 or 200 end)
expect(at == 19, "we fall behind three ticks later: pressed then", at)
at = run(function(i) return { foe(ADD, 9000 - 200 * i), i >= 15 and foe(OTHER, 9000) or nil }, { [ADD] = 20 }, i == 16 end, function() return 880 end)
expect(at == 16, "another has come and not struck yet: not known, pressed", at)
-- A second one seen from tick 2 walks to us and strikes first at tick 16, for 60: over its walk
-- that would be 4 a tick, and we would seem to outlast them.
at = run(function(i) return { foe(ADD, 9000 - 200 * i), i >= 2 and foe(OTHER, 1000) or nil }, { [ADD] = 20, [OTHER] = i >= 16 and 60 or nil }, i == 16 end, function() return 880 end)
expect(at == 16, "one that walked to us has struck once: not known, pressed", at)
at = run(function(i) return { foe(ADD, 9000) }, { [ADD] = 20 }, i == 16 end, function() return 880 end)
expect(at == 16, "none has lost anything: pressed", at)
at = run(function(i) if i == 10 then memory.outlast = 5 end return { foe(ADD, 9000 - 200 * i) }, { [ADD] = 60 }, i == 16 end, function() return 880 end)
expect(at == 16, "memory of another shape: no error", at)
if bad > 0 then error(bad .. " wrong") end
