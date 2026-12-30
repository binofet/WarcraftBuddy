-- raid/ruins.lua: out of the sand trap, the mana burned away, the eggs broken
-- beside him who runs, the crystals used one after another. Against a stand-in.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none, auras, pressed, used, spells = function() end, {}, nil, nil, {}
wb = setmetatable({ auras = function(g) return auras[g] or {} end, use_object = function(g) used = g return true end, spawns = function() return {} end },
  { __index = function() return none end })
inc["dungeon/camp"] = { known = function(n) return spells[n] end, press = function(_, n, g) pressed = n .. " " .. (g or "") return true end,
                         aura = function(g, n) for _, a in ipairs(auras[g] or {}) do if a.name == n then return a end end end }
local mates = {}
inc["raid/allies"] = { list = function() return mates end, find = function(_, g) for _, m in ipairs(mates) do if m.guid == g then return m end end end }
local ruins = include("raid/ruins")
local went, struck, stood, said
local function how(role, holds) went, struck, stood, said, used, pressed = nil, nil, nil, nil, nil, nil
  return { me = "ventok", role = role, holds = holds, go = function(p) went = p end, stand = function() stood = true end, say = function(t) said = t end,
           strike = function(u) struck = u.guid end, alive = function(n) return n == "ventok" end } end
local function look(tick, x, more)
  local o = { tick = tick, guid = "me", class = 4, x = x, y = 0, z = 0, power = 900, max_power = 1000, units = {}, objects = {}, moving = false }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local function him(x, more)
  local u = { guid = "boss", x = x, y = 0, z = 0, health = 900, max_health = 1000, distance = 30, power = 0, max_power = 0, target = "tank" }
  for k, v in pairs(more or {}) do u[k] = v end
  return u
end
local function gap(p, x, y) return p and math.sqrt((p.x - x) ^ 2 + (p.y - (y or 0)) ^ 2) or 0 end

memory = {}
local o = look(1, 0, { objects = { { guid = "t", entry = 180647, x = 2, y = 0, z = 0, distance = 2 } } })
expect(ruins.run(o, {}, him(30), { ruins = "trap" }, how("damage")) and gap(went, 2) >= 10, "out of a sand trap, ten yards and more", gap(went, 2))
expect(not ruins.run(o, {}, him(30), { ruins = "trap" }, how("tank", true)), "his tank stays")
expect(not ruins.run(look(2, 0), {}, him(30), { ruins = "trap" }, how("damage")), "no trap, no step")

went, pressed = nil, nil
expect(not ruins.run(look(3, 0, { class = 5 }), {}, him(20, { power = 500, max_power = 1000 }), { ruins = "mana" }, how("healer")) and not went and not pressed, "his mana half full: nothing yet")
expect(ruins.run(look(4, 0, { class = 8 }), {}, him(20, { power = 700, max_power = 1000 }), { ruins = "mana" }, how("damage")) and went and gap(went, 20) >= 48, "nearly full: 49 yards from him", gap(went, 20))
memory.erupt, went = nil, nil
expect(not ruins.run(look(4, -10, { class = 8 }), {}, him(20, { power = 700, max_power = 1000 }), { ruins = "mana" }, how("damage")) and not went, "who stands at range leaves later")
expect(ruins.run(look(4, -10, { class = 8 }), {}, him(20, { power = 800, max_power = 1000 }), { ruins = "mana" }, how("damage")) and went, "at 78% he too")
memory.erupt, went = nil, nil
expect(not ruins.run(look(4, 0, { class = 5 }), {}, him(20, { power = 900, max_power = 1000 }), { ruins = "mana" }, how("healer")) and not went, "a healer stays with the tanks")
memory.erupt = nil
memory.erupt, went = nil, nil
local fiend = { guid = "f", entry = 15527, x = 5, y = 0, z = 0, distance = 5, health = 10, max_health = 10 }
expect(not ruins.run(look(4, 0, { class = 8 }), { fiend }, him(20, { power = 700, max_power = 1000 }), { ruins = "mana" }, how("damage")) and not went, "his Fiends among us: they are fought, nobody waits outside")
expect(ruins.run(look(4, 0, { class = 8 }), { fiend }, him(20, { power = 900, max_power = 1000 }), { ruins = "mana" }, how("damage")) and went, "only at the very end out of it")
memory.erupt, went = nil, nil
expect(not ruins.run(look(5, 0), {}, him(20, { power = 700, max_power = 1000 }), { ruins = "mana" }, how("tank", true)) and not went, "his tank stays")
expect(ruins.run(look(6, 0), {}, him(20, { power = 700, max_power = 1000 }), { ruins = "mana" }, how("tank")) and went, "a tank who holds nobody steps out of it", went and went.x)
expect(ruins.run(look(6, -30), {}, him(20, { power = 900, max_power = 1000 }), { ruins = "mana" }, how("damage")) and not went, "far enough: waits there")
expect(not ruins.run(look(7, -30), {}, him(20, { power = 50, max_power = 1000 }), { ruins = "mana" }, how("damage")) and memory.erupt == nil, "it has burst: back to the fight")

