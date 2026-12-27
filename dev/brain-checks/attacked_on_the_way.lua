-- Thirty come at a tank on its way to the next stop, and after it as it walks: the walk ends where they
-- came (Stratholme's trap, Nordan's five, 27 Dec 2026, 06:02:19: 65 yards on into two packs).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [9634] = "Dire Bear Form", [6795] = "Growl" }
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



local ME = "0000000000000300"
-- The world moves: seven yards a second toward where the last order sent us, until we stop or are there.
-- `known`: the walk is one of go()'s, which keeps where to; that up to a pack to be pulled keeps nothing.
local function run(class, moving, known, extra)
  local x, to = 0, moving and 80 or nil
  local stops, at = 0, {}
  base("Degdan", { sight = function() return false end, stop = function() to = nil stops = stops + 1 return true end,
                   move_to = function(px) to = px return true end,
                   approach = function(g) to = at[g] return true end,
                   spell_count = function() return class == 11 and 2 or 0 end,
                   spellbook = function() return class == 11 and { { id = 9634, name = "Dire Bear Form", level = 40 }, { id = 6795, name = "Growl", level = 10 } } or {} end,
                   auras = function(g) return class == 11 and g == ME and { { spell = 9634, remaining = -1, stacks = 1, mine = true } } or {} end })
  memory.phase, memory.run = "walk", { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.on_map, memory.arrived, memory.arrived_time = 34, 0, 0   -- not just through a door
  memory.stop, memory.since, memory.going = 2, 4000, known and 80 or nil
  for k, v in pairs(extra or {}) do memory[k] = v end
  local far = 0
  for i = 1, 60 do
    if to then x = math.abs(to - x) <= 1.75 and to or x + (to > x and 1.75 or -1.75) if x == to then to = nil end end
    local o = obs_of(4000 + i, ME, class)
    o.x, o.moving, memory.now = x, to ~= nil, o.time
    for k = 1, 30 do   -- another one is the nearest at every look
      local u = { guid = string.format("F1300000000002%02X", k), entry = 10536, name = "Plagued Maggot", hostile = true, dead = false, is_player = false, health = 900, max_health = 900,
                  level = 25, x = x - 2 - (k + i) % 30 / 10, y = 0, z = 0, moving = false, power_type = 0, max_power = 0, power = 0, unit_flags = 0x80000, target = ME, targeting_me = true }
      u.distance, at[u.guid] = x - u.x, u.x + 2
      o.units[#o.units + 1] = u
    end
    table.sort(o.units, function(a, b) return a.distance < b.distance end)
    decide(o)
    far = math.max(far, x)
  end
  return far, stops
end
for _, c in ipairs({ { 11, "a druid in bear form" }, { 1, "a warrior" }, { 2, "a paladin" } }) do
  local far = run(c[1], true, true)
  expect(far < 8, c[2] .. " on its way to the next stop when they come: no walk on past them", far)
  far = run(c[1], true, false)
  expect(far < 8, c[2] .. " on its way up to a pack when they come: no walk on past them", far)
end
local far = run(11, false)
expect(far < 1, "one who stands when they come: stays by them", far)
-- A pull of ours: the walk back to the place we chose goes on.
far = run(1, true, true, { phase = "pull", plan = "far", anchor = { x = 40, y = 0, z = 0 }, since = 4000 })
expect(far > 30, "a pull of ours: on to the place, as before", far)
if bad > 0 then error(bad .. " wrong") end
