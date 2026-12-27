-- class.lay_stone: a warlock's soulstone, made and laid on one of ours, or
-- the reason why not (agreed between the leads, 26 Dec).
local inc = {} function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local log, s
local MAKE, LAY, STONE, SHARD = 20757, 20765, 16896, 6265
local function spell(name, cast, percent, range, effect) return { name = name, dispel = 0, mechanic = 0, cost = 0, cost_percent = percent, power_type = 0, cast_time = cast, cooldown = 0, range_min = 0, range = range, range_friend = range,
  duration = 0, radius = 0, points = { 0, 0, 0 }, auras = { 0, 0, 0 }, effects = { effect, 0, 0 }, targets = { 1, 0, 0 } } end
local FACT = { [MAKE] = spell("Create Soulstone", 3, 68, 0, 24), [LAY] = spell("Soulstone Resurrection", 3, 0, 30, 6) }
wb = setmetatable({ spell_count = function() return 1 end,
  spellbook = function() return s.unknown and {} or { { id = MAKE, name = "Create Soulstone", level = 60 } } end,
  spell = function(i) return FACT[i] end, cooldown = function() return 0 end, mounted = function() return s.mounted or false end, channeling = function() return nil end,
  sight = function() return s.sight ~= false end, auras = function(g) return g == "heal" and s.has and { { spell = LAY, remaining = s.left or not s.unsaid and 1200 or nil, harmful = false } } or {} end,
  items = function() return s.bag end, item = function() return not s.new and { name = "Major Soulstone", use_spell = LAY, sell_price = 0 } or { name = "Major Soulstone" } end,
  roster = function() return { in_group = true, raid = true, subgroup = 1, members = { { guid = "heal", name = "Healer", in_view = true, online = true, distance = s.far or 10, dead = s.dead or false, x = 10, y = 0, z = 0 } } } end,
  cast = function(i) log[#log + 1] = "cast " .. i end, use_item = function(g, t) log[#log + 1] = "use " .. g .. " on " .. tostring(t) end, stop = function() log[#log + 1] = "stop" end,
  log = function() end, uses = function() return {} end, group = function() return {} end }, { __index = function() return function() end end })
local HELD = { { guid = "stone", entry = STONE, count = 1 } }
local SHARDS = { { guid = "sh", entry = SHARD, count = 1 } }
local bad = 0
local function T(title, case, want_ok, want_why, want_did, keep)
  inc, log, s = {}, {}, case
  if not keep then memory = {} end
  s.bag = s.bag or HELD
  local o = { guid = "me", class = 9, tick = case.tick or 1000, time = 250, level = 60, map = 409, health = 4000, max_health = 4000, power = case.power or 4000, max_power = 4000, power_type = 0, base_mana = 2000,
    x = 0, y = 0, z = 0, facing = 0, moving = case.moving or false, in_combat = case.fight or false, move_remaining = 0, casting_spell = case.casting, units = {}, auras = {}, items = {}, presses = case.presses or {}, free_slots = case.free or 5 }
  local target = "heal"
  if case.ask then target = nil end
  local ok, why = include("class").lay_stone(o, target, case.needs)
  local did = table.concat(log, ", ")
  local good = ok == want_ok and why == want_why and did == want_did
  if not good then bad = bad + 1 end
  print((good and "ok   " or "WRONG") .. " " .. title .. " -> " .. tostring(ok) .. " " .. tostring(why) .. " [" .. did .. "]")
end
T("a stone held, the healer near", {}, true, nil, "use stone on heal")
T("just made, not described yet: not pressed", { new = true }, false, "busy", "")
T("none held: made first", { bag = SHARDS }, true, nil, "cast " .. MAKE)
T("no stone and no shard", { bag = {} }, false, "no shard", "")
T("no stone, not learned", { bag = SHARDS, unknown = true }, false, "unknown", "")
T("no stone, too little mana", { bag = SHARDS, power = 1000 }, false, "no mana", "")
T("bags full, two shards", { bag = { { guid = "a", entry = SHARD, count = 1 }, { guid = "b", entry = SHARD, count = 1 } }, free = 0 }, false, "no room", "")
T("bags full, one shard: no room either", { bag = SHARDS, free = 0 }, false, "no room", "")
T("the healer has one already", { has = true }, false, "done", "")
T("one that lasts long enough", { has = true, left = 700, needs = 600 }, false, "done", "")
T("one that would run out too soon: another over it", { has = true, left = 120, needs = 600 }, true, nil, "use stone on heal")
T("the same, but ours still rests", { has = true, left = 120, needs = 600, presses = { { id = 8, spell = LAY, stage = "launched", age = 780 } } }, false, "cooldown", "")
T("the client does not say how long: let lie", { has = true, unsaid = true, needs = 600 }, false, "done", "")
T("in a fight", { fight = true }, false, "fight", "")
T("the healer dead", { dead = true }, false, "no body", "")
T("the healer at fifty yards", { far = 50 }, false, "far", "")
T("behind a wall", { sight = false }, false, "unseen", "")
T("mounted", { mounted = true }, false, "held", "")
T("on the move: stands still first", { moving = true }, true, nil, "stop")
T("making it", { bag = SHARDS, casting = MAKE }, true, nil, "")
T("laying it", { casting = LAY }, true, nil, "")
T("nobody named, a stone held", { ask = true }, false, "ready", "")
T("nobody named, none held: made", { ask = true, bag = SHARDS }, true, nil, "cast " .. MAKE)
T("one just went on", { bag = SHARDS, presses = { { id = 7, spell = LAY, stage = "launched", age = 4 } } }, false, "cooldown", "")
T("fourteen minutes later, that press forgotten", { bag = SHARDS, tick = 1000 + 14 * 240 }, false, "cooldown", "", true)
T("fifteen minutes later", { bag = SHARDS, tick = 1000 + 15 * 240 }, true, nil, "cast " .. MAKE, true)
if bad > 0 then error("failed: " .. bad .. " wrong") end