local function egg(g, x, hp) return { guid = g, entry = 15514, x = x, y = 0, z = 0, health = hp or 1000, max_health = 1000, distance = 20 } end
memory = {}
local near, far = egg("near", 40), egg("far", -80)
ruins.run(look(1, 0, { units = { near, far } }), {}, him(-30, { target = "me" }), { ruins = "eggs" }, how("damage"))
expect(memory.egg == "near" and went and went.x > 40, "he is after us: past the egg he is not nearer to", tostring(memory.egg) .. " " .. tostring(went and went.x))
ruins.run(look(2, 48, { units = { near, far, egg("next", 100) } }), {}, him(42, { target = "me", distance = 6 }), { ruins = "eggs" }, how("damage"))
expect(memory.egg == "next", "when he has come to it, on to the next", memory.egg)
memory.egg, memory.egg_was = "near", "near"
ruins.run(look(3, 48, { units = { near, egg("next", 130) } }), {}, him(42, { target = "me", distance = 6 }), { ruins = "eggs" }, how("damage"))
expect(memory.egg == "next", "and be it eighty yards off: never back to the one he stands at", memory.egg)
memory.egg, memory.egg_was = "near", "near"
ruins.run(look(4, 48, { units = { near } }), {}, him(42, { target = "me", distance = 6 }), { ruins = "eggs" }, how("damage"))
expect(memory.egg == nil and went and went.x > 60, "with no other egg, away from him", tostring(memory.egg) .. " " .. tostring(went and went.x))
memory = {}
wb.foes = function() return { egg("distant", 70) } end
ruins.run(look(9, 0, { units = {} }), {}, him(-30, { target = "me" }), { ruins = "eggs" }, how("damage"))
expect(memory.egg == "distant", "an egg beyond the short list is found too", memory.egg)
wb.foes = nil
memory, mates = {}, { { guid = "runner", x = 45, y = 0 } }
expect(ruins.run(look(3, 20, { units = { near, far } }), {}, him(0, { target = "runner" }), { ruins = "eggs" }, how("damage")) and struck == "near", "the others wear the egg down beforehand", struck)
near.health = 250
expect(ruins.run(look(4, 20, { units = { near, far } }), {}, him(0, { target = "runner" }), { ruins = "eggs" }, how("damage")) and not struck, "and leave the rest of it until he is there", struck)
expect(ruins.run(look(5, 20, { units = { near, far } }), {}, him(33, { target = "runner" }), { ruins = "eggs" }, how("damage")) and struck == "near", "then it is broken", struck)
expect(not ruins.run(look(6, 20, { units = { near } }), {}, him(33, { target = "runner", health = 190 }), { ruins = "eggs" }, how("damage")), "at a fifth he is fought")
expect(not ruins.run(look(7, 20, { units = { near } }), {}, him(33, { target = "runner" }), { ruins = "eggs" }, how("healer")), "healers heal")

