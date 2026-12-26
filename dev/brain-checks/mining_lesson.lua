-- Mining beside skinning (trades.lua): who takes it up, the lesson and the pick, and when the ore is told of.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = (loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua")))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local days = include("days")
local function guid_of(name) for i = 1, 999 do local g = string.format("%016x", i) if days.temperament(g).name == name then return g end end end
local HOME, SOLDIER = guid_of("homebody"), guid_of("soldier")
local KNIFE, PICK = 7005, 2901
local TEACHER, SKINNER, SELLER = 3357, 3355, 3358
local NAMES = { [TEACHER] = "Makaru", [SKINNER] = "Thuwd", [SELLER] = "Gorina" }
local skills, spells, bags, said, copper, lists, learnt, bought, path, asked
local function own() local l = {} for n in pairs(spells) do l[#l + 1] = { name = n } end return l end
local function count() local n = 0 for _ in pairs(spells) do n = n + 1 end return n end
wb = setmetatable({ name = "Miner", log = function(t) said[#said + 1] = t end, spell_count = count, spellbook = own,
  skills = function() local l = {} for id in pairs(skills) do l[#l + 1] = { id = id } end return l end,
  items = function() return bags end, item = function() return { buy_price = 81 } end, creature_name = function(e) return NAMES[e] end,
  creature = function(e) return { subname = e == TEACHER and "Mining Trainer" or e == SKINNER and "Skinning Trainer" or "Mining Supplies" } end,
  kept = function() return { trades = { path = path } } end, keep = function() return true end,
  services = function() return { { entry = SKINNER, x = 5, y = 0, z = 0 }, { entry = TEACHER, x = 2, y = 0, z = 0 } } end,
  sellers = function() return { { entry = SELLER, x = 1, y = 0, z = 0 } } end,
  object_spawns = function(kind) asked = asked + 1 return kind == 1731 and copper and { { x = 0, y = 0, distance = copper } } or {} end,
  trainer = function(g) lists = g end,
  trainer_spells = function() return lists and { npc = lists, spells = { { name = "Apprentice Miner", state = "available", cost = 10, spell = 2581 } } } end,
  learn = function(s) learnt[#learnt + 1] = s if s == 2581 then spells.Mining, skills[186] = true, true end end,
  vendor = function() end, vendor_items = function() return { npc = "u" .. SELLER, items = { { entry = PICK, price = 81 } } } end,
  buy = function(e) bought[#bought + 1] = e bags[#bags + 1] = { entry = e, count = 1 } end }, { __index = function() return function() end end })
wb.unlearn = nil
local function start(o)
  inc.trades, memory, said, lists, learnt, bought, asked = nil, o.memory or {}, {}, nil, {}, {}, 0
  spells, skills, bags, copper, path = { Skinning = true }, { [393] = true }, { { entry = KNIFE, count = 1 } }, o.copper or 120, o.path
  for _, s in ipairs(o.skills or {}) do skills[s] = true end
  if o.miner then spells.Mining, skills[186] = true, true end
  if o.pick then bags[2] = { entry = PICK, count = 1 } end
  local trades = include("trades")
  trades.mines = o.off == nil
  local units = {}
  for e in pairs(NAMES) do units[#units + 1] = { entry = e, guid = "u" .. e, distance = 2, x = 1, y = 0, z = 0 } end
  for t = 1, 400 do trades.step({ tick = t, guid = o.guid or HOME, level = 22, money = o.money or 1000, free_slots = 5, items = bags, map = 1, x = 0, y = 0, z = 0, units = units, health = 9, max_health = 9 }, 700) end
  return memory.trades, table.concat(said, " | ")
end
local t, log = start({})
expect(learnt[1] == 2581 and bought[1] == PICK and #learnt == 1 and #bought == 1, "a homebody, copper near: one lesson, one pick", log)
expect(t.want[186] and t.want[393] and t.keep[PICK] and not t.job, "then the ore is wanted beside the hides, and the pick kept", log)
local function none(o, what) local m, l = start(o) expect(#learnt == 0 and #bought == 0 and not m.want[186] and not m.keep[PICK] and m.want[393] == (o.path == nil and true or nil), what, l) end
none({ guid = SOLDIER }, "another nature: none, skinning as ever")
none({ copper = 301 }, "no copper about: none")
none({ skills = { 182 } }, "two professions held: none")
none({ off = true }, "a policy that does not ask for it (the residents'): none")
none({ money = 60 }, "too poor: none")
none({ path = "alchemist" }, "set on a path: none")
expect(start({ memory = { genes = { bg = 0.7, stretch = 20, matches = 3 } } }).want[186] == nil and #learnt == 0, "an heir by its genes, not by its guid", #learnt)
t, log = start({ miner = true, guid = SOLDIER, copper = 9999 })
expect(#learnt == 0 and bought[1] == PICK and t.want[186], "knows Mining, the pick gone: another, whoever it is", log)
expect(asked == 0, "and the map is not asked for copper any more", asked)
t = start({ miner = true, pick = true, memory = { artisan = { on = true } } })
expect(t.want[186] == nil and #bought == 0, "an artisan's Mining is left to artisan.lua", tostring(t.want[186]))
t = start({ guid = SOLDIER, memory = { trades = { want = { [186] = true } } } })
expect(t.want[186] == nil, "no miner, and wanted from before: taken back", tostring(t.want[186]))
start({ guid = SOLDIER })
expect(asked == 0, "who would not is not asked about copper", asked)
if bad > 0 then error(bad .. " wrong") end
