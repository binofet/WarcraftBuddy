-- One that becomes something bigger if it lives is struck before all others, stands it
-- off or sleeps it (dungeon/turns.lua; Nexus-Prince Shaffar and his Ethereal Beacons, the
-- Mana-Tombs, 2026-12-27 04:31:12 to 04:32:07).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL, LORD, B1, B2 = "0000000000000300", "0000000000000401", "f1300047a80000a4", "f1300047ff000099", "f1300047ff00009a"
local said, fought, target = {}, {}, nil
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
-- opt: beacons { { guid, x, health, asleep } }, on (memory.target), sleeper, me ("Oultok": the mage's side, named `named`)
local function run(opt)
  said, fought = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local member = opt.named ~= nil
  local me = member and "0000000000000402" or LEAD
  wb = setmetatable({ name = member and "Delzin" or "Degdan", log = function(t) said[#said + 1] = t end, kept = none, keep = function() return true end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    sight = function() return true end, move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance tombs")
  memory.woke, memory.inside, memory.on_map, memory.arrived, memory.shop = "used", true, 557, 0, false
  if not member then
    memory.phase, memory.plan, memory.anchor, memory.stop, memory.target = "fight", "hold", { x = 0, y = 0, z = 0 }, 3, opt.on
    memory.leash, memory.since, memory.fighting = { ticks = 9999 }, 50000, 12490
    memory.run = { n = 6, at = 1, last_fight = 0, pulls = 31, down = {}, passed = {} }
    memory.fought, memory.sleeper, memory.slept_at = { [LORD] = true, [B1] = true, [B2] = true }, opt.sleeper, 50000
  end
  include("combat").fight = function(_, u) fought[#fought + 1] = u.guid end
  for t = 50001, 50008 do
    local o = { tick = t, time = t / 4, guid = me, map = 557, x = 0, y = 0, z = 0, facing = 0, health = 7000, max_health = 7000, power = 500, max_power = 1000, power_type = member and 0 or 1, base_mana = 300,
                level = 66, race = 1, class = member and 8 or 1, money = 1000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, bar = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    local function foe(g, e, n, x, h, m, asleep)
      o.units[#o.units + 1] = { guid = g, entry = e, name = n, hostile = true, dead = false, is_player = false, health = h, max_health = m, level = 66, x = x, y = 0, z = 0, distance = math.abs(x),
                                target = not asleep and LEAD or nil, power = 100, max_power = 100, power_type = 0, moving = false, unit_flags = 0x80000, auras = {} }
    end
    foe(LORD, 18344, "Nexus-Prince Shaffar", 3, 70000, 88056)
    for _, b in ipairs(opt.beacons) do foe(b[1], opt.kind or 18431, "Ethereal Beacon", b[2], b[3], 3549, b[4]) end
    local function mate(g, n, class)
      o.units[#o.units + 1] = { guid = g, name = n, class = class, is_player = true, hostile = false, dead = false, distance = 5, x = 0, y = 5, z = 0, health = 5000, max_health = 5000, target = LORD }
      o.party[#o.party + 1] = { name = n, guid = g, unit = #o.units, in_view = true, online = true, distance = 5, x = 0, y = 5, z = 0, health = 5000, max_health = 5000, power = 900, max_power = 900,
                                power_type = 0, level = 66, dead = false }
      on_message(n, string.format("hi 557 %s 0 0 1 1 0 0 - 0", class == 1 and "tank" or class == 5 and "healer" or "dps"))
    end
    if member then mate(LEAD, "Guxdan", 1) mate(HEAL, "Nusbel", 5) else mate(HEAL, "Degmir", 5) end
    if member then memory.orders = { time = memory.now, phase = "fight", map = 557, x = 0, y = 5, z = 0, target = opt.named } end
    decide(o)
  end
  target = memory.target
end
local function all() return tostring(target) .. " " .. tostring(fought[#fought]) .. " " .. table.concat(said, " | ") end
run({ on = B1, beacons = { { B1, 17, 663 } } })
expect(target == B1 and not has("hangs back"), "seventeen yards from our ground: we stay on it", all())
run({ on = LORD, beacons = { { B1, 12, 3549 }, { B2, 5, 2433 } } })
expect(target == B2 and has("becomes something bigger if it lives"), "from the boss to the one with the least left, said", all())
run({ on = LORD, beacons = { { B1, 8, 3549 }, { B2, 5, 2433, true } }, sleeper = B2 })
expect(target == B1 and memory.sleeper == B2, "one sleeps, one is awake: the one awake", all())
run({ on = LORD, beacons = { { B2, 5, 2433, true } }, sleeper = B2 })
expect(target == B2 and memory.sleeper ~= B2 and has("its turn"), "only the one asleep is left: its turn", all())
run({ on = LORD, beacons = { { B1, 30, 3549 } } })
expect(target == LORD, "thirty yards from our ground: not gone after", all())
run({ on = LORD, beacons = { { B2, 5, 9000 } }, kind = 18315 })
expect(target == LORD, "any other kind: as before", all())
run({ named = B2, beacons = { { B2, 12, 2433, true } } })
expect(fought[#fought] == B2, "the mage: at the one asleep that the leader names", all())
if bad > 0 then error("failed: " .. bad) end
