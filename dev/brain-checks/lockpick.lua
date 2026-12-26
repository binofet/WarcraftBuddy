-- lockpick.lua: picks only when told, only boxes it can open and learn from,
-- one line an opening, fights who attacks, lies still when dead.
memory = nil                -- as the client starts a policy
ate = 0
local fought, used, moved, said, value, max = 0, {}, 0, {}, 1, 300
function include(n)
  if n == "combat" then return { fight = function() fought = fought + 1 end } end
  if n == "dungeon/camp" then return { consume = function() ate = ate + 1 return false end } end
  error("unexpected include " .. n)
end
local none = function() end
local LOCKS = { [178244] = 1, [500] = 70 }
wb = setmetatable({
  log = function(t) said[#said + 1] = t end,
  skills = function() return { { id = 633, value = value, max = max } } end,
  lock = function(e) return LOCKS[e] and { id = 5, ways = { { lock_type = 1, skill = LOCKS[e] } } } or { id = 9, ways = { { item = 11 } } } end,
  use_object = function(g) used[#used + 1] = g return true, #used end,
  approach = function() moved = moved + 1 return true, 1 end,
  move_to = function(x, y, z) moved = moved + 1 goal = { x, y, z } if noway then return nil, noway end return true, 1 end,
}, { __index = function() return none end })
assert(loadfile(BRAINS .. "/lockpick.lua"))()
local bad, tick = 0, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function box(d, e, ready) return { guid = "f11000000000000" .. d, entry = e or 178244, name = "Practice Lockbox", ready = ready ~= false, distance = d, x = -9225.42, y = -2694.12, z = 89.09 } end
local function run(objects, extra)
  tick = tick + 1
  local o = { tick = tick, time = tick / 4, map = 0, x = -9225.42, y = -2694.12, z = 89, health = 100, max_health = 100, objects = objects or {}, units = {}, presses = {} }
  for k, v in pairs(extra or {}) do o[k] = v end
  decide(o)
end
local function heard(p) for _, t in ipairs(said) do if string.find(t, p) then return t end end end

run({ box(2) })
expect(#used == 0, "does nothing until told", #used)
on_input("boxes 2")
run({ box(9) }, { x = -9216 })
expect(#used == 0 and moved == 1, "walks up to a box", moved)
run({ box(2, 9999), box(3, 500) })
expect(#used == 0, "leaves a lock that wants a key, or more skill than we have", #used)
for i = 1, 5 do memory.pick.back["Redridge" .. i] = i ~= 3 and 1e9 or nil end   -- the others were opened a while ago
for _ = 1, 3 do run({ box(2, nil, false) }) end
expect(#used == 0 and heard("waiting at Redridge"), "waits for a box that is not back", #used)
run({ box(2) })
expect(#used == 1, "picks a box in reach", #used)
run({ box(2) }, { casting_spell = 1804, presses = { { id = 1, stage = "started" } } })
run({ box(2) }, { presses = { { id = 1, stage = "launched" } }, loot = { id = 7, guid = box(2).guid, stage = "opening" } })
expect(#used == 1, "holds still while it is picked and looted", #used)
value = 2
for _ = 1, 2 do run({}, { presses = { { id = 1, stage = "launched" } }, loot = { id = 7, guid = box(2).guid, stage = "done" } }) end
expect(heard("PICK 1 Practice Lockbox need=1 skill=1%->2 press=launched reason=%- loot=done"), "one line with the skill before and after", said[#said])

-- Attacked: a creature, then a player; one who only looks at us is left alone.
run({ box(2) }, { units = { { guid = "a", targeting_me = true, is_player = true, distance = 5 } } })
expect(fought == 0 and #used == 2, "a player who only looks at us is no attack", fought)
run({ box(2) }, { in_combat = true, units = { { guid = "a", targeting_me = true, hostile = true, distance = 5 } } })
expect(fought == 1 and heard("attacked by a creature"), "fights a creature", fought)
run({ box(2) }, { in_combat = true, units = { { guid = "b", targeting_me = true, is_player = true, distance = 5 } } })
expect(fought == 2 and heard("attacked by the player") and #used == 2, "fights a player, picks nothing meanwhile", fought)
run({}, {})
expect(heard("fight over"), "and says when it is over", said[#said])

-- The second of two, refused by the server: counted, named, and then it stops.
run({ box(2) })
for _ = 1, 2 do run({ box(2) }, { presses = { { id = 3, stage = "failed", reason = 50, reason_name = "low skill" } } }) end
expect(heard("PICK 2 .*press=failed reason=50 low skill") and heard("stop: as many as asked for"), "a refusal is named; two asked for, two done", said[#said])
run({ box(2) })
expect(#used == 3, "nothing more after that", #used)

-- A slip (132) is over at once, though the client still waits for loot from it.
on_input("boxes 1")
run({ box(2) })
local before = #used
for _ = 1, 2 do run({ box(2) }, { presses = { { id = before, stage = "failed", reason = 132, reason_name = "" } }, loot = { id = 9, guid = box(2).guid, stage = "opening" } }) end
expect(heard("PICK 3 .*reason=slipped loot=none"), "a slip is named and not waited on", said[#said])
used[4] = nil

-- No more points here; dead.
value = 101
on_input("boxes on")
run({ box(2) })
expect(#used == 3 and heard("Redridge gives no points at 101; best now Durnholde, map 0"), "a hundred above the lock: it stops and names the next place, it does not walk there", #used)
local n = #said
run({}, { dead = true }) run({}, { dead = true })
expect(#said == n + 1 and heard("PICK DEAD"), "dead: said once, lies still", #said - n)

-- The tour, at Durnholde: from box to box, each back after its time.
local clock, at, stand = 1000, { -500, -1500, 53 }, {}
local function tour(extra)
  clock = clock + 1
  local seen = {}
  for i, b in ipairs(stand) do seen[i] = { guid = "f1" .. i, entry = b.e or 500, name = "Battered Footlocker", ready = true, distance = 1, x = b[1], y = b[2], z = b[3] } end
  run(seen, { time = clock, x = at[1], y = at[2], z = at[3], health = 100 })
end
local A, B = { -489.8, -1554.2, 53.2 }, { -475.5, -1576.4, 53.7 }
local function open_it()   -- the press runs through
  local k = #used
  for _ = 1, 2 do run({}, { time = clock, x = at[1], y = at[2], z = at[3], presses = { { id = k, stage = "launched" } } }) end
end
memory, said, used, value, moved = { pick = { n = 3, points = 1, fights = 0 } }, {}, {}, 101, 0   -- with the memory of the version before
on_input("boxes on")
stand = { A, B }
tour()
expect(heard("PICK place: Durnholde") and goal[1] == -541.1, "works the place with the nearest box, and goes to that box", goal and goal[1])
at = { -541.1, -1515.6, 53.3 }
tour() tour()
expect(#used == 0 and heard("PICK empty: no box of Durnholde at %-541"), "an empty place is named once and left", said[#said])
expect(goal[1] == -549.9, "and on to the nearest of the others", goal[1])
at = A
tour()
expect(#used == 1, "picks there", #used)
open_it() stand = { B }
tour()
expect(goal[1] == B[1], "then to the next one, not back to the one just opened", goal[1])
stand = { A, B } at = A
tour()
expect(#used == 2, "one that is back before its time is seen and taken", #used)
open_it() stand = {}

-- No way: named, left out, the next one. A walk that ends no nearer than it began counts as none.
noway, at = "no path", { -489.8, -1554.2, 60 }
tour()
expect(heard("no way to a box of Durnholde at .*no path"), "a refused walk is named", said[#said])
noway = nil
tour()
local first = goal[1]
tour() -- under way
run({}, { time = clock, x = at[1], y = at[2], z = at[3], moving = true })
tour()
expect(heard("the walk ended %d+ yd short"), "so is one that ends where it began", said[#said])
tour()
expect(goal[1] ~= first, "and that box is left out", goal[1])

-- Hurt after a fight: whole first. Then a better place is named, once, and we stay.
run({}, { in_combat = true, time = clock, x = at[1], y = at[2], z = at[3], units = { { guid = "c", targeting_me = true, hostile = true, distance = 5 } } })
moved = 0
run({}, { time = clock, x = at[1], y = at[2], z = at[3], health = 40 })
expect(moved == 0 and ate == 1, "no walk while hurt; food if there is any", moved)
value = 176
said = {}
tour() tour()
local times = 0
for _, t in ipairs(said) do if string.find(t, "PICK better") then times = times + 1 end end
expect(heard("whole again") and times == 1 and moved > 0, "another place that gives more is named once", times)
value = 299
said = {}
tour()
expect(heard("Durnholde gives no points at 299; best now Azshara, map 1"), "too good for this place: it stops and names the next, with its map", said[#said])
if bad > 0 then error(bad .. " wrong") end
