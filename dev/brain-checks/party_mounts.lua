-- A party's riding (dungeon/saddle.lua with world/mount.lua): who buys, where and in what order; riding beside the leader;
-- and nobody walks out of the cast that calls his mount.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"), n)() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local RIDE = { [33388] = 75, [33391] = 150 }
local said, learned, bought, used, cast, orders, book, skill, me, t, list, mounted, stopped
local function wolf(speed) return { name = "Wolf", auras = { 78, 32 }, points = { 0, speed }, cast_time = 1.5 } end
local FACTS = { [6654] = wolf(60), [23250] = wolf(100), [1] = { name = "Strike", auras = {}, points = {}, cast_time = 0 } }
local function setup(o)
  inc, memory = {}, {}
  said, learned, bought, used, cast, orders, skill, t, list, mounted, stopped = {}, {}, {}, {}, {}, {}, o.skill or 0, 1000, nil, false, 0
  book = {} for _, id in ipairs(o.book or {}) do book[#book + 1] = { id = id, name = FACTS[id].name } end
  me = { race = o.race or 2, class = o.class or 1, level = o.level or 51, money = o.money or 2000000, map = o.map or 1, x = o.x or 2151, y = o.y or -4654, z = 50, items = {}, far = o.far }
  wb = setmetatable({ log = function(l) said[#said + 1] = l end, name = "Ragdan",
    skills = function() return skill > 0 and { { id = 762, value = skill } } or {} end,
    spellbook = function() return book end, spell_count = function() return 50 + #book end, spell = function(id) return FACTS[id] end,
    mounted = function() return mounted end, dismount = function() mounted = false return true end, stop = function() stopped = stopped + 1 end,
    path = function(x, y, z) return { points = { { x, y, z } }, partial = o.partial or false } end,
    trainer = function(g) list = { npc = g, spells = { { spell = 33388, cost = 40000, state = skill >= 75 and "known" or "available" }, { spell = 33391, cost = 500000, state = skill >= 75 and "available" or "unavailable" } } } end,
    trainer_spells = function() return list end,
    vendor = function(g) list = { npc = g, items = { { entry = 1132, price = 10000 }, { entry = 18796, price = 100000 } } } end,
    vendor_items = function() return list end,
    learn = function(s) learned[#learned + 1] = s skill = RIDE[s] me.money = me.money - (s == 33388 and 40000 or 500000) end,
    buy = function(e) bought[#bought + 1] = e me.items[#me.items + 1] = { entry = e, guid = "i" .. e } me.money = me.money - (e == 1132 and 10000 or 100000) end,
    use_item = function(g) used[#used + 1] = g me.items = {} local id = g == "i1132" and 6654 or 23250 book[#book + 1] = { id = id, name = "Wolf" } end,
    cast = function(id) cast[#cast + 1] = id end, auras = function(g) return g == "L" and me.led and { { spell = 6654 } } or {} end,
  }, { __index = function() return none end })
  return include("saddle")
end
local function obs(more)
  local o = { tick = t, time = t / 4, guid = "0000000000000300", map = me.map, x = me.x, y = me.y, z = me.z, race = me.race, class = me.class, level = me.level, money = me.money, items = me.items,
    free_slots = 5, units = me.far and {} or { { entry = 4752, guid = "T", distance = 2, x = me.x, y = me.y, z = 50 }, { entry = 3362, guid = "S", distance = 2, x = me.x, y = me.y, z = 50 } },
    objects = {}, party = {}, presses = {}, moving = false, in_combat = false, dead = false, ghost = false, health = 100, max_health = 100 }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local function run(n, f) for _ = 1, n do f(obs()) t = t + 1 end end

-- ---- Buying.
local A = setup({})
expect(A.word(obs()) == 102, "51, 200 gold, no riding: says that it buys", A.word(obs()))
run(900, function(o) A.buy(o, none) end)
expect(table.concat(learned, " ") == "33388 33391" and table.concat(bought, " ") == "1132 18796" and #used == 2, "both lessons and both mounts, each learned", table.concat(learned, " ") .. " | " .. table.concat(bought, " ") .. " | " .. #used)
expect(A.word(obs()) == 0, "and then nothing more to say", A.word(obs()))
A = setup({ level = 34, money = 1000000 })
run(900, function(o) A.buy(o, none) end)
expect(table.concat(learned, " ") == "33388" and table.concat(bought, " ") == "1132", "34: the first step alone", table.concat(learned, " "))
A = setup({ money = 30000 })
expect(A.word(obs()) == 100, "three gold: says nothing", A.word(obs()))
A = setup({ skill = 75, book = { 6654 }, money = 400000 })
expect(A.word(obs()) == 0, "40 gold and the slow one owned: the second step is not open yet", A.word(obs()))
A = setup({ far = true })
run(900, function(o) A.buy(o, none) end)
expect(#learned == 0 and A.word(obs()) == 100, "the trainer is not there: given up, and nobody waits", A.word(obs()))

-- ---- The leader's errand: a troll buys at Sen'jin, an orc in Orgrimmar.
local function errand(S, heard, n)
  local goes = {}
  local r
  for _ = 1, n do
    for _, h in pairs(heard) do h.time = t / 4 end
    r = S.errand(obs(), { me = "ragdan", heard = heard, run = 1, go = function(_, p) goes[#goes + 1] = math.floor(p.x) end, say = function(_, l) said[#said + 1] = l end, way_top = function() return me.top or 20 end, upkeep = none })
    t = t + 1
  end
  return r, goes
end
A = setup({ x = 0, y = -4600, skill = 150, book = { 6654, 23250 } })
local r, goes = errand(A, { ragmir = { saddle = 8 }, ragsyn = { saddle = 0 } }, 3)
expect(r == true and goes[1] == -853, "one of us buys: the five go there together", tostring(goes[1]))
r = errand(A, { ragmir = { saddle = 0 } }, 2)
expect(r == false, "it has bought: on", r)
A = setup({ x = 0, y = -4600, skill = 150, book = { 6654, 23250 } })
r, goes = errand(A, { ragmir = { saddle = 1 } }, 3)
expect(r == false and #goes == 0, "the place lies over the sea: not now", r)
A = setup({ x = 0, y = -4600, skill = 150, book = { 6654, 23250 } })
me.top = 60
r, goes = errand(A, { ragmir = { saddle = 8 } }, 5)
expect(r == false and #goes == 0, "ground far above us on the way: not walked", r)
A = setup({ x = 0, y = -4600, skill = 150, book = { 6654, 23250 }, partial = true })
r, goes = errand(A, { ragmir = { saddle = 8 } }, 5)
expect(r == false and #goes == 0, "no whole way: not walked", r)

A = setup({ x = -853, y = -4885, race = 2, skill = 150, book = { 6654, 23250 } })
r = errand(A, { ragmir = { saddle = 8 } }, 700)
local held = r
r = errand(A, { ragmir = { saddle = 8 } }, 40)
expect(held == true and r == false, "one who never comes to the counter: waited for three minutes, then on", tostring(held) .. " " .. tostring(r))
r, goes = errand(A, { ragmir = { saddle = 8 } }, 40)
expect(r == false and #goes == 0, "and not gone back to before the next run", #goes)
A = setup({ x = -853, y = -4885, race = 2, skill = 150, book = { 6654, 23250 } })
errand(A, { ragmir = { saddle = 8 }, ragtok = { saddle = 8 } }, 600)
r = errand(A, { ragmir = { saddle = 0 }, ragtok = { saddle = 8 } }, 600)
expect(r == true, "one of two is done: the other has its three minutes", r)

-- ---- Riding beside the leader.
A = setup({ skill = 150, book = { 6654, 23250 } })
me.led = true
local L = { guid = "L", distance = 10 }
expect(A.ride(obs(), L) == true and cast[1] == 23250, "he is up: we call our fastest", cast[1])
t = t + 2
local press = { { spell = 23250, stage = "sent" } }
expect(A.hold(obs({ presses = press })) == true, "and stand still for it")
t = t + 20
expect(A.hold(obs({ presses = press })) == false, "no longer than the cast")
t = t - 20
expect(A.hold(obs({ presses = { { spell = 23250, stage = "failed" } } })) == false, "nor after a refusal")
mounted, me.led = true, false
expect(A.ride(obs(), L) == true and mounted == false, "he is down beside us: we get down", mounted)
A = setup({})
me.led = true
expect(A.ride(obs(), L) == false and #cast == 0, "no mount: on foot after him", #cast)
-- One of us without a mount: the leader goes on foot (Ragdan's five, 1 January 2027, 13:16 to 13:23).
A = setup({ skill = 150, book = { 6654, 23250 } })
local function of(saddle, more) local h = { time = t / 4, map = 1, saddle = saddle } for k, v in pairs(more or {}) do h[k] = v end return { ragmir = h, ragsyn = { time = t / 4, map = 1, saddle = 0 } } end
mounted = true
expect(A.walks and A.walks(obs(), of(100)) == true and not mounted and memory.unsaddled == t, "the healer on foot: he gets down, and calls no mount", mounted)
mounted, memory.unsaddled = true, nil
expect(A.walks and not A.walks(obs(), of(0)) and mounted and not memory.unsaddled, "all with mounts: he rides", mounted)
expect(A.walks and not A.walks(obs(), of(100, { map = 0 })) and not A.walks(obs(), of(100, { dead = true })) and not A.walks(obs(), of(100, { time = 1 })) and mounted, "on another land, dead, or not heard of lately: he rides", mounted)
memory.saddle, memory.mount = "old", nil
expect(pcall(errand, A, {}, 2), "what is remembered of another shape: no error")
if bad > 0 then error("failed: " .. bad) end
