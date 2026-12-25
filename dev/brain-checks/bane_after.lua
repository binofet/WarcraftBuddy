-- A curse that strikes our own side outlives the one who laid it: with no foe
-- left, all of us keep apart until it is over, the tank too (Omor's
-- Treacherous Aura, the Alliance five in the Ramparts, 2026-12-25 14:21:35).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local TANK, MAGE, LOCK = "0000000000000401", "0000000000000402", "0000000000000403"
local said, orders
local function facts(id)
  if id == 30695 then return { name = "Treacherous Aura", cast_time = 2, radius = 0, duration = 15, effects = { 6, 0, 0 }, auras = { 23, 0, 0 }, triggers = { 30697, 0, 0 }, points = { 0, 0, 0 } } end
  if id == 30697 then return { name = "Treacherous Aura", cast_time = 0, radius = 15, effects = { 2, 0, 0 }, auras = { 0, 0, 0 }, triggers = { 0, 0, 0 }, points = { 400, 0, 0 } } end
end
-- who: the character played; cursed: whose aura; phase: the leader's word; gap: yards between us and the others
local function scene(who, cursed, opt)
  opt = opt or {}
  said, orders = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local me = who == "Degdan" and TANK or MAGE
  wb = setmetatable({ name = who, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, spell = facts,
    auras = function(g) return g == cursed and { { spell = 30695, harmful = true } } or {} end,
    move_to = function(x, y) orders[#orders + 1] = { x = x, y = y } return true end, approach = function(g) orders[#orders + 1] = { near = g } return true end,
  }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  if who == "Degdan" then on_input("instance ramps") end
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 543, 0
  if who == "Degdan" then
    memory.run, memory.stop, memory.phase, memory.since = { n = 1, at = 0, last_fight = 0, pulls = 5, kills = 0, down = {} }, 1, "fight", 1000
    memory.on_map, memory.arrived, memory.fighting, memory.anchor = 543, 0, 240, { x = 0, y = 0, z = 0 }
  end
  if opt.shape then memory.bane_at = "x" end
  local gap = opt.gap or 4
  for tick = 1, 12 do
    local o = { tick = 1000 + tick, time = (1000 + tick) / 4, guid = me, map = 543, x = 0, y = 0, z = 0, facing = 0, health = 3000, max_health = 3800, power = 80, max_power = 100,
                power_type = who == "Degdan" and 1 or 0, base_mana = 0, level = 61, class = who == "Degdan" and 1 or 8, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
                errands = {}, presses = {}, auras = {}, objects = {}, in_combat = opt.in_combat == true, moving = false, move_remaining = 0, dead = false, ghost = false }
    local n = 0
    for _, m in ipairs({ { "Degdan", TANK, 1 }, { "Degzan", MAGE, 8 }, { "Degvar", LOCK, 9 } }) do
      if m[2] ~= me then
        n = n + 1
        o.units[n] = { guid = m[2], name = m[1], class = m[3], is_player = true, hostile = false, dead = false, x = -gap, y = 0, z = 0, distance = gap, health = 3000, max_health = 3800, unit_flags = 0 }
        o.party[n] = { name = m[1], guid = m[2], unit = n, in_view = true, online = true, distance = gap, x = -gap, y = 0, z = 0, health = 3000, max_health = 3800, power = 3000,
                       max_power = 3000, power_type = 0, level = 61, dead = false }
        memory.now = o.time
        if m[1] == "Degdan" and tick == 1 then on_message("Degdan", "in ramps") end
        if m[1] == "Degdan" then on_message("Degdan", string.format("st %s 543 %.1f 0.0 0.0 none 0.0 0.0 0.0 none 0 0", opt.phase or "ready", -gap))
        else on_message(m[1], "hi 543 dps 0 0 0 1 0 0 - 0") end
      end
    end
    decide(o)
  end
  local c = 0
  for _, t in ipairs(said) do if string.find(t, "Treacherous Aura on", 1, true) then c = c + 1 end end
  return orders[1], c
end
local to, n = scene("Degzan", LOCK)
expect(to and to.x and to.x > 10 and n == 1, "the fight over, the warlock cursed beside the mage: away from them, said once", tostring(to and (to.x or to.near)) .. " " .. n .. " | " .. table.concat(said, " | "))
to, n = scene("Degzan", LOCK, { phase = "fight" })
expect(to and to.x and to.x > 10 and n == 1, "the leader's word still \"fight\", no foe left: the same", tostring(to and to.x) .. " " .. n)
to, n = scene("Degzan", MAGE)
expect(to and to.x and to.x > 10 and n == 1, "cursed ourselves: away from the others", tostring(to and to.x) .. " " .. n)
to, n = scene("Degdan", LOCK)
expect(to and to.x and to.x > 10 and n == 1, "the tank and leader: away from the one cursed", tostring(to and to.x) .. " " .. n .. " | " .. table.concat(said, " | "))
to, n = scene("Degdan", LOCK, { in_combat = true })
expect(to and to.x and to.x > 10 and n == 1, "the tank not yet out of combat: the same", tostring(to and to.x) .. " " .. n)
-- Struck at 19.1 yards, spared from 19.5: the bodies count (the Horde 61s, Omor, 2026-12-25 15:52:05 to 15:52:31).
to, n = scene("Degzan", LOCK, { gap = 19 })
expect(to and to.x and to.x >= 4 and n == 1, "19 yards from the one cursed: still struck, on to 24", tostring(to and to.x) .. " " .. n)
to, n = scene("Degzan", LOCK, { gap = 22 })
expect(n == 0, "22 yards from the one cursed: nothing", n)
to, n = scene("Degdan", "nobody")
expect(n == 0, "nobody cursed: nothing", n)
to, n = scene("Degzan", LOCK, { shape = true })
expect(to and to.x and to.x > 10, "memory of another shape: no error", tostring(to and to.x))
if bad > 0 then error("failed: " .. bad) end
