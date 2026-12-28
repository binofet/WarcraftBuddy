-- A shut door is a wall (Degdan's five, Shadowfang Keep, 2026-12-27 09:10:13:
-- after a worg through the shut Courtyard Door; at 09:33:08 it was opened with
-- the lever behind it. Three fives in the Deadmines the same morning: two
-- Heavy Doors that any hand opens, shut the whole run and walked through).
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
local said, used, raw, stopped, points
local LOCK = { [18895] = { id = 85, ways = {} }, [17153] = { id = 86, ways = { { lock_type = 10 } } }, [104591] = { id = 299, ways = { { item = 7146 }, { lock_type = 1, skill = 175 } } } }
local function has(t) for _, s in ipairs(said) do if string.find(s, t, 1, true) then return s end end end
local function fresh(key)
  said, used, raw, stopped = {}, {}, {}, 0
  for k in pairs(inc) do inc[k] = nil end
  wb = setmetatable({ name = "Degdan", log = function(s) said[#said + 1] = s end, use_object = function(g) used[#used + 1] = g return true end,
    move_to = function(x, y) raw[#raw + 1] = { "to", x, y } return true end, approach = function(g) raw[#raw + 1] = { "at", g } return true end,
    stop = function() stopped = stopped + 1 return true end, lock = function(e) return LOCK[e] end,
    path = function() if not points then return nil, "planning" end return { length = 20, partial = false, points = points } end,
    spellbook = function() return {} end, spell_count = function() return 0 end, services = function() return {} end, sellers = function() return {} end,
    spawns = function() return {} end, skills = function() return {} end }, { __index = function() return none end })
  memory = { instance = key }
  assert(loadfile(BRAINS .. "/dungeon/party.lua"))()
end
local doors = {}
local function look(key, tick, t)
  local o = { tick = tick, time = tick / 4, map = include("instances").instances[key].map, items = {}, units = {}, objects = doors, moving = false, run_speed = 7 }
  for k, v in pairs(t) do o[k] = v end
  for _, d in ipairs(doors) do d.distance = math.sqrt((d.x - o.x) ^ 2 + (d.y - o.y) ^ 2) end
  memory.now, memory.last_tick, memory.seen_objects, memory.seen_units = o.time, tick, doors, o.units
  include("shut_doors").look(o, include("instances").instances[key], not t.follows)
  return o
end

-- 1. The Courtyard Door: no hand opens it.
fresh("sfk")
local yard = { guid = "F1100049CF000001", entry = 18895, name = "Courtyard Door", type = 0, ready = true, flags = 34, x = -242.6, y = 2159.1, z = 90.6 }
doors = { yard }
local worg = { guid = "F130000F0B000001", entry = 3862, name = "Slavering Worg", hostile = true, x = -236, y = 2175, z = 90.6, distance = 25 }
local here = { x = -243, y = 2150, z = 90.6, units = { worg } }
points = { { -243, 2150, 90.6 }, { -240.3, 2157.1, 90.6 }, { -238.4, 2163.7, 90.6 }, { -236, 2175, 90.6 } }
look("sfk", 100, here)
local ok, why = wb.approach(worg.guid, 3)
expect(ok == false and string.find(why or "", "no path", 1, true) and #raw == 0, "a creature beyond the shut Courtyard Door: no way to it", tostring(ok) .. " " .. #raw)
look("sfk", 101, here)
ok = wb.move_to(-236, 2175, 90.6)
expect(ok and #raw == 1 and raw[1][1] == "at" and raw[1][2] == yard.guid and #used == 0, "a walk beyond it: up to the door, and no farther", tostring(ok) .. " " .. #raw)
look("sfk", 102, { x = -241, y = 2155, z = 90.6 })
ok, why = wb.move_to(-236, 2175, 90.6)
expect(ok == false and #raw == 1 and #used == 0, "at the door: no way on, and not a click on what only an event opens", tostring(ok))
local lever = { guid = "F110018DB4000001", entry = 101812, name = "Lever", type = 1, ready = true, x = -236.3, y = 2164, z = 91.2, distance = 10 }
memory.aside = { [lever.guid] = { far = 20 } }
doors = { yard, lever }
look("sfk", 103, here)
expect(wb.approach(lever.guid, 3) ~= false and raw[#raw][2] == yard.guid and memory.aside[lever.guid], "its lever on the far side: not walked to through the door")
-- The way that does not cross it, and the same way once it stands open.
points = { { -243, 2150, 90.6 }, { -250, 2140, 85 } }
look("sfk", 104, here)
ok = wb.move_to(-250, 2140, 85)
expect(ok and raw[#raw][1] == "to", "a way that does not cross it: walked")
points = { { -243, 2150, 90.6 }, { -236, 2175, 90.6 } }
yard.ready = false
look("sfk", 105, here)
ok = wb.approach(worg.guid, 3)
expect(ok and raw[#raw][2] == worg.guid, "open: through it")
-- Another floor's door is not in our way.
yard.ready = true
points = { { -243, 2150, 110 }, { -236, 2175, 110 } }
look("sfk", 106, { x = -243, y = 2150, z = 110 })
ok = wb.move_to(-236, 2175, 110)
expect(ok and raw[#raw][1] == "to", "a way that passes above it: walked")

-- 2. About to run into it: stopped. Round the corner before it: not.
points = { { -240, 2155.5, 90.6 }, { -238.4, 2163.7, 90.6 } }
memory.walk_to = { x = -238.4, y = 2163.7, z = 90.6 }
stopped = 0
look("sfk", 110, { x = -240, y = 2156.5, z = 90.6, moving = true, facing = 1.4 })
expect(stopped == 1 and has("stopped before Courtyard Door"), "a yard and a half before the shut leaf, running at it: stopped", stopped)
points = { { -240, 2156.5, 90.6 }, { -230, 2156, 90.6 } }
stopped = 0
look("sfk", 111, { x = -240, y = 2156.5, z = 90.6, moving = true, facing = 1.4 })
expect(stopped == 0, "facing it on a way that turns off before it: on", stopped)
-- The way we know is another walk's (Nordan's five, Stratholme, 2026-12-27
-- 11:48:01: all five through the shut Hoard Door at a run).
points = { { -240, 2156.5, 90.6 }, { -242, 2140, 90.6 } }
stopped = 0
look("sfk", 111, { x = -240, y = 2156.5, z = 90.6, moving = true, facing = 1.4 })
expect(stopped == 1, "running at it, the way we know leads the other way: stopped", stopped)
points = { { -240, 2156.5, 90.6 }, { -239.8, 2157.5, 90.6 } }
stopped = 0
look("sfk", 111, { x = -240, y = 2156.5, z = 90.6, moving = true, facing = 1.4 })
expect(stopped == 1, "the way we know ends a yard on: stopped", stopped)
-- One of ours whom the nearest 24 leave out: the frames say where.
points = { { -243, 2150, 90.6 }, { -240.3, 2157.1, 90.6 }, { -238.4, 2163.7, 90.6 }, { -236, 2175, 90.6 } }
raw, memory.seen_party = {}, { { guid = "0000000000000999", x = -236, y = 2175, z = 90.6 } }
look("sfk", 111, { x = -243, y = 2150, z = 90.6 })
wb.approach("0000000000000999", 5)
expect(#raw == 1 and raw[1][2] == yard.guid, "a companion beyond it, not among the units in view: up to the door, not through", raw[1] and raw[1][2])
look("sfk", 111, { x = -243, y = 2150, z = 90.6 })
wb.approach("0000000000000777", 5)
expect(memory.walk_to == nil, "one we know no place of: the way of the walk before is forgotten")
stopped = 0
look("sfk", 112, { x = -240, y = 2156.5, z = 90.6, moving = true, facing = 1.4, ghost = true })
expect(stopped == 0, "a ghost is let be")

-- 3. The Deadmines' Heavy Door: any hand opens it, and does.
fresh("dm")
local heavy = { guid = "F110004301000001", entry = 17153, name = "Heavy Door", type = 0, ready = true, flags = 32 }
for _, l in ipairs(include("door_leaves")[36]) do if l[1] == 17153 then heavy.leaf = l heavy.x, heavy.y, heavy.z = l[2], l[3], l[8] end end
local l = heavy.leaf
local mx, my = (l[4] + l[6]) / 2, (l[5] + l[7]) / 2
local nx, ny = -(l[7] - l[5]) / 9, (l[6] - l[4]) / 9
local function off(n) return mx + nx * n, my + ny * n end
doors = { heavy }
local tx, ty = off(-12)
local x, y = off(15)
points = { { x, y, l[8] + 1 }, { tx, ty, l[8] + 1 } }
look("dm", 200, { x = x, y = y, z = l[8] + 1 })
wb.move_to(tx, ty, l[8] + 1)
expect(raw[1] and raw[1][2] == heavy.guid and #used == 0, "a door a hand opens, 15 yards on: up to it first")
x, y = off(2)
points = { { x, y, l[8] + 1 }, { tx, ty, l[8] + 1 } }
for t = 201, 206 do look("dm", t, { x = x, y = y, z = l[8] + 1 }) ok = wb.move_to(tx, ty, l[8] + 1) end
expect(ok and #used == 1 and #raw == 1 and has("opening Heavy Door"), "at it: opened, once, and not walked through while it is shut", #used .. " " .. #raw)
for t = 207, 240 do look("dm", t, { x = x, y = y, z = l[8] + 1 }) ok = wb.move_to(tx, ty, l[8] + 1) end
expect(ok == false and #used == 3, "three clicks and still shut: no way", tostring(ok) .. " " .. #used)
heavy.ready = false
look("dm", 241, { x = x, y = y, z = l[8] + 1 })
expect(include("shut_doors").look({ tick = 242, time = 60.5, map = 36, items = {}, units = {}, objects = doors, moving = false, x = x, y = y, z = l[8] + 1, facing = 0 }, include("instances").instances.dm, true) ~= true,
       "said once that it opened, not every tick")
memory.door_tried = { guid = heavy.guid, at = 243, n = 1 }
expect(include("shut_doors").look({ tick = 244, time = 61, map = 36, items = {}, units = {}, objects = doors, moving = false, x = x, y = y, z = l[8] + 1, facing = 0 }, include("instances").instances.dm, true) == true,
       "it opened: the walk is asked for anew at once (Sevdan, 03:35:00)")
wb.move_to(tx, ty, l[8] + 1)
expect(#raw == 2 and raw[2][1] == "to", "open: on with the walk")

-- 4. The Chapel Door: with the Scarlet Key it is opened, without it is a wall.
fresh("smcath")
local chapel = { guid = "F11001988F000001", entry = 104591, name = "Chapel Door", type = 0, ready = true, flags = 34 }
for _, c in ipairs(include("door_leaves")[189]) do if c[1] == 104591 then l = c chapel.x, chapel.y, chapel.z = c[2], c[3], c[8] end end
mx, my = (l[4] + l[6]) / 2, (l[5] + l[7]) / 2
nx, ny = -(l[7] - l[5]) / 12, (l[6] - l[4]) / 12
doors = { chapel }
x, y = off(2)
tx, ty = off(-12)
points = { { x, y, l[8] + 1 }, { tx, ty, l[8] + 1 } }
look("smcath", 300, { x = x, y = y, z = l[8] + 1 })
ok = wb.move_to(tx, ty, l[8] + 1)
expect(ok == false and #used == 0, "a locked door and no key: no way, no click", tostring(ok) .. " " .. #used)
look("smcath", 301, { x = x, y = y, z = l[8] + 1, items = { { entry = 7146, count = 1 } } })
ok = wb.move_to(tx, ty, l[8] + 1)
expect(ok and #used == 1, "the key in our bags: opened", tostring(ok) .. " " .. #used)
-- The way not known yet: walked from farther off, the look before the leaf stops us
-- there; within two ticks' run of the leaf not begun (Degdan's five, Shadowfang
-- Keep, 2026-12-27 12:57:31 to 13:04:43: all five through the Courtyard Door).
points = nil
local n = #raw
look("smcath", 302, { x = x, y = y, z = l[8] + 1 })
ok, why = wb.move_to(tx, ty, l[8] + 1)
expect(ok == false and string.find(why or "", "planning", 1, true) and #raw == n, "two yards before a shut leaf, the way still being planned: not begun", tostring(ok) .. " " .. tostring(why))
x, y = off(15)
look("smcath", 303, { x = x, y = y, z = l[8] + 1 })
expect(wb.move_to(tx, ty, l[8] + 1) and raw[#raw][1] == "to", "fifteen yards before it: begun")

-- 5. A lever by the door on our side: the leader pulls it (the same five,
-- 14:12:02 to 14:18: the run over, the Courtyard Door shut before them).
fresh("sfk")
yard.ready = true
lever = { guid = "F110018DB4000001", entry = 101812, name = "Lever", type = 1, ready = true, x = -236.3, y = 2164, z = 91.2 }
doors = { yard, lever }
local inside = { x = -240, y = 2161, z = 90.6 }
points = { { -240, 2161, 90.6 }, { -242, 2150, 90.6 }, { -231, 2105, 79.8 } }
local way_out = points
wb.path = function(px, py) if px == lever.x then return { length = 5, partial = false, points = { { -240, 2161, 90.6 }, { lever.x, lever.y, 90.6 } } } end return { length = 60, partial = false, points = way_out } end
look("sfk", 400, { x = -240, y = 2161, z = 90.6, follows = true })
ok = wb.move_to(-231, 2105, 79.8)
expect(ok == false and #used == 0 and #raw == 0, "one who follows: waits at the door, hands off the lever", tostring(ok) .. " " .. #raw)
look("sfk", 401, inside)
ok = wb.move_to(-231, 2105, 79.8)
expect(ok and #raw == 1 and raw[1][2] == lever.guid and #used == 0, "the leader: to the lever", tostring(ok) .. " " .. #raw)
for t = 402, 408 do look("sfk", t, { x = -237, y = 2163, z = 90.6 }) ok = wb.move_to(-231, 2105, 79.8) end
expect(ok and #used == 1 and used[1] == lever.guid and has("pulling the Lever by Courtyard Door"), "at it: pulled, once", #used)
for t = 409, 440 do look("sfk", t, { x = -237, y = 2163, z = 90.6 }) ok = wb.move_to(-231, 2105, 79.8) end
expect(ok == false and #used == 3, "three pulls and still shut: no way", tostring(ok) .. " " .. #used)
yard.ready = false
look("sfk", 441, inside)
expect(wb.move_to(-231, 2105, 79.8) and raw[#raw][1] == "to", "open: out")
-- 6. One step of the way from the door down the whole stair behind it (the same five,
-- 16:42:12, on the way to Silverlaine: the client's own points).
fresh("sfk")
yard.ready = true
doors = { yard }
points = { { -240.9, 2158.1, 90.8 }, { -234.7, 2176.0, 83.6 }, { -213.3, 2197.3, 79.8 } }
look("sfk", 500, { x = -240.9, y = 2158.1, z = 90.6 })
ok, why = wb.move_to(-275.3, 2297.4, 76.2)
expect(ok == false and #raw == 0 and string.find(why or "", "no path", 1, true), "a step from the shut door down the stair: no way", tostring(ok) .. " " .. #raw)
points = { { -240.9, 2158.1, 80 }, { -234.7, 2176.0, 83.6 } }
look("sfk", 501, { x = -240.9, y = 2158.1, z = 80 })
expect(wb.move_to(-275.3, 2297.4, 76.2), "ten yards below the door: passes under it")
-- The Giant Doors read as shut once the Shadowforge Lock has opened the way: the body
-- behind them is the wall (Maldan's five, 2026-12-28 13:28:30 to 14:26).
fresh("brd")
local giant = { guid = "F1100268E3000001", entry = 157923, name = "Giant Doors", type = 0, ready = true, flags = 32, x = 723.1, y = -105.9, z = -71.5 }
local body = { guid = "F1100276B6000001", entry = 161462, name = "Giant Door Fake Collision", type = 0, ready = false, flags = 32, x = 723.1, y = -105.9, z = -71.5 }
doors = { giant, body }
points = { { 717.1, -99.9, -71.5 }, { 729.1, -111.9, -71.5 }, { 893.5, -267.1, -71.9 } }
look("brd", 600, { x = 717.1, y = -99.9, z = -71.5 })
expect(wb.move_to(893.5, -267.1, -71.9) and raw[#raw][1] == "to", "the lock turned: through the Giant Doors", #raw)
giant.ready, body.ready = false, true
fresh("brd")
doors = { giant, body }
look("brd", 601, { x = 717.1, y = -99.9, z = -71.5 })
ok = wb.move_to(893.5, -267.1, -71.9)
expect(not (raw[#raw] and raw[#raw][1] == "to") and #used == 0, "the lock not turned: no way through, and not a click", tostring(ok))
giant.ready = true
look("sfk", 602, { x = -241, y = 2155, z = 90.6 })
expect(giant.ready == true, "another instance's row leaves its state alone")
if bad > 0 then error(bad .. " wrong") end
