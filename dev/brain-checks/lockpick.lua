-- lockpick.lua: picks only when told, only boxes it can open and learn from,
-- one line an opening, fights who attacks, lies still when dead.
memory = nil                -- as the client starts a policy
local fought, used, moved, said, value, max = 0, {}, 0, {}, 1, 300
function include(n)
  if n == "combat" then return { fight = function() fought = fought + 1 end } end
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
  move_to = function() moved = moved + 1 return true, 1 end,
}, { __index = function() return none end })
assert(loadfile(BRAINS .. "/lockpick.lua"))()
local bad, tick = 0, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function box(d, e, ready) return { guid = "f11000000000000" .. d, entry = e or 178244, name = "Practice Lockbox", ready = ready ~= false, distance = d, x = 0, y = 0, z = 0 } end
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
run({ box(9) })
expect(#used == 0 and moved == 1, "walks up to a box", moved)
run({ box(2, 9999), box(3, 500) })
expect(#used == 0, "leaves a lock that wants a key, or more skill than we have", #used)
run({ box(2, nil, false) })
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
expect(#used == 3 and heard("no place listed"), "a hundred above the lock: it stops, no point is left", #used)
local n = #said
run({}, { dead = true }) run({}, { dead = true })
expect(#said == n + 1 and heard("PICK DEAD"), "dead: said once, lies still", #said - n)
if bad > 0 then error(bad .. " wrong") end
