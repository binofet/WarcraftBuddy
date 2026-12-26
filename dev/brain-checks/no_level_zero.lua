-- Beaten by lone creatures, one pulls lower ones, but never only what does not exist:
-- there is nothing under level 1 (world/quest.lua, reach).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
wb = setmetatable({ name = "Ann" }, { __index = function() return function() end end })
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local quest = include("quest")
-- level, times beaten, pulls up to
for _, case in ipairs({ { 1, 1, 1 }, { 1, 2, 1 }, { 1, 3, 1 }, { 2, 3, 1 }, { 3, 3, 1 }, { 10, 1, 10 }, { 10, 3, 8 } }) do
  memory = { quest = { beaten = case[2] } }
  local got = quest.reach({ level = case[1] })
  expect(got == case[3], "level " .. case[1] .. ", beaten " .. case[2] .. " times: pulls up to " .. case[3], got)
end
if bad > 0 then error(bad .. " wrong") end
