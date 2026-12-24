-- When one of us dies or a foe joins on one of us not the tank, the tank
-- tells its presses of the last ten seconds, its rage and whom each foe is
-- on (dga at Dextren Ward, 2026-12-23 17:05-17:06: five in two seconds, one
-- on the healer, the tank dead, his presses gone by the time anyone looked).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, kept, told, used, cast = {}, nil, {}, {}, {}
local none = function() end
local SPELLS = { [118] = "Polymorph", [12975] = "Last Stand", [2054] = "Heal", [355] = "Taunt", [7386] = "Sunder Armor" }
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


local MIR = "0000000000000401"
local function fight(extra_ticks, healer_dead, old_shape)
  base("Degdan")
  memory.phase, memory.run = "fight", { n = 9, at = 0, last_fight = 0, pulls = 48, down = {} }
  if old_shape then memory.run.pressed, memory.run.seen_dead = 5, "x" end
  memory.stop, memory.since = 5, 1000
  memory.anchor, memory.plan = { x = 0, y = 0, z = 0 }, "hold"
  local presses = {}
  for tick = 1, extra_ticks do
    local o = obs_of(50000 + tick, "0000000000000300", 1, { power = 250, max_power = 1000, target = "F130000600000081" })
    if tick == 1 then memory.fighting = o.time - 5 end
    if tick == 3 then table.insert(presses, 1, { id = 6200, spell = 7386, stage = "launched", reason = 0, age = 0 }) end
    if tick == 6 then table.insert(presses, 1, { id = 6201, spell = 355, stage = "launched", reason = 0, age = 0 }) end
    for _, p in ipairs(presses) do o.presses[#o.presses + 1] = { id = p.id, spell = p.spell, stage = p.stage, reason = p.reason, age = (tick - (p.id == 6200 and 3 or 6)) / 4 } end
    o.units[1] = { guid = "F130000600000081", entry = 1707, name = "Defias Captive", hostile = true, dead = false, is_player = false, health = 1500,
                   max_health = 1500, x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0,
                   target = o.guid }
    if tick >= 10 then
      o.units[2] = { guid = "F130000600000082", entry = 1708, name = "Defias Inmate", hostile = true, dead = false, is_player = false, health = 1500,
                     max_health = 1500, x = -6, y = 0, z = 0, distance = 6, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0,
                     target = MIR }
    end
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 4,
                     x = -4, y = 0, z = 0, health = 900, max_health = 900, power = 1500, max_power = 1500, power_type = 0, level = 25,
                     dead = healer_dead and n == "Degmir" and tick >= (type(healer_dead) == "number" and healer_dead or 40) or false }
    end
    decide(o)
  end
end

-- 1. A foe joins on the healer: the tank's story, presses with targets, rage, foes.
fight(12)
local story = has("tank story (joined on degmir)")
expect(story and string.find(story, "rage 25", 1, true) and string.find(story, "Taunt on Defias Captive", 1, true) and
       string.find(story, "Sunder Armor on Defias Captive", 1, true) and string.find(story, "Defias Inmate->degmir", 1, true) and
       string.find(story, "Defias Captive->tank", 1, true), "a foe on the healer: presses, rage and who is on whom", story or table.concat(said, " | "))
-- 2. The healer dies seven seconds later: told again (at most one story in five seconds).
fight(50, true)
expect(has("tank story (degmir died)"), "the healer dead: the story told", table.concat(said, " | "))
-- 2b. The healer dead 17 s after the Sunder: the whole fight's presses, not the
--     last ten seconds (Thrall, dgh SFK 22:48).
fight(80, 70)
local died = has("tank story (degmir died)") or ""
expect(string.find(died, "Sunder Armor on Defias Captive", 1, true) and string.find(died, "Taunt on Defias Captive", 1, true),
       "the healer dead 17 s on: every press of the fight told", died)
-- 3. Old values where the new keys go: no error, started afresh.
local ok, err = pcall(fight, 12, false, true)
expect(ok and has("tank story (joined on degmir)"), "a kept value of another shape: started afresh", tostring(err))
-- 4. Input "flags <name>": the unit_flags of those so named in sight, said once.
fight(2)
on_input("flags defias cap")
local o = obs_of(60000, "0000000000000300", 1, { power = 250, max_power = 1000 })
o.units[1] = { guid = "F130000600000081", entry = 1707, name = "Defias Captive", hostile = true, dead = false, is_player = false, health = 1500,
               max_health = 1500, x = 2, y = 0, z = 0, distance = 2, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x40000 }
decide(o)
local fl = has("flags: Defias Captive (entry 1707) unit_flags=0x40000")
expect(fl, "input flags: the flags of the unit named", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
