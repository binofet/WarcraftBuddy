-- Guards seen (world/life.lua) survive a process restart in the kept table:
-- read back once, each entry checked; written at most once a minute, only
-- after a new guard; other files' keys in the kept table left as they are.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local file, writes = nil, 0          -- the kept file on disk, as Lua text would hold it
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end
local function boot()                -- a fresh process: memory gone, the file kept
  inc, memory = {}, { life = {} }
  wb = setmetatable({ name = "Dunbel", log = function() end,
    keep = function(t) file, writes = copy(t), writes + 1 return true end,
    kept = function() return copy(file) or {} end },
    { __index = function() return function() end end })
  return include("life")
end
local function obs(tick, units)
  return { tick = tick, map = 0, x = 0, y = 0, z = 0, level = 20, in_combat = false, moving = false, units = units or {}, objects = {}, party = {} }
end
local guard = { guid = "g", name = "Guard", is_player = false, hostile = false, level = 60, distance = 100, x = 100.4, y = 0.6, z = 5.2 }
local side = { hubs = {} }

file = { errands = { mailboxes = { a = { map = 0, x = 1, y = 2, z = 3 } } } }
local life = boot()
life.flee(obs(8, { guard }), side)
expect(memory.life.guards["0:2:0"], "a guard seen goes to memory")
expect(writes == 0, "not written on the tick it was seen", writes)
life.flee(obs(16, {}), side)
expect(writes == 1 and file.life and file.life.guards["0:2:0"], "written on the next tick", writes)
local g = file.life.guards["0:2:0"]
expect(g.x == 100 and g.y == 1 and g.z == 5, "whole yards", g.x .. " " .. g.y .. " " .. tostring(g.z))
expect(file.errands and file.errands.mailboxes.a, "the errands' mailboxes left in the kept table")
local far = { guid = "h", name = "Guard", is_player = false, hostile = false, level = 60, distance = 300, x = 300, y = 0, z = 0 }
life.flee(obs(24, { far }), side)
life.flee(obs(32, {}), side)
expect(writes == 1, "a second guard within the minute: not written yet", writes)
life.flee(obs(260, {}), side)
expect(writes == 2 and file.life.guards["0:7:0"], "after the minute: written", writes)
life.flee(obs(600, {}), side)
expect(writes == 2, "nothing new: not written again", writes)

-- The restart: memory gone, the guards come back from the file.
life = boot()
life.flee(obs(1000, {}), side)
expect(memory.life.guards["0:2:0"] and memory.life.guards["0:7:0"], "after a restart: both guards known again")
local o = obs(1001, {})
local n = life.nearest_guard(o)
expect(n and n.x == 100, "nearest_guard reads them", n and n.x)
expect(writes == 2, "read back, not written", writes)

-- A bad kept table is ignored entry by entry, never fails the read.
file = { life = { guards = { ["0:1:1"] = { map = 0, x = "a", y = 0 }, ["0:2:2"] = 7, [5] = { map = 0, x = 1, y = 1 },
                              ["0:3:3"] = { map = 0, x = 120, y = 120 } } } }
life = boot()
life.flee(obs(8, {}), side)
local count = 0
for _ in pairs(memory.life.guards) do count = count + 1 end
expect(count == 1 and memory.life.guards["0:3:3"], "bad entries dropped, the good one kept", count)
file = { life = "nonsense" }
life = boot()
local ok = pcall(life.flee, obs(8, {}), side)
expect(ok and next(memory.life.guards) == nil, "a wrong life entry: an empty table, no fault")

-- A reload keeps memory: what was already known stays, the file only adds.
file = { life = { guards = { ["0:9:9"] = { map = 0, x = 380, y = 380 } } } }
life = boot()
memory.life.guards = { ["0:2:0"] = { map = 0, x = 100, y = 0 } }
life.flee(obs(8, {}), side)
expect(memory.life.guards["0:2:0"] and memory.life.guards["0:9:9"], "after a reload: memory's and the file's both")

if bad > 0 then error(bad .. " wrong") end
