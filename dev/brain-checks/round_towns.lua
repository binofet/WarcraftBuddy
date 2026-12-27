-- On the road outside the ways go round the other side's places. (Ouldan's five,
-- 2026-12-27: the planner's way to the Mana-Tombs leads through Stonebreaker Hold.)
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local sent, said
local function fresh()
  sent, said, memory = {}, {}, {}
  wb = setmetatable({ name = "Ouldan", log = function(t) said[#said + 1] = t end, avoid = function(r) sent[#sent + 1] = r end }, { __index = function() return function() end end })
end
local function say(_, t) said[#said + 1] = t end
local row = include("instances").instances.tombs
local function ob(t, more)
  local o = { tick = t, map = 530, x = -707, y = 2737, z = 95, race = 1, level = 66, party = { { name = "Oulmir", level = 66 } }, objects = {}, units = {} }
  for k, v in pairs(more or {}) do o[k] = v end
  return o
end
local function ring(list, x, y) for _, r in ipairs(list or {}) do if r[1] == x and r[2] == y then return r end end end
local function keep(o, foes) include("shut").keep(o, row, nil, say, foes) end

fresh() keep(ob(1000))
local hold = ring(sent[1], -2633, 4419)
expect(#sent == 1 and hold and hold[3] == 80 + 24, "an Alliance five on Hellfire: round Stonebreaker Hold, as far as its highest notices", hold and hold[3] or #sent)
expect(#(sent[1] or {}) <= 32, "no more rings than the planner takes", #(sent[1] or {}))
expect(not ring(sent[1], -2965, 4000), "its own side's Allerian Stronghold is no place to go round", "ringed")
expect(#said == 1, "said once", table.concat(said, " | "))
for t = 1001, 1060 do keep(ob(t)) end
expect(#sent == 1 and #said == 1, "standing there: sent and said once", #sent .. " " .. #said)
keep(ob(1100, { x = -2300, y = 4246 }))
expect(ring(sent[#sent], -2633, 4419), "still there from close by", #sent)

fresh() keep(ob(1000, { party = { { name = "Oulmir", level = 60 } } }))
expect((ring(sent[1], -2633, 4419) or {})[3] == 80 + 30, "with one of level 60: wider", (ring(sent[1], -2633, 4419) or {})[3])
fresh() keep(ob(1000, { race = 2 }))
expect(sent[1] and not ring(sent[1], -2633, 4419) and ring(sent[1], -2965, 4000), "a Horde five: round Allerian Stronghold, not round Stonebreaker Hold", #sent)
fresh() memory.enemy_ground = { stage = "walk" } keep(ob(1000))
expect(#sent == 0, "undressed through their land: the straight way, as before", #sent)
fresh() keep(ob(1000)) keep(ob(1004, { map = 557 }))
expect(#sent == 2 and #sent[2] == 0, "inside: the rings of the road are taken off at once", #sent)
keep(ob(1006))
expect(#sent == 3 and ring(sent[3], -2633, 4419), "out again: back at once", #sent)
fresh() memory.round_at, memory.round_map = "x", {} keep(ob(1000))
expect(#sent == 1, "memory of another shape: looked up afresh", #sent)
if bad > 0 then error("failed: " .. bad) end
