-- The event lines (events.lua): for programs, so their form is held here to
-- the letter. The banter tool missed a party's deaths when a line meant for
-- people was worded anew (2026-12-25).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local E = include("events")
local function is(got, want, what) expect(got == want, what, got) end
is(E.line("boss", 60, { name = "Hamhock", fight = 12 }), 'EV {"v":1,"kind":"boss","t":60,"fight":12,"name":"Hamhock"}', "a boss: to the letter")
is(E.line("fight_over", 9.26, { fight = 3, seconds = 75.04, hp = 0.2, leader_died = true }), 'EV {"v":1,"kind":"fight_over","t":9.26,"fight":3,"hp":0.2,"leader_died":true,"seconds":75.04}', "numbers and yes or no")
is(E.line("died", 1, { who = "Roga", by = nil }), 'EV {"v":1,"kind":"died","t":1,"who":"Roga"}', "what is not known is left out")
is(E.line("boss", 1, { name = 'Edwin "The Kingpin" \\ X\n' }), 'EV {"v":1,"kind":"boss","t":1,"name":"Edwin \\"The Kingpin\\" \\\\ X\\n"}', "quotes, backslashes and line ends")
is(E.line("wipe", 1, { fight = 0 / 0 }), 'EV {"v":1,"kind":"wipe","t":1,"fight":null}', "no number: null")
-- The brain itself.
local none, said = function() end, {}
local BOSS, FOE = "F130000600000001", "F130000600000002"
local function base(name)
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) said[#said + 1] = t end, kept = function() return nil end, spellbook = function() return {} end,
    spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
    move_to = function() return true end, approach = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 34, 0
end
local function obs_of(tick, class, foes, extra)
  local o = { tick = tick, time = tick / 4, guid = "0000000000000300", map = 34, x = 100, y = 0, z = 0, facing = 0, health = 450, max_health = 900, power = 300, max_power = 1000,
              power_type = class == 1 and 1 or 0, base_mana = 0, level = 25, class = class, money = 10000, free_slots = 20, items = {}, units = foes or {}, party = {}, errands = {},
              presses = {}, auras = {}, objects = {}, in_combat = foes ~= nil, moving = false, move_remaining = 0, dead = false, ghost = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function foe(guid, entry, name, dead)
  return { guid = guid, entry = entry, name = name, hostile = true, dead = dead == true, is_player = false, health = dead and 0 or 900, max_health = 900, level = 25, x = 103, y = 0, z = 0,
           distance = 3, moving = false, power_type = 1, max_power = 0, power = 0, unit_flags = 0x80000, target = not dead and "0000000000000300" or nil }
end
local function events(kind)
  local out = {}
  for _, t in ipairs(said) do if string.sub(t, 1, 4) == "EV {" and string.find(t, '"kind":"' .. kind .. '"', 1, true) then out[#out + 1] = t end end
  return out
end
local function readable(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end return false end
local function all() return table.concat(said, " | ") end
local function leader()
  base("Degdan")
  on_input("instance stocks")
  memory.run = { n = 2, at = 0, last_fight = 0, pulls = 5, kills = 0, down = {} }
  memory.stop, memory.since, memory.phase = 2, 1000, "walk"
end
local boss_entry, boss_name
do
  leader()
  local data = include("instances")
  for _, st in ipairs(data.instances.stocks.stops) do if st.boss and not boss_entry then boss_entry, boss_name = st.boss, st.name end end
end
leader()
for t = 1001, 1010 do decide(obs_of(t, 1, { foe(FOE, 1706, "Defias Prisoner") })) end
local ev = events("fight_start")
expect(#ev == 1 and string.find(ev[1], '"first":"Defias Prisoner","size":1}', 1, true) and string.find(ev[1], '"fight":6', 1, true), "the leader: a fight begun, once", all())
expect(readable("fight 6 size=1 of 1"), "and the readable line as before", all())
for t = 1011, 1060 do decide(obs_of(t, 1, nil, { units = { foe(BOSS, boss_entry, boss_name, true) } })) end
ev = events("fight_over")
expect(#ev == 1 and string.find(ev[1], '"fight":6,"hp":0.5,"leader_died":false,"most":1,"seconds":', 1, true) and readable("fight 6 over seconds="), "a fight over, once", all())
leader()
for t = 1001, 1010 do decide(obs_of(t, 1, { foe(FOE, 1706, "Defias Prisoner") })) end
for t = 1011, 1030 do decide(obs_of(t, 1, { foe(FOE, 1706, "Defias Prisoner") }, { dead = true, health = 0 })) end
ev = events("fight_over")
expect(#ev == 1 and string.find(ev[1], '"leader_died":true', 1, true), "the leader dead in it: the fight is over, once", all())
expect(readable("lost its leader after ") and readable("who came: 1 Defias Prisoner"), "and in words: how long, how many counted, who came", all())
ev = events("died")
expect(#ev == 1 and string.find(ev[1], '"by":"Defias Prisoner","leader":"Degdan","who":"Degdan"}', 1, true), "his death, by what, once", all())
-- A boss that turned into another in the fight counts for its stop, alive or
-- dead (Stratholme's Dathrohan dies as Balnazzar, 2026-12-26 00:38:17).
leader()
on_input("instance strat")
memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 329, 0
memory.run = { n = 2, at = 0, last_fight = 0, pulls = 5, kills = 0, down = {} }
memory.stop, memory.since, memory.phase = 6, 1000, "walk"
for t = 1001, 1010 do decide(obs_of(t, 1, { foe(BOSS, 10813, "Balnazzar") }, { map = 329 })) end
expect(#events("boss") == 0, "Balnazzar alive: not down", all())
for t = 1011, 1030 do decide(obs_of(t, 1, nil, { map = 329, units = { foe(BOSS, 10813, "Balnazzar", true) } })) end
expect(#events("boss") == 1 and readable("boss down Grand Crusader Dathrohan") and memory.run.down[10812], "dead as Balnazzar: Dathrohan is down, once", all())
leader()
memory.now = 250
on_message("Degmir", "down " .. tostring(boss_entry))
on_message("Degmir", "down " .. tostring(boss_entry))
expect(include("events").name(nil) == nil and include("events").name({}) == nil, "no name: none", "a name")
ev = events("boss")
expect(#ev == 1 and string.find(ev[1], '"name":"' .. boss_name .. '"', 1, true) and string.find(ev[1], '"seen_by":"Degmir"', 1, true), "a boss down, seen by another: once", all())
base("Degmir")
for t = 1001, 1010 do decide(obs_of(t, 5, nil, { dead = true, health = 0, units = {} })) end
ev = events("died")
expect(#ev == 1 and string.find(ev[1], '"kind":"died","t":%d+[%d.]*,"leader":"Degdan","who":"Degmir"}'), "a member dead of nothing we see: who, whose party, and no `by`", all())
if bad > 0 then error("failed: " .. bad) end
