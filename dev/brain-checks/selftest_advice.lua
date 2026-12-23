-- tests/advice.lua is run by wb_selftest (C++), which the Lua checks never build: a class.lua
-- change broke it on 22 Dec and CI on main stayed red for ten merges. Run here as well.
local seen = {}
function include(n)
  if seen[n] == nil then seen[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() or false end
  return seen[n]
end
dofile(BRAINS .. "/../../tests/advice.lua")
