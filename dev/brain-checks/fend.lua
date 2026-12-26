-- Struck by players of the other side, a dungeon party fights back
-- (dga on the road to the Monastery, 2026-12-25 23:35:36).
local inc, bad = {}, 0
local fought, stopped, said = nil, 0, ""
function include(n)
  if inc[n] == nil then
    inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))()
    if n == "combat" then inc[n].fight = function(_, u) fought = u.guid end end
  end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
wb = setmetatable({ name = "Degdan", log = function(t) said = said .. t .. "\n" end, kept = function() return nil end, spellbook = function() return {} end,
  spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end, spawns = function() return {} end,
  items = function() return {} end, stop_attack = function() stopped = stopped + 1 end }, { __index = function() return none end })
memory = {}
assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
local ME, HIM = "0000000000000300", "0000000000000301"
local tick = 1000
local function foe(t)
  local u = { guid = "0000000000000500", target = ME, is_player = true, hostile = true, dead = false, health = 900, max_health = 900, level = 34, class = 1,
    unit_flags = 0x80008, npc_flags = 0, distance = 12, x = 12, y = 0, z = 0, bearing = 0, targeting_me = true, moving = false, auras = {} }
  for k, v in pairs(t or {}) do u[k] = v end
  return u
end
local function friend(flags)
  return foe({ guid = HIM, target = "0", hostile = false, targeting_me = false, unit_flags = flags, in_party = true, distance = 8, x = 8 })
end
local function run(units, t)
  fought = nil
  tick = tick + 1
  local o = { tick = tick, time = tick / 4, guid = ME, map = 0, x = 0, y = 0, z = 0, level = 35, class = 1, race = 1, health = 900, max_health = 949, power = 0, max_power = 100,
    money = 100, free_slots = 10, in_combat = true, moving = false, dead = false, ghost = false, is_leader = true, bar = {}, cooldowns = {}, objects = {}, loot = {}, quests = {},
    errands = {}, auras = {}, items = {}, units = units, party = { { guid = HIM, name = "Degmir", health = 700, max_health = 737, dead = false, map = 0, x = 8, y = 0, z = 0 } } }
  for k, v in pairs(t or {}) do o[k] = v end
  local ok, why = pcall(decide, o)
  return fought, ok and "" or why
end
-- Struck: one of ours had more health a look ago, and no creature is on them.
local function anew() memory.fend = nil end
local function wounded() memory.fend = { on = {}, left = {}, hp = { [ME] = 901, [HIM] = 701 } } end
local A, B = "0000000000000500", "0000000000000501"

