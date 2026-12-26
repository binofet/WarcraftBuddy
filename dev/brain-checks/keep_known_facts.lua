-- quest.keep asks the client about each kind of thing held once, not every tick,
-- and still keeps what the server describes as a quest item only later.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local asked, unknown = 0, { [120] = true }
wb = setmetatable({ item = function(e) asked = asked + 1 if unknown[e] then return nil end return { entry = e, class = e >= 119 and 12 or 7, sell_price = 0 } end },
                  { __index = function() return function() end end })
memory = {}
local quest = include("quest")
local function keep(t)
  local items = {}
  for i = 1, 20 do items[i] = { guid = "g" .. i, entry = 100 + i, count = 1 } end
  return quest.keep({ tick = t, items = items, quests = { { id = 1, objectives = { { kind = "item", id = 105 } } } } })
end
local k = keep(1)
expect(k[105] and k[119] and not k[104], "kept: what a quest asks for and what is a quest item, nothing else")
expect(not k[120], "one not described yet: not known")
asked = 0
for t = 2, 101 do keep(t) end
expect(asked == 100, "a hundred ticks: only the one not yet described is asked again", asked)
unknown[120] = nil
expect(keep(102)[120], "described now: kept")
asked = 0
keep(103)
expect(asked == 0, "and all known: nothing asked", asked)
if bad > 0 then error(bad .. " wrong") end
