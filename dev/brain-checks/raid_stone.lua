-- raid/stone.lua: one healer carries a soulstone; a warlock who cannot is passed over until it can.
local answer, asked, auras, body = { true }, nil, {}, { distance = 10 }
function include(n)
  if n == "class" then return { lay_stone = function(_, g) asked = g return answer[1], answer[2], answer[3] end } end
  if n == "raid/allies" then return { find = function() return body end } end
  error("unexpected include " .. n)
end
memory = {}
local said, told = {}, {}
wb = { auras = function(g) return auras[g] or {} end, log = function(t) said[#said + 1] = t end, self_raise = function() end, raise_self = function() end }
local R = assert(loadfile(BRAINS .. "/raid/stone.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local up = { p1 = "g1", h1 = "g2", w1 = "g3", w2 = "g4" }
local tick = 0
local function lead(on)
  told, said = {}, {}
  for _ = 1, 4 do tick = tick + 1 R.lead({ tick = tick }, { on = on ~= false, healers = { "p1", "h1" }, warlocks = { "w1", "w2" }, alive = function(n) return up[n] end,
    tell = function(n, t) told[n] = t end, log = function(t) said[#said + 1] = t end }) end
end
lead(false) expect(next(told) == nil, "no boss ahead, none is laid")
lead() expect(told.w1 == "rq g1 p1" and not told.w2, "the first warlock, the first priest", told.w1)
R.no("w1", { "rq", "cooldown", "100" }, tick) lead()
expect(told.w2 == "rq g1 p1" and not told.w1, "one on cooldown is passed over", told.w2)
R.no("w2", { "rq", "no_shard" }, tick) lead()
expect(next(told) == nil and said[1] and string.find(said[1], "no warlock"), "none can: said once, nobody waits", said[1])
lead() expect(#said == 0, "and not again")
tick = tick + 400 lead()
expect(told.w1 ~= nil and not told.w2, "its cooldown over, the first is asked again")
up.p1 = nil lead() expect(told.w1 == "rq g2 h1", "the priest dead: another healer", told.w1)
auras.g2 = { { spell = 20765 } } lead()
expect(next(told) == nil and string.find(said[1] or "", "lies on h1"), "who carries one gets no second", said[1])

said = {}
local boss = { guid = "b", name = "Venoxis" }
local s = { healers = { "p1", "h1", "h1" }, alive = function(n) return up[n] end, log = function(t) said[#said + 1] = t end }
auras.g2[1].remaining = 431.6
for _ = 1, 3 do R.pulled({ tick = tick }, boss, s) end
expect(#said == 1 and said[1] == "STONE at the pull of Venoxis: h1 432 s", "at the pull, once: what the stone has left", said[1])
auras.g2, said = nil, {}
R.pulled({ tick = tick }, { guid = "c", entry = 5 }, s)
expect(said[1] == "STONE at the pull of 5: none", "or that there is none", said[1])

memory = {}
local at, no = { tick = 100, guid = "me" }, nil
local function run() at.tick = at.tick + 1 return R.run(at, function(t) no = t end) end
expect(not run(), "no order, nothing done")
R.heard({ "rq", "g1", "p1" }, at.tick) expect(run() and asked == "g1", "at it: nothing else that tick")
body.distance, asked = 60, nil expect(not run() and asked == nil, "far away: no stone is made for it")
body.distance, answer = 10, { false, "no mana" } expect(not run() and no == nil and memory.stone_order, "short of mana it drinks, and the order stands")
answer = { false, "cooldown", 321.4 } expect(not run() and no == "rq cooldown 321" and not memory.stone_order, "on cooldown it says for how long", no)
R.heard({ "rq", "g1", "p1" }, at.tick) at.in_combat = true
expect(not run() and not memory.stone_order, "a fight ends the order")
if bad > 0 then error(bad .. " wrong") end
