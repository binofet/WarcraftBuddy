-- A door that closes by itself in the middle of a fight (the Cathedral's
-- Chapel Door, 299 seconds; the Alliance 36s, 2026-12-26 06:49:28): forty of the
-- healer's presses refused for want of sight a yard from the tank, who died.
-- By the map all was in sight: whoever is hindered opens the nearest shut door.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local said, used, walked, clear = {}, {}, {}, true
local none = function() end
local TANK, DOORG = "000000000000015B", "F11001988F000001"
local function base(fight)
  said, used, walked, clear = {}, {}, {}, true
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degmir", log = function(s) said[#said + 1] = s end, use_object = function(g) used[#used + 1] = g end,
    approach = function(g) walked[#walked + 1] = g return true end, move_to = function() return true end,
    sight = function() return clear end, spellbook = function() return {} end, spell_count = function() return 0 end,
    services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
    spell = function(id) return id == 2053 and { name = "Lesser Heal", range = 40 } or nil end,
    creature = function() return { type = 7, rank = 1 } end }, { __index = function() return none end })
  memory = {}
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
  on_input("instance smcath")
  memory.woke, memory.inside, memory.on_map, memory.arrived = "used", true, 189, 0
  memory.stood_open = { [DOORG] = true }   -- we came through it
end
local function tick(t, opt)
  local here = include("instances").instances[opt.key or "smcath"]
  local o = { tick = 1000 + t, time = 250 + t / 4, guid = "000000000000015C", map = here.map, x = 1071, y = 1402, z = 30, facing = 0,
              health = 900, max_health = 900, power = 900, max_power = 1500, power_type = 0, base_mana = 900, level = 36, class = 5, money = 0, free_slots = 9,
              items = {}, units = opt.units or {}, errands = {}, auras = {}, in_combat = opt.fight ~= false, moving = false, move_remaining = 0, dead = false, ghost = false,
              presses = opt.reason and { { id = t, spell = 2053, age = 0.2, stage = "failed", reason = opt.reason } } or {},
              objects = { { guid = DOORG, entry = 104591, name = "Chapel Door", type = 0, ready = not opt.open, distance = opt.off or 3, x = 1070, y = 1399, z = 30 } },
              party = { { name = "Degdan", guid = TANK, online = true, in_view = true, unit = nil, x = 1072, y = 1402, z = 30, distance = 1,
                          health = opt.dead and 0 or 400, max_health = 1200, power = 0, max_power = 100, power_type = 1, level = 36, dead = opt.dead or false } } }
  memory.now = o.time
  decide(o)
end
if include("instances").instances.smcath == nil then error("no row smcath") end
base() for t = 1, 6 do tick(t, { reason = 47 }) end
expect(#used == 1 and used[1] == DOORG, "in the fight, refused for want of sight, all in sight by the map: the door is opened, one click", #used .. " | " .. table.concat(said, " | "))
base() for t = 1, 6 do tick(t, { reason = 47, dead = true, fight = false }) end
expect(#used >= 1, "the raise refused by the body: the door too", #used)
base() for t = 1, 3 do tick(t, { reason = 47, off = 7 }) end
expect(#used == 0 and walked[1] == DOORG, "the door seven yards off: to it first", #used .. " " .. tostring(walked[1]))
base() clear = false for t = 1, 6 do tick(t, { reason = 47 }) end
expect(#used == 0, "a wall between by the map: no door is blamed", #used)
base() for t = 1, 6 do tick(t, { reason = 97 }) end
expect(#used == 0, "refused for another reason: none", #used)
base() for t = 1, 6 do tick(t, { reason = 47, open = true }) end
expect(#used == 0, "the door stands open: none", #used)
base() for t = 1, 80 do tick(t, { reason = 47 }) end
expect(#used >= 3 and #used <= 6, "it stays shut: again every four seconds, not every tick", #used)
base() memory.leaf = "x"
expect(pcall(tick, 1, { reason = 47 }), "memory.leaf of another shape: no error", "")
-- The Deadmines' Heavy Doors: seventy times that morning, nineteen dead on the way.
base() for t = 1, 6 do tick(t, { reason = 47, off = 79 }) end
expect(#used == 0 and #walked == 0, "79 yards off, farther than the spell reaches: not that one", #walked)
base() memory.stood_open = nil for t = 1, 6 do tick(t, { reason = 47, off = 20 }) end
expect(#used == 0 and #walked == 0, "never seen open: it did not fall shut", #walked)
base() memory.stood_open = nil for t = 1, 3 do tick(t, { open = true }) end for t = 4, 9 do tick(t, { reason = 47 }) end
expect(#used == 1, "seen open, now shut: opened", #used)
-- One that sleeps beside the way to it.
local function by_it(flags)
  return { { guid = "F130000600000031", entry = 4300, name = "Scarlet Wizard", hostile = true, dead = false, is_player = false, health = 900, max_health = 900,
             level = 38, x = 1070, y = 1396, z = 30, distance = 6, unit_flags = flags } }
end
local function straight() wb.path = function(x, y, z) return { points = { { x, y, z } }, length = 3 } end end
base() straight() for t = 1, 6 do tick(t, { reason = 47, units = by_it(0) }) end
expect(#used == 0, "one not in the fight stands by it: not there", #used)
base() straight() for t = 1, 6 do tick(t, { reason = 47, units = by_it(0x80000) }) end
expect(#used == 1, "it is in the fight already: opened", #used)
-- A door on the floor below: near in a straight line, far on foot (Uldaman's Temple Door, 21:38:55).
local function way(length, partial, why) wb.path = function(x, y, z) if why then return nil, why end return { points = { { x, y, z } }, length = length, partial = partial } end end
base() way(288) for t = 1, 6 do tick(t, { reason = 47, off = 19 }) end
expect(#used == 0 and #walked == 0 and memory.leaf == nil, "19 yards off, 288 on foot: not that one", #walked)
base() way(12) for t = 1, 6 do tick(t, { reason = 47, off = 7 }) end
expect(walked[1] == DOORG, "12 on foot: to it", #walked)
base() way(5, true) for t = 1, 6 do tick(t, { reason = 47, off = 7 }) end
expect(#walked == 0, "the way does not get there: not that one", #walked)
base() way(nil, nil, "planning") for t = 1, 2 do tick(t, { reason = 47, off = 7 }) end
expect(#walked == 0 and memory.leaf == nil, "the way not known yet: nothing held", #walked)
way(7) tick(3, { reason = 47, off = 7 })
expect(walked[1] == DOORG, "known a moment later: to it", #walked)
base() way(288) memory.leaf = { guid = DOORG, tries = 0 } tick(1, { off = 19, fight = false })
expect(memory.leaf == nil and #walked == 0, "one held from before this rule: let go", #walked)
base() way(7) wb.approach = function() return nil, "cannot get closer" end tick(1, { reason = 47, off = 7 })
expect(memory.leaf == nil, "no step towards it: let go", "")
base() memory.stood_open = 7
expect(pcall(tick, 1, { reason = 47 }), "memory.stood_open of another shape: no error", "")
if bad > 0 then error("failed: " .. bad) end
