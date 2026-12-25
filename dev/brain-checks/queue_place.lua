-- arathi_play.lua and eots_play.lua: a character waiting in the queue keeps its
-- place there. The realm serves it first come, first served.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

local left, joined = 0, 0
wb = setmetatable({ bg_leave = function() left = left + 1 return true end, bg_join = function() joined = joined + 1 return true end },
  { __index = function() return function() return false end end })
function include() return setmetatable({}, { __index = function() return function() return false end end }) end

for name, kind in pairs({ arathi_play = 3, eots_play = 7 }) do
  memory, left, joined = {}, 0, 0
  local play = assert(loadfile(BRAINS .. "/" .. name .. ".lua"))()
  local function tick(time, waited)
    play.queue({ tick = time * 4, time = time, guid = "0000000000000101", race = 2, class = 5, map = 1,
                 battlefields = waited and { { status = "queued", type = kind, time = waited } } or {} })
  end
  tick(1000)
  expect(joined == 1, name .. ": out of the queue: join it", joined)
  for s = 1, 1700 do tick(1000 + s, s) end
  expect(left == 0, name .. ": 28 minutes in the queue: the place is kept", left)
  for s = 1701, 1810 do tick(1000 + s, s) end
  expect(left == 1, name .. ": past half an hour: leave once", left)
  tick(2820)
  expect(joined == 2, name .. ": and join again", joined)
end

if bad > 0 then error(bad .. " wrong") end
