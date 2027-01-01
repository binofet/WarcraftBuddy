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
expect(on(sea) and not sea.goes("alliance") and writes == 0, "nobody said anything: on for the Horde only, nothing written", writes)
expect(not sea.goes("horde", true), "not for a resident, who keeps to its town")
sea.input("sea trips off")
expect(not on(sea) and disk.sea_trips == false and disk.other == 7 and writes == 1, "off: at once and kept, beside what others keep there", writes)
sea.input("sea trips off")
expect(writes == 1, "said twice: written once", writes)
sea = restart()
expect(not on(sea) and not on(sea) and said == 1, "after a restart: still off, said once", said)
sea.input("sea trips on")
expect(on(sea) and sea.goes("horde", true) and sea.goes("alliance") and disk.sea_trips == true, "on by the word: for anybody")
sea = restart()
expect(on(sea) and sea.goes("alliance"), "after another restart: on")
disk = { other = 7 }
memory = { over_sea = { read = true } }
expect(on(sea), "switched off by the old rule, which left no word: on by the new one")
wb.kept, wb.keep = nil, nil
sea = restart()
expect(on(sea) and sea.input("sea trips off") and not on(sea), "a client without a store: until its restart")
if bad > 0 then error(bad .. " wrong") end
