-- A walk begun to one enemy ends when the one we fight now is in reach
-- (dungeon/party.lua tank_fight; Ourdan, the Mana-Tombs, 2026-12-26 23:35:17).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL, NEAR, FAR = "0000000000000300", "0000000000000401", "f13000479b000022", "f130004789000023"
local function run(opt)
  local stops, fought, said = 0, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = none, keep = function() return true end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end, stop = function() stops = stops + 1 return true end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance tombs")
  memory.woke, memory.inside, memory.on_map, memory.arrived, memory.shop = "used", true, 557, 0, false
  memory.phase, memory.plan, memory.anchor, memory.stop, memory.target = "fight", "hold", { x = 0, y = 0, z = 0 }, 3, NEAR
  memory.leash, memory.since, memory.fighting = { ticks = 9999 }, 50000, 12500
  memory.run = { n = 6, at = 1, last_fight = 0, pulls = 31, down = {}, passed = {} }
  memory.closing_on = opt.to
  include("combat").fight = function(_, u) fought[#fought + 1] = u.guid end
  for t = 50001, 50000 + (opt.ticks or 1) do
    local o = { tick = t, time = t / 4, guid = LEAD, map = 557, x = 0, y = 0, z = 0, facing = 0, health = 7000, max_health = 7193, power = 0, max_power = 1000, power_type = 1,
      base_mana = 300, level = 65, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = true,
      objects = {}, moving = true, move_remaining = 30, dead = false, ghost = false }
    local function foe(guid, entry, name, d)
      return { guid = guid, entry = entry, name = name, hostile = true, dead = false, health = 13000, max_health = 13720, level = 65, x = d, y = 0, z = 0, distance = d, unit_flags = 0x80000,
        npc_flags = 0, reach = guid == NEAR and opt.reach or nil, dynamic_flags = 0, faction = 16, power = 3000, max_power = 3000, power_type = 0, moving = false, target = LEAD, targeting_me = true, bearing = 0, auras = {} }
    end
    o.units = { { guid = HEAL, name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = -8, y = 0, z = 0, distance = 8, health = 5265, max_health = 5265, unit_flags = 0x80000 },
      foe(NEAR, 18331, "Ethereal Darkcaster", opt.near or 2), foe(FAR, 18313, "Ethereal Sorcerer", 37) }
    o.party = { { name = "Degmir", guid = HEAL, unit = 1, in_view = true, online = true, distance = 8, x = -8, y = 0, z = 0, health = 5265, max_health = 5265, power = 7000, max_power = 7208,
      power_type = 0, level = 65, dead = false } }
    memory.now = o.time
    on_message("Degmir", "hi 557 healer 0 0 0 1 0 0 - 0")
    decide(o)
  end
  return stops, table.concat(fought, " ") .. " | " .. table.concat(said, " | ")
end
local n, got = run({ to = { guid = FAR, d = 37, asked = 50000 } })
expect(n == 1 and string.find(got, NEAR, 1, true), "walking to the Sorcerer, on the Darkcaster beside us: the walk ends", n .. " " .. got)
n, got = run({ to = { guid = FAR, d = 37, asked = 50000 }, ticks = 4 })
expect(n == 1, "once, not every tick", n .. " " .. got)
n, got = run({ to = { guid = NEAR, d = 4, asked = 50000 } })
expect(n == 0, "walking to the one we are on: goes on", n .. " " .. got)
n, got = run({ to = { guid = FAR, d = 37, asked = 50000 }, near = 12 })
expect(n == 0, "the one we are on not in reach: as before", n .. " " .. got)
n, got = run({ to = { guid = FAR, d = 37, asked = 50000 }, near = 7, reach = 5 })
expect(n == 1, "seven yards off a great one: that is in reach", n .. " " .. got)
n, got = run({ to = { guid = FAR, d = 37, asked = 50000 }, near = 7, reach = 1.5 })
expect(n == 0, "seven yards off one of our size: not", n .. " " .. got)
n, got = run({ to = "x" })
expect(n == 0, "remembered in another shape: no error", n .. " " .. got)
if bad > 0 then error("failed: " .. bad) end
