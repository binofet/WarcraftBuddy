-- The run's first pull waits for everyone heard, wherever they are; after
-- three minutes one who has not come is left, when the healer and two more
-- are here; never the tank alone (dgh, SFK 2026-12-23 17:44: the four stood
-- outside, bound for another instance; Ragdan pulled alone and died).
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


local ROLES = { degmir = "healer", degzan = "damage", degvar = "damage", degbel = "damage" }
-- `inside`: who of the four stand inside with us; the rest are at the door outside (map 0, not close).
local function run_inside(inside, ticks, pulls, extra)
  base("Degdan")
  memory.phase, memory.stop, memory.since = "ready", 1, -10000
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 50000 / 4, last_fight = 0, pulls = pulls, down = {} }
  for k, v in pairs(extra or {}) do memory.run[k] = v end
  for tick = 1, ticks do
    local t = 50000 + tick
    local o = obs_of(t, "0000000000000300", 1, { in_combat = false, power = 0 })
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      local here_ = inside[string.lower(n)]
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = here_ or false, online = true,
                     distance = here_ and 4 or 0, x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500,
                     power_type = 0, level = 25, dead = false }
    end
    memory.now = o.time
    for name, role in pairs(ROLES) do
      on_message(name, string.format("hi %d %s 0 0 0 %d 0 0 - 0", inside[name] and 34 or 0, role, inside[name] and 1 or 0))
    end
    decide(o)
  end
end
local function waited_for(name) for _, s in ipairs(said) do if string.find(s, "waiting: " .. name, 1, true) then return s end end end

-- 1. The first pull: three at the door outside are waited for, though not near "our" door.
run_inside({ degmir = true }, 400, nil)
expect(waited_for("degzan") or waited_for("degvar") or waited_for("degbel"), "the first pull: those outside are waited for",
       table.concat(said, " | "))
-- 2. Three minutes on, the healer and two more here: the one missing is left, said once.
run_inside({ degmir = true, degzan = true, degvar = true }, 1000, nil)
local left = 0 for _, s in ipairs(said) do if string.find(s, "first pull without degbel", 1, true) then left = left + 1 end end
expect(left == 1, "after three minutes: the first pull without the one missing, said once", table.concat(said, " | "))
-- 3. The tank alone inside: still waiting after three minutes, nobody left behind.
run_inside({}, 1000, nil)
expect(not has("first pull without") and (waited_for("degmir") or waited_for("degzan")), "the tank alone: waits on", table.concat(said, " | "))
-- 4. After the first pull, one out of reach outside is not waited for (as before).
run_inside({ degmir = true, degzan = true, degvar = true }, 400, 4)
expect(not waited_for("degbel"), "later pulls: as before", table.concat(said, " | "))
-- 5. Kept values of another shape: no error.
local ok, err = pcall(run_inside, { degmir = true, degzan = true, degvar = true }, 1000, nil, { gather = "x", left = 5 })
expect(ok and has("first pull without degbel"), "values of another shape: no error, started afresh", tostring(err))
if bad > 0 then error("failed: " .. bad) end
