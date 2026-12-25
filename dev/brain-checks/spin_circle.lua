-- Out of a spinning foe's reach, not away from the tank with it behind us
-- (dungeon/circle.lua; the Horde 32s in the Armory, 2026-12-25 16:21:54).
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local M = assert(loadfile(BRAINS .. "/dungeon/circle.lua"))()
local function obs_at(x, y, tank)
  return { x = x, y = y, z = 0, units = { { x = tank, y = 0, z = 0, dead = false } }, party = { { name = "Ragdan", unit = 1 } } }
end
local function gap(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end
local p = M.place(obs_at(2, 0, -2), { x = 0, y = 0 }, 14, "ragdan")
expect(math.abs(p.x - 14) < 0.1, "beside the tank: straight out past the reach", p.x)
p = M.place(obs_at(-5, 0, 0), { x = 0, y = 0 }, 11, "ragdan")
expect(math.abs(p.x + 11) < 0.1 and math.abs(p.y) < 0.1, "a short step stays the shortest", p.x .. " " .. p.y)
p = M.place(obs_at(3, 0, 0), { x = 0, y = 0 }, 11, "nobody")
expect(math.abs(p.x - 11) < 0.1, "no tank to be seen: straight away", p.x)
expect(pcall(M.place, { x = 1, y = 0, z = 0, units = {} }, { x = 0, y = 0 }, 11, nil), "nor a party: no error")
-- The film again: it follows him, four yards behind, both at seven yards a second.
local me, foe, most, closest = { x = -8, y = 0 }, { x = -2, y = 0 }, 0, 99
for _ = 1, 240 do
  if gap(me, foe) < 9 then
    local to = M.place(obs_at(me.x, me.y, 0), foe, 11, "ragdan")
    local d = math.max(gap(me, to), 0.01)
    local s = math.min(1.75, d)
    me = { x = me.x + (to.x - me.x) / d * s, y = me.y + (to.y - me.y) / d * s }
  end
  local d = gap(me, foe)
  if d > 4 then foe = { x = foe.x + (me.x - foe.x) / d * 1.7, y = foe.y + (me.y - foe.y) / d * 1.7 } end
  most, closest = math.max(most, gap(me, { x = 0, y = 0 })), math.min(closest, gap(me, foe))
end
expect(most < 25, "a minute with it after us: never 25 yards from the tank", most)
expect(closest > 3, "nor into its arms", closest)
if bad > 0 then error("failed: " .. bad) end
