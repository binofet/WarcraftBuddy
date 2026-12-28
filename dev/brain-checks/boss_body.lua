-- What becomes of a boss's body is in the log (dungeon/boss_body.lua).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said
wb = setmetatable({ name = "Baxhil", log = function(t) said[#said + 1] = t end, spellbook = function() return {} end, spell_count = function() return 0 end }, { __index = function() return function() return nil end end })
memory = {}
local M = include("boss_body")
local HERE = { stops = { { boss = 6243, name = "Gelihast" } } }
local function look(t, o)
  local units = {}
  if not o.gone then units[1] = { guid = "f1", entry = o.entry or 6243, dead = not o.alive, lootable = o.ours, distance = o.far or 8, x = 8, y = 0, z = 0 } end
  if o.guard then units[2] = { guid = "f2", entry = 1, name = "Myrmidon", hostile = true, dead = false, health = 500, max_health = 500, level = 25, unit_flags = 0, faction = 16, distance = 14, x = 14, y = 0, z = 0 } end
  M.look({ tick = t, guid = "me", units = units, free_slots = o.free or 9, in_combat = false, quests = {}, x = 0, y = 0, z = 0 }, HERE)
end
local function all() return table.concat(said, " | ") end
local function has(t) return string.find(all(), t, 1, true) ~= nil end
said, memory = {}, {} look(1, { alive = true }) look(2, { entry = 99, ours = true }) look(3, { gone = true })
expect(#said == 0, "alive, or no boss: nothing said", all())
said, memory = {}, {} look(1, { ours = true }) look(2, { ours = true }) look(3, {}) look(4, {}) look(5, { gone = true })
expect(#said == 2 and has("ours to open, 8 yards off") and has("opened, nothing left"), "ours, then opened: each said once", all())
said, memory = {}, {} look(1, { ours = true, guard = true }) look(2, { gone = true })
expect(has("left closed: somebody living within twenty yards"), "left beside one living: said why", all())
said, memory = {}, {} look(1, { ours = true, free = 0 }) look(2, { gone = true })
expect(has("left closed: no free place"), "bags full: said why", all())
said, memory = {}, {} look(1, {}) look(2, { gone = true })
expect(#said == 1 and has("never ours to open"), "another's turn: said", all())
said, memory = {}, { boss_body = { f1 = "x", f3 = 7 }, looted = nil }
expect(pcall(look, 1, { ours = true }), "kept things of another shape: no error", "")
-- Out of sight and back: said once (Azshir, 2026-12-26 07:55:14 to 07:55:23, eleven lines).
said, memory = {}, {} for t = 1, 6 do look(t * 2, { ours = true, free = 0 }) look(t * 2 + 1, { gone = true }) end
expect(#said == 2, "seen, lost, seen again: each word once", all())
said, memory = {}, {} look(1, { ours = true }) memory.looted, memory.loot_opened = { f1 = 1 }, { f1 = 1 } look(2, { ours = true }) look(3, { gone = true })
expect(has("opened once, and not again"), "opened and still marked: said so", all())
-- The next run's boss has the same guid in its copy.
said, memory = {}, {} look(1, { ours = true }) memory.looted, memory.loot_opened = { f1 = 1 }, { f1 = 1 } look(2, {}) look(900, { alive = true }) look(990, { ours = true }) look(995, { gone = true })
local _, twice = string.gsub(all(), "ours to open", "")
expect(twice == 2 and has("left closed"), "the same boss in the next run: his body has its own lines", all())
-- The places kept for a quest are not kept from a boss of the run (Gelihast, dg4h, 2026-12-26 06:54:04).
local camp, opened = include("camp"), {}
wb.loot = function(g) opened[#opened + 1] = g end
local function open_it(stops, free)
  opened, memory = {}, {} camp.stops = stops
  local o = { tick = 10, guid = "me", units = { { guid = "f1", entry = 6243, dead = true, lootable = true, distance = 3, x = 3, y = 0, z = 0 } }, free_slots = free, in_combat = false,
    x = 0, y = 0, z = 0, items = {}, presses = {}, quests = { { id = 1, objectives = { { kind = "item", id = 777 } } } } }
  camp.loot(o)
  return #opened, camp.closed(o, o.units[1])
end
local n, why = open_it(HERE.stops, 2)
expect(n == 1 and (why == nil or why == "tried a moment ago"), "a boss, two places left: opened", tostring(n) .. " " .. tostring(why))
expect(open_it(HERE.stops, 0) == 0, "no place at all: not")
expect(open_it({}, 2) == 0, "no boss of ours, two places left for the quest: not, as before")
-- A boss as far as we see it, once; another's body thirty yards at most (Arugal, dg4h, 2026-12-26 13:13:27).
do
  local went = {}
  local was = wb.approach
  wb.approach = function(g) went[#went + 1] = g return true end
  local function far(stops, tried)
    went, memory = {}, { looted = tried and { f1 = 1 } or nil } camp.stops = stops
    local o = { tick = 900, guid = "me", units = { { guid = "f1", entry = 6243, dead = true, lootable = true, distance = 42, x = 42, y = 0, z = 0 } }, free_slots = 9, in_combat = false,
      x = 0, y = 0, z = 0, items = {}, presses = {}, quests = {} }
    return camp.loot(o), #went, camp.closed(o, o.units[1])
  end
  local got, n, why = far(HERE.stops)
  expect(got == true and n == 1 and why == nil, "a boss 42 yards off: gone to", tostring(got) .. " " .. n .. " " .. tostring(why))
  got, n, why = far(HERE.stops, true)
  expect(got == false and n == 0 and why == "42 yards off", "tried once: not gone back to", tostring(got) .. " " .. n .. " " .. tostring(why))
  got, n = far({})
  expect(got == false and n == 0, "no boss of ours: not, as before", tostring(got) .. " " .. n)
  wb.approach = was
end
-- And a place is made for it (room.lua).
local thrown = {}
wb.destroy = function(g) thrown[#thrown + 1] = g end
wb.item = function(e) return { class = e == 40 and 15 or 0, quality = 1 } end
wb.trade = nil
local function make(free, stops, o2)
  thrown, memory = {}, {} camp.stops = stops
  local items = { { guid = "bread", entry = 41, quality = 1, sell_price = 1, count = 1, use_spell = 5 }, { guid = "grime", entry = 40, quality = 1, sell_price = 38, count = 7 }, { guid = "green", entry = 40, quality = 2, sell_price = 1, count = 1 } }
  local o = { tick = 12, level = 28, guid = "me", units = { { guid = "f1", name = "Gelihast", entry = 6243, dead = true, lootable = true, distance = 9 } }, free_slots = free, in_combat = o2 == "fight" }
  include("room").body(o, items, function() return false end, 30, camp.boss)
  return table.concat(thrown, " ")
end
expect(make(0, HERE.stops) == "grime", "a boss's body, bags full: the cheapest for the vendor goes, no food, nothing green", table.concat(thrown, " "))
expect(make(1, HERE.stops) == "", "one place free: nothing", table.concat(thrown, " "))
expect(make(0, {}) == "", "no boss of ours: nothing", table.concat(thrown, " "))
expect(make(0, HERE.stops, "fight") == "", "in a fight: nothing", table.concat(thrown, " "))
-- One on the floor above cannot see us there (Odo over Rethilgore, Shadowfang Keep, 2026-12-26).
local function beside(sight, z)
  wb.sight, memory, opened = sight, {}, {}
  local body = { guid = "f1", entry = 3914, dead = true, lootable = true, distance = 3, x = 3, y = 0, z = 0 }
  local o = { tick = 50, guid = "me", in_combat = false, free_slots = 9, quests = {}, x = 0, y = 0, z = 0, units = { body,
    { guid = "f2", entry = 4279, name = "Odo", hostile = true, dead = false, health = 500, max_health = 500, level = 25, unit_flags = 0, faction = 24, distance = 9, x = 6, y = 0, z = z or 9 } } }
  local why = camp.closed(o, body)
  camp.loot(o)
  return #opened, why
end
local n, why = beside(function(...) if select("#", ...) == 6 then return false end end)
expect(n == 1 and not why, "living six yards off, a floor between: opened", why)
n, why = beside(function() return true end)
expect(n == 0 and why, "living and in sight: left", n)
n, why = beside(function() return nil end)
expect(n == 0 and why, "no telling whether it sees us: left, as before", n)
n, why = beside(nil)
expect(n == 0 and why, "a client that cannot tell: left, as before", n)
-- What is said of him once we are gone: opened once, or never got to.
local BB = include("boss_body")
local function gone(how)
  memory, opened = {}, {}
  camp.stops, wb.sight = HERE.stops, nil
  wb.approach = function() return how ~= "no way" end
  local lines, log = {}, wb.log
  wb.log = function(t) lines[#lines + 1] = t end
  local o = { tick = 10, guid = "me", in_combat = false, free_slots = 2, quests = {}, x = 0, y = 0, z = 0,
    units = { { guid = "f1", entry = 6243, dead = true, lootable = true, distance = how == "opened" and 3 or 12, x = 3, y = 0, z = 0 } } }
  camp.loot(o) BB.look(o, HERE)
  o.tick, o.units = 20, {}
  BB.look(o, HERE)
  wb.log = log
  return lines[#lines] or ""
end
local said = gone("opened")
expect(#opened == 1 and string.find(said, "opened once", 1, true) and not string.find(said, "left closed", 1, true), "opened, a roll still on: not called closed", said)
said = gone("no way")
expect(#opened == 0 and string.find(said, "left closed: no way to it, tried once", 1, true), "no way to him: closed, and why", said)
-- The server's mark and nobody in view who fights is no fight (Rattlegore, 28 December 2026, 07:18:28).
do
  local function opens(more, in_combat)
    local C, looted = include("camp"), nil
    memory = {}
    wb.loot = function(g) looted = g end
    local o = { tick = 50, guid = "me", in_combat = in_combat ~= false, free_slots = 2, quests = {}, party = {}, items = {}, x = 0, y = 0, z = 0, moving = false,
                units = { { guid = "f1", entry = 6243, dead = true, health = 0, lootable = true, hostile = true, unit_flags = 0x80000, distance = 3, x = 3, y = 0, z = 0 }, more } }
    C.loot(o)
    return looted, C.closed(o, o.units[1])
  end
  local got, why = opens()
  expect(got == "f1", "marked, nobody fights: the body is opened", tostring(why))
  got, why = opens({ guid = "f3", entry = 1, name = "one who fights", hostile = true, health = 100, max_health = 100, unit_flags = 0x80000, distance = 50, x = 50, y = 0, z = 0, level = 24 })
  expect(got == nil and why == "in a fight", "an enemy in the fight: not", tostring(why))
  got = opens({ guid = "f4", entry = 2, name = "Rat", hostile = false, health = 9, max_health = 9, unit_flags = 0x80000, distance = 50, x = 50, y = 0, z = 0, level = 1 })
  expect(got == "f1", "a Rat in it: opened", tostring(got))
end
if bad > 0 then error("failed: " .. bad) end
