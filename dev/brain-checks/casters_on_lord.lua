-- One whose blow is a cast of seconds stays on him who wakes the others, not on the
-- small one that is dead before the cast is done (dungeon/last_blow.lua; Archaedas,
-- 2026-12-27 04:21:51 to 04:23:55).
local bad, inc = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none = function() end
local said, aimed = {}, {}
local LORD, SMALL, TANK = "f130000abc000001", "f130001c8d000002", "0000000000000401"
local CLASS = { Guxdan = 1, Nusbel = 5, Delzin = 8, Joxfay = 9, Bexhil = 3, Degbel = 4 }
local function base(name)
  said, aimed = {}, {}
  for k in pairs(inc) do inc[k] = nil end
  local function aim(g) aimed[#aimed + 1] = g return true end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = none, keep = function() return true end, tell = function() return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 4, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    sight = function() return true end, attack = aim, shoot = aim, approach = aim, cast = function(_, g) return aim(g) end, spell = none, uses = function() return {} end,
    move_to = function() return true end, path = function() return { length = 10, partial = false, points = {} } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  include("combat").fight = function(_, e) aim(e.guid) end
  on_input("instance ulda")
  memory.woke, memory.inside, memory.shop = "used", true, false
end
-- opt: name; lord (his health, nil: not there); far (yards to him); bites: the small one is on us
local function run(opt)
  base(opt.name)
  for tick = 1, 24 do
    local t = 8000 + tick
    local me = "0000000000000300"
    local o = { tick = t, time = t / 4, guid = me, map = 70, x = 90, y = 265, z = -52, facing = 0, health = 900, max_health = 900, power = 900, max_power = 900, power_type = 0, base_mana = 300,
                level = 38, race = 1, class = CLASS[opt.name], money = 1000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, bar = {},
                in_combat = true, moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    local function foe(g, e, n, d, h, m, on)
      o.units[#o.units + 1] = { guid = g, entry = e, name = n, hostile = true, dead = false, is_player = false, health = h, max_health = m, level = 38, x = 90 + d, y = 265, z = -52, distance = d,
                                target = on, targeting_me = on == me, power = 0, max_power = 0, power_type = 1, moving = false, unit_flags = 0x80000, auras = {} }
    end
    if opt.lord then foe(LORD, 2748, "Archaedas", opt.far or 15, opt.lord, 22860, TANK) end
    foe(SMALL, 7309, "Earthen Custodian", opt.bites and 3 or 14, 300, 349, opt.bites and me or TANK)
    local i = 0
    for _, m in ipairs({ "Guxdan", "Nusbel", "Delzin", "Joxfay", "Bexhil" }) do
      i = i + 1
      if m ~= opt.name then
        local g = string.format("%016x", 0x400 + i)
        o.units[#o.units + 1] = { guid = g, name = m, class = CLASS[m], is_player = true, hostile = false, dead = false, distance = 12, x = 102, y = 265, z = -52, health = 900, max_health = 900, target = SMALL }
        o.party[#o.party + 1] = { name = m, guid = g, unit = #o.units, in_view = true, online = true, distance = 12, x = 102, y = 265, z = -52, health = 900, max_health = 900, power = 900,
                                  max_power = 900, power_type = 0, level = 38, dead = false }
        on_message(m, string.format("hi 70 %s 0 0 0 1 0 0 - 0", m == "Nusbel" and "healer" or m == "Guxdan" and "tank" or "dps"))
      end
    end
    memory.orders = { time = memory.now, phase = "fight", map = 70, x = 102, y = 265, z = -52, target = SMALL }
    decide(o)
  end
  return aimed[#aimed]
end
local function all() return tostring(aimed[#aimed]) .. " " .. table.concat(said, " | ") end
for _, name in ipairs({ "Delzin", "Joxfay" }) do
  expect(run({ name = name, lord = 9000 }) == LORD, name .. ", who casts: stays on Archaedas", all())
end
expect(run({ name = "Bexhil", lord = 9000 }) == SMALL, "the hunter: the small one, as named", all())
expect(run({ name = "Delzin", lord = 9000, bites = true }) == SMALL, "the small one on the mage: that one", all())
expect(run({ name = "Delzin", lord = 9000, far = 40 }) == SMALL, "Archaedas out of reach: the small one, no walk to him", all())
expect(run({ name = "Delzin", lord = 200 }) == SMALL, "he has less left than the small one: as named", all())
expect(run({ name = "Delzin" }) == SMALL, "without him: the small one", all())
if bad > 0 then error("failed: " .. bad) end
