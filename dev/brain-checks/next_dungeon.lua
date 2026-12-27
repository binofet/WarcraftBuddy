-- After a clean full clear the party goes on to the next instance not yet
-- cleared for its levels (next.lua; the owner's rule: one clean full clear,
-- then the next. dg4h asked for a third Blackfathom, 2026-12-25 22:56).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said, kept, WITHOUT = {}, nil, nil   -- WITHOUT: whom the row leaves out, for the scenes below
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
-- The end of a run outside, all five out: `key` the instance, `level` ours.
local function finish(who, key, level, race, opt)
  opt = opt or {}
  said, kept = {}, opt.kept
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = who[1], log = function(s) said[#said + 1] = s end, keep = function(k) kept = k return true end, kept = function() return kept end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, move_to = function() return true end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance " .. key)
  local inst = include("instances").instances[key]
  inst.without = WITHOUT
  local down = {}
  for _, s in ipairs(inst.stops) do if s.boss and not s.rare and s.boss ~= opt.missing then down[s.boss] = true end end
  memory.shop, memory.woke, memory.inside, memory.phase, memory.stop = false, "used", true, "leave", #inst.stops + 1
  memory.run = { n = 1, at = 1, down = down, back = {}, deaths = opt.deaths, wipes = opt.wipes, used = opt.used }
  if opt.slain then
    memory.run.slain = opt.slain == true and {} or opt.slain
    if opt.slain == true then for entry in pairs(down) do if entry ~= opt.body then memory.run.slain[entry] = true end end end
  end
  local out = inst.outside
  local four, heard = {}, {}
  for i = 2, 5 do
    local n = who[i]
    four[i - 1] = { name = n, guid = string.format("%016x", 0x157 + i), online = true, in_view = true, health = 900, max_health = 900, power = 100, max_power = 100,
                    power_type = 1, dead = false, distance = 3, x = out.meet.x, y = out.meet.y, z = out.meet.z, level = i == 5 and opt.lowest or level }
    heard[string.lower(n)] = { time = 0.25, map = out.map, role = i == 2 and "healer" or "dps", close = true }
  end
  memory.heard = heard
  for tick = 1, 16 do
    memory.now = tick / 4
    if memory.reset then break end
    decide({ tick = tick, time = tick / 4, guid = "0000000000000156", map = out.map, x = out.meet.x, y = out.meet.y, z = out.meet.z, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = level, race = race, class = 1, money = 1000, free_slots = 20, items = {}, units = {},
             objects = {}, party = four, errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  return memory.instance
end
local DG4H, DG4A = { "Baxhil", "Baxbel", "Bonzin", "Dorfay", "Durtok" }, { "Guxdan", "Nusbel", "Delzin", "Joxfay", "Bexhil" }
local DGH = { "Ragdan", "Ragmir", "Ragtok", "Ragsyn", "Ragbol" }
local TAUREN, HUMAN, ORC = 6, 1, 2

expect(finish(DG4H, "bfd", 26, TAUREN) == "gnomer" and has("is cleared, nobody dead: next Gnomeregan"), "Blackfathom clean at 26: Gnomeregan", tostring(memory.instance) .. " | " .. table.concat(said, " | "))
expect(kept and kept.cleared and kept.cleared.bfd == true and kept.assigned == "gnomer", "written down, and the new one kept", kept and tostring(kept.assigned))
expect(finish(DG4H, "bfd", 25, TAUREN, { deaths = 1 }) == "bfd" and not (kept and kept.cleared), "one death: again there, not written down", memory.instance)
expect(finish(DG4H, "bfd", 25, TAUREN, { wipes = 1 }) == "bfd", "a wipe: again there", memory.instance)
expect(finish(DG4H, "bfd", 25, TAUREN, { missing = 4832 }) == "bfd", "a boss not down: again there", memory.instance)
expect(finish(DG4H, "bfd", 25, TAUREN, { used = true }) == "bfd", "a copy not reset: again there", memory.instance)
-- Ragefire Chasm, Guxdan's five, 2026-12-26 23:36:43 to 00:19:20.
expect(finish(DG4H, "bfd", 26, TAUREN, { used = true, slain = true }) == "gnomer" and has("every boss fell in it: the copy was whole") and not has("does not count"), "a copy not reset, but every boss fell to us in this run: it counts", tostring(memory.instance) .. " | " .. table.concat(said, " | "))
expect(finish(DG4H, "bfd", 25, TAUREN, { used = true, slain = true, body = 4832 }) == "bfd" and has("does not count"), "one of them only lay there dead: again there", memory.instance)
expect(finish(DG4H, "bfd", 25, TAUREN, { used = true, slain = true, deaths = 1 }) == "bfd", "whole, but one of us died: again there", memory.instance)
expect(finish(DG4H, "bfd", 25, TAUREN, { used = true, slain = "x" }) == "bfd", "kept in another shape: no error, again there", memory.instance)
expect(finish(DG4H, "gnomer", 26, TAUREN, { lowest = 25, kept = { cleared = { bfd = true, stocks = true, dm = true } } }) == "gnomer" and has("none left for our levels: again here"), "one of us still 25: no Graveyard yet; said", tostring(memory.instance) .. " | " .. table.concat(said, " | "))
expect(finish(DG4H, "gnomer", 31, TAUREN) == "smgy", "all 31: the Graveyard", memory.instance)
expect(finish(DG4A, "gnomer", 25, HUMAN) == "bfd", "the Alliance at 25, the Stockade cleared: Blackfathom, whose creatures are higher than the Keep's", memory.instance)
local DGA = { "Degdan", "Degmir", "Degzan", "Degvar", "Degbel" }
expect(finish(DGA, "smarm", 38, HUMAN) == "smcath", "the Armory clean at 38: the Cathedral, before Uldaman", memory.instance)
expect(finish(DGA, "smcath", 38, HUMAN, { kept = { cleared = { smarm = true } } }) == "ulda", "the Cathedral clean at 38: Uldaman", memory.instance)
expect(finish(DGH, "smcath", 38, ORC, { kept = { cleared = { smarm = true } } }) == "ulda", "and the Horde the same", memory.instance)
-- From the creatures' middle level on, as our recordings have it. (Guxdan's five, all
-- 32, the Scarlet Armory, 2026-12-27 14:02: a wipe against 35 and 36.)
expect(finish(DG4A, "smlib", 32, HUMAN) == "smgy", "the Library clean at 32: the Graveyard, not the Armory with its 35s", memory.instance)
expect(finish(DG4A, "smlib", 35, HUMAN) == "smarm", "at 35: the Armory", memory.instance)
do
  local pick, rows = include("next"), include("instances").instances
  expect(pick.from("smarm", rows.smarm) == 35 and pick.from("smcath", rows.smcath) == 38, "the middle level where it is above the row's number", pick.from("smarm", rows.smarm))
  expect(pick.from("rfk", rows.rfk) == 29, "never below the row's number", pick.from("rfk", rows.rfk))
  expect(pick.from("scholo", rows.scholo) == 58, "never filmed: the row's number", pick.from("scholo", rows.scholo))
  for key, row in pairs(include("creature_levels")) do
    if rows[key] and rows[key].levels and row.middle > rows[key].levels[2] then expect(false, "the middle level lies above the row's last", key) end
  end
end
expect(finish(DGH, "smcath", 37, ORC, { kept = { cleared = { smarm = true } } }) == "rfd", "at 37: Razorfen Downs before it", memory.instance)
expect(finish(DGA, "smarm", 35, HUMAN) == "smarm", "the Armory clean at 35: again there, not Razorfen Downs (dga, 2026-12-26 02:56:22)", memory.instance)
expect(finish(DGA, "ulda", 37, HUMAN, { kept = { cleared = { smarm = true, smcath = true } } }) == "rfd" and has("Uldaman is cleared, nobody dead: next") and
       kept.cleared.ulda == true, "Uldaman with all of them: written as whole, without the three who are the Alliance's own", tostring(kept and kept.cleared and kept.cleared.ulda) .. " " .. table.concat(said, " | "))
expect(finish(DGH, "ulda", 37, ORC, { kept = { cleared = { smarm = true, smcath = true } }, missing = 6907 }) == "ulda" and kept.cleared.ulda == nil, "the Horde and one of the three alive: again there", tostring(memory.instance))
expect(finish(DGH, "smcath", 38, ORC, { kept = { cleared = { smarm = true, ulda = "Ironaya and Baelog's three" } } }) == "ulda", "cleared but for Ironaya, before the row had her: back there", tostring(memory.instance))
-- A row that leaves a boss out is no full clear: written down as such, the
-- party goes on, and comes back once the row has them all.
WITHOUT = { alliance = "Ironaya", horde = "Ironaya and Baelog's three" }
expect(finish(DGA, "ulda", 37, HUMAN, { kept = { cleared = { smarm = true, smcath = true } } }) == "rfd" and has("Uldaman is cleared but for Ironaya, nobody dead: next") and
       kept.cleared.ulda == "Ironaya", "Uldaman without Ironaya: said and written so, and on", tostring(kept and kept.cleared and kept.cleared.ulda))
expect(finish(DGH, "ulda", 37, ORC, { kept = { cleared = { smarm = true, smcath = true } } }) == "rfd" and kept.cleared.ulda == "Ironaya and Baelog's three", "the Horde: and Baelog's three", kept and tostring(kept.cleared.ulda))
WITHOUT = nil
do
  local rows, was = { u = { without = { alliance = "X" } } }, kept
  kept = { cleared = { u = "X" } }
  local N = assert(loadfile(BRAINS .. "/dungeon/next.lua"))()
  expect(N.cleared(rows, {}, "u") == true, "so written, and still left out: not sent there again", "")
  rows.u.without = { alliance = "Y" }
  expect(N.cleared(rows, {}, "u") == false, "the row has some of them now: back to it", "")
  expect(N.cleared(rows, { but = { u = "Y" } }, "u") == false and N.cleared(rows, { but = { v = "Y" } }, "v") == false, "what we wrote down goes before the party's own list", "")
  kept = nil
  expect(N.cleared(rows, { but = { u = "Y" } }, "u") == true and N.cleared(rows, { but = { u = "X" } }, "u") == false, "a party's list from before: the same rule", "")
  kept = { cleared = { u = "X" } }
  rows.u.without = nil
  expect(N.cleared(rows, {}, "u") == false, "the row has them all now: not cleared, back to it", "")
  N.record("u") expect(kept.cleared.u == true and N.cleared(rows, {}, "u"), "a full clear writes over it", tostring(kept.cleared.u))
  N.record("u", "X") expect(kept.cleared.u == true, "and is not written down again to less", tostring(kept.cleared.u))
  kept = was
end
expect(finish(DG4H, "gnomer", 24, TAUREN) == "bfd", "the Horde, Blackfathom open to it: not the Stockade first", memory.instance)
do
  local all = { bfd = true, sfk = true, wc = true, wcd = true, gnomer = true, smgy = true }
  expect(finish(DG4H, "gnomer", 24, TAUREN, { kept = { cleared = all } }) == "stocks", "all others cleared: the Stockade is open to the Horde", memory.instance)
  all.stocks = true
  expect(finish(DG4H, "gnomer", 24, TAUREN, { kept = { cleared = all } }) == "dm", "and then the Deadmines", memory.instance)
  local N = assert(loadfile(BRAINS .. "/dungeon/next.lua"))()
  local rows = { near = { levels = { 17, 24 }, outside = {}, land = "alliance" }, far = { levels = { 20, 24 }, outside = {}, land = "horde" } }
  expect(N.pick({ level = 22, race = 1 }, rows, {}) == "near" and N.pick({ level = 22, race = 2 }, rows, {}) == "far", "each side: its own land first", "")
  expect(N.pick({ level = 22, race = 1 }, rows, { cleared = { "near" } }) == "far" and N.pick({ level = 22, race = 2 }, rows, { cleared = { "far" } }) == "near", "then the other's", "")
end
expect(finish(DGH, "smarm", 33, ORC) == "rfk", "at 33: Razorfen Kraul, which has Roogug now", memory.instance)
expect(finish(DGH, "smarm", 33, ORC, { kept = { cleared = { rfk = true } } }) == "gnomer", "then Gnomeregan, whose row has Grubbis now", memory.instance)
expect(finish(DGH, "smarm", 33, ORC, { kept = { cleared = { rfk = true, gnomer = true } } }) == "smarm", "all cleared at 33: again there", memory.instance)
expect(finish({ "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }, "bf", 63, ORC) == "slave", "the Blood Furnace clean at 63: the Slave Pens", memory.instance)
expect(finish({ "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }, "slave", 64, ORC, { kept = { cleared = { bf = true } } }) == "ubog", "the Slave Pens clean at 64: the Underbog", memory.instance)
expect(finish({ "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }, "slave", 64, ORC, { deaths = 1, kept = { cleared = { bf = true } } }) == "slave", "a death in the Slave Pens at 64: there again first", memory.instance)
expect(finish({ "Ourdan", "Ourmir", "Ourtok", "Oursyn", "Ourbel" }, "ubog", 65, ORC, { kept = { cleared = { bf = true, slave = true } } }) == "tombs", "the Underbog clean at 65: Mana-Tombs", memory.instance)
expect(finish(DGH, "smarm", 38, ORC) == "smcath", "at 38: the Cathedral", memory.instance)
expect(finish(DG4H, "gnomer", 26, TAUREN, { kept = { cleared = { smgy = true, bfd = true, stocks = true, dm = true } } }) == "gnomer", "what was written down counts", memory.instance)
expect(finish(DG4H, "gnomer", 26, TAUREN, { kept = { cleared = { smgy = true } } }) == "bfd", "cleared before Aku'mai was in the row: back to Blackfathom for him", memory.instance)
expect(finish(DG4H, "gnomer", 26, TAUREN, { kept = { cleared = { smgy = true, bfd = "Old Serra'kis" } } }) == "bfd", "cleared but for Old Serra'kis, who is in the row now: back to Blackfathom", memory.instance)
expect(finish(DG4H, "bfd", 26, TAUREN, { kept = { cleared = "x" } }) == "gnomer", "a kept list of another shape: no fault", memory.instance)
-- To the Mana-Tombs, all met before the door, the shopping done: `have` mana
-- potions with the healer (Ouldan's five, 2026-12-27: five times in with none).
local function set_off(have, level, opt)
  opt = opt or {}
  said = {}
  for k in pairs(inc) do inc[k] = nil end
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance tombs")
  local out = include("instances").instances.tombs.outside
  memory.shop, memory.woke, memory.inside, memory.phase = false, "outside", nil, "travel"
  memory.run = opt.run or { n = 1, done = true }
  local four, heard = {}, {}
  for i, n in ipairs({ "Oulmir", "Oultok", "Oulsyn", "Oulbel" }) do
    four[i] = { name = n, guid = string.format("%016x", 0x8ab + i), online = true, in_view = true, health = 900, max_health = 900, power = 100, max_power = 100, power_type = 1,
                dead = false, distance = 3, x = out.meet.x, y = out.meet.y, z = out.meet.z, level = level }
    heard[string.lower(n)] = { time = 0.25, map = out.map, role = i == 1 and "healer" or "dps", close = true }
  end
  memory.heard = heard
  for tick = 1, 16 do
    memory.now = tick / 4
    if have and tick == 1 then memory.potion_ask = { name = "oulmir", have = have, time = opt.at or 0.25, room = 4, level = 0 } end
    decide({ tick = tick, time = tick / 4, guid = "00000000000008AB", map = out.map, x = out.meet.x + 100, y = out.meet.y, z = out.meet.z, facing = 0, health = 900,
             max_health = 900, power = 100, max_power = 100, power_type = 1, level = level, race = HUMAN, class = 1, money = 1000, free_slots = 20, items = {}, units = {},
             objects = {}, party = four, errands = {}, presses = {}, auras = {}, in_combat = false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
  return memory.instance
end
expect(set_off(0, 66) == "ubog" and has("oulmir has no mana potion and none was to be had: not into Mana-Tombs, to The Underbog in the meantime"), "a healer with none: the Underbog, not the Mana-Tombs",
       tostring(memory.instance) .. " | " .. table.concat(said, " | "))
expect(set_off(3, 66) == "tombs", "three: in", memory.instance)
expect(set_off(nil, 66) == "tombs", "not said (five or more, or an older version): in", memory.instance)
expect(set_off(0, 66, { at = -50 }) == "tombs", "said long ago: in", memory.instance)
expect(set_off(0, 66, { run = { n = 1, at = 1 } }) == "tombs", "a run under way is not given up for it", memory.instance)
if bad > 0 then error("failed: " .. bad) end
