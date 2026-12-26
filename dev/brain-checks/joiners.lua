-- dungeon/field.lua: a pull is fought away from others within reach of the
-- fight (dga Gnomeregan 06:03: Dark Iron Agents from 11 yards; dgh BFD 06:47:
-- Twilight Shadowmages from 27-32 yards; both wiped).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ name = "Degdan", log = function() end }, { __index = function() return function() end end })
memory = { inside_map = 90 }
local field = include("field")
local function unit(guid, x, y) return { guid = guid, hostile = true, dead = false, is_player = false, health = 100, max_health = 100, x = x, y = y, z = 0,
                                         power_type = 1, max_power = 0, unit_flags = 0, level = 30, entry = 1 } end
local obs = { map = 90, x = 0, y = 0, z = 0, units = {} }
-- The trail back along -x, a crumb every 5 yards.
memory.trail = {}
for i = 20, 1, -1 do memory.trail[#memory.trail + 1] = { x = -5 * i, y = 0, z = 0 } end
local pack = { unit("p1", 20, 0) }
-- 1. One other 30 yards ahead of us, 10 from the pack: back to ground out of its reach.
local plan, at = field.plan(obs, pack, { unit("o1", 30, 0) })
expect(plan == "far" and at and at.x <= -15 and field.gap(at, { x = 30, y = 0, z = 0 }) >= 35, "another 30 yards from where we stand: fought back out of its reach",
       tostring(plan) .. " " .. tostring(at and at.x))
-- 2. None within reach: as before (two in the pull, no crowd: hold here).
plan, at = field.plan(obs, pack, { unit("o2", 80, 0) })
expect(plan == "hold" and at.x == 0, "none within reach: held here as before", tostring(plan))
-- 3. Others all along the trail too: no clear ground within 50 yards, as before.
local all = { unit("o3", 30, 0) }
for i = 1, 12 do all[#all + 1] = unit("t" .. i, -5 * i, 20) end
plan, at = field.plan(obs, pack, all)
expect(plan ~= "far" or at.x == nil, "no clear ground within fifty yards: not moved for it", tostring(plan) .. " " .. tostring(at and at.x))
-- 3b. Beside a crowd: the first ground 25 yards back is 23 yards from one of
--     them, outside its notice (20): farther back, out of reach of all
--     (the Slave Pens, 2026-12-26 08:27:45).
local crowded = { unit("c1", 28, 5), unit("c2", 28, -5), unit("c3", 30, 0), unit("c4", -15, 21) }
plan, at = field.plan(obs, pack, crowded)
expect(plan == "far" and at and not field.reached(at, crowded, field.REACH), "beside a crowd: ground none of the others reaches", tostring(plan) .. " " .. tostring(at and at.x))
-- 3c. ... and with no such ground: outside their notice, as before.
local along = { unit("c1", 28, 5), unit("c2", 28, -5), unit("c3", 30, 0) }
for i = 1, 8 do along[#along + 1] = unit("a" .. i, -12 * i, 24) end
plan, at = field.plan(obs, pack, along)
expect(plan == "far" and at and at.x == -25, "no such ground: outside their notice, as before", tostring(plan) .. " " .. tostring(at and at.x))
-- 4. One on another level (12 yards below): not in reach.
local low = unit("o4", 30, 0) low.z = -12
plan, at = field.plan(obs, pack, { low })
expect(plan ~= "far" and at.x == 0, "one on another level: not in reach, not moved for it", tostring(plan))
-- 5. Outside our instance: no moving the fight (no trail of ours to trust).
memory.inside_map = 1
plan, at = field.plan(obs, pack, { unit("o5", 30, 0) })
expect(plan ~= "far" and at.x == 0, "outside our instance: not moved for it", tostring(plan))
if bad > 0 then error("failed: " .. bad) end
