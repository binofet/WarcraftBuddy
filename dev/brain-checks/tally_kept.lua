-- What a run has counted goes over a restart with it (newcomers' Caverns and
-- Deadmines, 2026-12-26: full clears reported with three or four bosses).
local inc, bad, kept, said = {}, 0, {}, {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local function load()
  for k in pairs(inc) do inc[k] = nil end
  said = {}
  wb = setmetatable({ name = "Degdan", log = function(t) said[#said + 1] = t end, kept = function() return kept end, keep = function(t) kept = t return true end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, items = function() return {} end, creature = function() return { type = 7, rank = 1 } end, cooldown = function() return 0 end,
    mounted = function() return false end, sight = function() return true end, move_to = function() return true end, approach = function() return true end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance stocks")
end
local stops
local frame_dead, word_dead = false, false
local function look(t, units)
  local o = { tick = t, time = t / 4, guid = "0000000000000300", map = 34, x = 54, y = 0, z = -18, facing = 0, health = 600, max_health = 600, power = 0, max_power = 100,
    power_type = 1, base_mana = 0, level = 24, class = 1, race = 1, money = 10000, free_slots = 20, items = {}, units = units or {}, errands = {}, presses = {}, auras = {}, objects = {},
    bar = {}, cooldowns = {}, loot = {}, quests = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false, is_leader = true,
    party = { { name = "Degmir", guid = "0000000000000401", in_view = true, online = true, distance = 3, x = 57, y = 0, z = -18, health = 600, max_health = 600, power = 900,
                max_power = 1000, power_type = 0, level = 24, dead = frame_dead } } }
  memory.now = o.time
  on_message("Degmir", "hi 34 healer " .. (word_dead and "1" or "0") .. " 0 0 1 0 0 - 0")
  decide(o)
end
load()
stops = include("instances").instances.stocks.stops
local boss = stops[1].boss
memory.woke, memory.inside, memory.on_map, memory.arrived, memory.phase, memory.stop = "used", true, 34, 0, "ready", 2
memory.run = { n = 1, at = 9000, last_fight = 9990, boss_at = 9900, pulls = 20, kills = 41, bosses = 3, deaths = 2, wipes = 1, down = { [boss] = true } }
for t = 40001, 40020 do look(t) end
expect(kept.dungeon and type(kept.dungeon.tally) == "table" and kept.dungeon.tally.bosses == 3, "the tally is kept with the stop", kept.dungeon and kept.dungeon.tally)
local writes, keep = 0, wb.keep
wb.keep = function(t) writes = writes + 1 return keep(t) end
for t = 40021, 40100 do look(t) end
expect(writes == 0, "nothing new counted: not written again", writes)
memory.run.deaths = 3
for t = 40101, 40120 do look(t) end
expect(writes == 1 and kept.dungeon.tally.deaths == 3, "a death: written, once", writes)
local saved = kept.dungeon

load() for t = 40400, 40440 do look(t) end
local r = memory.run
expect(r.bosses == 3 and r.deaths == 3 and r.wipes == 1 and (r.pulls or 0) >= 20 and (r.kills or 0) >= 41, "after a restart: counted on from there",
  string.format("bosses %s deaths %s wipes %s pulls %s; %s", tostring(r.bosses), tostring(r.deaths), tostring(r.wipes), tostring(r.pulls), said[#said] or ""))
expect(r.at == 9000, "and timed from its own start", r.at)
kept = { dungeon = saved } load() for t = 400, 440 do look(t) end
expect(memory.run.at and memory.run.at <= 110 and memory.run.bosses == 3, "the machine's clock begun anew: timed from now", memory.run.at)
saved.tally = "x" kept = { dungeon = saved } load() for t = 40400, 40440 do look(t) end
expect(memory.run.resumed and not memory.run.bosses, "kept before this, or of another shape: as before, no error", memory.run.bosses)
saved.tally = { bosses = 3, deaths = 3, pulls = 20, at = 9000 } saved.down = { boss } kept = { dungeon = saved } load()
for t = 40400, 40460 do
  look(t, t > 40440 and { { guid = "f1", entry = boss, name = "Boss", hostile = true, dead = false, health = 900, max_health = 900, level = 25, x = 90, y = 0, z = -18, distance = 36, unit_flags = 0, target = "0" } } or {})
end
expect(not memory.run.bosses and not memory.run.deaths and memory.run.at and memory.run.at > 10000, "a boss of its list alive: a new copy, nothing counted", tostring(memory.run.bosses) .. " " .. tostring(memory.run.at))
-- Every death once: seen in the frames, told by the dead one, or both.
local function deaths(steps)
  saved.tally = nil kept = {} load()
  memory.woke, memory.inside, memory.on_map, memory.arrived, memory.phase, memory.stop = "used", true, 34, 0, "ready", 2
  memory.run = { n = 1, at = 9000, last_fight = 9990, pulls = 20, down = {} }
  local t = 40001
  for _, s in ipairs(steps) do frame_dead, word_dead = s[1], s[2] for _ = 1, s[3] do look(t) t = t + 1 end end
  frame_dead, word_dead = false, false
  return memory.run.deaths or 0
end
expect(deaths({ { false, false, 8 }, { true, false, 1 }, { false, false, 8 } }) == 1, "up at once by a soulstone, never told: one", deaths({ { false, false, 8 }, { true, false, 1 }, { false, false, 8 } }))
expect(deaths({ { false, false, 8 }, { true, false, 6 }, { true, true, 8 }, { false, true, 4 }, { false, false, 8 } }) == 1, "seen, then told: one")
expect(deaths({ { false, false, 8 }, { false, true, 4 }, { true, true, 8 }, { false, false, 8 } }) == 1, "told, then seen: one")
expect(deaths({ { false, false, 8 }, { true, false, 1 }, { false, false, 8 }, { true, false, 4 }, { true, true, 8 }, { false, false, 8 } }) == 2, "a soulstone, and dead once more: two")
expect(deaths({ { false, false, 8 }, { false, true, 8 }, { false, false, 8 } }) == 1, "told and not seen: one, as before")
if bad > 0 then error("failed: " .. bad) end
