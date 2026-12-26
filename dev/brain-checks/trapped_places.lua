-- Ground with no way off (travel.lua, trapped): stuck three times at one place
-- in half an hour, and home by hearthstone. Several places are counted at once:
-- Caldan was stuck in turn at two ends of one shelf (25 Dec, from 22:59).
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
local casts, cooling = 0, 0
wb = setmetatable({ name = "Caldan", log = function() end, cooldown = function() return cooling end,
  use_item = function() casts = casts + 1 end }, { __index = function() return function() end end })
local travel = include("travel")
local bad = 0
local function expect(ok, what, got) print(ok and "ok" or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function stuck(s, t, x, y, map)
  return travel.trapped({ map = map or 0, x = x, y = y, z = 321, tick = t, level = 39, race = 1, in_combat = false, units = {}, objects = {},
                          items = { { entry = 6948, guid = "stone", count = 1 } } }, s)
end
local EAST, WEST = { -6042, -3126 }, { -6103, -3150 }
local s = {}
local how = {}
for i = 0, 2 do
  how[#how + 1] = stuck(s, 1000 + i * 960, EAST[1], EAST[2]) and "home" or "no"
  if casts == 0 then how[#how + 1] = stuck(s, 1100 + i * 960, WEST[1], WEST[2]) and "home" or "no" end
end
expect(table.concat(how, " ") == "no no no no home" and casts == 1, "two places 65 yd apart in turn: home at the third time at one", table.concat(how, " "))
expect(s.traps == nil, "and all counts begin anew")

casts, s = 0, {}
for i = 0, 9 do stuck(s, 1000 + i * 960, i * 100, 0) end
expect(casts == 0 and #s.traps <= 4, "ten different places: no reason to go, and four kept", casts .. " " .. #(s.traps or {}))
s = {}
for i = 0, 5 do stuck(s, 1000 + i * 7300, EAST[1], EAST[2]) end
expect(casts == 0, "one place, but half an hour apart: no", casts)
s = {}
stuck(s, 1000, 10, 10, 0) stuck(s, 1100, 10, 10, 1) stuck(s, 1200, 10, 10, 0)
expect(casts == 0, "the same spot on another map is another place", casts)
s, cooling = {}, 100
for i = 0, 3 do stuck(s, 1000 + i * 500, EAST[1], EAST[2]) end
expect(casts == 0, "the stone not ready: not used", casts)
cooling = 0
expect(stuck(s, 3000, EAST[1], EAST[2]) and casts == 1, "ready: at the next time stuck", casts)
expect(pcall(stuck, { traps = "x", trap = { x = 1, y = 1, n = 2, at = 1 } }, 5000, 1, 1) and pcall(stuck, { traps = { 3, { x = "a" } } }, 5000, 1, 1), "a memory of another shape: no error")
if bad > 0 then error(bad .. " wrong") end