local stop = { ruins = "crystals", runners = { "paxbel", "ventok" } }
local function crystal(g, x, d) return { guid = g, entry = 180619, x = x, y = 0, z = 0, distance = d } end
memory = {}
ruins.run(look(1, 0, { objects = { crystal("a", 40, 40), crystal("b", 90, 90) } }), {}, him(30), stop, how("damage"))
expect(went and went.x == 40 and not used, "the runner goes to the crystal nearest to him", went and went.x)
do   -- On a long leg nobody passes four fifths of his tank's threat.
  local was = memory
  memory = {}
  local stops, cancels, list = 0, 0, nil
  local w_stop, w_cancel = rawget(wb, "stop_attack"), rawget(wb, "cancel")
  rawset(wb, "stop_attack", function() stops = stops + 1 end)
  rawset(wb, "cancel", function() cancels = cancels + 1 end)
  local h = how("damage")
  h.tanked = function(g) return g == "tank" end
  h.threat = function() return list end
  h.long = true
  local function leg(tick, away, mine, target, age, weak)
    list = mine and { holder = "tank", age = age or 0, { guid = "tank", threat = 1000 }, { guid = "me", threat = mine } } or nil
    local o = { guid = "me", tick = tick, x = 0, y = 0, z = 0, attacking = true, casting_spell = 5 }
    return ruins.over(o, { guid = "boss", x = 0, y = 0, z = 0, target = target or "tank" }, { guid = "n", x = away, y = 0, z = 0 }, weak or 30, h)
  end
  expect(not leg(10, 100, 950), "a short leg: nobody is held")
  expect(leg(11, 180, 950) and stops == 1 and cancels == 1, "a long one, over four fifths: stops, cast and all", stops)
  expect(not leg(12, 170, 700), "under it: strikes")
  expect(leg(13, 60, 950, nil, nil, 0), "still held in the gap at its end, sixty yards off")
  expect(not leg(14, 60, 950, "mage"), "at one who is no tank: that is the other rule's")
  expect(not leg(15, 60, 950, nil, 9) and not leg(16, 60), "an old list, or none: nobody is held")
  expect(not leg(17, 38, 950) and not leg(18, 60, 950), "within forty yards of the next it is over")
  h.stop, memory = true, {}
  expect(not leg(19, 100, 10), "the full stop: not on a short leg")
  expect(leg(20, 180, 10) and leg(21, 60, 10, "mage", nil, 0), "on a long one nobody but the tanks, whoever he looks at")
  expect(not leg(22, 38, 10), "until he is within forty yards")
  -- With a second tank on his list: under four fifths of that one's threat they strike.
  h.holder = function(g) return (g == "tank" or g == "next") and 1 or nil end
  local function two(tick, mine, second, age)
    h.threat = function() return { holder = "tank", age = age or 0, { guid = "tank", threat = 1000 }, { guid = "mage", threat = 900 }, second and { guid = "next", threat = second } or nil, { guid = "me", threat = mine } } end
    local o = { guid = "me", tick = tick, x = 0, y = 0, z = 0, attacking = true, casting_spell = 5 }
    return ruins.over(o, { guid = "boss", x = 0, y = 0, z = 0, target = "tank" }, { guid = "n", x = 180, y = 0, z = 0 }, 30, h)
  end
  memory = {}
  expect(not two(30, 300, 500), "a long leg, under four fifths of his second tank's threat: strikes")
  expect(two(31, 450, 500), "over it: stops, though far under the first tank's")
  expect(not two(32, 390, 500), "under it again: strikes")
  expect(two(33, 300, 500, 9), "an old list: only the tanks")
  expect(two(34, 10, nil), "no second tank: only the tanks")
  h.holder, h.threat = nil, function() return list end
  h.stop = nil
  memory, h.long = {}, false
  expect(not leg(20, 180, 950), "the half that does not try it: nobody is held on a long leg")
  -- From his waking.
  local up = { guid = "boss", x = 0, y = 0, z = 0, target = "tank", in_combat = true, health = 1000, max_health = 1000 }
  local function open(tick, mine, weak)
    list = { holder = "tank", age = 0, { guid = "tank", threat = 1000 }, { guid = "me", threat = mine } }
    return ruins.over({ guid = "me", tick = tick, x = 0, y = 0, z = 0 }, up, nil, weak, h)
  end
  memory = {}
  expect(ruins.early({ tick = 100 }, up) and ruins.early({ tick = 119 }, up) and not ruins.early({ tick = 120 }, up), "his first five seconds")
  expect(open(121, 950, 0) and not open(122, 700, 0), "then the same measure, until he is weak")
  expect(not open(123, 950, 30) and not open(124, 950, 0), "and no longer")
  memory = {}
  up.health = 900
  expect(not ruins.early({ tick = 100 }, up), "who comes late counts no waking")
  wb.stop_attack, wb.cancel, memory = w_stop, w_cancel, was
end
do
  local h, called = how("damage"), nil
  h.call = function(c) called = c.guid end
  ruins.run(look(2, 39, { objects = { crystal("a", 40, 1) } }), {}, him(10), stop, h)
  expect(called == "a", "the runner calls the crystal it sees", called)
