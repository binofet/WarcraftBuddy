-- Gone back to for a boss behind a lever: to the lever first (the Alliance 61s
-- and Broggok, 2026-12-25 18:11 to 18:16).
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
  on_input("instance bf")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 542, 0
  include("combat").support = function() healed = healed + 1 return true end
end
local function base(t, guid, class, x)
  return { tick = t, time = t / 4, guid = guid, map = 542, x = x, y = 0, z = 0, facing = 0, health = 600, max_health = 600, power = 900, max_power = 1000,
           power_type = class == 1 and 1 or 0, base_mana = 300, level = 62, class = class, money = 10000, free_slots = 20, items = {}, units = {}, party = {},
           errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
end
local function add(o, name, guid, class, x, hp)
  local d = math.abs(x - o.x)
  o.units[#o.units + 1] = { guid = guid, name = name, class = class, is_player = true, hostile = false, dead = false, x = x, y = 0, z = 0, distance = d,
                            health = hp, max_health = 600, unit_flags = 0x80000 }
  o.party[#o.party + 1] = { name = name, guid = guid, unit = #o.units, in_view = true, online = true, distance = d, x = x, y = 0, z = 0, health = hp,
                            max_health = 600, power = 900, max_power = 1000, power_type = 0, level = 62, dead = false }
end


local M = "0000000000000999"
local function run(opt)
  load_as("Degdan")
  local stops = include("instances").instances.bf.stops
  memory.phase, memory.stop = "ready", opt.at
  memory.chore = { name = stops[2].name, begun = 1, tries = 1, walk = 0, first = 2, at = 2, last = 50000 }
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {}, backing = opt.backing, resume = opt.resume, passed = {} }
  for i, s in ipairs(stops) do if s.boss and i ~= 3 then memory.run.down[s.boss] = true end end
  if opt.order then on_input("stop " .. opt.order) end
  if opt.over then memory.run.down[stops[3].boss], memory.stop = true, 4 end
  for t = 50001, 50016 do
    local o = base(t, LEAD, 1, 440)
    o.in_combat, o.z = false, 9.6
    add(o, "Degmir", HEAL, 5, 437, 600)
    if opt.seen then
      o.units[#o.units + 1] = { guid = M, entry = stops[3].boss, name = "Broggok", hostile = true, dead = false, health = 30000, max_health = 30000, level = 63,
        x = 455, y = -58, z = 9.6, distance = 60, unit_flags = 0, npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0, moving = false }
    end
    memory.now = o.time
    on_message("Degmir", "hi 542 healer 0 0 0 1 0 0 - 0")
    memory.heard.degmir = { time = o.time, map = 542, role = "healer", close = true }
    decide(o)
  end
  return memory.stop
end
local n = run({ at = 5 })
expect(n == 2, "the route done, Broggok not down: back to his lever", n)
n = run({ at = 4, seen = true })
expect(n == 2, "seen in passing behind his bars: his lever first", n)
n = run({ at = 3, backing = 3, order = 2 })
expect(n == 2, "sent to the lever while gone back for him: there", n)
n = run({ at = 4, order = 2, over = true })
expect(n == 4, "sent to the lever, and he falls: on from where we were", n)
local L = include("lever")
expect(L.first and L.first({ { boss = 1 }, { boss = 2 } }, 2) == 2 and L.first({ { boss = 1 } }, 1) == 1, "no lever before it: its own stop")
if bad > 0 then error("failed: " .. bad) end