wounded() local got, why = run({ foe() })
expect(got == A, "struck by a player: struck back", tostring(got) .. " " .. why)
expect(string.find(said, "struck by players, 1 of them", 1, true), "and said", said)
got = run({ foe({ target = "0", targeting_me = false }) })
expect(got == A, "its target dropped a moment: still a foe", got)
tick = tick + 100
got = run({ foe({ target = "0", targeting_me = false }) })
expect(got == nil, "twenty seconds on, at none of ours: let go", got)
wounded() got = run({ foe({ target = HIM, targeting_me = false }), friend(0x80008) }, { in_combat = false })
expect(got == A, "one of ours struck: we help", got)
wounded() got = run({ foe({ target = HIM, targeting_me = false }), friend(0x8) }, { in_combat = false })
expect(got == nil, "it only looks at one of ours, who is in no fight: left be", got)
wounded() got = run({ foe({ unit_flags = 0x8 }) })
expect(got == nil, "in no fight itself: left be", got)
wounded() got = run({ foe({ hostile = false }) })
expect(got == nil, "not hostile: never", got)
wounded() got = run({ foe({ distance = 60, x = 60 }) })
expect(got == nil, "sixty yards off: not gone after", got)
wounded() got = run({ foe({ health = 800 }), foe({ guid = B, health = 300, distance = 20, x = 20 }) })
expect(got == B, "two: the weaker", got)
got = run({ foe({ health = 100 }), foe({ guid = B, health = 300, distance = 20, x = 20 }) })
expect(got == B, "and kept to while it lives", got)
got = run({ foe({ health = 100 }), foe({ guid = B, health = 0, dead = true }) })
expect(got == A, "then the other", got)
wounded() memory.resting_order = true
got = run({ foe() })
expect(got == A, "told to stand by: struck back all the same", got)
memory.resting_order = nil
wounded()
for _ = 1, 70 do got = run({ foe() }) end
expect(got == A, "seventeen seconds since its last blow: still at it", got)
for _ = 1, 20 do got = run({ foe() }) end
expect(got == nil, "over twenty: let go, no standing there for ever", got)
anew() got = nil
for _ = 1, 20 do got = got or run({ foe() }) end
expect(got == nil, "selected, in combat, no creature about, nobody wounded: left be (10:01:30)", got)
local function digger() return foe({ guid = "f130000338093127", entry = 1732, is_player = false, name = "Defias Digger", health = 300, level = 15, distance = 6, x = 6 }) end
anew() run({ foe(), digger() }) got = run({ foe() }, { health = 850 })
expect(got == nil, "the last blow of a Defias that died just then: not the player's", got)
wounded()
for i = 1, 200 do got = run({ foe({ health = 900 - i }) }) end
expect(got == A, "fifty seconds, and it is being hurt: on with it", got)
anew() got = run({ foe() }, { dead = true, health = 0 })
expect(got == nil, "dead: nothing", got)
-- Husdan's five and five of the Alliance, both at the Defias (2026-12-26 09:37:02): selected and in combat is not struck.
local function defias(at) return foe({ guid = "f130000338093127", entry = 1732, is_player = false, name = "Defias Digger", target = at, targeting_me = at == ME, health = 300, level = 15, distance = 6, x = 6 }) end
local function party(health) return { { guid = HIM, name = "Degmir", health = health, max_health = 737, dead = false, map = 0, x = 8, y = 0, z = 0 } } end
anew()
run({ foe(), defias("0000000000000502") }) got = run({ foe(), defias("0000000000000502") })
expect(got ~= A, "it has us selected while its own fight Defias, nobody wounded: left be", got)
anew()
run({ foe(), defias(ME) }, { health = 900 }) got = run({ foe(), defias(ME) }, { health = 850 })
expect(got ~= A, "a Defias on us, and we are wounded: the Defias's work", got)
anew()
run({ foe(), defias("0000000000000502") }, { health = 900 }) got = run({ foe(), defias("0000000000000502") }, { health = 850 })
expect(got == A, "wounded with no creature on us: struck, and struck back", got)
anew()
run({ foe({ target = HIM, targeting_me = false }), friend(0x80008), defias(ME) }, { party = party(700) })
got = run({ foe({ target = HIM, targeting_me = false }), friend(0x80008), defias(ME) }, { party = party(640) })
expect(got == A, "one of ours wounded so while a Defias is on us: we help", got)
-- The server refuses our press as "bad target" (reason 12): no player's fight yet.
wounded() run({ foe() }) run({ foe() })
got = run({ foe() }, { presses = { { id = 1, spell = 355, stage = "failed", reason = 12, age = 0.2 } } })
expect(got == nil, "refused as no target: left alone", got)
got = run({ foe() })
expect(got == nil, "and not taken up again at once", got)
got = run({ foe() }, { health = 700 })
expect(got == A, "till it wounds us", got)
wounded() run({ foe() }) for _ = 1, 8 do run({ foe() }) end
got = run({ foe() }, { presses = { { id = 1, spell = 355, stage = "failed", reason = 12, age = 30 } } })
expect(got == A, "a refusal from before it: nothing to do with it", got)
memory.fend = { on = { [A] = tick / 4 }, left = {} } got = run({ foe() })
expect(got == A, "memory.fend from before this rule: no error", got)
-- Risen into a fight with players and fallen again: a death of its own (09:40:59: "no nearer in three minutes", from the first one's clock).
wounded() memory.died = { tick = tick - 700, map = 0, best = 20, best_at = tick - 700 }
for _ = 1, 20 do run({ foe() }) end
expect(memory.died == nil, "five seconds on our feet, fighting a player: the old death is over", type(memory.died))
-- Area spells: none beside a player of the other side who has done nothing; all of them once struck.
wb.spell_count = function() return 1 end
wb.spellbook = function() return { { id = 1449, name = "Arcane Explosion", level = 14 }, { id = 116, name = "Frostbolt", level = 4 } } end
anew() memory.shy = "x" run({ foe({ target = "0", targeting_me = false }) })
expect(type(memory.shy) == "table" and memory.shy[1449] and not memory.shy[116], "a bystander of the other side: no Arcane Explosion, Frostbolt as ever", type(memory.shy))
memory.shy = {} wounded() run({ foe() })
expect(not memory.shy[1449], "struck by one: every spell", "barred")
memory.shy = {} anew() run({ digger() })
expect(not memory.shy[1449], "creatures only: every spell", "barred")
-- The client says who struck whom (wb.blows): asked first, and no wound weighed.
local C = "f140000338000001"
local blows
local function told(...) local l = { ... } blows = l wb.blows = function() return l end end
local function blow(by, to, kind, landed) return { by = by, to = to, kind = kind or "melee", amount = landed == false and 0 or 40, landed = landed ~= false, age = 0.1 } end
local function wolf(target, flags) return foe({ guid = C, entry = 1, is_player = false, class = 0, target = target, targeting_me = target == ME, unit_flags = 0x80000 + (flags or 0), distance = 5, x = 5 }) end
told() wounded() got = run({ foe() })
expect(got == nil, "wounded, and the server names no blow of theirs: left be", got)
anew() told(blow(A, ME)) got = run({ foe() })
expect(got == A, "its blow, no wound seen yet: struck back", got)
anew() told(blow(A, ME, "melee", false)) got = run({ foe() })
expect(got == A, "a miss: struck at all the same", got)
anew() told(blow(A, HIM, "spell")) got = run({ foe({ target = HIM, targeting_me = false }), friend(0x8) }, { in_combat = false })
expect(got == A, "one of ours struck: we help", got)
anew() told(blow(A, ME, "heal")) got = run({ foe() })
expect(got == nil, "a heal is no blow", got)
anew() told(blow(ME, A)) got = run({ foe() })
expect(got == nil, "our blow, not theirs: no attack of theirs", got)
anew() told(blow(A, ME, "spell")) got = run({ foe({ target = C, targeting_me = false }), wolf("0000000000000502") })
expect(got ~= A, "its spell at the creatures around touches us: no attack", got)
anew() told(blow(A, ME, "spell")) got = run({ foe({ target = "0", targeting_me = false }) })
expect(got == A, "the same with no creature about: meant for us", got)
anew() told(blow(C, ME)) got = run({ foe({ class = 3 }), wolf(ME, 0x8) })
expect(got == A, "a hunter's beast bites, its master has us selected: the hunter", got)
anew() told(blow(C, ME)) got = run({ foe({ class = 1 }), wolf(ME, 0x8) })
expect(got ~= A, "a warrior beside it: not the warrior's beast", got)
wb.blows = function() return nil end
wounded() got = run({ foe() })
expect(got == A, "a client that cannot say: by the wound, as before", got)
wb.blows = nil
if bad > 0 then error("failed: " .. bad) end
