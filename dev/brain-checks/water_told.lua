-- A mage's answer ("water yes 20") reaches water.lua through both world policies (world/alliance.lua, world/horde.lua).
-- On 25 Dec it did not: 45 askers of 45 waited twenty seconds beside a mage that had said yes, then went to a vendor.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local none = function() end
for _, side in ipairs({ "alliance", "horde" }) do
  local heard, others = {}, 0
  local any = setmetatable({}, { __index = function() return none end })
  function include(name)
    if name == "water" then return setmetatable({ heard = function(p, t) if string.sub(t, 1, 6) ~= "water " then return false end heard[#heard + 1] = p .. ": " .. t return true end }, { __index = any }) end
    if name == "band" then return setmetatable({ heard = function() others = others + 1 end }, { __index = any }) end
    return any
  end
  memory = { travel = {} }
  wb = setmetatable({ name = "Fushil", log = none }, { __index = function() return none end })
  assert(loadfile(BRAINS .. "/world/" .. side .. ".lua"))()
  on_message("mira", "water yes 20")
  expect(heard[1] == "mira: water yes 20" and others == 0, side .. ": a mage's answer is heard", heard[1])
  on_message("mira", "band hello")
  expect(others == 1, side .. ": other words go on to the rest", others)
end
if bad > 0 then error(bad .. " wrong") end
