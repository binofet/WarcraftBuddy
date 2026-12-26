-- The last foe is one we put to sleep: fought at once, not rested beside
-- (the Alliance five in the Ramparts, 2026-12-25 14:09:53 to 14:11:02).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local ME, SHEEP = "0000000000000300", "F130000600000002"
local said, attacked, asleep
local LEFT   -- seconds of sleep left, as the client tells them
local function has(t) local n = 0 for _, s in ipairs(said) do if string.find(s, t, 1, true) then n = n + 1 end end return n end
-- opt: mana (the healer's share), away (yards), wakes (after so many ticks), sheep = false (not asleep), memory
local function scene(opt)
  said, attacked, asleep = {}, {}, opt.sheep ~= false
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = function() return nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end,
    cooldown = function() return 0 end, mounted = function() return false end, attack = function(g) attacked[g] = (attacked[g] or 0) + 1 return true end,
    auras = function(guid) return guid == SHEEP and asleep and { { spell = 118, remaining = LEFT } } or {} end,
    spell = function(id) return id == 118 and { name = "Polymorph", cost = 25, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
      range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
  include("instances").instances.sfk.stops[1].waves = opt.waves
  memory.woke, memory.inside, memory.phase = "used", true, "fight"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, kills = 0, down = {} }
  memory.stop, memory.since, memory.on_map, memory.arrived = 1, 1000, 33, 0
  memory.fighting, memory.anchor, memory.sleeper, memory.target = 245, { x = -200, y = 2100, z = 80 }, SHEEP, "F130000600000001"
  for k, v in pairs(opt.memory or {}) do memory[k] = v end
  local hp = 1500
  for tick = 1, opt.ticks or 80 do
    if opt.wakes ~= false and attacked[SHEEP] and asleep then asleep = false end
    if not asleep and opt.dies then hp = math.max(0, hp - 100) end
    local d = opt.away or 9
    local o = { tick = 1000 + tick, time = (1000 + tick) / 4, guid = ME, map = 33, x = -200, y = 2100, z = 80, facing = 0, health = 900, max_health = 900, power = 300,
                max_power = 1000, power_type = 1, base_mana = 0, level = 25, class = 1, money = 10000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {},
                auras = {}, objects = {}, in_combat = hp > 0, moving = false, move_remaining = 0, dead = false, ghost = false,
                units = { { guid = SHEEP, entry = 1702, name = "Darkcaster", hostile = true, dead = hp <= 0, is_player = false, health = hp, max_health = 1500,
                            x = -200 + d, y = 2100, z = 80, distance = d, moving = false, power_type = 0, max_power = 500, power = 400, unit_flags = 0,
                            target = not asleep and hp > 0 and ME or nil } } }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x400 + i), unit = 100 + i, in_view = true, online = true, distance = 5, x = -203, y = 2100, z = 80,
                     health = 900, max_health = 900, power = i == 1 and 900 * (opt.mana or 0.42) or 900, max_power = 900, power_type = 0, level = 25, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 33 %s 0 0 %d 1 0 0 - 0", n == "Degmir" and "healer" or "dps", n == "Degzan" and 1 or 0))
    end
    decide(o)
  end
end
scene({ dies = true })
expect(has("the last one is asleep: Darkcaster") == 1 and (attacked[SHEEP] or 0) > 0, "asleep and alone: fought at once, said once", table.concat(said, " | "))
expect(has("fight 5 over") == 1 and has("retreat fight") == 0 and memory.sleeper == nil and memory.waking == nil, "one fight, over when it is dead", table.concat(said, " | "))
local first, over = 0, 0
for i, s in ipairs(said) do if string.find(s, "the last one is asleep", 1, true) then first = i elseif string.find(s, "fight 5 over", 1, true) then over = i end end
expect(first > 0 and over > first, "not called over before it", first .. " " .. over)
scene({ mana = 0.1 })
expect(has("the last one is asleep") == 0 and not attacked[SHEEP], "the healer dry: left asleep, as before", table.concat(said, " | "))
scene({ away = 60 })
expect(has("the last one is asleep") == 0, "60 yards off: none of ours", table.concat(said, " | "))
scene({ wakes = false, ticks = 120 })
expect(has("the last one is asleep") == 1 and has("fight 5 over") == 1, "it cannot be woken in ten seconds: over, no loop", table.concat(said, " | "))
scene({ memory = { waking = "x" }, dies = true })
expect(has("the last one is asleep") == 1, "memory of another shape: as fresh", table.concat(said, " | "))
-- A fight in waves: more come when it dies, so the healer gets her breath.
local function woken() for i, s in ipairs(said) do if string.find(s, "fought now that it is alone", 1, true) then return tonumber(string.match(s, "DG ([%d.]+)")) - 250 end end end
LEFT = 45
scene({ waves = true, ticks = 120 })
expect(has("a breather for the healer, at 42%") == 1 and not woken() and not attacked[SHEEP] and has("fight 5 over") == 0, "in waves, the healer at 42%: left asleep, the fight not over, said once", table.concat(said, " | "))
scene({ waves = true, ticks = 240, dies = true })
expect(woken() and woken() > 39 and woken() < 42, "forty seconds of it at most, then fought", woken())
scene({ waves = true, mana = 0.8, dies = true })
expect(has("a breather") == 0 and woken() and woken() < 1, "the healer at 80%: at once", woken())
LEFT = 4
scene({ waves = true, dies = true })
expect(has("a breather") == 0 and woken() and woken() < 1, "four seconds of sleep left: at once", woken())
LEFT = 45
scene({ dies = true })
expect(has("a breather") == 0 and woken() and woken() < 1, "no waves: at once, as before", woken())
scene({ waves = true, memory = { breather = "x" }, ticks = 40 })
expect(has("a breather") == 1, "memory of another shape: as fresh", table.concat(said, " | "))
if bad > 0 then error("failed: " .. bad) end
