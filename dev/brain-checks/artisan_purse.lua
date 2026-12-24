-- What an artisan's purse keeps, and its experience allowance: five gold and 2%
-- of a level unless set, both kept over a restart, and safe over an old store.
local inc = {}
function include(n) if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua"))() end return inc[n] end
local kept = {}
wb = setmetatable({ name = "Brewer", log = function() end, kept = function() return kept end, keep = function(k) kept = k return true end },
  { __index = function() return function() end end })
memory = {}
local artisan, work = include("artisan"), include("artisan_work")
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end

expect(work.floor() == 50000, "nothing set, no store yet: five gold", work.floor())
memory = { artisan = { on = true, made = {}, tried = {}, visited = {}, gain = {}, stat = { nodes = 0, xp = 0, fights = 0 } } }
expect(artisan.input("artisan report") and work.floor() == 50000, "a store from before: five gold", work.floor())
expect(artisan.input("artisan on") and artisan.input("artisan purse 1500") and work.floor() == 1500, "set: that much", work.floor())
expect(work.floor(true) == 0, "a tool may still take it all", work.floor(true))
artisan.input("artisan xp 100")
memory = {}
artisan.input("artisan report")
expect(work.floor() == 1500 and memory.artisan.allowance == 100 and memory.artisan.on, "both, and being on, kept over a restart", work.floor())
expect(not artisan.input("artisan purse lots") and work.floor() == 1500, "nonsense changes nothing", work.floor())
if bad > 0 then error(bad .. " wrong") end
