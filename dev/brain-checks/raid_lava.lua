-- raid/lava.lua and what asks it: out of the lava to where one last stood dry, away from a boss
-- only over dry ground, and no step into it for a body. The ground: a ledge at -208 for x < 0,
-- lava three yards under it for x >= 0,
-- its bed at -216, and a shallow edge half a yard deep for the first two yards.
memory = {}
local bad, logs, went, swims, did = 0, {}, nil, false, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function bed(x) return x < 0 and -208 or x < 2 and -211.5 or -216 end
wb = setmetatable({ log = function(t) logs[#logs + 1] = t end,
  swimming = function() return swims end,
  walkable = function(x, y, z, r) local g = bed(x) if math.abs(g - z) <= r then return x, y, g end end,
  water = function(x, y, z) if x >= 0 and z < -210 then return 5, -211, -216 end end }, { __index = function() return function() end end })
local lava = assert(loadfile(BRAINS .. "/raid/lava.lua"))()
local function go(_, p) went = p end
local function me(tick, x, z, more)
  local o = { tick = tick, map = 409, x = x, y = 0, z = z or -208, health = 3000, max_health = 4000, dead = false, ghost = false }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
expect(lava.dry(-5, 0, -208) and not lava.dry(5, 0, -208), "the ledge is dry, over its edge it is not")
expect(lava.dry(-5, 0, -211) == true, "and from down in the lava the ledge is still found")
-- Away from one at -10: to the east is the lava, and a dry way is taken instead, all of it dry.
local p = lava.away(me(1, -8), { x = -10, y = 0 }, 27, 0)
expect(p and p.x < 0 and (p.x + 10) ^ 2 + p.y ^ 2 > 20 ^ 2, "away from him over dry ground", p and p.x .. " " .. p.y)
expect(lava.away(me(1, -8), { x = -10, y = 0 }, 27, math.pi).x < -30, "straight away where that is dry")
expect(lava.away(me(1, 40, -212), { x = 40, y = 0 }, 20, 0) == nil, "nowhere dry: says so")
-- In it: to where we last stood, at once and until out.
expect(not lava.out(me(10, -1), true, go) and went == nil, "dry: nothing to do")
swims = true
expect(lava.out(me(11, 3, -212), true, go) and went and went.x == -1, "in the lava: back to where we stood", went and went.x)
went = nil
expect(lava.out(me(12, 2, -212), true, go) and went and went.x == -1 and #logs == 1, "until out, said once", #logs)
went = nil
expect(not lava.out(me(13, 2, -212), false, go) and went == nil, "elsewhere water is water")
expect(not lava.out(me(14, 2, -212, { dead = true }), true, go), "nor when dead")
memory = { orders = { x = -4, y = 0, z = -208, map = 409 } }
expect(lava.out(me(15, 2, -212), true, go) and went and went.x == -4, "never seen dry: to our leader", went and went.x)
-- In the shallows one stands, does not swim, and burns all the same: out, and never taken for dry.
memory, logs, swims, went = {}, {}, false, nil
lava.out(me(60, -1), true, go)
expect(lava.out(me(61, 1, -211.5), true, go) and went and went.x == -1, "standing in the shallows: out of them too", went and went.x)
expect(memory.dry_at.x == -1 and not lava.dry(1, 0, -211.5), "and they are no dry place", memory.dry_at.x)
-- What memory calls dry is looked at first, and where it burns still the nearest dry ground is found.
memory, went, swims = { dry_at = { x = 1, y = 0, z = -211.5, map = 409, tick = 1 } }, nil, true
expect(lava.out(me(70, 3, -212), true, go) and went and went.x < 0, "a remembered place in the lava is not gone to", went and went.x)
memory, went, swims = { in_lava = { at = 70, to = { x = 1, y = 0, z = -211.5 } } }, nil, false
expect(lava.out(me(80, 1, -211.5), true, go) and went and went.x < 0, "there and burning still: to the nearest dry ground", went and went.x)
-- And there too: asked again and again, each time further off, never left standing.

for i = 1, 4 do lava.out(me(80 + 5 * i, 1, -211.5), true, go) end
expect(memory.in_lava.n == 1, "on the way it is not asked anew at once", memory.in_lava.n)
memory.in_lava.to = { x = 1, y = 0, z = -211.5 }
lava.out(me(121, 1, -211.5), true, go)
expect(memory.in_lava.n >= 2 and (went.x - 1) ^ 2 + went.y ^ 2 >= 5.9 ^ 2, "the second place burns too: a third, further off", memory.in_lava.n .. " " .. went.x)
memory, logs = {}, {}
local back = 0
for i = 1, 5 do
  swims = false lava.out(me(100 + 8 * i, -1), true, go)
  swims = true if lava.out(me(104 + 8 * i, 3, -212), true, go) then back = back + 1 end
end
expect(back == 3, "a way that leads through it: turned back three times, then across", back)
-- Only touched in passing: walked on through; burned, standing, too long or in a fight: out as ever.
local function pass(ticks, more, burn)
  memory, swims = {}, false
  lava.out(me(200, -1), true, go)
  for i = 1, ticks do
    local o = me(200 + i, 1, -211.5, { moving = true, health = 3000 - (burn or 0) * (i > 2 and 1 or 0) })
    for k, v in pairs(more or {}) do o[k] = v end
    if lava.out(o, true, go) then return i end
  end
end
expect(pass(10) == nil, "walking through an edge unhurt: on", pass(10))
expect(pass(10, nil, 600) == 3, "hurt by it: out at once", pass(10, nil, 600))
expect(pass(20) == 13, "three seconds and still in it: out", pass(20))
expect(pass(10, { moving = false }) == 1, "standing in it: out", pass(10, { moving = false }))
expect(pass(10, { in_combat = true }) == 1, "in a fight: out", pass(10, { in_combat = true }))
-- The tank's place at the edge, by one who stands in it himself.
local rag = { { x = 90, y = 0, still = true, stand = { x = 1, y = 0 } }, { rooted = true, stand = { x = 1, y = 0 }, rim = { { { x = 1, y = 0 }, { x = 6, y = 0 } } } } }
expect(lava.edge({ x = 2, y = 1 }, rag) and lava.edge({ x = 7, y = 1 }, rag), "a tank at his edge is let be")
expect(not lava.edge({ x = 12, y = 0 }, rag) and not lava.edge({ x = 2, y = 1 }, { rag[1] }), "not further in, nor at any other boss")
-- A healer and a body in it: raised from the ledge within reach, not waded after beyond.
package = nil
local camp = { known = function() return 1 end, press = function(_, s, g) did[#did + 1] = "raise " .. g return true end, consume = function() return false end }
local bodies
function include(n) return n == "dungeon/camp" and camp or { list = function() return bodies end } end
local raise = assert(loadfile(BRAINS .. "/raid/raise.lua"))()
wb.approach = function(g) did[#did + 1] = "walk " .. g return true end
local function heal(d, bars)
  did, memory = {}, {}
  bodies = { { guid = "b", dead = true, distance = d, x = -5 + d, y = 0, z = -211 } }
  raise.bars = bars
  raise.run({ tick = 50, class = 5, map = 409, x = -5, y = 0, z = -208, power = 900, max_power = 1000, presses = {} }, 0)
  return table.concat(did, ",")
end
expect(heal(20, lava.bars) == "raise b", "a body in the lava within reach: from here", heal(20, lava.bars))
expect(heal(40, lava.bars) == "", "one out of reach: not waded after", heal(40, lava.bars))
expect(heal(40, nil) == "walk b", "where there is no lava: walked to", heal(40, nil))
if bad > 0 then error("failed: " .. bad) end
