-- One we pull walks on into others before it has come: broken off, judged anew
-- (dungeon/walked_on.lua; Tibdan's five, Stratholme, 2026-12-27 22:21:37, places by its recording).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [6770] = "Sap", [355] = "Taunt", [1161] = "Challenging Shout",
                 [100] = "Charge", [1784] = "Stealth" }
local moved   -- the last place walked to
local function base(name, extra)
  said, kept, told, used, cast, moved = {}, nil, {}, {}, {}, nil
  local t = {
    name = name,
    log = function(s) said[#said + 1] = s end,
    keep = function(k) kept = k return true end, kept = function() if KEPT_BEATS then kept = kept or {} kept.beats = KEPT_BEATS end return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function(x, y, z) moved = { x = x, y = y, z = z } return true end, approach = function(g) moved = { guid = g } return true end,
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
local function sap_said() for _, s in ipairs(said) do if string.match(s, "^DG [%d.]+ sap: ") then return s end end end
local function obs_of(tick, guid, class, extra)
  local o = { tick = tick, time = tick / 4, guid = guid, map = 34, x = 0, y = 0, z = 0, facing = 0,
              health = 900, max_health = 900, power = 300, max_power = 1000, power_type = class == 1 and 1 or 0, base_mana = 300,
              level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {},
              auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end



local ME = "0000000000000300"

local GHOUL, STILL = "F1300028A50000D1", 10381
-- The pack it left, 10 to 18 yards round it, and the next one.
local PACKS = { { 3549, -3375 }, { 3547, -3379 }, { 3555, -3365 }, { 3551, -3390 }, { 3543, -3375 }, { 3552, -3387 },
                { 3536, -3412 }, { 3542, -3411 }, { 3543, -3415 }, { 3537, -3424 }, { 3543, -3422 } }
local function there(o, gx, gy, packs)
  local function add(guid, entry, x, y, moving)
    o.units[#o.units + 1] = { guid = guid, entry = entry, name = entry == 10405 and "Plague Ghoul" or "Skeletal Guardian", hostile = true, dead = false, is_player = false,
                              health = 1500, max_health = 1500, x = x, y = y, z = 0, distance = math.sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2), moving = moving, power_type = 1,
                              max_power = 0, power = 0, unit_flags = 0, level = 24, facing = 0 }
  end
  add(GHOUL, 10405, gx, gy, true)
  for i, p in ipairs(packs or PACKS) do add("F13000288D0000" .. (10 + i), STILL, p[1], p[2], false) end
  return o
end
-- The tank runs up to it as it walks 2.5 yards a second to the south; until broken off, or `ticks`.
local function pull(ticks, opt)
  opt = opt or {}
  base("Degdan", { approach = function() return true end })
  memory.phase, memory.stop, memory.since = "pull", 2, 50000
  memory.on_map, memory.arrived, memory.arrived_time = 34, 0, 0
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 5, down = {} }
  memory.pulling, memory.target, memory.expect, memory.plan, memory.anchor = GHOUL, GHOUL, opt.counted or 3, "far", { x = 3486, y = -3374, z = 0 }
  memory.walked_on = opt.memory
  for t = 1, ticks do
    local o = obs_of(50000 + t, "0000000000000300", 1, { in_combat = false, x = 3513 + t * 0.3, y = -3375 - t * 0.2, power = 0 })
    there(o, 3540, -3392 - (opt.still and 0 or t * 0.6), opt.packs)
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4, x = o.x - 4, y = o.y, z = 0,
                     health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 34 %s 0 0 0 1 0 0 - 0", n == "Degmir" and "healer" or "damage"))
    end
    decide(o)
    if memory.phase ~= "pull" then return t end
  end
end
local t = pull(24)
expect(t and t <= 10 and has("Plague Ghoul walked on"), "it walks on, among more than we counted: broken off before we are among them", tostring(t) .. " " .. table.concat(said, " | "))
expect(has("where we counted 3: broken off, judged anew"), "and said", table.concat(said, " | "))
t = pull(24, { still = true })
expect(not has("broken off"), "it stands where it stood: the pull goes on", table.concat(said, " | "))
t = pull(24, { counted = 14 })
expect(not has("broken off"), "all of them counted: the pull goes on", table.concat(said, " | "))
t = pull(24, { packs = { { 3600, -3300 } } })
expect(not has("broken off"), "it walks on alone: the pull goes on", table.concat(said, " | "))
t = pull(24, { memory = { guid = GHOUL, n = 2, since = 1, x = 0, y = 0 } })
expect(not has("broken off"), "broken off twice before: pulled all the same", table.concat(said, " | "))
t = pull(24, { memory = "x" })
expect(has("broken off"), "memory of another shape: no error", table.concat(said, " | "))
t = pull(24, { counted = "x" })
expect(not has("broken off"), "no count known: as before", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
