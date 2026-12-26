-- A rogue that has just vanished out of a fight gets away from what it fled and does
-- not first loot a body beside it (world/life.lua, live(); the getaway is class.slip).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function scene(class, fled, foe_at, hp)
  inc, memory = {}, {}
  local did = {}
  local names = { [1] = "Vanish", [2] = "Sprint" }
  wb = setmetatable({ name = "Ann", log = function(t) did.log = (did.log or "") .. " | " .. t end, items = function() return {} end, spawns = function() return {} end, transports = function() return {} end,
    services = function() return {} end, spellbook = function() return { { id = 1, name = "Vanish", level = 10 }, { id = 2, name = "Sprint", level = 10 } } end, spell_count = function() return 2 end,
    spell = function(i) return names[i] and { name = names[i], cost = 0, cost_percent = 0, power_type = 3, cooldown = 0, cast_time = 0, range = 0, range_friend = 0, range_min = 0, effects = { 0, 0, 0 },
      points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } end,
    cooldown = function() return 0 end, mounted = function() return false end, combo_points = function() return 0 end, auras = function() return {} end, kept = function() return {} end,
    move_to = function(x) did.x = x return true end, approach = function(g) did.near = g return true end, loot = function(g) did.loot = g return true end,
    can_fly = function() return false end, home = function() return 0, 0, 0 end, xp = function() return 0, 1000 end }, { __index = function() return function() end end })
  local life = include("life")
  memory.fled = fled and 1000 - fled or nil
  local function unit(guid, x, more) local u = { guid = guid, entry = 5, name = guid, level = 20, x = x, y = 0, z = 0, distance = x, bearing = 0, health = 100, max_health = 100, npc_flags = 0, unit_flags = 0,
    dynamic_flags = 0, faction = 14, moving = false } for k, v in pairs(more) do u[k] = v end return u end
  local o = { guid = "me", tick = 1000, time = 250, map = 1, x = 0, y = 0, z = 0, facing = 0, level = 22, race = 8, class = class, health = hp or 320, max_health = 1000, power = 100, max_power = 100, power_type = 3,
    base_mana = 0, money = 100, free_slots = 10, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false, xp = 0, next_xp = 1000,
    units = { unit("BODY", 6, { dead = true, health = 0, lootable = true }), unit("FOE", foe_at, { hostile = true }) }, objects = {}, party = {}, auras = {}, items = {}, quests = {}, presses = {}, errands = {} }
  local ok, err = pcall(life.decide, o, { name = "horde", hubs = {} })
  did.err = not ok and err or nil
  return did
end
local d = scene(4, 4, 8)
expect(d.x and d.x < -5 and not d.near and not d.loot, "vanished a second ago, the foe 8 yd off: away, no looting", tostring(d.x) .. " " .. tostring(d.near) .. " " .. tostring(d.err))
d = scene(4, nil, 8)
expect(d.near == "BODY", "nothing fled: to the body, as before", tostring(d.x) .. " " .. tostring(d.err))
d = scene(4, 4, 40)
expect(d.near == "BODY", "nobody near any more: to the body", tostring(d.x) .. " " .. tostring(d.err))
d = scene(4, 100, 8)
expect(d.near == "BODY", "long ago: to the body", tostring(d.x) .. " " .. tostring(d.err))
d = scene(4, 4, 8, 900)
expect(d.near == "BODY", "hardly hurt: no getaway, to the body", tostring(d.x) .. " " .. tostring(d.err))
d = scene(1, 4, 8)
expect(d.near == "BODY", "a class without one: to the body", tostring(d.x) .. " " .. tostring(d.err))
if bad > 0 then error(bad .. " wrong") end
