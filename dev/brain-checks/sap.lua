-- Before a pull of four: the mage's sheep marked on one, our rogue's Sap on
-- another (stealthed, on one not fighting yet); the Sap holding, the sheep's
-- mark is back in its slot and the sapped one is not fought. A failed sap
-- goes on with the sheep alone; never with Joel's party (Thrall, 2026-12-23,
-- after three deaths with the healer dry on pulls of four).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [6770] = "Sap" }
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


local SAPPED = {}
local at_fail   -- the sleeper slot on the tick the sap was said to fail
local ME = "0000000000000300"
local PACK, BOSS = 4, nil
local function pack_of(o, spoil)
  for i = 1, PACK do
    local g = string.format("F13000060000002%d", i)
    o.units[#o.units + 1] = { guid = g, entry = (i == 1 and BOSS) or 1700 + i, name = "Defias Inmate " .. i, hostile = true, dead = false, is_player = false,
                              health = 1500, max_health = 1500, x = 20 + i, y = i, z = 0, distance = 20 + i, moving = false,
                              power_type = i == 3 and 0 or 1, max_power = i == 3 and 500 or 0, power = 0, unit_flags = 0,
                              target = (spoil and i ~= 1) and ME or nil, level = 24 }
  end
end
local function prepull(ticks, sap_lands, spoil, escort)
  base("Degdan", { auras = function(g) return SAPPED[g] and { { spell = 6770 } } or {} end })
  for k in pairs(SAPPED) do SAPPED[k] = nil end
  at_fail = nil
  if escort then
    for _, p in ipairs(include("instances").parties) do if p[1] == "degdan" then p.escort = true end end
  end
  memory.phase, memory.stop, memory.since = "ready", 2, -10000
  memory.on_map, memory.arrived = 34, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  for tick = 1, ticks do
    local o = obs_of(50000 + tick, ME, 1, { in_combat = false, power = 0 })
    pack_of(o, spoil and tick > 20)
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 %d 1 0 %d - 0", n == "Degmir" and "healer" or "damage", n == "Degzan" and 1 or 0, n == "Degbel" and 1 or 0))
    end
    decide(o)
    if at_fail == nil and has("sap failed") then at_fail = memory.sleeper or false end
    if sap_lands and type(memory.sap) == "table" and memory.sap.guid and tick > 12 then SAPPED[memory.sap.guid] = true end
  end
  if escort then
    for _, p in ipairs(include("instances").parties) do if p[1] == "degdan" then p.escort = nil end end
  end
end

-- 1. A pull of four: sheep marked on one, Sap on another; it holds; the mark is back.
prepull(60, true)
local mark, sapline, holds = has("to sleep on the pull: "), has("sap: "), has("sap holds")
local marked = mark and string.match(mark, "to sleep on the pull: (.-),")
local sapname = sapline and string.match(sapline, "sap: (.*)$")
expect(marked and sapname and marked ~= sapname, "the sheep marked on one, the sap on another", table.concat(said, " | "))
expect(holds and memory.sapped and memory.sleeper and memory.sapped ~= memory.sleeper,
       "the sap holds: the sapped kept apart, the sheep's mark back in its slot", tostring(memory.sapped) .. " / " .. tostring(memory.sleeper))
-- 2. The sap spoiled (the target starts fighting): said, the pull goes on with the sheep alone.
prepull(60, false, true)
local mark2 = has("to sleep on the pull: ") and string.match(has("to sleep on the pull: "), "pull: (.-),")
expect(has("sap failed") and at_fail and memory.sap and at_fail ~= memory.sap.guid and has("fight "),
       "a failed sap: said, and the sheep's mark back", table.concat(said, " | "))
-- 3. Joel's party: no sap.
prepull(60, true, false, true)
expect(not has("sap: "), "Joel's party: no sap", table.concat(said, " | "))
-- 4. The fight: the sapped one is not the kill target.
prepull(60, true)
local sap_guid = memory.sapped
expect(sap_guid ~= nil and memory.target ~= sap_guid, "the sapped one is not pulled or fought", tostring(memory.target))
-- 5. A boss with one more beside him (Kam Deepfury and his cell): a big pull,
--    with the sheep and the sap, though only two.
for _, stop in ipairs(include("instances").instances.stocks.stops) do if stop.boss and not BOSS then BOSS = stop.boss end end
PACK = 3
prepull(60, true)
expect(has("big pull: ") and has("sap: "), "a boss with two more: a big pull, sheep and sap", table.concat(said, " | "))
-- ... and two ordinary ones are not.
BOSS = nil
prepull(30, true)
PACK = 4
expect(not has("big pull: "), "three without a boss: not a big pull", table.concat(said, " | "))

-- 6. A kept value of another shape: no error.
local ok, err = pcall(function() base("Degdan") memory.sap, memory.sapped = "x", 7 prepull(30, true) end)
expect(ok, "values of another shape: no error", tostring(err))
if bad > 0 then error("failed: " .. bad) end
