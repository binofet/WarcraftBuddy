-- Nobody takes blows and does nothing: whatever rule sends one walking, whoever strikes within arm's length is struck back.
local wrong = 0
local function expect(ok, what, got) if not ok then wrong = wrong + 1 end print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) end
local auras, held, inc = {}, {}, {}
memory = {}
local did
wb = { attack = function(g) did[#did + 1] = "swing " .. g return true end, stop_attack = function() did[#did + 1] = "stop" return true end,
       move_to = function() did[#did + 1] = "walk" return true end, log = function() end, channeling = function() return 0 end }
inc["camp"] = { aura = function(_, n) return auras[n] end, known = function(n) return n == "Shield Slam" and n or nil end,
                press = function(obs, n, g) memory.camp_at = { [n] = obs.tick } did[#did + 1] = n .. " " .. g return true end }
inc["class"] = { held = function(g) return held[g] end }
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local rule
local function scene(ticks, more, foe)
  did, memory = {}, {}
  decide = function(obs) rule(obs) end
  include("raid/strike").wrap()
  for tick = 1, ticks do
    local u = { guid = "f1", hostile = true, health = 100, target = "me", distance = 3, bearing = 0.2 }
    for k, v in pairs(foe or {}) do u[k] = v end
    local o = { tick = tick, guid = "me", class = 1, health = 100, in_combat = true, moving = true, units = { u } }
    for k, v in pairs(more or {}) do o[k] = v end
    decide(o)
  end
  return table.concat(did, ",")
end
local function walk() wb.move_to(1, 2, 3) end
rule = walk
local s = scene(2)
expect(s:find("swing f1", 1, true) and s:find("Shield Slam f1", 1, true), "on the way to a post, struck: a swing and a blow within two ticks", s)
expect(not s:find("stop", 1, true) and select(2, s:gsub("walk", "")) == 2, "and the walk goes on", s)
s = scene(2, { moving = false })
expect(s:find("swing f1", 1, true), "waiting in place, struck: the same", s)
s = scene(1, { attacking = true, attack_target = "f1" })
expect(not s:find("swing", 1, true) and s:find("Shield Slam", 1, true), "already swinging: only the blow", s)
s = scene(4, { class = 5 })
expect(s:find("swing f1", 1, true) and not s:find("Shield Slam", 1, true), "a priest swings too", s)
s = scene(4, nil, { bearing = 2.5 })
expect(s:find("swing f1", 1, true) and not s:find("Shield Slam", 1, true), "behind us: no blow that would be refused, and no turn", s)
s = scene(4, nil, { distance = 12 })
expect(s == "walk,walk,walk,walk", "out of reach: nothing", s)
s = scene(4, nil, { distance = 12, reach = 10 })
expect(s:find("swing f1", 1, true), "a dragon's reach is longer", s)
s = scene(4, nil, { target = "another" })
expect(s == "walk,walk,walk,walk", "it strikes another: the rules decide", s)
s = scene(4, { casting_spell = 5 })
expect(s == "walk,walk,walk,walk", "a cast is not broken", s)
held.f1 = true
s = scene(4)
expect(s == "walk,walk,walk,walk", "held by a sheep or a trap: not woken", s)
held.f1, auras["Feign Death"] = nil, {}
s = scene(4)
expect(s == "walk,walk,walk,walk", "feigning death: nothing", s)
auras["Feign Death"] = nil
rule = function(obs) if obs.tick == 1 then wb.stop_attack() else walk() end end
s = scene(12, { attack_target = "f1" })
expect(not s:find("swing", 1, true) and not s:find("Slam", 1, true), "called off this one by a rule: it holds", s)
rule = function(obs) if obs.tick == 1 then wb.stop_attack() elseif obs.tick == 6 then wb.attack("f1") else walk() end end
s = scene(20, { attack_target = "f1" })
expect(s:find("Slam", 1, true), "until a rule strikes it again", s)
rule = function(obs) memory.hands_off = obs.tick walk() end
s = scene(4)
expect(s == "walk,walk,walk,walk", "taming a beast: no blow ends it", s)
-- On a boss within reach, a small one of his claws at us: we stay on the boss.
rule = walk
did, memory, decide = {}, {}, function(obs) rule(obs) end
include("raid/strike").wrap()
local boss, bone = { guid = "b1", hostile = true, health = 9, target = "tank", distance = 4, bearing = 0 }, { guid = "f1", hostile = true, health = 9, target = "me", distance = 2, bearing = 0 }
local function both(from, to, at) did = {} boss.distance = at for tick = from, to do decide({ tick = tick, guid = "me", class = 4, health = 9, in_combat = true, attacking = true, attack_target = "b1", units = { bone, boss } }) end return table.concat(did, ",") end
s = both(1, 4, 4)
expect(not s:find("f1", 1, true), "on the boss, clawed by a small one: we stay on him", s)
s = both(5, 8, 20)
expect(s:find("swing f1", 1, true), "still twenty yards from him: the one who claws is struck", s)
inc["class"].fight = function() return true end
rule = function(obs) include("class").fight(obs, boss) end
local whole = inc["class"].fight
s = both(20, 24, 4)
expect(s == "" and inc["class"].fight == whole, "our class fought this tick: nothing beside it", s)
inc["class"].fight = nil
rule = function() error("broken") end
did, memory, decide = {}, {}, function(obs) rule(obs) end
local swing = wb.attack
inc["raid/strike"].wrap()
expect(not pcall(decide, { tick = 1, guid = "me", units = {} }) and wb.attack == swing, "a rule's error is still seen, and nothing stays changed")
if wrong > 0 then error(wrong .. " wrong") end
