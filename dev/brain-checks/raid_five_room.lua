-- A raid's five with full bags: a blue drop is rolled for, and grey things,
-- drink beyond sixty and white things of little worth make room for it.
-- (Hoxdan's five, Stratholme, 2026-12-26: sixteen drops passed on.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local DEW, AXE, CLOTH, ROCK, COIN, ORB, BLUE, GREEN, KINGS, RECIPE, SPARE, BAG = 8766, 13819, 14047, 7912, 19705, 12811, 12103, 14287, 21177, 14504, 12602, 14046
local ITEMS = {
  [DEW] = { class = 0, subclass = 5, quality = 1, use_spell = 1137, required_level = 45 }, [AXE] = { class = 2, quality = 0 }, [CLOTH] = { class = 7, quality = 1 },
  [ROCK] = { class = 7, quality = 1 }, [COIN] = { class = 12, quality = 2 }, [ORB] = { class = 7, quality = 3 }, [BLUE] = { class = 4, quality = 3 },
  [GREEN] = { class = 4, quality = 2 }, [KINGS] = { class = 5, quality = 1 }, [RECIPE] = { class = 9, quality = 2 }, [SPARE] = { class = 4, quality = 3 }, [BAG] = { class = 1, quality = 1 } }
for _, f in pairs(ITEMS) do f.inventory_type, f.subclass = f.inventory_type or 0, f.subclass or 0 end   -- the client gives both for every item
local bags, votes, thrown, logs, unknown
local function load_as(name)
  votes, thrown, logs, unknown = {}, {}, {}, nil
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = name, log = function(t) logs[#logs + 1] = t end, kept = function() return nil end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, creature = function() return { type = 7, rank = 1 } end,
    combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end, move_to = function() return true end,
    item = function(e) return e ~= unknown and ITEMS[e] or nil end, item_name = function(e) return "item " .. e end,
    spell = function() return { name = "Drink", effects = { 6 }, auras = { 85 } } end, items = function() return bags end,
    roll = function(_, _, vote) votes[#votes + 1] = vote return true end,
    destroy = function(g) for i, it in ipairs(bags) do if it.guid == g then thrown[#thrown + 1] = it.entry table.remove(bags, i) return true end end end },
    { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 329, 0
end
local SIZE = 12
local function put(list)
  bags = {}
  for i, e in ipairs(list) do
    local id, n = e, 1
    if type(e) == "table" then id, n = e[1], e[2] end
    bags[i] = { guid = "g" .. i, entry = id, name = "item " .. id, slot = i, bag = 0, worn = false, count = n, sell_price = id == AXE and 19881 or 400, quality = ITEMS[id].quality,
                use_spell = ITEMS[id].use_spell, required_level = ITEMS[id].required_level or 0, inventory_type = 0 }
  end
end
-- `free` slots at the start; the drops; for `ticks` ticks.
local function run(name, free, list, drops, ticks, o2)
  o2 = o2 or {}
  put(list)
  load_as(name)
  unknown = o2.unknown
  local size = #bags + free
  memory.rolls = {}
  for i, e in ipairs(drops) do memory.rolls[i] = { source = "s", slot = i, item = e, mask = 7 } end
  for t = 1000, 1000 + ticks do
    if o2.known_at == t then unknown = nil end
    decide({ tick = t, time = t / 4, guid = "0000000000000300", map = 329, x = 3600, y = -3300, z = 130, facing = 0, health = 4000, max_health = 4000, power = 0, max_power = 1000,
      power_type = 1, base_mana = 0, level = 61, class = 1, money = 10000, free_slots = size - #bags, items = bags, units = {}, party = {}, errands = {}, presses = {}, auras = {},
      objects = {}, bar = {}, quests = o2.quests, in_combat = o2.fight or false, moving = false, move_remaining = 0, dead = false, ghost = false })
  end
end
local function v() return table.concat(votes, " ") end
local function t() return table.concat(thrown, " ") end
local function none_of(...) for _, e in ipairs({ ... }) do for _, x in ipairs(thrown) do if x == e then return false end end end return true end
local FULL = { SPARE, COIN, KINGS, RECIPE, BAG, { CLOTH, 20 }, { ROCK, 2 }, AXE, { DEW, 20 }, { DEW, 20 }, { DEW, 20 }, { DEW, 5 } }

run("Hoxdan", 1, FULL, { BLUE }, 3)
expect(#votes == 1 and votes[1] ~= "pass", "one slot free, a blue: rolled for", v())
run("Hoxdan", 1, FULL, { GREEN }, 60)
expect(v() == "pass" and #thrown == 0, "a green: passed on, nothing thrown away", v() .. " / " .. t())
run("Hoxdan", 0, FULL, { ORB }, 20)
expect(#votes == 1 and votes[1] ~= "pass" and thrown[1] == AXE, "no slot free, a blue: the grey axe goes, then rolled for", v() .. " / " .. t())
run("Hoxdan", 0, FULL, { ORB }, 200)
expect(t() == AXE .. " " .. DEW .. " " .. ROCK, "three slots in all: the axe, the odd five drinks, the stones", t())
expect(none_of(SPARE, COIN, KINGS, RECIPE, BAG, CLOTH), "no spare shield, token, reagent, recipe, bag; nor cloth, not needed", t())
run("Hoxdan", 0, FULL, { ORB }, 200, { quests = { { id = 1, objectives = { { kind = "item", id = ROCK, have = 2, need = 10 }, { kind = "item", id = AXE, have = 1, need = 1 } } } } })
expect(none_of(ROCK, AXE) and thrown[1] == DEW, "stones and a grey axe a quest in the log collects: neither thrown away", t())
run("Hoxdan", 0, { SPARE, COIN, KINGS, RECIPE, BAG, { DEW, 20 }, { DEW, 20 }, { DEW, 20 } }, { ORB }, 200)
expect(#thrown == 0 and v() == "pass", "nothing to spare: nothing thrown away, passed on after twenty seconds", v() .. " / " .. t())
run("Hoxdan", 2, FULL, { BLUE, ORB, SPARE }, 3)
expect(#votes >= 2 and votes[1] ~= "pass" and votes[2] ~= "pass", "two slots, three blues: two rolled for at once", v())
run("Hoxdan", 0, FULL, { ORB }, 30, { fight = true })
expect(#thrown == 0 and #votes == 0, "in a fight: nothing thrown away, the roll waits", v() .. " / " .. t())
run("Hoxdan", 1, FULL, { BLUE }, 20, { unknown = BLUE, known_at = 1010 })
expect(#votes == 1 and votes[1] ~= "pass", "its facts come after two seconds: waited for", v())
run("Hoxdan", 0, FULL, {}, 60)
expect(#thrown == 0, "no drop: nothing thrown away", t())
run("Degdan", 1, FULL, { BLUE }, 70)   -- after a time of its own (ponder.lua)
expect(#votes == 1 and v() ~= "pass", "a party of our own, one slot free: rolled for (five_room.lua)", v())
if bad > 0 then error("failed: " .. bad) end
