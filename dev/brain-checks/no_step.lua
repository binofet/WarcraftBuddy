-- An approach to a foe refused by the client: said why, and walked where a
-- whole way leads (dungeon/no_step.lua; Ghaz'an, 2026-12-26 19:59:34).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local M = assert(loadfile(BRAINS .. "/dungeon/no_step.lua"))()
local said, went, way
wb = { log = function(t) said[#said + 1] = t end, path = function() return way end }
local function foe(o) local u = { guid = "g", name = "Ghaz'an", hostile = true, x = 40, y = 0, z = 1, distance = 40 } for k, v in pairs(o or {}) do u[k] = v end return u end
local WHY = "cannot get closer: the closest reachable point is 40.2 yd from it\n"
local function run(u, yards, why, mem)
  said, went, memory = {}, nil, mem or { last_tick = 100, now = 25 }
  return M.walk(u, yards, why, function(x, y, z) went = { x, y, z } return true end)
end
way = { partial = false, length = 40, points = { { 0, 0, 0 }, { 40, 0, 1 } } }
expect(run(foe(), 22, WHY) == true and went and math.abs(went[1] - 18) < 0.3, "forty yards off, refused, a whole way: walked to 22 yards of it", went and went[1])
expect(#said == 1 and string.find(said[1], "40 yards off: cannot get closer", 1, true) and string.find(said[1], "walked", 1, true), "said once, with the client's reason", said[1])
way.points = { { 0, 0, 0 }, { 0, 30, 0 }, { 40, 30, 0 }, { 40, 0, 1 } }
expect(run(foe(), 22, WHY) == true and went[1] > 39 and math.abs(went[2] - 22) < 0.3, "round a corner: along the way, not across", went and went[1] .. " " .. went[2])
way.partial = true
expect(run(foe(), 22, WHY) == false and not went and string.find(said[1], "no whole way", 1, true), "only part of a way: not walked, said", said[1])
way.partial = false
expect(run(foe(), 22, "planning: worked out") == false and #said == 0, "still being worked out: left alone")
expect(run(foe({ distance = 20 }), 22, "already within range") == false and #said == 0, "near enough: nothing")
expect(run(foe({ dead = true }), 3, WHY) == false and run(foe({ hostile = false }), 3, WHY) == false and run(nil, 3, WHY) == false, "a body, a friend, nobody in view: as before")
run(foe(), 22, WHY) local kept = memory
kept.last_tick = 120 run(foe(), 22, WHY, kept)
expect(#said == 0 and went, "again within ten seconds: walked, not said", #said)
expect(pcall(run, foe(), nil, nil, { no_step = "x" }) and pcall(run, foe({ z = false }), 22, WHY), "other shapes: no error")
if bad > 0 then error("failed: " .. bad) end