end
ruins.run(look(2, 39, { objects = { crystal("a", 40, 1) } }), {}, him(10), stop, how("damage"))
expect(not used, "not used while he is thirty yards off", used)
ruins.run(look(3, 39, { objects = { crystal("a", 40, 1) } }), {}, him(35), stop, how("damage"))
expect(used == "a", "used when he is beside it", used)
auras.boss = { { spell = 25178, remaining = 30 } }
ruins.run(look(60, 39, { objects = { crystal("a", 40, 1) } }), {}, him(35), stop, how("damage"))
expect(not used, "not again while he is weak", used)
memory = {}
local t = how("tank", true) t.me = "maldan"
went = nil
ruins.run(look(4, 5, { class = 1, objects = { crystal("a", 40, 35) } }), {}, him(3, { target = "me", distance = 2 }), stop, t)
expect(went and went.x > 40, "his tank leads him to the next from the start of a weakness", went and went.x)
-- One who strikes from afar walks only when he is out of reach, and then towards the next crystal.
memory, went = {}, nil
local m = how("damage") m.me = "maltok"
ruins.run(look(5, 20, { class = 8, objects = { crystal("a", 90, 70) } }), {}, him(3, { target = "other", distance = 17 }), stop, m)
expect(not went, "a mage in reach does not walk with him", went and went.x)
ruins.run(look(6, 60, { class = 8, objects = { crystal("a", 90, 30) } }), {}, him(3, { target = "other", distance = 57 }), stop, m)
expect(went and went.x > 3 and went.x < 40, "a mage out of reach goes on along his way", went and went.x)
-- The runner: as he comes, so as to be away before he is there; and hurt with him there, at once.
do
  local keep = auras.boss
  local function at(tick, x, left, health)
    used = nil
    auras.boss = { { spell = 25183, name = "Shadow Weakness", remaining = left } }
    ruins.run(look(tick, 39, { health = health or 1000, max_health = 1000, objects = { crystal("a", 40, 1) } }), {}, him(x, { target = "other", distance = 39 - x }), stop, how("damage"))
    return used
  end
  memory = {}
  at(400, 0, 9)
  expect(not at(404, -1, 7), "not while he stands forty yards off")
  memory = {}
  at(406, 30, 9)
  expect(at(408, 30, 7) == "a", "used with him standing ten yards off")
  memory = {}
  at(410, -5, 9)
  expect(at(420, 10, 7) == "a", "used thirty yards ahead of him as he comes fast")
  memory = {}
  at(430, -5, 20)
  expect(not at(440, 10, 18), "but not with much of the weakness left")
  memory = {}
  expect(not at(450, 35, 12), "well, with him beside it, the runner waits for eight seconds")
  expect(at(451, 35, 12, 600) == "a", "hurt, it does not wait")
  memory = {}
  at(453, 35, 25)
  expect(not at(454, 35, 24, 600), "but hurt with twenty-four seconds of it left, it does")
  -- The end of the last weakness and the new one, both on him: the longer counts.
  auras.boss = { { spell = 25183, name = "Shadow Weakness", remaining = 3 }, { spell = 25178, name = "Frost Weakness", remaining = 40 } }
  local left = ruins.weak(look(455, 39), him(35))
  expect(left == 40 and memory.weak_to == "frost", "two weaknesses on him: the one that lasts longest", tostring(left) .. " " .. tostring(memory.weak_to))
  -- Struck down already, he is not taken for faster than three yards a second.
  memory = {}
  local burst
  for i = 0, 12 do burst = burst or at(470 + i, i * 2 - 26, 3) end
  expect(not burst, "a burst from sixty-six yards to forty-two: not used yet", burst)
  for i = 13, 17 do burst = burst or at(470 + i, i * 2 - 26, 3) end
  expect(burst == "a", "but from thirty-two", burst)
  -- None is begun with his stomp due in its five seconds.
  local function stomped(ago) memory = {} memory.stomp = { guid = "boss", seen = 459, at = 460 - ago * 4 } end
  stomped(27)
  expect(not at(460, 35, 6), "a stomp in three seconds: the crystal waits for it")
  stomped(1)
  expect(at(460, 35, 6) == "a", "the stomp past, it is used")
  stomped(21)
  expect(at(460, 35, 12) == "a", "due while the weakness ends: it is used before")
  stomped(10)
  expect(not at(460, 35, 12), "far from a stomp it waits as ever")
  memory, pressed, spells["Aspect of the Cheetah"] = {}, nil, 5118
  ruins.run(look(460, 0, { objects = { crystal("a", 60, 60) } }), {}, him(-30, { target = "other" }), stop, how("damage"))
  expect(pressed == "Aspect of the Cheetah ", "a hunter runs by the Cheetah", pressed)
  spells["Aspect of the Cheetah"], auras.boss, pressed = nil, keep, nil
end
-- A crystal used as he comes: he is led on to where it stood until it works, then to the next.
do
  local keep = auras.boss
  auras.boss = { { spell = 25183, name = "Shadow Weakness", remaining = 6 } }
  local w = how("tank", true) w.me = "maldan"
  local function at(tick, guid, x, bx)
    went = nil
    ruins.run(look(tick, bx + 2, { class = 1, objects = { crystal(guid, x, 40) } }), {}, him(bx, { target = "me", distance = 2 }), stop, w)
    return went and went.x
  end
  memory = {}
  expect((at(600, "a", 40, 8) or 0) > 40, "he is led to the crystal")
  expect((at(601, "b", -130, 9) or 0) > 40, "used thirty yards ahead of him, he is still led to where it stood", went and went.x)
  expect(at(610, "b", -130, 36) == nil, "and is held beside it", went and went.x)
  expect((at(640, "b", -130, 36) or 0) < -130, "and when it has worked, on to the next", went and went.x)
  memory = {}
  at(650, "a", 40, -17)
  expect((at(651, "b", -130, -16) or 0) > 40, "used with him fifty-six yards off and coming, he is led on to it", went and went.x)
  -- The next one out of everybody's sight: the first is known for used all the same.
  local function none(tick, bx)
    went = nil
    ruins.run(look(tick, bx + 2, { class = 1, objects = {} }), {}, him(bx, { target = "me", distance = 2 }), stop, w)
    return went and went.x
  end
  memory = {}
  at(700, "a", 40, 12)
  memory = { called_c = { guid = "c", x = 190, y = 0, z = 0, tick = 720 } }
  expect((none(721, 36) or 0) > 190, "none in sight, but called by the runner: led there", went and went.x)
  memory = { called_c = { guid = "c", x = 60, y = 0, z = 0, tick = 720 } }
  none(721, 36)
  expect(memory.called_c == nil, "called, near, and not to be seen: it is used")
  memory = {}
  at(700, "a", 40, 12)
  expect((none(701, 13) or 0) > 40, "gone with no other in sight: led to where it stood", went and went.x)
  expect(none(710, 36) == nil, "and held there too", went and went.x)
  auras.boss = keep
