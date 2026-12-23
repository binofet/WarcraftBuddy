-- A `talk` stop (Shadowfang Keep's prisoner): the leader walks up, says hello,
-- chooses the plain option that names the door, waits while the door opens,
-- and goes on; with nobody there it says so and goes on without.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local said, kept, hello, chosen, dialog = {}, nil, 0, {}, nil
local none = function() end
local ADAMANT = "F130000F09000001"
wb = setmetatable({
  name = "Ragdan",
  log = function(t) said[#said + 1] = t end,
  keep = function(t) kept = t return true end, kept = function() return kept end,
  spellbook = function() return {} end, spell_count = function() return 0 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  combo_points = function() return 0 end, cooldown = function() return 0 end,
  move_to = function() return true end, approach = function() return true end,
  path = function(x, y, z) return { length = 5, partial = false, points = {} } end,
  quest_hello = function(g)
    hello = hello + 1
    dialog = { npc = g, options = { { index = 0, text = "<Bribe the guard>", coded = true },
                                    { index = 1, text = "Tell me about the keep." },
                                    { index = 2, text = "Please unlock the courtyard door." } } }
    return true
  end,
  dialog = function() return dialog end,
  gossip_select = function(g, i) chosen[#chosen + 1] = i dialog = { npc = g, closed = true, options = {} } return true end,
}, { __index = function() return none end })

local function scene(with_npc, open_after)
  said, kept, hello, chosen, dialog = {}, nil, 0, {}, nil
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance sfk")
  memory.woke, memory.inside, memory.phase = "used", true, "ready"
  memory.run = { n = 1, at = 0, last_fight = 0, pulls = 5, down = {} }
  memory.stop, memory.since = 2, 1000
  local stop = include("instances").instances.sfk.stops[2]
  local start
  for tick = 1, 120 do
    local t = tick + 4000
    local o = { tick = t, time = t / 4, guid = "0000000000000342", map = 33, x = stop.x + 1, y = stop.y, z = stop.z, facing = 0,
                health = 900, max_health = 900, power = 0, max_power = 1000, power_type = 1, level = 26, class = 1,
                money = 10000, free_slots = 20, items = {}, units = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {},
                in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false }
    if with_npc then
      o.units[#o.units + 1] = { guid = ADAMANT, entry = 3849, name = "Deathstalker Adamant", hostile = false, dead = false, is_player = false,
                                health = 500, max_health = 500, x = stop.x, y = stop.y, z = stop.z, distance = 1, unit_flags = 0 }
    end
    start = start or (#chosen > 0 and tick)
    o.objects[1] = { guid = "F110000000004F2F", entry = 18895, name = "Courtyard Door", type = 0, x = -242.6, y = 2159.1, z = 90.6, distance = 46,
                     ready = not (start and tick - start >= open_after) }
    local names, classes = { "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }, { 5, 8, 3, 4 }
    for i, n in ipairs(names) do
      o.party[i] = { name = n, guid = string.format("%016X", 0x500 + i), unit = 100 + i, in_view = true, online = true, distance = 3,
                     x = o.x - 3, y = o.y, z = o.z, health = 800, max_health = 800, power = 800, max_power = 800,
                     power_type = classes[i] == 4 and 3 or 0, level = 26, dead = false }
      memory.now = o.time
      on_message(n, string.format("hi 33 %s 0 0 0 1 0 0 - 0", n == "Ragmir" and "healer" or "dps"))
    end
    decide(o)
    if memory.stop ~= 2 then return tick end
  end
end

local done = scene(true, 20)
expect(hello >= 1 and #chosen == 1 and chosen[1] == 2, "hello, then the plain option that names the door (2), once",
       hello .. " hello, chosen " .. table.concat(chosen, ","))
local line
for _, t in ipairs(said) do if string.find(t, "said to Deathstalker Adamant", 1, true) then line = t end end
expect(line ~= nil, "what was said is logged", table.concat(said, " | "))
local fin
for _, t in ipairs(said) do if string.find(t, "done: free Deathstalker Adamant", 1, true) then fin = t end end
expect(done and fin, "the door open, the stop is done and the run goes on", tostring(done) .. " | " .. table.concat(said, " | "))

done = scene(false, 20)
local why
for _, t in ipairs(said) do if string.find(t, "cannot do free Deathstalker Adamant: nobody there", 1, true) then why = t end end
expect(done and why and #chosen == 0, "nobody there: said, nothing chosen, and on without", tostring(done) .. " | " .. table.concat(said, " | "))

if bad > 0 then error("failed: " .. bad) end
