-- Emi Shortfuse's charges in Gnomeregan: out of a tunnel once she has left it.
-- The places are the published ones: her way, and where each blast lands.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local here = include("instances").instances.gnomer
local M = include("blast")
local said, went
local function run(mx, my, ex, ey, o2)
  o2 = o2 or {}
  said, went = {}, nil
  memory = o2.memory or {}
  local units = {}
  if ex then units[1] = { entry = 7998, name = "Blastmaster Emi Shortfuse", health = o2.health or 2000, dead = o2.dead or false, x = ex, y = ey, z = -155 } end
  local obs = { map = o2.map or 90, x = mx, y = my, z = -155, units = units, in_combat = o2.fight or false, dead = o2.me_dead or false, ghost = false }
  local r = M.step(obs, o2.here or here, function(_, p) went = p end, function(_, t) said[#said + 1] = t end)
  return r and went ~= nil
end
expect(run(-548, -108, -517.6, -106.8) and went.x == -517.6 and #said == 1, "she waits outside the first tunnel, we in it: out to her, said", said[1])
expect(run(-548, -108, -517.6, -106.8, { fight = true }), "in a fight: out all the same")
expect(run(-548, -108, -517.6, -106.8, { memory = { charges_said = true } }) and #said == 0, "said once")
expect(run(-500, -92, -521.7, -119.6), "the second tunnel, she at the end of her way: out")
expect(not run(-545, -104, -541.3, -96.7), "she lays the charge there: we stay and fight by her")
expect(not run(-505, -92, -512.4, -86.3), "the same in the second tunnel")
expect(not run(-522, -108, -517.6, -106.8), "beside her: nothing to do")
expect(not run(-548, -108, -514.9, -138.5), "she has not set out: the tunnel is a place like any other")
expect(not run(-548, -108, nil), "she is not in sight: nothing")
expect(not run(-548, -108, -517.6, -106.8, { dead = true, health = 0 }), "she is dead: nothing blows")
expect(not run(-548, -108, -517.6, -106.8, { me_dead = true }), "dead ourselves: nothing")
expect(not run(-548, -108, -517.6, -106.8, { map = 0 }), "another map: nothing")
expect(not run(-548, -108, -517.6, -106.8, { here = include("instances").instances.wcd }), "a row without charges: nothing")
-- Where she stands when each blows (her way's eleventh and last point) we are safe beside her.
for i, p in ipairs({ { -517.6, -106.8 }, { -521.7, -119.6 } }) do
  local b
  for _, s in ipairs(here.stops) do if s.blasts then b = s.blasts[i] end end
  expect(math.sqrt((p[1] - b.x) ^ 2 + (p[2] - b.y) ^ 2) > 30 + 8, "eight yards from her is outside blast " .. i)
end
print("failed: " .. bad)
if bad > 0 then os.exit(1) end
