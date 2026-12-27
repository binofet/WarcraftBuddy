-- combat.fits: mail and plate only once learned. Paladins, hunters and shamans of 40 and over who had
-- not been to the trainer were offered them, and refused what they can wear (26 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/world/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local skills, count = {}, 10
wb = setmetatable({ log = function() end, name = "Me", skills = function() return skills end, spell_count = function() return count end },
                  { __index = function() return function() end end })
local combat = include("combat")
local bad = 0
local function expect(got, want, what) print(got == want and "ok   " or "WRONG", what) if got ~= want then bad = bad + 1 end end
local function chest(kind) return { class = 4, subclass = kind, inventory_type = 5, required_level = 40 } end
local function fits(class, level, kind) return combat.fits({ class = class, level = level, items = {} }, chest(kind)) end
expect(fits(2, 48, 4), true, "skills not told yet: by level, as before")
skills = { { id = 414 }, { id = 413 } }
expect(fits(2, 48, 4), false, "a paladin of 48 without plate: no plate")
expect(fits(2, 48, 3), true, "but mail")
skills, count = { { id = 414 }, { id = 413 }, { id = 293 } }, 11
expect(fits(2, 48, 4), true, "plate learned: plate")
expect(fits(2, 48, 3), false, "and mail no more")
skills, count = { { id = 414 } }, 12
expect(fits(3, 45, 3), false, "a hunter of 45 without mail: no mail")
expect(fits(3, 45, 2), true, "but leather")
if bad > 0 then error(bad .. " wrong") end
