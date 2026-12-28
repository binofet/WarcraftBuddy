-- "sea trips on" outlives a restart (world/over_sea.lua): it is in the character's own store, and "off" takes it out again.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad, disk, writes, said = 0, { other = 7 }, 0, 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function copy(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
wb = setmetatable({ name = "Ann", log = function(s) if s:find("as before the restart") then said = said + 1 end end, kept = function() return copy(disk) end,
  keep = function(k) disk, writes = copy(k), writes + 1 return true end }, { __index = function() return function() end end })
local function restart() memory, inc = {}, {} return include("over_sea") end
local function on(sea) return sea.goes("horde") end
local sea = restart()
expect(type(sea.goes) == "function", "to be asked")
sea.sides = sea.sides or {}
sea.sides.horde = nil
expect(not on(sea) and writes == 0, "nobody said anything: off, nothing written", writes)
sea.input("sea trips on")
expect(on(sea) and disk.sea_trips == true and disk.other == 7 and writes == 1, "on: kept, beside what others keep there", writes)
sea.input("sea trips on")
expect(writes == 1, "said twice: written once", writes)
sea = restart() sea.sides.horde = nil
expect(on(sea) and on(sea) and said == 1, "after a restart: still on, said once", said)
sea.input("sea trips off")
expect(not on(sea) and disk.sea_trips == nil and disk.other == 7, "off: at once, and out of the store")
sea = restart() sea.sides.horde = nil
expect(not on(sea), "after another restart: off")
memory = { over_sea = { trial = true } }
expect(on(sea), "a memory from before this rule: as it was")
wb.kept, wb.keep = nil, nil
sea = restart() sea.sides.horde = nil
expect(not on(sea) and sea.input("sea trips on") and on(sea), "a client without a store: until its restart")
if bad > 0 then error(bad .. " wrong") end
