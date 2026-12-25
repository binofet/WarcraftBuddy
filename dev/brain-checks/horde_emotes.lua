-- The Horde world policy calls emotes.tick once a tick, before any return in
-- decide (Jaina, #669), and the call does nothing where the client has no wb.emote.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local ticks, aloft, tamings = 0, false, 0
local the_rally
local any = setmetatable({}, { __index = function() return function() end end })
local real = {}
the_rally = setmetatable({}, { __index = function() return function() end end })
function include(name)
  if name == "emotes" then return { tick = function(obs) ticks = ticks + (obs and 1 or 0) return false end } end
  if name == "travel" then return setmetatable({ flying = function() return aloft end }, { __index = any }) end
  if name == "rally" then return the_rally end
  if name == "class" then return setmetatable({ taming = function() tamings = tamings + 1 end }, { __index = any }) end
  return any
end
memory = {}
wb = setmetatable({ name = "Dunnus", log = function() end }, { __index = function() return function() end end })
assert(loadfile(BRAINS .. "/world/horde.lua"))()
-- At rest decide returns at once: the earliest return there is.
memory.resting = true
decide({ tick = 1, guid = "a", level = 30, units = {}, party = {} })
expect(ticks == 1, "at rest, where decide returns first: emotes.tick was called, once", ticks)
memory.resting = nil
decide({ tick = 2, guid = "a", level = 30, units = {}, party = {} })
expect(ticks == 2, "a full tick: called once more", ticks)
-- Aloft on a flight path: the emote tick still runs, nothing after it.
local before = tamings
aloft = true
decide({ tick = 3, guid = "a", level = 30, units = {}, party = {} })
expect(ticks == 3 and tamings == before, "aloft: emotes.tick called, and nothing after it", tamings - before)
expect(the_rally.aloft == true, "aloft: rally.lua is told, so it answers no call", tostring(the_rally.aloft))
aloft = false
decide({ tick = 4, guid = "a", level = 30, units = {}, party = {} })
expect(tamings == before + 1, "down again: the tick goes on as before", tamings - before)
expect(the_rally.aloft == false, "down again: rally.lua is told that too", tostring(the_rally.aloft))
-- On leave from a town: rally.lua is told which, before its step, and told when it is over.
local function on_leave(leave) memory.life = { leave = leave } decide({ tick = 5, guid = "a", level = 30, units = {}, party = {} }) return rawget(the_rally, "shun") end
local shun = on_leave({ from = "Tarren Mill", map = 0, to = { name = "Hammerfall" } })
expect(shun and shun.name == "Tarren Mill" and shun.map == 0 and shun.x and shun.y, "on leave from Tarren Mill: rally is told to stay away from it", shun)
expect(on_leave({ from = "Tarren Mill", map = 0, to = false }) == nil, "with nowhere to go: calls answered as before")
expect(on_leave({ from = "Tarren Mill", map = 0 }) ~= nil and on_leave(nil) == nil, "the leave over: told that too")
memory.life = nil
-- The module itself, with no wb.emote in the client: nothing done, nothing kept.
memory = {}
wb = { log = function() end }
local emotes = assert(loadfile(BRAINS .. "/emotes.lua"))()
expect(emotes.tick({ tick = 1, guid = "a", level = 30, units = {}, party = {} }) == false and memory.emotes == nil,
       "no wb.emote in the client: nothing done, nothing kept")
if bad > 0 then error(bad .. " wrong") end
