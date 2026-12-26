-- The way is cleared from 350 yards before the meeting place, and once begun
-- to 450: a foe standing behind the line had the leader turn on it (dga
-- before the Armory, 2026-12-25 15:12:37 to 15:18:50: at 349 yards to the
-- Scarlet Vanguard, at 351 on to the door, twice a second).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local MEET
local tick
local function start(extra)
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = none, kept = function() return nil end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 0 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, sight = function() return true end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smarm")
  MEET = include("instances").instances.smarm.outside.meet
  memory.woke, memory.on_map, memory.arrived, memory.phase, memory.since = "used", 0, 0, "travel", 1000
  memory.made_run, memory.shopped = true, true
  for k, v in pairs(extra or {}) do memory[k] = v end
  tick = 1000
end
-- A second at `gap` yards from the meeting place; the phases seen.
local function at(gap)
  local seen = {}
  for _ = 1, 4 do
    tick = tick + 1
    local o = { tick = tick, time = tick / 4, guid = "0000000000000300", map = 0, x = MEET.x - gap, y = MEET.y, z = MEET.z, facing = 0, health = 900, max_health = 900,
                power = 0, max_power = 1000, power_type = 1, base_mana = 0, level = 34, class = 1, race = 1, money = 10000, free_slots = 20, items = {}, units = {},
                party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    for i, n in ipairs({ "Degmir", "Degzan", "Degvar", "Degbel" }) do
      o.party[i] = { name = n, guid = string.format("%016x", 0x400 + i), in_view = true, online = true, distance = 3, x = o.x, y = o.y + 3, z = o.z, health = 900,
                     max_health = 900, power = 900, max_power = 900, power_type = 0, level = 34, dead = false }
    end
    memory.now = o.time
    decide(o)
    seen[#seen + 1] = memory.phase or "none"
  end
  return memory.phase, table.concat(seen, " ")
end
start()
local p, all = at(360)
expect(p == "travel", "360 yards off, not begun: travels", all)
p, all = at(345)
expect(p ~= "travel", "345: clears the way", all)
p, all = at(355)
expect(p ~= "travel", "355, begun: clears on", all)
p, all = at(460)
expect(p == "travel", "460: travels again", all)
p, all = at(360)
expect(p == "travel", "360 after that: travels", all)
start({ clearing_to = "x" })
local ok
ok, all = pcall(at, 360)
expect(ok and memory.phase == "travel", "memory of another shape: no error, travels", all)
if bad > 0 then error("failed: " .. bad) end
