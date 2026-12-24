-- A minute outside the instance, alive, drops the kept run (hearthed out),
-- but not with Resurrection Sickness on us: that is a spirit healer's res
-- after a death (dga, 2026-12-24 00:44: restarted as ghosts after the
-- Gnomeregan wipe, a spirit healer's res, the kept run dropped).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local kept, auras
local none = function() end
local SPELLS = { [15007] = "Resurrection Sickness", [8326] = "Ghost" }
local function run(with_aura)
  kept = { assigned = "gnomer", dungeon = { instance = "gnomer", map = 90, stop = 2, n = 16, down = {} } }
  auras = with_aura and { { spell = 15007 } } or {}
  wb = setmetatable({
    name = "Degdan", log = none,
    keep = function(k) kept = k return true end, kept = function() return kept end,
    auras = function() return auras end,
    spell = function(id) return SPELLS[id] and { name = SPELLS[id], cost = 0, cost_percent = 0, power_type = 1, cooldown = 0, cast_time = 0, range = 0,
                                                 range_min = 0, range_friend = 0, effects = { 0, 0, 0 }, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, targets = { 0, 0, 0 } } or nil end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, creature = function() return nil end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end, path = function() return { length = 10, points = 2 } end,
  }, { __index = function() return none end })
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance gnomer")
  memory.woke = "outside"
  for i = 0, 90, 5 do
    local o = { tick = 1000 + i * 4, time = 5000 + i, guid = "0000000000000300", map = 0, x = -5163, y = 927, z = 257, facing = 0,
                health = 900, max_health = 900, power = 0, max_power = 100, power_type = 1, base_mana = 0, level = 28, class = 1, money = 10000,
                free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = false,
                moving = false, move_remaining = 0, dead = false, ghost = false }
    memory.now = o.time
    decide(o)
  end
  return kept.dungeon
end
expect(run(false) == nil, "alive outside a minute and a half, no sickness: the kept run is dropped", "kept")
expect(run(true) ~= nil and run(true).stop == 2, "with Resurrection Sickness: the kept run is kept", "dropped")
if bad > 0 then error("failed: " .. bad) end
