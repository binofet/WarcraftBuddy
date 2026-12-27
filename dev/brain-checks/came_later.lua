-- What joins a fight under way and is weaker dies first (dungeon/came_later.lua;
-- Ouldan, the Mana-Tombs, 2026-12-26 23:38:09 to 23:39:07).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local LEAD, HEAL, BIND, WRAITH = "0000000000000300", "0000000000000401", "f1300047880000aa", "f1300047da0000c8"
local function run(opt)
  local stops, fought, said = 0, {}, {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = none, keep = function() return true end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end, stop = function() stops = stops + 1 return true end,
    blows = opt.blows and function() return opt.blows end or nil,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance tombs")
  memory.woke, memory.inside, memory.on_map, memory.arrived, memory.shop = "used", true, 557, 0, false
  memory.phase, memory.plan, memory.anchor, memory.stop, memory.target = "fight", "hold", { x = 0, y = 0, z = 0 }, 3, BIND
  memory.leash, memory.since, memory.fighting = { ticks = 9999 }, 50000, 12500
  memory.run = { n = 6, at = 1, last_fight = 0, pulls = 31, down = {}, passed = {} }
  memory.fought, memory.came_later = { [BIND] = true }, opt.kept
  include("combat").fight = function(_, u) fought[#fought + 1] = u.guid end
  for t = 50001, 50000 + (8) do
    local o = { tick = t, time = t / 4, guid = LEAD, map = 557, x = 0, y = 0, z = 0, facing = 0, health = 7000, max_health = 7193, power = 0, max_power = 1000, power_type = 1,
      base_mana = 300, level = 65, class = 1, money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, in_combat = true,
      objects = {}, moving = true, move_remaining = 30, dead = false, ghost = false }
    local function foe(guid, entry, name, d, hp, most)
      return { guid = guid, entry = entry, name = name, hostile = true, dead = false, health = hp, max_health = most, level = 65, x = d, y = 0, z = 0, distance = d, unit_flags = 0x80000,
        npc_flags = 0, dynamic_flags = 0, faction = 16, power = 3000, max_power = 3000, power_type = 0, moving = false, target = LEAD, targeting_me = true, bearing = 0, auras = {} }
    end
    o.units = { { guid = HEAL, name = "Degmir", class = 5, is_player = true, hostile = false, dead = false, x = -8, y = 0, z = 0, distance = 8, health = 5265, max_health = 5265, unit_flags = 0x80000 },
      foe(BIND, opt.entry or 18312, "Ethereal Spellbinder", 3, opt.left or 13000, 14187) }
    if t > 50002 then o.units[3] = foe(WRAITH, 18394, "Ethereal Wraith", opt.far or 9, opt.whole or 4228, opt.whole or 4228) end
    o.party = { { name = "Degmir", guid = HEAL, unit = 1, in_view = true, online = true, distance = 8, x = -8, y = 0, z = 0, health = 5265, max_health = 5265, power = 7000, max_power = 7208,
      power_type = 0, level = 65, dead = false } }
    memory.now = o.time
    on_message("Degmir", "hi 557 healer 0 0 0 1 0 0 - 0")
    decide(o)
  end
  return memory.target, table.concat(said, " | ")
end
local n, got = run({})
expect(n == WRAITH and string.find(got, "it came later and falls sooner", 1, true), "a Wraith comes, 4,228 to 13,000: it first", tostring(n) .. " " .. got)
n, got = run({ left = 3000 })
expect(n == BIND, "the one we are on falls sooner: it first", tostring(n) .. " " .. got)
n, got = run({ whole = 14187 })
expect(n == BIND, "as strong as ours: as before", tostring(n) .. " " .. got)
n, got = run({ far = 30 })
expect(n == BIND, "thirty yards off, ours beside us: as before", tostring(n) .. " " .. got)
n, got = run({ entry = 18344 })
expect(n == BIND, "on a boss of the row: as before", tostring(n) .. " " .. got)
local function deals(by, amount, kind) return { by = by, to = LEAD, kind = kind or "spell", amount = amount, landed = true, age = 0.1 } end
n, got = run({ entry = 18344, blows = { deals(BIND, 106), deals(WRAITH, 68) } })
expect(n == WRAITH and string.find(got, "a second with 4228 health left", 1, true), "on a boss, and the newcomer deals more for its health: it first, with the figures", tostring(n) .. " " .. got)
n, got = run({ entry = 18344, blows = { deals(BIND, 400), deals(WRAITH, 10) } })
expect(n == BIND, "it deals next to nothing: the boss", tostring(n) .. " " .. got)
n, got = run({ entry = 18344, blows = { deals(BIND, 100), deals(WRAITH, 900, "heal") } })
expect(n == BIND, "it only mends: that is another rule's", tostring(n) .. " " .. got)
do
  local M = include("came_later")
  memory.fighting, memory.came_later = 100, { fight = 100, who = { u = true }, from = { u = 100, n = 100 }, dealt = { u = 200, n = 9000 }, time = 110 }
  local why = M.first({ guid = "u", health = 4000, max_health = 4228 }, { guid = "n", health = 13000, max_health = 14187 }, false)
  expect(why == nil, "both counted, and ours deals far more for its health: ours", tostring(why))
end
n, got = run({ left = 3000, blows = { deals(BIND, 38), deals(WRAITH, 123) } })
expect(n == WRAITH, "ours falls sooner, the newcomer deals three times as much: it first", tostring(n) .. " " .. got)
for _, k in ipairs({ { fight = 12500, who = {}, dealt = 3, from = {} }, { fight = 12500, who = {}, dealt = { [BIND] = "x" }, from = { [BIND] = "x" }, time = "x" } }) do
  n, got = run({ kept = k, blows = { deals(BIND, 38), deals(WRAITH, 123) } })
  expect(n == WRAITH, "the count of another shape: no error", tostring(n) .. " " .. got)
end
for _, k in ipairs({ "x", { fight = 12500 }, { fight = 12500, who = 3 } }) do
  n, got = run({ kept = k })
  expect(n == WRAITH, "remembered in another shape: no error", tostring(n) .. " " .. got)
end
if bad > 0 then error("failed: " .. bad) end
