-- One wb.items a tick for the whole policy (Muradin, #647): the first file to
-- ask leaves the list on the observation as obs.held and the others take it.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = { life = {}, stats = { deaths = 0 } }
local calls, bags = 0, { { entry = 1, count = 2 } }
wb = setmetatable({ log = function() end, items = function() calls = calls + 1 return bags end },
  { __index = function() return function() end end })
local life, quest = include("life"), include("quest")
local o = { tick = 1, items = {} }
local a = quest.holdings(o)
local b = life.holdings(o)
local c = quest.holdings(o)
expect(calls == 1 and a == bags and b == bags and c == bags, "quest and life on one observation: one wb.items, the same list", calls)
expect(o.held == bags, "left on the observation for the next file")
-- A list another file left there is taken, with no call of our own.
calls = 0
local theirs = { { entry = 9, count = 1 } }
expect(life.holdings({ tick = 2, items = {}, held = theirs }) == theirs and calls == 0, "another file's list on the observation: taken, no call", calls)
-- A new observation: asked again.
calls = 0
quest.holdings({ tick = 3, items = {} })
expect(calls == 1, "the next tick's observation: asked once more", calls)
if bad > 0 then error(bad .. " wrong") end
