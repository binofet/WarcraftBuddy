-- A resident of Outland moves its house on when another inn there has more quests open to it than are left at its own and in
-- hand (world/resident.lua, onward). Nobody who came to Hellfire ever left it: its towns keep a count of quests to 66.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local THRALLMAR = { entry = 16602, map = 530, x = 191, y = 2611, z = 87, name = "Floyd Pinkus" }
local ZABRA = { entry = 18245, x = 245, y = 7866, z = 20, name = "Zabra'jin's keeper" }
local EAST = { entry = 99, x = 10000, y = -7000, z = 20, name = "a keeper of Quel'Thalas" }
local said, moves, kept, open, hot, held_at
local function start(over)
  inc, said, moves, memory = {}, {}, {}, {}
  hot, held_at = nil, 530
  kept = { resident = { inn = THRALLMAR, home = THRALLMAR.entry } }
  for k, v in pairs(over or {}) do kept[k] = v end
  local names = { [THRALLMAR.entry] = THRALLMAR.name, [ZABRA.entry] = ZABRA.name, [EAST.entry] = EAST.name }
  wb = setmetatable({ name = "Tarnus", log = function(t) said[#said + 1] = t end, kept = function() return kept end, keep = function(k) kept = k return true end,
    services = function(flags) return flags == 0x10000 and { { entry = THRALLMAR.entry, x = THRALLMAR.x, y = THRALLMAR.y, z = 87, distance = 50 }, { entry = ZABRA.entry, x = ZABRA.x, y = ZABRA.y, z = 20, distance = 5200 },
      { entry = EAST.entry, x = EAST.x, y = EAST.y, z = 20, distance = 13000 } } or {} end,
    creature = function(e) return { name = names[e] or "?" } end, home = function() return 530, THRALLMAR.x, THRALLMAR.y, 87, 1 end,
    bind = function() return true end, move_to = function(x, y) moves[#moves + 1] = { x = x, y = y } return true end,
    path = function(x, y, z) return { length = 450, points = { { x, y, z } }, partial = false } end,
    spellbook = function() return {} end, spell_count = function() return 0 end, sellers = function() return {} end,
    quest_givers = function(id) return { { kind = "creature", entry = id } } end, spawns = function(e) return e >= 1 and e < 50 and held_at == 530 and { { x = 200, y = 2600, z = 87, distance = 20 } } or {} end,      -- (as the client: our map only, unnamed)
    cooldown = function() return 0 end, xp = function() return 0, 100 end }, { __index = function() return none end })
  assert(loadfile(BRAINS .. "/world/resident.lua"))()
  include("quest_places").givers = function()
    local list = {}
    for i, place in ipairs({ THRALLMAR, ZABRA, EAST }) do
      local ids = {}
      for n = 1, open[i] or 0 do ids[n] = i * 1000 + n end
      if #ids > 0 then list[#list + 1] = { entry = i, x = place.x + 20, y = place.y, z = 0, ids = ids } end
    end
    return list
  end
  local travel = include("travel")
  local real = travel.hot
  travel.hot = function(obs, map, x, y) if hot then return true end return false end
end
local function run(from, to, over)
  for t = from, to do
    local o = { tick = t, time = t / 4, guid = "00000000000001a3", map = 530, x = 180, y = 2600, z = 87, facing = 0, race = 6, health = 4000, max_health = 4000, power = 100, max_power = 100,
      power_type = 0, level = 63, class = 11, money = 0, free_slots = 12, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, quests = {}, objects = {},
      in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    for k, v in pairs(over or {}) do o[k] = v end
    decide(o)
  end
end
local function inn() return memory.resident and memory.resident.inn and memory.resident.inn.entry end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end

open = { 4, 8 } start() run(230, 245)
expect(inn() == ZABRA.entry and has("8 quests open round Zabra'jin's keeper for one of 63, 4 left here and in hand"), "8 open in Zangarmarsh, 4 left at Thrallmar: on, and said", table.concat(said, " | "))
expect(kept.resident.inn.entry == ZABRA.entry and kept.resident.inn.onward == true and not kept.resident.home, "kept for a restart, home not yet")
expect(not memory.resident.home_done, "and it goes to live there")
local k = kept
open = { 9, 1 } memory.resident.home_done = true run(470, 485)
expect(inn() == ZABRA.entry, "six hours before it moves again", inn())
start() kept = k memory = {} run(1, 12)
expect(inn() == ZABRA.entry, "after a restart on the way: still there", inn())

open = { 8, 8 } start() run(230, 245)
expect(inn() == THRALLMAR.entry, "no more there than here: stays", inn())
open = { 4, 8 } start() run(230, 245, { quests = { { id = 1, objectives = {} }, { id = 2, objectives = {} }, { id = 3, objectives = {} }, { id = 4, objectives = {} } } })
expect(inn() == THRALLMAR.entry, "four of Hellfire's in hand: those first", inn())
open = { 4, 8 } start() held_at = 0 run(230, 245, { quests = { { id = 1, objectives = {} }, { id = 2, objectives = {} }, { id = 3, objectives = {} }, { id = 4, objectives = {} } } })
expect(inn() == ZABRA.entry, "four old ones of Azeroth in hand hold nobody", inn())
open = { 4, 8 } start() hot = true run(230, 245)
expect(inn() == THRALLMAR.entry, "its ground is above us: not", inn())
open = { 4, 8 } start() run(230, 245, { party = { { name = "Kerbel", guid = "0000000000000a02", health = 1, max_health = 1 } } })
expect(inn() == THRALLMAR.entry, "not in company", inn())
open = { 0, 0, 12 } start() run(230, 245)
expect(inn() == THRALLMAR.entry, "Quel'Thalas is another land of the same map", inn())
open = { 0, 8 } start() memory.resident = { unreached = { [ZABRA.entry] = true } } run(230, 245)
expect(inn() == THRALLMAR.entry, "a town there was no way to is passed over", inn())

-- Killed on the way there.
open = { 4, 8 } start() run(230, 245)
local used
wb.use_item, wb.resident_use_item = function(g) used = g end, function(g) used = g end      -- (the second: past guard_hearth)
wb.items = function() return { { entry = 6948, guid = "STONE" } } end
local far = { x = 200, y = 5000, items = { { entry = 6948, guid = "STONE" } } }
memory.stats = memory.stats or {}
local before = memory.stats.deaths or 0
memory.stats.deaths = before + 1 run(246, 250, far)
expect(inn() == ZABRA.entry and not used, "killed once on the way: on", inn())
memory.stats.deaths = before + 2 run(251, 255, far)
expect(inn() == THRALLMAR.entry and has("killed twice on the way to Zabra'jin's keeper: back to Floyd Pinkus"), "twice: the old town again", inn())
expect(used == "STONE", "and by the stone", tostring(used))
expect(kept.resident.inn.entry == THRALLMAR.entry and kept.resident.home == THRALLMAR.entry, "kept so for a restart")
memory.resident.onward_at = nil run(470, 485)
expect(inn() == THRALLMAR.entry, "and not sent there again", inn())
open = { 4, 8 } start() run(230, 245)
memory.resident.home_done = true memory.stats = { deaths = 9 } run(246, 250)
expect(inn() == ZABRA.entry, "once at home there deaths send nobody back", inn())
if bad > 0 then error(bad .. " wrong") end
