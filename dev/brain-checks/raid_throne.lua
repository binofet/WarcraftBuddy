-- Nefarian: his waves are met beside his throne, who wears no cloak goes behind it when he comes, and a priest he has
-- called presses no direct heal (raid/throne.lua). Not a record of play: he has not been fought yet.
local bad, inc = 0, {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/raid/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua"))() end
  return inc[n]
end
memory, wb = {}, { log = function() end }
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local throne = include("raid/throne")
local data = include("raid/data")
local row, at
for i, s in ipairs(data.instances.bwl.stops) do if s.boss == 11583 then row, at = s, i end end
expect(row and at == #data.instances.bwl.stops, "he is the last stop", tostring(at))
expect(throne.of(data.instances.bwl.stops) == row, "found by his waves")
expect(not throne.of(data.instances.mc.stops), "nobody in the Molten Core has any")

memory = {}
local said, went, stood, phase = {}, nil, false, nil
local require_breath = include("raid/breath")
local act = { say = function(_, t) said[#said + 1] = t end, go = function(_, p) went = p end, stand = function() stood = true end,
  near = function(o, p, d) return (o.x - p.x) ^ 2 + (o.y - p.y) ^ 2 < d ^ 2 end, set_phase = function(_, p) phase = p memory.phase = p end }
local function heard(text) for _, t in ipairs(said) do if string.find(t, text, 1, true) then return true end end return false end
local far, auras = {}, {}
rawset(wb, "foes", function() return far end)
rawset(wb, "auras", function(guid) return auras[guid] or {} end)
local me = { guid = "me", tick = 100, x = row.x, y = row.y, z = row.z, units = {}, class = 1 }

-- The leader.
expect(not throne.lead(me, row, {}, act), "not spoken to yet: nothing of ours")
memory.call = { boss = 11583, at = 90 }
expect(not throne.lead(me, row, {}, act), "spoken to, his speech not over: the talk goes on")
memory.call.chosen = 100
expect(throne.lead(me, row, {}, act) and memory.anchor == row.waves.stand and memory.behind == row.waves.wait, "his waves: beside the throne")
expect(went == row.waves.stand and phase == "pull", "the leader goes there, and all are told", tostring(phase))
me.tick, me.x, me.y, memory.phase = 200, row.waves.stand.x, row.waves.stand.y, "fight"
expect(not throne.lead(me, row, { { guid = "a" } }, act), "somebody to fight: the fight's own rules")
phase = nil
me.tick = 260
expect(throne.lead(me, row, {}, act) and phase == nil, "a gap between two waves: the fight is not over", tostring(phase))
far = { { guid = "nef", entry = 11583, x = -7500, y = -1200, z = 520 } }
me.tick = 300
throne.lead(me, row, { { guid = "a" } }, act)
expect(memory.anchor == row.stand and memory.behind == row.wait and heard("himself is here"), "he comes: to his place")
-- Forty-two have fallen: he comes next, and those without a cloak go before he is seen.
memory.throne, memory.anchor, memory.behind, far, said = nil, nil, nil, {}, {}
act.kills = 7
throne.lead(me, row, {}, act)
act.kills = 48
expect(not throne.lead(me, row, { { guid = "a" } }, act) and memory.behind == row.waves.wait, "forty-one of this try: all fight on")
act.kills = 49
expect(throne.lead(me, row, { { guid = "a" } }, act) and went == row.stand and memory.behind == row.aside and memory.anchor == row.stand, "the forty-second: behind the throne, the tanks stay")
far = { { guid = "nef", entry = 11583, x = -7500, y = -1200, z = 478 } }
throne.lead(me, row, { { guid = "a" } }, act)
expect(memory.anchor == row.stand and memory.behind == row.wait, "and when he is there, his place as before")
act.kills = nil
-- All lost, he sits there again.
far = {}
memory.throne, memory.call = nil, { boss = 11583, chosen = 1000 }
me.tick = 1000 throne.lead(me, row, {}, act)
me.units = { { guid = "vic", entry = 10162, hostile = false } }
me.tick = 1400
expect(throne.lead(me, row, {}, act), "not two minutes yet: waited for")
me.tick = 1481
expect(not throne.lead(me, row, {}, act) and memory.call == nil, "he can be spoken to again: once more")

-- Everybody else.
memory, said = {}, {}
local cloak = false
act.cloaked = function() return cloak end
local you = { guid = "you", tick = 10, x = row.waves.wait.x, y = row.waves.wait.y, z = 481, units = {}, class = 5 }
expect(not throne.hide(you, row, act), "his waves alone: nobody hides")
far = { { guid = "nef", entry = 11583, x = -7500, y = -1200, z = 520, target = "0" } }
went = nil
expect(throne.hide(you, row, act) and went == row.aside, "he is seen in the air: behind the throne")
you.x, you.y, you.moving, stood = row.aside.x, row.aside.y, true, false
you.tick = 400
expect(throne.hide(you, row, act) and stood, "there, for as long as he is aloft")
far[1].z, far[1].target = 478, "67b"
you.tick = 420
expect(throne.hide(you, row, act), "he lands: the flame begins")
auras.nef = { { spell = 22992 } }
you.tick = 440
expect(throne.hide(you, row, act) and heard("landing's flame"), "seen on him: it counts from there")
auras.nef = {}
you.tick = 480
expect(throne.hide(you, row, act), "ten seconds: not out yet")
you.tick = 486
expect(not throne.hide(you, row, act) and heard("the flame is out"), "over eleven: out again")
you.tick = 500
expect(not throne.hide(you, row, act), "and not in again for the same one")
memory, cloak, went = {}, true, nil
expect(not throne.hide(you, row, act) and went == nil, "who wears the cloak stays")
far = {}
expect(not throne.hide(you, row, act) and memory.his_landing == nil, "he is gone: the next landing is a new one")

-- On the leader's word, before he is seen.
memory, cloak, went = {}, false, nil
act.behind = row.waves.wait
expect(not throne.hide(you, row, act), "his waves still come: nobody hides")
act.behind = { x = -7592.5, y = -1264.5, z = 481.2 }
you.x, you.y, you.moving = -7560, -1208, false
expect(throne.hide(you, row, act) and went == row.aside, "the leader's word: behind the throne from the doors")
cloak = true
expect(not throne.hide(you, row, act), "a tank with a cloak ends what is left")
cloak = false
you.x, you.y = row.aside.x, row.aside.y
local mended = false
act.mend = function() mended = true end
expect(throne.hide(you, row, act) and mended, "a healer goes on healing from there")
act.mend, act.behind = nil, nil

-- Out from before him, and to our place.
memory, went = {}, nil
act.tank = function(guid) return guid == "tank" end
local he = { guid = "nef", entry = 11583, x = -7557, y = -1246, z = 477, target = "tank", dead = false, distance = 13 }
local tank = { guid = "tank", hostile = false, x = -7547, y = -1237, z = 477, is_player = true, dead = false, health = 5000, max_health = 6000, distance = 5 }
you.units, you.class = { he, tank }, 5
you.x, you.y, you.z = -7536, -1230, 477                    -- beyond his tank
expect(throne.aside(you, row, { he }, act) and went == row.wait, "a healer beyond his tank goes round to our place")
do
  local was = rawget(wb, "spell")
  wb.spell = function(id) return { name = id == 20748 and "Rebirth" or "Healing Touch" } end
  you.casting_spell, went = 20748, nil
  expect(not throne.aside(you, row, { he }, act) and not went, "raising one of the dead: it stands till that is done", went)
  you.casting_spell = 25297
  expect(throne.aside(you, row, { he }, act) and went == row.wait, "a heal is broken off for it")
  you.casting_spell, wb.spell = nil, was
end
you.x, you.y, went = row.wait.x, row.wait.y, nil
expect(not throne.aside(you, row, { he }, act) and not went, "at his back: it stays")
tank.x, tank.y = (he.x + row.wait.x) / 2, (he.y + row.wait.y) / 2
you.x, you.y = row.wait.x - 3, row.wait.y - 3
expect(not throne.aside(you, row, { he }, act), "he looks at our place itself: his tank turns him, nobody runs")
he.target = "mage"
expect(not throne.aside(you, row, { he }, act), "at one who is no tank, and no tank lives: not this rule's")
do
  local mage = { guid = "mage", hostile = false, x = -7580, y = -1240, z = 477, is_player = true, dead = false, health = 5000, max_health = 6000, distance = 5 }
  act.tanks = function() return true end
  local function at(x, y, tick) local new = {} for k, v in pairs(you) do new[k] = v end you = new you.x, you.y, you.tick, you.units, went = x, y, tick, { he, tank, mage }, nil end
  at(-7582, -1242, 4000)
  expect(throne.aside(you, row, { he }, act) and went and require_breath.off(you, he, went.x, went.y) > 60, "beside the one he looks at: out to his side", went and require_breath.off(you, he, went.x, went.y))
  at(went.x, went.y, 4001)
  expect(not throne.aside(you, row, { he }, act) and not went, "there: it goes on")
  at(-7582, -1242, 4002)
  local mine = you.guid
  you.guid, he.target = "6a1", "6a1"
  expect(throne.aside(you, row, { he }, act) and went == row.stand, "he looks at me: I lead him to the tanks")
  act.tanks, memory.astray, you.guid = nil, nil, mine
end

-- Back from the doors.
memory, went = {}, nil
you.x, you.y = row.waves.stand.x + 40, row.waves.stand.y + 40
expect(throne.home(you, row, row.waves.stand, act) and went == row.waves.wait, "forty yards out in his waves: back to us")
expect(not throne.home(you, row, row.stand, act) and memory.to_us == nil, "he is here: that rule is over")
you.x, you.y = row.waves.wait.x, row.waves.wait.y
expect(not throne.home(you, row, row.waves.stand, act), "at our place: it stays")

-- The tank he looks at nearly out of a healer's reach.
memory, went = {}, nil
he.x, he.y, he.target = -7541, -1220, "tank"
tank.x, tank.y, tank.dead = -7539, -1207, false
do local new = {} for k, v in pairs(you) do new[k] = v end you = new end      -- another tick: our own are read anew
you.x, you.y, you.units = -7580, -1250, { he, tank }
you.tick = 5000
expect(throne.reach(you, row, { he }, act) and went and math.sqrt((went.x - tank.x) ^ 2 + (went.y - tank.y) ^ 2) < 26, "to where his tank is in reach")
expect(went and require_breath.off(you, he, went.x, went.y) > 60, "and not before him", went and require_breath.off(you, he, went.x, went.y))
you.x, you.y, you.tick = went.x, went.y, 5001
went = nil
expect(not throne.reach(you, row, { he }, act) and not went, "there: it stays and heals")

-- A tank he does not look at stays under his tank's threat.
memory = {}
local stopped, list = false, { holder = "tank", age = 1, { guid = "tank", threat = 1000 }, { guid = "you", threat = 800 } }
rawset(wb, "threat", function() return list end)
rawset(wb, "stop_attack", function() stopped = true end)
expect(not throne.under(you, he) and not stopped, "at 80%: it strikes on")
list[2].threat = 950
expect(throne.under(you, he) and stopped, "at 95%: it stops")
list[1].threat = 1100
expect(not throne.under(you, he) and memory.near_his == nil, "under it again: on")
list.holder = "you"
expect(not throne.under(you, he), "he looks at it: all it has")
he.target = "67b"

local breath = include("raid/breath")
-- His fallen rise at a fifth: two tanks stay with him, the other warriors wait where they rise, and shout by turns.
do
  local hp, distance, class = he.health, he.max_health, you.class
  local guids = { one = "t1", two = "t2", three = "t3", four = "t4" }
  local pressed = {}
  local a = { go = act.go, stand = act.stand, near = act.near, tanks = { "one", "two", "three", "four" }, living = function(n) return guids[n] end,
    known = function(n) return n == "Challenging Shout" or n == "Berserker Rage" or n == "Shield Wall" or n == "Last Stand" end, press = function(_, n) pressed[#pressed + 1] = n return true end }
  local guid, target = you.guid, he.target
  local function at(who, tick, part, units) you.guid, you.tick, he.health, he.max_health, you.units, went = who, tick, part * 100, 100, units or { he }, nil end
  he.target, memory = "t1", {}
  you.x, you.y = -7550, -1250
  you.class = 1
  local was, auras, spell = breath.allies, rawget(wb, "auras"), rawget(wb, "spell")
  local kind, on = { t1 = 1, t2 = 1, t3 = 1, t4 = 1 }, false
  breath.allies = function() local l = {} for g, c in pairs(kind) do l[#l + 1] = { guid = g, class = c } end return l end
  wb.auras = function() return on and { { spell = 871 } } or {} end
  wb.spell = function() return { name = "Shield Wall" } end
  at("t3", 100, 0.5)
  expect(not throne.bones(you, row, he, a), "at half: not yet")
  at("t3", 104, 0.23)
  expect(throne.bones(you, row, he, a) and went == row.bones, "near a fifth: to where they rise")
  at("t2", 104, 0.23)
  expect(not throne.bones(you, row, he, a), "the next tank stays with him")
  at("t1", 104, 0.23)
  expect(not throne.bones(you, row, he, a), "and the one he looks at")
  local up = { he }
  for i = 1, 4 do up[#up + 1] = { guid = "b" .. i, entry = row.bones.entry, target = "mage", distance = 5, dead = false } end
  memory = {}
  at("t3", 120, 0.2, up)
  expect(throne.bones(you, row, he, a) and pressed[1] == "Shield Wall" and #pressed == 1, "they are up: his wall first", pressed[1])
  on = true
  at("t3", 121, 0.2, up)
  expect(throne.bones(you, row, he, a) and pressed[2] == "Challenging Shout", "behind it the shout", pressed[2])
  at("t3", 122, 0.2, up)
  expect(throne.bones(you, row, he, a) and pressed[3] == "Last Stand", "and Last Stand", pressed[3])
  at("t3", 123, 0.2, up)
  expect(not throne.bones(you, row, he, a) and #pressed == 3, "once, and then as the leader says")
  memory, pressed, on, a.press = {}, {}, false, function() return false end
  at("t3", 120, 0.2, up)
  expect(not throne.bones(you, row, he, a) and not memory.bones.shouted, "no wall to be had: no shout")
  a.press = function(_, n) pressed[#pressed + 1] = n return true end
  on = true
  memory, pressed = {}, {}
  at("t4", 120, 0.2, up)
  expect(not throne.bones(you, row, he, a) and #pressed == 0, "the second of them waits its turn")
  at("t4", 143, 0.2, up)
  expect(not throne.bones(you, row, he, a) and #pressed == 0, "until the first one's shout is over")
  at("t4", 144, 0.2, up)
  expect(throne.bones(you, row, he, a) and pressed[1] == "Challenging Shout", "then its own")
  memory, pressed, kind.t3 = {}, {}, 11
  at("t4", 120, 0.2, up)
  expect(throne.bones(you, row, he, a) and #pressed == 1, "a bear before it does not count")
  you.class = 11
  at("t3", 120, 0.23)
  expect(not throne.bones(you, row, he, a) and not went, "and the bear stays with him")
  -- The first has his wall up before they rise; the second is nowhere near.
  you.class, kind.t3, memory, pressed, on = 1, 1, {}, {}, false
  you.x, you.y = row.bones.x, row.bones.y
  at("t3", 200, 0.22)
  expect(throne.bones(you, row, he, a) and #pressed == 0, "at 22 in a hundred he only waits there", pressed[1])
  at("t3", 201, 0.205)
  expect(throne.bones(you, row, he, a) and pressed[1] == "Shield Wall", "just before a fifth: his wall", pressed[1])
  memory = {}
  at("t4", 201, 0.205)
  expect(not throne.bones(you, row, he, a) and not went and #pressed == 1, "the second stays away")
  wb.cooldown = function() return 90 end
  a.known = function() return 871 end
  memory = {}
  at("t3", 201, 0.22)
  expect(not throne.bones(you, row, he, a) and not went, "whose wall is not ready does not go there at all")
  wb.cooldown = nil
  breath.allies = was
  rawset(wb, "auras", auras) rawset(wb, "spell", spell)
  -- Berserker Rage before the next roar is due.
  memory, pressed, you.class = {}, {}, 1
  he.casting_spell = nil
  you.tick = 200
  expect(not throne.calm(you, row, he, a), "no roar yet: nothing")
  he.casting_spell, you.tick = row.roar, 204
  expect(throne.calm(you, row, he, a), "he roars: at once")
  he.casting_spell, you.tick = nil, 300
  expect(not throne.calm(you, row, he, a), "24 seconds after: not yet")
  you.tick = 304
  expect(throne.calm(you, row, he, a) and #pressed == 2, "25 after: before the next", #pressed)
  he.health, he.max_health, he.target, you.guid, you.class = hp, distance, target, guid, class
end

-- The rain falls on the place before they rise, then on the thickest heap.
do
  local keep = { he.health, he.max_health, you.class, you.x, you.y, you.units, you.power, you.max_power, you.moving }
  local fell, stood
  local a = { known = function(n) return n == "Blizzard" and 10187 or nil end, stand = function() stood = true end, cast_at = function(_, x, y) fell = { x, y } return true end }
  local function run(tick, part, bones)
    fell, stood = nil, nil
    you.tick, he.health, he.max_health = tick, part * 1000, 1000
    local l = { he }
    for _, u in ipairs(bones or {}) do l[#l + 1] = u end
    return throne.rain(you, row, l, a)
  end
  local function bone(x, y) return { guid = "b" .. x, entry = row.bones.entry, x = x, y = y, dead = false, distance = 20 } end
  memory, you.class, you.x, you.y, you.power, you.max_power, you.moving = {}, 8, row.bones.x, row.bones.y - 20, 100, 100, false
  expect(not run(100, 0.25) and not fell, "at a quarter: no rain yet")
  you.moving = true
  expect(run(101, 0.21) and stood and not fell, "just before a fifth: it stands")
  you.moving = false
  expect(run(102, 0.21) and fell and fell[1] == row.bones.x and fell[2] == row.bones.y, "and rains on the place")
  local heap = {}
  for i = 1, 6 do heap[i] = bone(-7560 + i, -1250) end
  heap[7] = bone(-7590, -1230)
  expect(run(110, 0.2, heap) and fell and fell[2] == -1250, "they are up: on the thickest heap")
  expect(not run(120, 0.2, { heap[1], heap[7] }), "few and apart: as ever, one at a time")
  expect(not run(130, 0.19) and not fell, "all dead: no more rain")
  memory, you.y = {}, row.bones.y - 34
  expect(run(140, 0.21) and fell and math.abs(fell[2] - (you.y + 29.5)) < 0.01, "four yards too far: as near as it reaches", fell and fell[2])
  memory, you.power = {}, 15
  expect(run(150, 0.21) and fell, "hardly any mana: tried all the same")
  you.presses = { { spell = 10187, stage = "failed", reason = 85, age = 0.5 } }
  expect(not run(158, 0.21) and not fell, "refused: something else")
  you.presses = nil
  memory, you.power, you.class = {}, 100, 5
  expect(not run(160, 0.21), "a priest has no rain")
  he.health, he.max_health, you.class, you.x, you.y, you.units, you.power, you.max_power, you.moving = keep[1], keep[2], keep[3], keep[4], keep[5], keep[6], keep[7], keep[8], keep[9]
end

-- Near a fifth of his health all but the tanks go elsewhere; not before.
do
  local hp, most = he.health, he.max_health
  local orders = { behind = { x = row.wait.x, y = row.wait.y, z = row.wait.z } }
  he.health, he.max_health = 40, 100
  throne.clear(row, { he }, orders)
  expect(orders.behind.x == row.wait.x, "at two fifths our place is the old one")
  he.health = 29
  throne.clear(row, { he }, orders)
  expect(orders.behind == row.off_bones, "under three tenths the other")
  he.health, he.max_health = hp, most
end
-- Pain Suppression on his tank, the priests in turn.
do
  local real, spell, casting = you.class, rawget(wb, "spell"), he.casting_spell
  rawset(wb, "spell", function(id) return { name = id == 33206 and "Pain Suppression" or "?" } end)
  local laid = {}
  local a = { tank = function(g) return g == "tank" end, priests = { "first", "second" }, me = "first", known = function() return 33206 end,
    press = function(_, n, g) laid[#laid + 1] = n .. ">" .. g return true end }
  local function at(tick, health, me)
    local new = {} for k, v in pairs(you) do new[k] = v end you = new
    tank.x, tank.y, tank.dead, tank.health, tank.max_health = he.x + 5, he.y, false, health, 6000
    you.class, you.tick, you.units, a.me = 5, tick, { he, tank }, me or "first"
    return throne.save(you, row, { he }, a)
  end
  he.target, he.casting_spell, memory, auras.tank = "tank", nil, {}, nil
  expect(not at(8000, 4400), "at 73% and no breath: not")
  he.casting_spell = row.breath
  expect(at(8001, 4400) and laid[1] == "Pain Suppression>tank", "a breath on its way: pressed", laid[1])
  expect(not at(8005, 4400), "not twice")
  he.casting_spell, memory, laid = nil, {}, {}
  expect(not at(8100, 2000, "second") and at(8102, 2000, "second"), "the second priest half a second later")
  memory, auras.tank = {}, { { spell = 23397 } }
  expect(at(8200, 6000), "called: at once, whole as it is")
  memory, auras.tank = {}, { { spell = 23397 }, { spell = 33206 } }
  expect(not at(8300, 1000), "one is on: no other over it")
  auras.tank, he.casting_spell, you.class = nil, casting, real
  rawset(wb, "spell", spell)
end

-- The call on the priests.
memory = {}
local known = function(name) return ({ ["Flash Heal"] = 1, ["Greater Heal"] = 2, ["Renew"] = 3 })[name] end
local cancelled = false
rawset(wb, "cancel", function(id) assert(type(id) == "number", "the game wants the spell") cancelled = true end)
expect(not throne.hush(you, known) and not memory.camp_at, "not called: every heal")
auras.you = { { spell = 23401, harmful = true } }
you.casting_spell = 2
expect(throne.hush(you, known) and memory.camp_at[1] == you.tick and memory.camp_at[2] == you.tick and not memory.camp_at[3], "called: no direct heal, Renew is free")
expect(cancelled, "the one begun is broken off")
you.class = 11 -- a druid
expect(not throne.hush(you, known), "a druid is not meant")
do      -- with his bones up the blades stay on him; before any other boss of the Lair the common rule holds
  local lair = include("raid/data").instances.bwl
  local who = {}
  for _, s in ipairs(lair.stops) do if include("raid/throne").stay(s) then who[#who + 1] = s.boss end end
  if #who ~= 1 or who[1] ~= 11583 or include("raid/throne").stay(nil) then bad = bad + 1 print("WRONG", "the blades stay on Nefarian alone", #who) else print("ok   ", "the blades stay on Nefarian alone") end
end
if bad > 0 then error("failed: " .. bad) end
