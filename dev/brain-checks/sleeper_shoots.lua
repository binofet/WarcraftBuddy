-- One marked for sleep that stands off and shoots at us: the mage steps nearer
-- to put it to sleep, and after eight seconds it is fought like the others
-- (the Horde five in the Ramparts, 2026-12-25 14:24:36 to 14:25:10).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local TANK, MAGE, HEAL = "0000000000000401", "0000000000000402", "0000000000000403"
local NEAR, DARK, OTHER = "F130000600000001", "F130000600000002", "F130000600000003"
local said, moved, pressed, asleep, gone, target
-- opt: who, away (the caster's yards from us), ticks, target, walks, bystander, asleep, mem
local function scene(opt)
  said, moved, pressed, asleep, gone, target = {}, {}, {}, opt.asleep, nil, nil
  for k in pairs(inc) do inc[k] = nil end
  local mage = opt.who == "Degzan"
  wb = setmetatable({ name = opt.who, log = function(t) said[#said + 1] = t end, kept = function() return nil end,
    spellbook = function() return mage and { { id = 118, name = "Polymorph", level = 8 } } or {} end, spell_count = function() return mage and 1 or 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    auras = function(g) return g == DARK and asleep and { { spell = 118 } } or {} end,
    spell = function(id) return id == 118 and { name = "Polymorph", cost = 25, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1500, range = 30, range_min = 0,
      range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
    cast = function(id, g) pressed[#pressed + 1] = { id = id, on = g } return true end,
    move_to = function(x, y) moved[#moved + 1] = { x = x, y = y } return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  if not mage then on_input("instance sfk") end
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 33, 0
  if not mage then
    memory.phase, memory.run = "fight", { n = 1, at = 0, last_fight = 0, pulls = 5, kills = 0, down = {} }
    memory.stop, memory.since, memory.fighting, memory.plan = 1, 1000, 249, "far"
    memory.anchor, memory.sleeper, memory.target = { x = 0, y = 0, z = 0 }, DARK, NEAR
  end
  for k, v in pairs(opt.mem or {}) do memory[k] = v end
  local away = opt.away or 34
  for tick = 1, opt.ticks or 60 do
    local o = { tick = 1000 + tick, time = (1000 + tick) / 4, guid = mage and MAGE or TANK, map = 33, x = 0, y = 0, z = 0, facing = 0, health = 900, max_health = 900,
                power = 900, max_power = 1000, power_type = mage and 0 or 1, base_mana = 0, level = 25, class = mage and 8 or 1, money = 10000, free_slots = 20, items = {},
                party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false,
                units = { { guid = NEAR, entry = 1701, name = "Hungerer", hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500, x = 3, y = 0, z = 0,
                            distance = 3, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x80000, target = TANK },
                          { guid = DARK, entry = 1702, name = "Darkcaster", hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500, x = away, y = 0, z = 0,
                            distance = away, moving = opt.walks == true, power_type = 0, max_power = 500, power = 400, unit_flags = 0x80000,
                            target = not asleep and (opt.target or HEAL) or nil } } }
    if opt.bystander then
      o.units[3] = { guid = OTHER, entry = 1703, name = "Bystander", hostile = true, dead = false, is_player = false, health = 1500, max_health = 1500, x = 8, y = 22, z = 0,
                     distance = 23.4, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0 }
    end
    for _, m in ipairs({ { "Degdan", TANK, 1 }, { "Degzan", MAGE, 8 }, { "Degmir", HEAL, 5 } }) do
      if m[2] ~= o.guid then
        local n, i = #o.units + 1, #o.party + 1
        o.units[n] = { guid = m[2], name = m[1], class = m[3], is_player = true, hostile = false, dead = false, x = -2, y = 0, z = 0, distance = 2, health = 900, max_health = 900, unit_flags = 0 }
        o.party[i] = { name = m[1], guid = m[2], unit = n, in_view = true, online = true, distance = 2, x = -2, y = 0, z = 0, health = 900, max_health = 900, power = 900,
                       max_power = 900, power_type = 0, level = 25, dead = false }
        memory.now = o.time
        if m[1] == "Degdan" then
          if tick == 1 then on_message("Degdan", "in sfk") end
          on_message("Degdan", string.format("st fight 33 0.0 0.0 0.0 %s 0.0 0.0 0.0 %s 0 0", NEAR, DARK))
        else on_message(m[1], string.format("hi 33 %s 0 0 %d 1 0 0 - 0", m[1] == "Degmir" and "healer" or "dps", m[1] == "Degzan" and 1 or 0)) end
      end
    end
    decide(o)
    if not mage and memory.sleeper ~= DARK and not gone then gone = tick end
  end
end
local function has(t) local n = 0 for _, s in ipairs(said) do if string.find(s, t, 1, true) then n = n + 1 end end return n end
local function told() return tostring(gone) .. " | " .. table.concat(said, " | ") end
local function step() for _, m in ipairs(moved) do if m.x > 5 and m.x < 15 and math.abs(m.y) < 2 then return m end end end
-- The leader.
scene({ who = "Degdan" })
expect(gone and gone >= 33 and gone <= 40 and has("was to sleep and does not") == 1, "standing off and shooting at us: given up after eight seconds, said once", told())
scene({ who = "Degdan", asleep = true })
expect(not gone, "asleep: kept", told())
scene({ who = "Degdan", walks = true })
expect(not gone, "still on its way to us: kept", told())
scene({ who = "Degdan", target = "00000000000009AB" })
expect(not gone, "not at any of ours: kept", told())
scene({ who = "Degdan", mem = { sleeper_shoots = "x" } })
expect(gone and gone <= 40, "memory of another shape: as fresh", told())
-- The mage.
scene({ who = "Degzan", ticks = 8 })
expect(step() ~= nil and math.abs(step().x - 8) < 1, "34 yards off: the mage steps to 26 yards from it", (moved[1] and moved[1].x or "no step") .. " " .. tostring(memory.branch) .. " " .. told())
scene({ who = "Degzan", ticks = 8, walks = true })
expect(step() == nil, "still on its way to us: no step", moved[1] and moved[1].x)
scene({ who = "Degzan", ticks = 8, bystander = true })
expect(step() == nil, "a step that leads to one not in the fight: none", moved[1] and moved[1].x)
scene({ who = "Degzan", ticks = 8, away = 60 })
expect(step() == nil, "60 yards off: no step", moved[1] and moved[1].x)
scene({ who = "Degzan", ticks = 8, mem = { sleep_step = "x" } })
expect(step() ~= nil, "memory of another shape: as fresh", "no step")
if bad > 0 then error("failed: " .. bad) end
