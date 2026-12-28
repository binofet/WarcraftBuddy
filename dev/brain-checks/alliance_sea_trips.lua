-- "sea trips on" and "sea trips off" reach over_sea.lua on the Alliance's side too (alliance.lua, on_input), and no other word does.
-- So do "seen towns last on" and "seen towns last off" life.lua.
local inc, said, bad = {}, {}, 0
local quiet = { __index = function() return function() end end }
function include(n)
  if n == "over_sea" and not inc[n] then inc[n] = assert(loadfile(BRAINS .. "/world/over_sea.lua"))() end
  inc[n] = inc[n] or setmetatable({}, quiet)
  return inc[n]
end
local told = {}
inc.life = setmetatable({ input = function(t) told[#told + 1] = t return t:find("^seen towns last ") ~= nil end }, quiet)
memory = {}
wb = setmetatable({ log = function(l) said[#said + 1] = l end }, quiet)
assert(loadfile(BRAINS .. "/world/alliance.lua"))()
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function trial() return type(memory.over_sea) == "table" and memory.over_sea.trial end
expect(not trial(), "nothing said to begin with", trial())
on_input("sea trips on")
expect(trial() == true and said[#said] == "quest trips over the sea: on", "sea trips on: on, and said", said[#said])
on_input("rest") on_input("go")
expect(trial() == true and not memory.resting, "other words do what they did", trial())
on_input("sea trips off")
expect(trial() == false and said[#said] == "quest trips over the sea: off", "sea trips off: off, and said", said[#said])
on_input("seen towns last on")
expect(told[#told] == "seen towns last on", "seen towns last on: told to life.lua", told[#told])
on_input("rest")
expect(memory.resting == true, "and what is not life.lua's word does what it did", memory.resting)
if bad > 0 then error(bad .. " wrong") end