end
-- His other tanks strike him until the walk is due; then from just ahead of him.
do
  local keep = auras.boss
  local function at(tick, left, well, x, used, far)
    went, struck = nil, nil
    auras.boss = { { spell = 25183, name = "Shadow Weakness", remaining = left } }
    local w = how("tank", true) w.me = "vendan"
    w.holder = function() return well end
    memory = { used_seen = used }
    return ruins.run(look(tick, x, { class = 1, objects = { crystal("a", far or 53, (far or 53) - x) } }), {}, him(3, { target = "other", distance = math.abs(3 - x) }), stop, w)
  end
  expect(not at(500, 44, 0.9, 1) and not went, "before the walk is due a tank strikes him", went and went.x)
  expect(at(501, 15, 0.9, 1) and went and went.x == 7, "then it goes just ahead of him", went and went.x)
  expect(not at(502, 15, 0.9, 7) and not went, "and strikes from there")
  expect(not at(503, 15, 0.2, 1) and not went, "from anywhere when the holder is nearly dead")
  expect(not at(504, 15, nil, 1) and not went, "or when no tank has him")
  expect(not at(505, 15, 0.9, 1, 500) and not went, "nor while the crystal just used has yet to work")
  -- On a long leg they leave at once and wait fourteen yards before him, for the one who leads may be stunned.
  expect(at(506, 30, 0.9, -5, 500, 153) and went and went.x == 19, "a long leg: before him at once, the crystal not yet worked", went and went.x)
  expect(at(507, 30, 0.9, 17, nil, 153) and not went and not struck, "there it waits for him", went and went.x)
  expect(at(508, 30, 0.2, -5, nil, 153) and went, "also with the holder nearly dead", went and went.x)
  expect(not at(509, 30, nil, -5, nil, 153) and not went, "but one who is no tank has him: it strikes", went and went.x)
  auras.boss = keep
end
-- A Guardian on a way between two crystals is found; one far off every way, dead or of another kind is not.
do
  local function g(id, x, y, more) local u = { guid = id, entry = 15355, x = x, y = y, z = 85, health = 60000 } for k, v in pairs(more or {}) do u[k] = v end return u end
  local me = { x = -9388, y = 1940 }
  local function find(...) local u = ruins.on_route(me, { ... }, function(v) return v.entry == 15355 end) return u and u.guid end
  expect(find(g("on", -9330, 1900)) == "on", "a Guardian on the way is found")
  expect(find(g("far", -8900, 1500)) == nil, "one far off every way is not")
  expect(find(g("dead", -9330, 1900, { dead = true }), g("other", -9330, 1900, { entry = 1 })) == nil, "nor one dead, nor one of another kind")
  expect(find(g("two", -9250, 1830), g("one", -9350, 1910)) == "one", "the nearest first")
  -- Once on the way, wanted until dead: out of sight it is looked for, off the way it is still wanted.
  local known = {}
  local function hunt(tick, ...) me.tick = tick local u, l = ruins.hunted(me, { ... }, function(v) return v.entry == 15355 end, known) return u and u.guid, l and l.guid end
  expect(hunt(1, g("walks", -9330, 1900)) == "walks", "one on the way is hunted")
  local here, gone = hunt(2)
  expect(not here and gone == "walks", "out of sight it is not forgotten", gone)
  expect(hunt(3, g("walks", -8900, 1500), g("other", -8900, 1500)) == "walks", "off the way it is hunted still, and no other")
  local _, off = ruins.hunted(me, { g("walks", -8900, 1500) }, function() return false end, known)
  expect(not off, "in sight and let be for a while, it is not lost", off and off.guid)
  here, gone = hunt(4, g("walks", -8900, 1500, { dead = true }))
  expect(not here and not gone, "dead, it is done with", gone)
end
-- In long strides: once gone, on until he is near, so that a whole heal fits before the next walk.
do
  memory = {}
  local w = how("healer") w.me = "malmir"
  local function at(tick, off, more)
    pressed, went = nil, nil
    local o = { class = 5, objects = { crystal("a", 90, 30) } }
    for k, v in pairs(more or {}) do o[k] = v end
    ruins.run(look(tick, off + 3, o), {}, him(3, { target = "other", distance = off }), stop, w)
    return went
  end
  expect(not at(300, 30), "a healer at thirty has not set off")
  expect(at(301, 36), "at thirty-six it sets off")
  expect(at(302, 30), "and goes on at thirty")
  expect(not at(303, 17), "until he is near")
  expect(not at(304, 30), "then it stands and heals")
  expect(not at(305, 35, { presses = { { spell = 25314, stage = "sent", age = 0.2 } } }), "a heal just asked for is not walked out of")
  spells["Renew"] = 25315
  at(306, 36, { moving = true })
  expect(pressed == "Renew other", "on the way it gives what needs no standing", pressed)
  at(307, 36, { moving = true })
  expect(went and not pressed, "once, and walks on", pressed)
  spells["Renew"] = nil
