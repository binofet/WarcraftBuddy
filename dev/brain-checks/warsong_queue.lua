-- warsong_play.lua: a character waiting in the queue keeps its place there. The
-- realm serves the queue first come, first served; leaving it to join again
-- puts us last.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local left, joined = 0, 0
wb = setmetatable({ bg_leave = function() left = left + 1 return true end, bg_join = function() joined = joined + 1 return true end },
  { __index = function() return function() return false end end })
local inc = {}
function include(n)
  if n == "combat" or n == "class" then return setmetatable({}, { __index = function() return function() return false end end }) end
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
memory = {}
local warsong = include("warsong_play")

local function tick(time, waited)
  warsong.queue({ tick = time * 4, time = time, guid = "0000000000000101", race = 2, class = 5, map = 1,
                  battlefields = waited and { { status = "queued", type = 2, time = waited } } or {} })
end

tick(1000)
expect(joined == 1, "out of the queue: join it", joined)
for s = 1, 1700 do tick(1000 + s, s) end
expect(left == 0, "28 minutes in the queue: the place is kept", left)
for s = 1701, 1810 do tick(1000 + s, s) end
expect(left == 1, "past half an hour: leave once, to join afresh", left)
tick(2820)
expect(joined == 2, "and join again", joined)

if bad > 0 then error(bad .. " wrong") end
