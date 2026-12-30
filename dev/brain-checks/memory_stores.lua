-- What each store costs, and whether it only ever grows: the memory job's
-- measurement (Thrall, 28 December: a character takes 24 MB fresh and 62-75 MB
-- after 12 to 16 hours; ~3-4 MB an hour). Each store below is filled with the
-- shape the real code gives it — the quest knowledge of world/quest.lua, the
-- roll list of combat.lua, the boards of quest.lua, the kept notes — and
-- collectgarbage("count") is read before and after, so the table says what a
-- store costs per entry and whether it grows without end. Run against any code;
-- it measures, it does not mend. The numbers go in DELAS-REPORT.md.
local inc = {}
-- The production loader resolves an include from the file that asks for it, so
-- dungeon scripts find their neighbours by bare name. The sandbox has no debug
-- library, so the loader sets inc_dir around each chunk's execution instead:
-- the caller's own folder first, then the BRAINS root and world/. Cached by the
-- resolved path, so dungeon/camp and raid/camp stay apart.
local inc_dir = nil
local function resolve(n)
  local cands = {}
  if inc_dir then cands[#cands + 1] = inc_dir .. "/" .. n .. ".lua" end
  cands[#cands + 1] = BRAINS .. "/" .. n .. ".lua"
  cands[#cands + 1] = BRAINS .. "/world/" .. n .. ".lua"
  -- raider asks for "brains/raid/x", which production resolves from the folder
  -- above the brains root; the stub offers the same candidate last.
  local parent = BRAINS:match("^(.*)/[^/]+$")
  if parent then cands[#cands + 1] = parent .. "/" .. n .. ".lua" end
  for i = 1, #cands do
    local f = loadfile(cands[i])
    if f then return cands[i], f end
  end
  -- raider's raid_include falls back when the production include fails with
  -- "include: cannot read"; the stub says the same so the fallback works.
  error("include: cannot read " .. table.concat(cands, ", "))
end
function include(n)
  local path, f = resolve(n)
  if inc[path] == nil then
    local prev = inc_dir
    inc_dir = path:match("^(.*)/[^/]+$") or BRAINS
    inc[path] = f()
    inc_dir = prev
  end
  return inc[path]
end
wb = setmetatable({ name = "someone", log = function() end, item_name = tostring, roll = function() end,
                    quests_of = function() return {} end, quest = function() return nil end },
  { __index = function() return function() end end })
memory = {}
collectgarbage()
local base = collectgarbage("count")
print(string.format("baseline after stubs: %.1f KB", base))

-- The quest store the real code makes (world/quest.lua store()): from, givers,
-- spots, drops, cells, skip, opened, done, wrong, and the kept-fed falls, fatal,
-- finished, beaten. board_has calls store(), so the real one is made here.
local quest = include("world/quest")
quest.board_has({ quests = {} }, 1)
local q = memory.quest
assert(type(q) == "table", "the real store() made memory.quest")
q.falls = q.falls or {}
print(string.format("after loading quest.lua and its store(): %.1f KB", collectgarbage("count")))

local function measure(name, fill)
  collectgarbage()
  local before = collectgarbage("count")
  fill()
  collectgarbage()
  local after = collectgarbage("count")
  print(string.format("%-28s %+9.1f KB", name, after - before))
  return after - before
end

-- N distinct creature entries, as a leveling journey meets them: spots (a list of
-- up to 12 places per entry, the real remember() shape), givers (one table per
-- entry), things (a set), drops (item -> entry set).
local N = 2000
measure("quest spots x" .. N, function()
  for i = 1, N do
    local spots = {}
    for j = 1, 12 do spots[j] = { map = 0, x = j, y = i, z = 0 } end
    q.spots[1000 + i] = spots
  end
end)
measure("quest givers x" .. N, function()
  for i = 1, N do
    q.givers[1000 + i] = { map = 0, x = i, y = i, z = 0, mark = "q" .. i, name = "Creature " .. i }
  end
end)
measure("quest things x" .. N, function()
  q.things = q.things or {}
  for i = 1, N do q.things[2000 + i] = true end
end)
measure("quest drops nested x" .. N, function()
  for i = 1, N do
    local set = {}
    for j = 1, 3 do set[3000 + j] = true end
    q.drops[4000 + i] = set
  end
end)
-- The append-only stores: falls (a table per death, quest.lua:1666) and the
-- roll list (combat.lua, appended per loot offer, removed after the vote).
measure("quest falls append x1000", function()
  for i = 1, 1000 do q.falls[#q.falls + 1] = { map = 0, x = i, y = i, level = 30, times = 1 } end
end)
local combat = include("combat")
measure("combat rolls append x1000", function()
  for i = 1, 1000 do combat.offered("source" .. i, 1, 5000 + i, 7) end
end)
-- The boards cache (quest.lua local boards): one list per board entry seen.
measure("quest boards x" .. N, function()
  for i = 1, N do quest.board_has({ quests = {} }, 6000 + i) end
end)
-- A full collect and a second pass: what remains is what the stores hold.
collectgarbage()
collectgarbage()
local final = collectgarbage("count")
print(string.format("after full collect: %.1f KB total; grew %.1f KB over baseline", final, final - base))
print(string.format("per-entry costs above are what a 12-hour journey multiplies: %d distinct entries is one hour of questing at the profiles' rate", N))
-- The early 24 MB: what loading the code costs. Every module under examples/brains,
-- loaded once each, the delta of collectgarbage("count") around it. The list is hardcoded
-- because the sandbox has no io or os to walk the folder; keep it in step with the files.
-- A module that include()s others at load time is charged for them: the first loader pays.
-- Measured 29 December against main; the sum is the code half of the early baseline.
local modules = {
  "alterac", "arathi", "arathi_play", "arathi_warsong", "artisan", "artisan_dive",
  "artisan_hunt", "artisan_work", "bank_bag", "bars", "brawl", "class",
  "classes/druid", "classes/hunter", "classes/mage", "classes/paladin", "classes/priest", "classes/rogue",
  "classes/shaman", "classes/warlock", "classes/warrior", "combat", "dungeon/adrift", "dungeon/afloat",
  "dungeon/afterburn", "dungeon/aloof", "dungeon/ammo_home", "dungeon/anchor_off", "dungeon/arms", "dungeon/ashore",
  "dungeon/ask", "dungeon/asleep", "dungeon/bags", "dungeon/bane", "dungeon/bank_trip", "dungeon/beats_seen",
  "dungeon/behind", "dungeon/behind_wall", "dungeon/blast", "dungeon/bolt", "dungeon/boss_body", "dungeon/breakers",
  "dungeon/breakers_seen", "dungeon/bring", "dungeon/burst", "dungeon/by_home", "dungeon/by_lift", "dungeon/bystander",
  "dungeon/callers", "dungeon/came_later", "dungeon/came_with", "dungeon/camp", "dungeon/chance", "dungeon/circle",
  "dungeon/comes", "dungeon/cone", "dungeon/cones", "dungeon/creature_levels", "dungeon/crossing", "dungeon/dive",
  "dungeon/door_leaves", "dungeon/door_shut", "dungeon/down", "dungeon/elsewhere", "dungeon/enemy_ground", "dungeon/escort",
  "dungeon/events", "dungeon/exit_reach", "dungeon/far_body", "dungeon/fend", "dungeon/fetch", "dungeon/field",
  "dungeon/frail", "dungeon/gaps", "dungeon/haul", "dungeon/held_back", "dungeon/held_by", "dungeon/held_off",
  "dungeon/hide", "dungeon/hold", "dungeon/home", "dungeon/home_after", "dungeon/homes", "dungeon/instances",
  "dungeon/kept_in", "dungeon/key_holder", "dungeon/killed_unseen", "dungeon/last_blow", "dungeon/lay_stone", "dungeon/lead_raise",
  "dungeon/let_go", "dungeon/lever", "dungeon/locked", "dungeon/lockpick", "dungeon/lone", "dungeon/los",
  "dungeon/lure", "dungeon/mends", "dungeon/mines", "dungeon/neutral", "dungeon/next", "dungeon/no_step",
  "dungeon/notice_far", "dungeon/on_way", "dungeon/one_by_one", "dungeon/one_wait", "dungeon/open_gate", "dungeon/other",
  "dungeon/outer_door", "dungeon/outlast", "dungeon/outrun", "dungeon/over_jump", "dungeon/own_steps", "dungeon/party",
  "dungeon/pieces", "dungeon/places", "dungeon/ponder", "dungeon/potion_wish", "dungeon/quiet", "dungeon/ran_off",
  "dungeon/refuge", "dungeon/rise", "dungeon/risen", "dungeon/risen_seen", "dungeon/road", "dungeon/room",
  "dungeon/round_towns", "dungeon/rounds", "dungeon/rouse", "dungeon/sap_walk", "dungeon/seek", "dungeon/share",
  "dungeon/shore", "dungeon/shut", "dungeon/shut_doors", "dungeon/shuttle", "dungeon/sneaks", "dungeon/soulstone",
  "dungeon/stand_off", "dungeon/stealth_sight", "dungeon/step_off", "dungeon/step_out", "dungeon/stock", "dungeon/stone_shop",
  "dungeon/stop_way", "dungeon/summon", "dungeon/surplus", "dungeon/swarm", "dungeon/taunts", "dungeon/throw",
  "dungeon/thrown", "dungeon/to_body", "dungeon/towns", "dungeon/turned", "dungeon/turned_seen", "dungeon/turns",
  "dungeon/uncharmed", "dungeon/uncurse", "dungeon/unseen", "dungeon/wake", "dungeon/wakeful", "dungeon/walked_on",
  "dungeon/wanted", "dungeon/ward", "dungeon/ward_heal", "dungeon/whole", "dungeon/worse", "emotes",
  "enchants", "eots", "eots_play", "fishing", "honor", "honor_sellers",
  "hunter", "instance", "keep", "market", "menders", "party",
  "petfood", "quester", "quiver", "raid/afterburn", "raid/allies", "raid/answered",
  "raid/arms", "raid/arrows", "raid/bags", "raid/beats_seen", "raid/blood", "raid/bot",
  "raid/breath", "raid/buffs", "raid/bystander", "raid/camp", "raid/cloak", "raid/coins",
  "raid/data", "raid/dispel", "raid/fallen", "raid/field", "raid/fire", "raid/gift",
  "raid/healthstone", "raid/hide", "raid/lava", "raid/mend", "raid/neutral", "raid/notice_far",
  "raid/opens", "raid/orb", "raid/pets", "raid/raid", "raid/raise", "raid/rebirth",
  "raid/risen", "raid/risen_seen", "raid/ruins", "raid/share", "raid/spare", "raid/standoff",
  "raid/stone", "raid/surplus", "raid/tank", "raid/thrown", "raid/to_bank", "raid/turned",
  "raid/turned_seen", "raid/wanted", "stock_up", "stoppable", "struck", "supply",
  "talents", "tame_lesson", "training_order", "uses", "warsong", "warsong_play",
  "water", "world/abroad", "world/alliance", "world/band", "world/birth", "world/brawl_ground",
  "world/class_chains", "world/class_trainers/alliance", "world/class_trainers/horde", "world/class_trip", "world/closed_kept", "world/company",
  "world/days", "world/dungeon_rows", "world/dungeon_takers", "world/ending", "world/errands", "world/far_lessons",
  "world/gather", "world/genes", "world/glance", "world/graveyards", "world/guarded", "world/hangout",
  "world/hangout_places", "world/healers", "world/horde", "world/journey", "world/jump", "world/lessons_away",
  "world/life", "world/lifts", "world/lineage", "world/mine", "world/mount", "world/neutral_guards",
  "world/offduty", "world/over_sea", "world/party", "world/pit", "world/pit_fight", "world/prize",
  "world/prize_hunt", "world/prize_list", "world/prizes", "world/pvp", "world/quest", "world/quest_callers",
  "world/quest_places", "world/quest_places/alliance_0", "world/quest_places/alliance_1", "world/quest_places/alliance_530", "world/quest_places/alliance_571", "world/quest_places/horde_0",
  "world/quest_places/horde_1", "world/quest_places/horde_530", "world/quest_places/horde_571", "world/quest_starters", "world/quest_takers/alliance_0", "world/quest_takers/alliance_1",
  "world/quest_takers/alliance_530", "world/quest_takers/horde_0", "world/quest_takers/horde_1", "world/quest_takers/horde_530", "world/quester", "world/raider",
  "world/rally", "world/referee", "world/resident", "world/rest_note", "world/ride", "world/stuff",
  "world/sunken", "world/tavern", "world/teleports", "world/town_guards", "world/town_quests", "world/trades",
  "world/travel", "world/unreleased", "world/watch", "world/workshop",
}
local loaded, failed, total = 0, 0, 0
local costs = {}
for _, name in ipairs(modules) do
  collectgarbage()
  local before = collectgarbage("count")
  local ok, err = pcall(include, name)
  collectgarbage()
  local after = collectgarbage("count")
  if ok then
    loaded = loaded + 1
    total = total + (after - before)
    costs[#costs + 1] = { name = name, kb = after - before }
  else
    failed = failed + 1
    print(string.format("module %-28s failed to load under the stubs: %s", name, tostring(err)))
  end
end
table.sort(costs, function(a, b) return a.kb > b.kb end)
print(string.format("modules loaded: %d, failed: %d, code total: %.1f KB (%.1f MB)", loaded, failed, total, total / 1024))
for i = 1, math.min(15, #costs) do
  print(string.format("  %-32s %8.1f KB", costs[i].name, costs[i].kb))
end

collectgarbage()
print(string.format("heap after every module: %.1f KB (%.1f MB)", collectgarbage("count"), collectgarbage("count") / 1024))