end
-- His stomp comes every thirty seconds: all but the tanks are out of its twenty yards before it.
do
  local keep = auras.boss
  auras.boss = { { spell = 25183, name = "Shadow Weakness", remaining = 40 } }
  local casts = {}
  wb.casts = function() return casts end
  local function at(tick, off, role, more, boss)
    went = nil
    local o = { class = 5, objects = { crystal("a", 90, 60) } }
    for k, v in pairs(more or {}) do o[k] = v end
    local b = { target = "other", distance = off }
    for k, v in pairs(boss or {}) do b[k] = v end
    local w = how(role or "healer", role == "tank") w.me = "malmir"
    local r = ruins.run(look(tick, 3 + off, o), {}, him(3, b), stop, w)
    return went and went.x, r
  end
  memory = {}
  at(1000, 15, nil, nil, { health = 1000 })      -- awake: the first is thirty seconds off
  for t = 1050, 1100, 50 do expect(at(t, 15) == nil, "long before a stomp nobody steps out", went and went.x) end
  expect((at(1110, 15) or 0) >= 3 + 23, "before it comes a healer steps out of its reach", went and went.x)
  expect(at(1110, 30) == nil, "one outside it stands", went and went.x)
  expect(at(1111, 15, "tank", { class = 1 }) == nil or went.x < 26, "a tank stays with him", went and went.x)
  expect(at(1112, 15, nil, { casting_spell = 25314 }) == nil, "a heal in hand is finished first", went and went.x)
  expect(at(1113, 38) == nil, "and nobody walks after him into it", went and went.x)
  said = nil
  at(1119, 21)
  expect(said and string.find(said, "STOMP due: he is 21 yards", 1, true), "as it is due, one who set off says how far they came", said)
  casts = { { spell = 25188, went = true, ago = 0.5 } }
  expect(at(1126, 15) == nil, "when it has come they stay again", went and went.x)
  casts = {}
  expect(at(1190, 15) == nil, "counted from the one seen", went and went.x)
  expect((at(1234, 15) or 0) >= 26, "and out before the next", went and went.x)
  -- In his Strength: eight seconds before it, and the other tanks and the blades as well.
  auras.boss = {}
  memory = {}
  at(3000, 30, nil, nil, { health = 1000 })
  expect((at(3060, 18, "damage", { class = 4 }) or 0) >= 26, "a blade stands off outside it", went and went.x)
  expect(at(3080, 15) == nil, "ten seconds before it a healer stays", went and went.x)
  expect((at(3092, 15) or 0) >= 26, "in his Strength out of its reach seven seconds before it", went and went.x)
  expect((at(3093, 15, "tank", { class = 1 }) or 0) >= 26, "the other tanks as well", went and went.x)
  casts = { { spell = 25188, went = true, ago = 0.5 } }
  at(3122, 30)
  casts = {}
  expect(at(3126, 18, "damage", { class = 4 }) == nil, "but nearer just after one", went and went.x)
  wb.casts, auras.boss = nil, keep
  -- One who walks away from us takes his stomp with him; one who comes, or stands, does not.
  do
    local kept = auras.boss
    auras.boss = { { spell = 25183, name = "Shadow Weakness", remaining = 30 } }
    local first = 0
    local function walked(step)
      memory, casts, first = {}, {}, first + 1000
      local back
      local w = how("healer") w.me = "malmir"
      for i = 0, 55 do
        went = nil
        local x = step > 0 and 18 + (i - 44) * step or 15
        -- He wakes 60 ticks before the rest, and his first stomp comes 120 after he woke.
        if i == 0 then ruins.run(look(5000 + first, 0, { class = 5, objects = { crystal("a", 160, 0) } }), {}, him(x, { target = "other", health = 1000, distance = math.abs(x) }), stop, w) end
        ruins.run(look(5060 + first + i, 0, { class = 5, objects = { crystal("a", 160, 0) } }), {}, him(x, { target = "other", distance = math.abs(x) }), stop, w)
        if i > 35 and went and went.x < 0 then back = i end
      end
      return back
    end
    expect(not walked(1.5), "he walks away from us: nobody steps back", walked(1.5))
    expect(walked(0), "he stands: out of his stomp", walked(0))
    auras.boss, memory = kept, {}
  end
