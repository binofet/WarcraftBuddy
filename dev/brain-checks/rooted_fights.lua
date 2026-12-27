-- A tank held by a root short of the anchor, what he pulled beside him or near: it is fought there
-- and the others are told so (Mennu, the Slave Pens, 2026-12-26 12:43:15 to 12:45:00: 104
-- seconds rooted by one totem after another, nothing pressed, the others told "pull").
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

-- The one we pulled is ten yards from us and 27 from the anchor, three not pulled stand by it.
local function run(rooted, off)
  base("Degdan", { sight = function() return true end })   -- the three not pulled see us
  memory.phase, memory.run = "pull", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since, memory.target = 2, 4000, BOSS
  memory.plan, memory.anchor = "far", { x = -20, y = 0, z = 0 }
  local n, fights = 0, 0
  for i = 1, 100 do
    local o = obs_of(4000 + i, "0000000000000300", 1)
    o.rooted, memory.now = rooted, o.time
    if not rooted then o.x = -4 * (i % 2) end   -- he gets along: not stuck
    memory.fighting = memory.fighting or o.time
    local b = unit(BOSS, 17941, "Mennu") b.x, b.distance = off, off
    o.units[1] = b
    for k = 1, 3 do local u = unit("F13000000000001" .. k, 17940, "Collaborator") u.x, u.y, u.distance, u.unit_flags, u.target = 14, 4 * k, 15, 0, nil o.units[#o.units + 1] = u end
    decide(o)
    n = n + 1
    if memory.phase == "fight" then fights = fights + 1 end
  end
  return fights, n
end
local fights, n = run(true, 10)
expect(fights >= n - 5, "rooted, it ten yards off: a fight for all of us", fights .. " of " .. n .. " " .. table.concat(said, " | "))
fights, n = run(false, 10)
expect(fights < n / 2, "free to walk: on the way to the anchor, as before", fights .. " of " .. n)
fights, n = run(true, 2)
expect(fights >= n - 5, "rooted, it beside us, far from the anchor: a fight", fights .. " of " .. n)
if bad > 0 then error(bad .. " wrong") end
