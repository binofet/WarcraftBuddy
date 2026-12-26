-- At the corner of a pull that shoots, none of them come yet: the tank stays
-- (dungeon/los.lua; the Alliance 61s in the Blood Furnace, 2026-12-25 17:24:48:
-- at the corner, about, and 37 yards back up to seven imps).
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
local function foe(o, i, x, on)
  o.units[#o.units + 1] = { guid = "f1300006ac00000" .. i, entry = 1707, name = "Defias Captive", hostile = true, dead = false, health = 900, max_health = 900,
    x = x, y = 0, z = 0, distance = math.abs(x - o.x), target = on, targeting_me = on == o.guid, in_combat = true, level = 23, unit_flags = 0x80000,
    npc_flags = 0, dynamic_flags = 0, faction = 16, power = 0, max_power = 0, moving = false }
end



-- The tank at 0, his corner; the foes `far` off until tick `come`, then beside him.
local function tank(ticks, far, come, opt)
  opt = opt or {}
  load_as("Degdan")
  wb.sight = function() return false end
  memory.phase, memory.stop, memory.since = "pull", 1, 49990
  memory.run = { n = 3, at = 1, last_fight = 0, pulls = 4, down = {} }
  memory.plan, memory.anchor, memory.expect, memory.fight, memory.fighting = "far", { x = 0, y = 0, z = 0 }, 5, { pull = 4 }, 12490
  memory.target = "f1300006ac000001"
  if opt.los ~= false then memory.los_pull = opt.los or { guid = "f1300006ac000001", tick = 49980, at = { x = 0, y = 0, z = 0 } } end
  local left, fought
  include("combat").fight = function() fought = true end
  for t = 50001, 50000 + ticks do
    local o = base(t, LEAD, 1, 0)
    add(o, "Degmir", HEAL, 5, -15, 500)
    for i = 1, 5 do foe(o, i, (come and t - 50000 >= come) and 4 or far, LEAD) end
    memory.now = o.time
    went = {}
    decide(o)
    for _, w in ipairs(went) do if not left and (string.find(w, "to f13", 1, true) or tonumber(string.match(w, "^(%-?%d+)")) and tonumber(string.match(w, "^(%-?%d+)")) > 4) then left = t - 50000 end end
    if (memory.phase == "fight" or fought) and not left then left = t - 50000 end
  end
  return left, table.concat(said, " | ")
end
local left, lines = tank(40, 37)
expect(left == nil, "all awake, 37 yards off, out of sight: he stays", tostring(left) .. " " .. lines)
expect(string.find(lines, "we stay, twelve seconds", 1, true), "and says so", lines)
left, lines = tank(80, 37)
expect(left and left >= 45 and left <= 60, "twelve seconds and none come: to them", tostring(left) .. " " .. lines)
left, lines = tank(40, 37, 16)
expect(left and left >= 16 and left <= 20, "they come round it: fought at once", tostring(left) .. " " .. lines)
left, lines = tank(40, 37, nil, { los = false })
expect(left and left < 6, "no corner chosen for shooters: as before", tostring(left) .. " " .. lines)
left, lines = tank(40, 37, nil, { los = { at = 7 } })
expect(left and left < 6, "memory of another shape: no error", tostring(left) .. " " .. lines)
if bad > 0 then error("failed: " .. bad) end
