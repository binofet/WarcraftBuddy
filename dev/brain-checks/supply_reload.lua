-- A reload keeps memory: a supply store made before lots and purchases existed must be completed, not crash (24 Dec).
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
wb = setmetatable({ log = function() end }, { __index = function() return nil end })
memory = { supply = { orders = {}, jobs = {}, asked = {}, refused = {}, sent = {} } }
local supply = include("supply")
local ok, err = pcall(supply.open, "mana")
local s = memory.supply
if not ok or not s.lots or not s.bought then print("WRONG an old store is completed", err) error("failed") end
print("ok    an old store is completed")
