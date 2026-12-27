-- dungeon/held_back.lua: a boss that changes its place is not finished off where no way leads to its body
-- (Archmage Arugal on his ledge, Degdan's five, 2026-12-27 11:24:20: never looted). The fights are our recordings'.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local M = assert(loadfile(BRAINS .. "/dungeon/held_back.lua"))()
local FIGHTS = assert(loadfile(BRAINS .. "/../../dev/brain-checks/data/held_back_fights.lua") or loadfile("dev/brain-checks/data/held_back_fights.lua"))()
local BOLT, DOT = { name = "Shadow Bolt", effects = { 2, 0, 0 }, auras = { 0, 0, 0 } }, { name = "Corruption", effects = { 6, 0, 0 }, auras = { 3, 0, 0 } }
local STOP, LEDGE = { name = "Counterspell", effects = { 68, 0, 0 }, auras = { 0, 0, 0 } }, -103.5
local said, casts, blows, NOW, NOWAY, asked
local function say(_, t) said[#said + 1] = t end
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return true end end end
local function fresh()
  memory, said, casts, blows, asked = {}, {}, {}, {}, 0
  NOWAY = function(x) return x == LEDGE end
  wb = { path = function(x) asked = asked + 1 return { partial = NOWAY(x) or nil, length = 30 } end,
         casts = function(_, s) local l = {} for _, c in ipairs(casts) do if NOW - c.at <= s then l[#l + 1] = { spell = c.spell, went = true, ago = NOW - c.at } end end return l end,
         blows = function() local l = blows blows = {} return l end }
end
local function tick(t, u, o)
  NOW = t
  o = o or {}
  local obs = { tick = math.floor(t * 4 + 0.5) + 10, time = t, guid = "me", health = o.hp or 2000, max_health = 2000, in_combat = true, x = -90, y = 2130, z = 145,
                party = { { name = "Degmir", guid = "healer", health = o.healer or 1500, max_health = 1500, dead = o.dead or false } } }
  return M.watch(obs, { u, o.add }, say), obs
end
local function boss(entry) return { guid = "b", entry = entry or 4275, name = "Archmage Arugal", x = -85, y = 2151, z = 155.6, health = 4640, max_health = 4640 } end

-- A recorded fight again: what struck him then strikes him now, unless the rule holds it back. `dots`: the harm on
-- his last ledge was harm over time, which strikes on when it was laid before. After the recording he goes on changing.
local function play(name, dots)
  fresh()
  local u, i, was, list = boss(), 1, 4640, FIGHTS[name]
  local last, t, held, free, lasting_barred = list[#list][1], 0, 0, 0, true
  local moved = 0
  while u.health > 0 and t < last + 60 do
    while list[i] and list[i][1] <= t do
      local e = list[i]
      if e[3] then u.x, u.y, u.z = e[2], e[3], e[4] casts[#casts + 1] = { at = e[1], spell = e[5] } moved = e[1]
      else
        local lost = was - e[2]
        was = e[2]
        if lost > 0 and not M.bars("b", dots and u.x == LEDGE and i > #list - 14 and DOT or BOLT) then u.health = math.max(u.health - lost, 0) end
      end
      i = i + 1
    end
    if not list[i] then
      if t - moved >= 13 then moved = t u.x, u.y, u.z = -105.7, 2155, 156.4 casts[#casts + 1] = { at = t, spell = 7136 } end
      if not M.bars("b", BOLT) and u.x ~= LEDGE then u.health = math.max(u.health - 60, 0) end
    end
    if u.health > 0 then if tick(t, u) then held = held + 1 end end
    t = t + 0.25
  end
  return u, held / 4, t
end
for _, name in ipairs({ "dga-sfk-pk2", "dg4h-sfk-pk2" }) do
  local u, held, t = play(name, name == "dga-sfk-pk2")
  expect(u.health == 0 and u.x ~= LEDGE, name .. ": dead where he can be reached, not on the ledge", u.health .. " at " .. u.x .. " after " .. t)
  expect(held > 3 and held < 27 and has("stands where no way leads to its body") and has("it has moved on"), "... held back, and both ends said", held .. " " .. table.concat(said, " | "))
end
local u, held = play("dg4h-sfk-pk3")
expect(u.health == 0 and u.x ~= LEDGE, "dg4h-sfk-pk3: dead where he can be reached, as then", u.health .. " at " .. u.x)

-- On the ledge near his end: from here what may and may not go at him.
local function at_ledge(entry, health)
  fresh()
  local b = boss(entry)
  for i = 0, 12 do b.health = 4640 - i * 300 tick(i, b) end
  b.health = health or 500
  tick(13, b)
  b.x, b.y, b.z = LEDGE, 2122.1, 155.7
  if not entry then casts = { { at = 13.2, spell = 7587 } } end
  return b, tick(13.5, b)
end
local b, spare = at_ledge()
expect(spare == "b" and M.is("b") and M.bars("b", BOLT) and M.bars("b", DOT) and M.bars("b", { name = "Shoot" }), "no bolt, no curse, no wand", tostring(spare))
expect(not M.bars("b", STOP) and not M.bars("add", BOLT) and memory.avoid.b ~= nil, "his casts are still broken, others still struck, he is passed over")
local add = { guid = "add", entry = 3853, name = "Worgen", x = -90, y = 2130, z = 145, health = 300, max_health = 900 }
expect(tick(13.75, b, { add = add }) == "b" and not M.bars("add", BOLT), "one of his beside him dies as usual")
expect(asked == 1, "one question for the way at each place", asked)
blows = { { by = "b", to = "healer", kind = "spell", amount = 400 } }
expect(tick(14, b, { healer = 790 }) == nil and not M.bars("b", BOLT) and has("Degmir is badly hurt"), "two of his blows would kill one of ours: he dies first", table.concat(said, " | "))
expect(tick(14.25, b) == nil, "... and it stays so on this ledge")
b = at_ledge()
expect(tick(14, b, { dead = true }) == nil and has("Degmir is dead"), "one of ours is dead: he dies first")
b = at_ledge()
tick(26, b)
expect(M.is("b"), "nearly due: still held")
expect(tick(28, b) == nil and has("it has not moved on"), "he does not move on when due: finished off", table.concat(said, " | "))
b, spare = at_ledge(nil, 4500)
expect(spare == nil and not M.bars("b", BOLT), "on the ledge with more health than we take from him until he moves: struck on")
expect(M.bars("b", DOT), "but no curse: he may die of it by the end of the next stay")


-- Others.
fresh()
b = boss(99)
b.x = LEDGE
for i = 0, 40 do b.health = 4640 - i * 110 tick(i, b) end
expect(#said == 0 and not M.is("b") and not M.bars("b", DOT), "one that has not moved is never held, way or no way", table.concat(said, " | "))
fresh()
b = boss(99)
local function hop(t, x) b.x = x tick(t, b) end
hop(0, -85) b.health = 4000 hop(10, -60) b.health = 3000
expect(#said == 0, "another that jumps: nothing yet is known of its stay")
for i = 11, 19 do tick(i, b) end
b.health = 2000 hop(20, -30) b.health = 700
for i = 21, 29 do tick(i, b) end
b.health = 600 hop(30, LEDGE)
expect(M.is("b"), "one learned in the fight: ten seconds a stay, now where no way leads: held", table.concat(said, " | "))
fresh()
b = boss(99)
for i = 0, 60 do b.x = -85 + i * 2 b.health = 4640 - i * 70 tick(i / 4 * 1, b) end
expect(#said == 0 and memory.held_back.on.b.moved == nil, "one that runs has not jumped")
fresh()
memory.held_back = "x"
expect(pcall(tick, 1, boss()) and pcall(function() memory.held_back = { on = {}, tick = 1, heavy = "y" } tick(2, boss()) end), "memory of another shape: no error")

-- The whole five's mage: Frostbolts at him in reach, none on the ledge, and again once he has moved on.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local none, sent, stops, NOW2 = function() end, {}, 0, 0
local blinked
wb = setmetatable({
  name = "Degzan", log = none, keep = function() return true end, kept = none, tell = none,
  cast = function(id) sent[#sent + 1] = { id = id, at = NOW2 } end, stop_attack = function() stops = stops + 1 end,
  spellbook = function() return { { id = 837, name = "Frostbolt", level = 14 } } end, spell_count = function() return 1 end,
  services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end, auras = function() return {} end,
  creature = function() return { type = 7, rank = 1 } end, combo_points = function() return 0 end, cooldown = function() return 0 end, mounted = function() return false end,
  spell = function(id) return id == 837 and { name = "Frostbolt", cost = 25, cost_percent = 0, power_type = 0, cooldown = 0, cast_time = 1.5, range = 30, range_min = 0, range_friend = 0,
                                              effects = { 2, 6, 0 }, points = { 40, 0, 0 }, auras = { 0, 33, 0 }, targets = { 6, 6, 0 } } or nil end,
  move_to = function() return true end, approach = function() return true end, sight = function() return true end,
  path = function(x) return { partial = x == LEDGE or nil, length = 20, points = 2 } end,
  casts = function() return blinked and { { spell = 7587, went = true, ago = NOW2 - blinked } } or {} end, blows = function() return {} end,
}, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
memory.woke, memory.inside = "used", true
local B, LEAD, hp = "F1300010B3000036", "0000000000000401", 4640
for i = 1, 200 do
  local t = 2000 + i
  NOW2 = t / 4
  local x, y, z = -85, 2151, 155.6
  if i == 61 then blinked = NOW2 elseif i == 113 then blinked = NOW2 end
  if i > 60 and i <= 112 then x, y, z = LEDGE, 2122.1, 155.7 end
  if i <= 60 then hp = 4640 - i * 70 end
  local o = { tick = t, time = NOW2, guid = "0000000000000402", map = 36, x = -90, y = 2135, z = 155, facing = 0, health = 700, max_health = 700, power = 600, max_power = 800, power_type = 0,
              base_mana = 400, level = 25, class = 8, money = 10000, free_slots = 20, items = {}, party = {}, errands = {}, presses = {}, auras = {}, objects = {}, in_combat = true,
              moving = false, move_remaining = 0, dead = false, ghost = false }
  o.units = { { guid = B, entry = 4275, name = "Archmage Arugal", hostile = true, dead = false, is_player = false, health = hp, max_health = 4640, x = x, y = y, z = z, distance = 16, bearing = 0,
                moving = false, power_type = 0, max_power = 900, power = 900, unit_flags = 0x80000, target = LEAD },
              { guid = LEAD, name = "Degdan", class = 1, is_player = true, hostile = false, dead = false, x = -88, y = 2140, z = 150, distance = 6, health = 900, max_health = 900 } }
  o.party[1] = { name = "Degdan", guid = LEAD, unit = 3, in_view = true, online = true, distance = 6, x = -88, y = 2140, z = 150, health = 900, max_health = 900, power = 300, max_power = 1000,
                 power_type = 1, level = 25, dead = false }
  memory.now = o.time
  on_message("Degdan", string.format("st fight 36 -88.0 2140.0 150.0 %s -88.0 2140.0 150.0 - 0 0", B))
  decide(o)
end
local before, on, after = 0, 0, 0
for _, c in ipairs(sent) do local i = c.at * 4 - 2000 if i <= 60 then before = before + 1 elseif i <= 112 then on = on + 1 else after = after + 1 end end
expect(before > 0 and on == 0 and after > 0, "the mage of a whole five: casts before, none on the ledge, and again after", before .. " " .. on .. " " .. after)
if bad > 0 then error("failed: " .. bad) end