end
-- His winds stun the one he looks at: freed at once by one who can, and not again within two minutes.
do
  memory = {}
  local racial = "Every Man for Himself"
  spells[racial] = 59752
  local freed, lines
  local function at(tick, on, target)
    local w = how("tank", true) w.me = "maldan"
    lines, freed = {}, false
    w.say = function(t) lines[#lines + 1] = t end
    auras.me = on and { { spell = 25189, name = "Enveloping Winds", remaining = 9 } } or {}
    pressed = nil
    local press = inc["dungeon/camp"].press
    inc["dungeon/camp"].press = function(_, n) if n == racial then freed = true end return true end
    ruins.run(look(tick, 3, { class = 1 }), {}, him(0, { target = target or "me", distance = 3 }), stop, w)
    inc["dungeon/camp"].press = press
    return freed
  end
  expect(not at(5000, false), "no winds, nothing pressed")
  expect(at(5001, true) and string.find(table.concat(lines, "|"), "WINDS on me, and he looks at me", 1, true), "stunned with him looking at us: freed", table.concat(lines, "|"))
  expect(not at(5002, true), "once")
  at(5010, false)
  expect(string.find(table.concat(lines, "|"), "WINDS off me after", 1, true), "and how long it held is told", table.concat(lines, "|"))
  expect(not at(5100, true), "not again within two minutes")
  at(5110, false)
  expect(at(5500, true), "after them again")
  memory = {}
  expect(not at(6000, true, "other"), "kept while he looks at another")
  spells[racial], auras.me = nil, nil
end
-- A mage's Arcane Missiles are a channel: neither a step nor another press for five seconds.
do
  memory = {}
  local keep = auras.boss
  local w = how("damage") w.me = "maltok"
  spells["Arcane Missiles"], auras.boss = 25345, { { spell = 25181, name = "Arcane Weakness", remaining = 30 } }
  local function at(tick, off, presses)
    pressed, went = nil, nil
    return ruins.run(look(tick, off + 3, { class = 8, presses = presses, objects = { crystal("a", 90, 30) } }), {}, him(3, { target = "other", distance = off }), stop, w)
  end
  at(100, 20)
  expect(pressed and string.find(pressed, "Arcane Missiles"), "a mage answers arcane with his missiles", pressed)
  expect(type(memory.channel) ~= "table", "the classes' own name for a channel is left alone", type(memory.channel))
  expect(at(108, 33) and not went and not pressed, "in the channel he neither walks nor presses", went and "walks" or pressed)
  at(109, 45)
  expect(went, "out of all reach he goes")
  memory = {}
  at(200, 20)
  at(204, 33, { { spell = 25345, stage = "failed", reason = 134, age = 0.9 } })
  expect(went, "refused, there is no channel to wait for")
  memory = {}
  at(300, 20)
  at(302, 20, { { spell = 25345, stage = "failed", reason = 51, age = 0.4 } })
  expect(pressed and string.find(pressed, "Arcane Missiles"), "refused, they are asked for again at once", pressed)
  spells["Arcane Missiles"], auras.boss = nil, keep
end
-- A healer reaches farther, and finishes the heal in hand before going (25 Dec 13:15).
local function walks(role, off, casting)
  memory, went = {}, nil
  local w = how(role) w.me = "malmir"
  ruins.run(look(6, off + 3, { class = 5, casting_spell = casting, objects = { crystal("a", 90, 30) } }), {}, him(3, { target = "other", distance = off }), stop, w)
  return went
end
expect(not walks("healer", 32), "a healer stands at thirty-two yards")
expect(walks("healer", 36), "a healer goes along at thirty-six")
expect(not walks("healer", 36, 25314), "but finishes the heal in hand first")
expect(walks("healer", 45, 25314), "and not when he is out of all reach")
-- On a long leg half the healers go before him, and stand once they are there.
do
  local keep = auras.boss
  auras.boss = { { spell = 25183, name = "Shadow Weakness", remaining = 30 } }
  local function before(van, x, used, far, casting)
    went = nil
    local w = how("healer") w.me, w.van = "malmir", van
    memory.used_seen, memory.used_place = used, used and { x = 3, y = 0, z = 0 } or nil
    ruins.run(look(1000, x, { class = 5, casting_spell = casting, objects = { crystal("a", far, 0) } }), {}, him(3, { target = "other", distance = math.abs(x - 3) }), stop, w)
    return went and went.x
  end
  memory = {}
  expect((before(true, -17, 990, 160) or 0) > 30, "one of the van goes before him", went and went.x)
  memory = {}
  expect(not before(false, -17, 990, 160), "the other half stays and heals", went and went.x)
  memory = {}
  expect(not before(true, -17, 990, 45), "not on a short leg", went and went.x)
  memory = {}
  expect(not before(true, -17, 990, 160, 25314), "a heal in hand is finished", went and went.x)
  memory = {}
  expect(not before(true, 33, 990, 160) and memory.van_there == 990, "thirty yards before him it stands", went and went.x)
  expect(not before(true, 20, 990, 160), "and goes on standing as he comes by", went and went.x)
  -- Coming after him with his tank under half: stopped at twenty-six, else at eighteen.
  for _, well in ipairs({ 0.3, 0.9 }) do
    memory, went = { striding = true }, nil
    local w = how("healer") w.me = "malmir" w.holder = function() return well end
    ruins.run(look(1000, -21, { class = 5, objects = { crystal("a", 160, 0) } }), {}, him(3, { target = "other", distance = 24 }), stop, w)
    expect((went == nil) == (well < 0.5), "a healer after him stops for a tank under half", tostring(well) .. " " .. tostring(went and went.x))
  end
  auras.boss, memory = keep, {}
end
-- A healer is not taken for a caster in a weakness (it was, 25 Dec 11:23, and three tanks died).
local h = how("healer") h.me = "malmir"
spells["Mind Blast"], pressed, auras.boss = true, nil, { { spell = 25183, remaining = 30 } }
ruins.run(look(7, 20, { class = 5, objects = {} }), {}, him(3, { target = "other", distance = 17 }), stop, h)
expect(not pressed, "a healer casts nothing at him in his weakness", pressed)
memory = {}
ruins.run(look(8, 20, { class = 5, objects = {} }), {}, him(3, { target = "other", distance = 17 }), stop, m)
expect(pressed and string.find(pressed, "Mind Blast"), "one who is no healer casts the school he is weak to", pressed)
-- Open ground whose place lies out of sight: known by its anchor, and who is not in sight of it is not gone after.
local here = { map = 469, open = { { x = 0, y = 0, wide = 50, low = 20, hidden = true, anchor = { x = 80, y = 0, z = 25 } } } }
local up = { map = 469, x = 0, y = 0, z = 40 }
expect(ruins.hidden(here, up, { x = 80, y = 0, z = 25 }) == here.open[1], "the place out of sight is known by its anchor")
expect(not ruins.hidden(here, up, { x = 70, y = 0, z = 25 }) and not ruins.hidden(here, up, nil), "another fight's place is not it")
expect(not ruins.hidden(here, { map = 1, x = 0, y = 0, z = 40 }, { x = 80, y = 0, z = 25 }), "nor on another map")
here.open[1].hidden = nil
expect(not ruins.hidden(here, up, { x = 80, y = 0, z = 25 }), "nor a place that is only off the open ground")
local f = { anchor = { x = 80, y = 0, z = 25 } }
wb.sight = function(_, _, _, x) if x == 7 then return nil end return x > 60 end
-- A healer who runs after him gives what needs no standing still (30 Dec 01:51:38 to 01:52:08).
for _, case in ipairs({ { 0.4, true, "Swiftmend his" }, { 0.4, false, "Rejuvenation his" }, { 0.8, true, "Rejuvenation his" } }) do
  memory, mates, spells = {}, {}, { ["Swiftmend"] = 18562, ["Rejuvenation"] = 25299, ["Wild Growth"] = 48438 }
  auras = { his = case[2] and { { name = "Rejuvenation" } } or {}, boss = { { spell = 25178, remaining = 30 } } }
  local h = how("healer")
  h.holder = function() return case[1] end
  local got = {}
  for tick = 1, 3 do
    pressed = nil
    ruins.run(look(tick, 0, { class = 11, moving = true, objects = { { guid = "a", entry = 180619, x = 230, y = 0, z = 0, distance = 230 } } }), {}, him(36, { target = "his", distance = 36 }), { ruins = "crystals", runners = { "paxbel" } }, h)
    got[tick] = pressed
  end
  expect(got[1] == case[3], "on the run, his tank at " .. case[1] .. (case[2] and ", under Rejuvenation" or ""), got[1])
  expect(got[3] ~= got[1], "and the next is another", got[3])
end
auras, spells = {}, {}
local came = ruins.come(up, f, { { guid = "top", x = 0, distance = 40 }, { guid = "down", x = 70, distance = 40 }, { guid = "beside", x = 5, distance = 6 }, { guid = "unknown", x = 7, distance = 40 } })
local names = {}
for i, u in ipairs(came) do names[i] = u.guid end
expect(table.concat(names, " ") == "down beside unknown", "who stands above is left there; who came, who is at us and whom the map cannot tell of are foes", table.concat(names, " "))
-- The pack that walks about before Ayamiss: 83 yards from her, 47 from where we stood to pull (30 Dec).
local found
local function seek(v, depth) if type(v) ~= "table" or depth > 6 then return end if v.boss == 15369 and v.x then found = v end for _, w in pairs(v) do seek(w, depth + 1) end end
seek(include("raid/data"), 0)
local from = found and math.sqrt((found.x + 9645) ^ 2 + (found.y - 1550) ^ 2)
expect(found and found.clear and from > (found.own or 40) and from < found.clear + 85, "Ayamiss: the pack beside her is in reach from where we clear, and not taken for hers", from)
if bad > 0 then error(bad .. " wrong") end
