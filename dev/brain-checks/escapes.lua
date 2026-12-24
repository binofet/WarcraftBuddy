-- Every spell a class flees with (its M.escape, and the warlock's fear()) is in
-- errands.ESCAPES, so the trainer counts it worth learning from a thin purse.
-- run.sh puts FOUND above this: { {class, spell name}, ... } read from classes/*.lua.
local inc = {}
function include(n)
  if inc[n] == nil then
    local f = loadfile(BRAINS .. "/world/" .. n .. ".lua") or assert(loadfile(BRAINS .. "/" .. n .. ".lua"))
    inc[n] = f()
  end
  return inc[n]
end
memory = {}
wb = setmetatable({ log = function() end }, { __index = function() return function() end end })
local errands = include("errands")
local bad = 0
assert(#FOUND >= 15, "too few escape spells found in the class files: " .. #FOUND)
for _, f in ipairs(FOUND) do
  if not errands.ESCAPES[f[2]] then print("WRONG", f[1], f[2], "not in errands.ESCAPES") bad = bad + 1 end
end
for _, name in ipairs({ "Ghost Wolf", "Earthbind Totem", "Blink" }) do
  if not errands.ESCAPES[name] then print("WRONG", name, "missing") bad = bad + 1 end
end
print(bad == 0 and "ok" or "WRONG", "escape spells of every class in errands.ESCAPES")
if bad > 0 then error("failed: " .. bad) end
