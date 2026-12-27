-- Held dead by the server while the client says alive (world/unreleased.lua). That the server heeds the release, Urksyn showed on
-- 26 Dec; that it ignores one from the living stands in its published code. This proves only when we ask.
local bad, asked, said = 0, 0, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = { release = function() asked = asked + 1 end, log = function() said = said + 1 end }
local u = assert(loadfile(BRAINS .. "/world/unreleased.lua"))()
local tick = 0
local function run(n, o)
  asked, said = 0, 0
  for _ = 1, n do
    tick = tick + 1
    local ob = { tick = tick, map = 0, x = 0, y = 0, z = 0, health = 1, max_health = 1436 }
    for k, v in pairs(o or {}) do ob[k] = v end
    u.step(ob)
  end
  return asked
end
expect(run(1) == 1, "health 1, alive by the client: asked at once", asked)
expect(run(120) == 10 and said == 0, "again every three seconds while it lasts, said once", asked .. " " .. said)
expect(run(50, { ghost = true }) == 0 and memory.unreleased, "a ghost: no more, and still known as the same death")
expect(run(5, { health = 700 }) == 0 and not memory.unreleased, "alive again: forgotten")
expect(run(50, { dead = true }) == 0, "dead as the client sees it: life.lua's to do")
expect(run(50, { in_combat = true }) == 0, "one point left in a fight: not")
expect(run(50, { health = 2 }) == 0, "two points: not")
if bad > 0 then error(bad .. " wrong") end
