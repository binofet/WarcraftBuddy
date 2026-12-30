-- What a boss plants to mend himself is killed first by those of us who
-- shoot, and nobody steps off it (dungeon/mends.lua; dg5h, the Slave Pens,
-- 2026-12-26 04:51).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local said, went, aimed = {}, 0, {}
local function has(t) for i, s in ipairs(said) do if string.find(s, t, 1, true) then return i end end end
local function all() return table.concat(said, " | ") end
local MINE, AGENT, GUARD = "f130004ef0000001", "f130004615000002", "f130001858000003"
local CLASS = { Guxdan = 1, Nusbel = 5, Delzin = 8, Joxfay = 4, Bexhil = 3 }
-- opt: name, seconds, d (yards to the mine), shooters (false: none), lives (seconds the mine lives), lead
local function run(opt)
  said, went, aimed = {}, 0, {}
  for k in pairs(inc) do inc[k] = nil end
  local function aim(g) aimed[#aimed + 1] = g return true end
  wb = setmetatable({ name = opt.name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, keep = function() return true end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function(e) return { type = e == opt.other and (opt.kind or opt.root and 11) or 7, rank = 1 } end,
    auras = function(g) return opt.root and g == "0000000000000401" and { { spell = opt.root, remaining = 8 } } or {} end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    sight = function() return true end, attack = aim, shoot = aim, approach = aim, cast = function(_, g) return aim(g) end, spell = function(id) return id == 31983 and { name = "Earthgrab", radius = 10, auras = { 26, 0, 3 }, effects = { 6, 3, 6 }, points = {}, targets = {}, cost = 0, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 0, range = 30, range_min = 0, range_friend = 0 } or nil end, uses = function() return {} end,
    move_to = function() went = went + 1 return true end, path = function() return { length = 10, partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  include("combat").fight = function(_, e) aim(e.guid) end
  on_input("instance " .. (opt.key or "slave"))
  memory.woke, memory.inside, memory.shop = "used", true, false
  local first
  for tick = 1, 12 + opt.seconds * 4 do
    local t = 8000 + tick
    local o = { tick = t, time = t / 4, guid = "0000000000000300", map = opt.map or 547, x = -700, y = 550, z = -280, facing = 0, health = 900, max_health = 900, power = 900, max_power = 900,
                power_type = opt.name == "Guxdan" and 1 or 0, base_mana = 300, level = 27, race = 1, class = CLASS[opt.name], money = 1000, free_slots = 20, items = {}, units = {}, party = {}, errands = {},
                presses = {}, auras = {}, objects = {}, bar = {}, in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    local function foe(g, e, n, d) o.units[#o.units + 1] = { guid = g, entry = e, name = n, hostile = true, dead = false, health = e == (opt.other or 20208) and 5 or 1000, max_health = e == (opt.other or 20208) and 5 or 1000, level = 27,
      x = -700 + d, y = 550, z = -280, distance = math.abs(d), target = opt.name == "Guxdan" and o.guid or "0000000000000401", targeting_me = opt.name == "Guxdan", power = 0, max_power = 0, power_type = 1, moving = false, facing = 0, reach = 1.5, unit_flags = 0x80000 } end
    local i = 0
    for _, m in ipairs({ "Guxdan", "Nusbel", "Delzin", "Joxfay", "Bexhil" }) do
      i = i + 1
      if m ~= opt.name then
        local g = string.format("%016x", 0x400 + i)
        o.units[#o.units + 1] = { guid = g, name = m, class = opt.shooters == false and (CLASS[m] == 8 or CLASS[m] == 3) and 4 or CLASS[m], is_player = true, hostile = false, dead = false, distance = 3, x = -702, y = 551, z = -280,
                                  health = 900, max_health = 900, target = AGENT }
        o.party[#o.party + 1] = { name = m, guid = g, unit = #o.units, in_view = true, online = true, distance = 3, x = -702, y = 551, z = -280, health = 900, max_health = 900, power = 900, max_power = 900,
                                  power_type = 0, level = 27, dead = false }
        on_message(m, string.format("hi " .. (opt.map or 547) .. " %s 0 0 0 1 0 0 - 0", m == "Nusbel" and "healer" or m == "Guxdan" and "tank" or "dps"))
      end
    end
    if opt.lead then foe(GUARD, 6233, "Mechanized Guardian", 4) end
    if not opt.alone or tick <= 12 then foe(AGENT, 17941, "Mennu the Betrayer", opt.near or 9) end
    if tick > 12 and (not opt.lives or tick - 12 <= opt.lives * 4) then foe(MINE, opt.other or 20208, opt.what or opt.other and "Corrupted Nova Totem" or "Mennu's Healing Ward", opt.d or 5) end
    if opt.lead and tick == 1 then memory.target = GUARD end
    if opt.name ~= "Guxdan" then memory.orders = { time = memory.now, phase = "fight", map = opt.map or 547, x = -702, y = 551, z = -280, target = AGENT } end
    decide(o)
    if not first and has("off ") then first = (tick - 12) / 4 end
  end
  return first
end
local function shot() for _, g in ipairs(aimed) do if g == MINE then return true end end return false end
for _, name in ipairs({ "Bexhil", "Delzin" }) do
  local first = run({ name = name, seconds = 3, d = 5 })
  expect(shot() and aimed[#aimed] == MINE and not first, name .. ": the ward is shot, and not stepped off", tostring(first) .. all())
end
run({ name = "Delzin", seconds = 3, d = 25 })
expect(shot() and has("mends them, 25 yards off: killed first"), "twenty-five yards off too, said", all())
run({ name = "Delzin", seconds = 3, d = 34 })
expect(not shot(), "out of reach: not run after", all())
local first = run({ name = "Nusbel", seconds = 3 })
expect(not first and not shot(), "the healer heals on, where they stand", tostring(first) .. all())
first = run({ name = "Delzin", seconds = 3, other = 18179 })
expect(first and not has("mends them"), "a totem that harms is still stepped off", tostring(first) .. all())
-- What holds the tank (the Slave Pens, 2026-12-26 12:43:15; the tank is two yards behind us).
run({ name = "Delzin", seconds = 3, other = 18176, root = 31983, d = 12 })
expect(not shot(), "the tank held, the totem beyond its root's reach of him: not that one", all())
run({ name = "Delzin", seconds = 3, other = 18176, root = 31983, d = -11 })
expect(shot() and has("holds guxdan, 11 yards off us: killed first"), "the totem that holds the tank is killed first, said", all())
run({ name = "Delzin", seconds = 3, other = 18176, d = -11 })
expect(not shot(), "nobody held: no shot at it", all())
run({ name = "Delzin", seconds = 3, other = 18177, root = 31983, d = -11 })
expect(not shot(), "one that harms nobody: no shot at it", all())
-- Zul'Farrak: the witch doctors' totems shot and not run from, the wards and the Servants not stepped off.
local function zf(name, entry, what) return run({ name = name, seconds = 3, key = "zf", map = 209, other = entry, what = what, kind = string.find(what, "Totem") and 11 or 10, near = name == "Guxdan" and 3 or nil }) end
first = zf("Delzin", 6017, "Lava Spout Totem")
expect(shot() and not first and has("Lava Spout Totem burns us, 5 yards off: killed first"), "a Lava Spout Totem is shot, and not stepped off", tostring(first) .. all())
first = zf("Guxdan", 6017, "Lava Spout Totem")
expect(not first, "the tank keeps his place beside it", tostring(first) .. all())
first = zf("Delzin", 7785, "Ward of Zum'rah")
expect(shot() and not first, "the Ward of Zum'rah the same", tostring(first) .. all())
for _, name in ipairs({ "Guxdan", "Delzin" }) do
  first = zf(name, 8179, "Greater Healing Ward")
  expect(not first, name .. " does not step off a Greater Healing Ward", tostring(first) .. all())
end
first = zf("Delzin", 8156, "Servant of Antu'sul")
expect(not first, "nor off a Servant", tostring(first) .. all())
first = zf("Guxdan", 6066, "Earthgrab Totem")
expect(first, "off an Earthgrab Totem, as before", all())
if bad > 0 then error("failed: " .. bad) end
