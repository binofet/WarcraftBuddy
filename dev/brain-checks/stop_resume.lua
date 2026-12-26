-- "stop N" by hand in a run, for a boss still up: when it is over, on from the
-- stop we were at (dg4h in Blackfathom, 2026-12-25 17:21).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL = "0000000000000300", "0000000000000401"
local said, went, healed

local function load_as(name)
  said, went, healed = {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end,
    move_to = function(x, y) went[#went + 1] = string.format("%.0f %.0f", x, y) return true end,
    approach = function(g) went[#went + 1] = "to " .. g return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 34, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 34, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
           power_type = class == 1 and 1 or 0, base_mana = 300, level = 24, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function add(o, name, guid, class, x, hp)
  local d = math.abs(x - o.x)
  o.units[#o.units + 1] = { guid = guid, name = name, class = class, is_player = true, hostile = false, dead = false, x = x, y = 0, z = 0, distance = d,
                            health = hp, max_health = 600, unit_flags = 0x80000 }
  o.party[#o.party + 1] = { name = name, guid = guid, unit = #o.units, in_view = true, online = true, distance = d, x = x, y = 0, z = 0, health = hp,
                            max_health = 600, power = 900, max_power = 1000, power_type = 0, level = 24, dead = false }
end

local function sent(n, opt)
  opt = opt or {}
  load_as("Degdan")
  memory.phase, memory.stop = "ready", opt.at or 4
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {}, done = opt.done, backing = opt.backing, resume = opt.resume }
  local stops = include("instances").instances.stocks.stops
  if opt.down then memory.run.down[stops[n].boss] = true end
  on_input("stop " .. n)
  local went_to = memory.stop
  memory.run.down[stops[n].boss] = true
  memory.stop = n + 1   -- the stop is over, as clear() and seek() leave it
  local o = base(50001, LEAD, 1, 0)
  o.in_combat = false
  add(o, "Degmir", HEAL, 5, -3, 600)
  memory.now = o.time
  on_message("Degmir", "hi 34 healer 0 0 0 1 0 0 - 0")
  memory.heard.degmir = { time = o.time, map = 34, role = "healer", close = true }
  decide(o)
  return went_to, memory.stop
end
local a, b = sent(2)
expect(a == 2 and b == 4, "sent back from stop 4 to 2: 2, then 4 again", a .. " " .. b)
a, b = sent(2, { down = true })
expect(a == 2 and b == 3, "its boss down already: the route from there, as before", a .. " " .. b)
a, b = sent(3, { at = 1 })
expect(a == 3 and b == 4, "sent forward: as before", a .. " " .. b)
a, b = sent(2, { at = 3, backing = 3, resume = 5 })
expect(a == 2 and b == 5, "sent back while gone back already: on from the first place", a .. " " .. b)
a, b = sent(2, { backing = "x", resume = {} })
expect(a == 2 and b == 4, "memory of another shape: no error", a .. " " .. b)
if bad > 0 then error("failed: " .. bad) end
