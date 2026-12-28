-- An altar that frees a boss in chains (dungeon/lever.lua, `wakes`): Pyroguard
-- Emberseer, the upper Spire, places and times by the recording of Vendan's five,
-- 2026-12-27 22:52:01 to 22:53:51. The altar's own state never changed.
local inc, bad = {}, 0
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/dungeon/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local stops = include("instances").instances.ubrs.stops
local at, boss
for i, s in ipairs(stops) do if s.wakes then at = i end if s.boss == 9816 then boss = i end end
expect(at and boss == at + 1 and stops[at].wakes == 9816 and stops[at].click == 175706, "the altar is the stop before him", tostring(at) .. " " .. tostring(boss))
if not at then error("failed: no such stop") end
local stop = stops[at]
local L, said, used, moved = include("lever"), {}, 0, 0
wb = setmetatable({ stop = function() end, use_object = function() used = used + 1 end, approach = function() moved = moved + 1 return true end },
  { __index = function() return function() end end })
local tired
local use = { say = function(_, t) said[#said + 1] = t end, unready = function() return tired end, consume = function() return false end,
              may_use = function() return true end, held = function() return {} end, passes = function() end, beyond = function() end }
local function obs(tick, fight, far)
  local o = { tick = tick, time = tick / 4, in_combat = fight or false, moving = false, objects = {}, units = {} }
  if not far then
    o.objects[1] = { entry = 175706, guid = "a", name = "Blackrock Altar", distance = 3, type = 18, flags = 0, ready = false }
    o.units[1] = { entry = 9816, guid = "e", name = "Pyroguard Emberseer", hostile = true, dead = false, health = 9, distance = 23, unit_flags = 0x2000140 }
  end
  return o
end
local function start() said, used, moved, memory = {}, 0, 0, { run = { down = {} } } end
local function has(t) for _, s in ipairs(said) do if s:find(t, 1, true) then return true end end end

start() tired = "Venmir drinks"
for t = 1, 20 do L.pull(obs(t), stop, use) end
expect(used == 0, "not pressed while one of us still drinks", used)
tired = nil
expect(L.pull(obs(21), stop, use) and used == 1, "all rested, he in sight in his chains: pressed", used)
local on = true
for t = 22, 49 do on = L.pull(obs(t), stop, use) and on end
expect(on and used == 1, "seven seconds until the first comes: held, not pressed again", used)
for t = 50, 184 do on = L.pull(obs(t, true), stop, use) and on end
for t = 185, 316 do on = L.pull(obs(t), stop, use) and on end
expect(on and used == 1, "his guards dead, he still in chains: we stay for him, no second press", tostring(on) .. " " .. used)
for t = 317, 460 do on = L.pull(obs(t, true), stop, use) and on end
expect(on, "he is fought: still at it", on)
memory.run.down[9816] = true
expect(L.pull(obs(461), stop, use) == false and has("done: "), "he is dead: done", table.concat(said, " | "))

start()
for t = 1, 60 do L.pull(obs(t), stop, use) end
expect(used == 2, "nothing came of the press: once more", used)
start()
for t = 1, 1000 do on = L.pull(obs(t), stop, use) if not on then break end end
expect(on == false and used == 5 and has("no effect"), "five presses and nothing: said, and on", used .. " " .. table.concat(said, " | "))

-- Fallen in that fight and back five minutes later: pressed anew.
start()
L.pull(obs(1), stop, use)
for t = 30, 200 do L.pull(obs(t, true), stop, use) end
L.pull(obs(1400), stop, use) L.pull(obs(1401), stop, use)
expect(used == 2, "after a wipe, back at the altar: pressed anew", used)
-- All down, one up by a soulstone and the rest raised at the altar in under two
-- minutes: pressed anew, once all are rested, not stood out to the ten minutes.
start()
L.pull(obs(1), stop, use)
for t = 30, 200 do L.pull(obs(t, true), stop, use) end
memory.run.wipes = 1 tired = "Venmir drinks"
for t = 400, 420 do L.pull(obs(t), stop, use) end
expect(used == 1, "raised at the altar after a wipe: rested first", used)
tired = nil
for t = 421, 440 do L.pull(obs(t), stop, use) end
expect(used == 2, "and then pressed anew, once", used)
memory.chore.wipes = "x"
L.pull(obs(441), stop, use)
expect(true, "a count of another shape: no error")
start() memory.run.wipes = 3
L.pull(obs(1), stop, use)
for t = 2, 40 do L.pull(obs(t), stop, use) end
expect(used == 1, "wipes from before the press: no matter", used)
-- He never wakes: ten minutes, then on.
start()
L.pull(obs(1), stop, use) L.pull(obs(30, true), stop, use)
for t = 31, 2500 do on = L.pull(obs(t), stop, use) if not on then break end end
expect(on == false and used == 1 and has("he has not come"), "ten minutes and he has not come: on", table.concat(said, " | "))
start() memory.run.down[9816] = true
expect(L.pull(obs(1), stop, use) == false and used == 0, "he was dead before: nothing pressed", used)
start() memory.run = nil
expect(L.pull(obs(1), stop, use) and used == 1, "no run known: no error", used)
if bad > 0 then error("failed: " .. bad) end
