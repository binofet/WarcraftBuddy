-- raid/fire.lua: a piece against fire goes on where we live longer in it, never for an epic, another kind or a weapon.
local list, put = {}, nil
local facts = {
  [1] = { subclass = 1, resist = { 0, 15 }, stats = { [6] = 5 } },            -- boots, 15 fire
  [2] = { subclass = 1, resist = {}, stats = { [7] = 5 } },                   -- boots, 5 stamina
  [3] = { subclass = 1, resist = {}, stats = { [7] = 60 } },                  -- boots, 60 stamina
  [4] = { subclass = 2, resist = {}, stats = {} },                            -- leather boots
}
function include(n)
  if n == "camp" then return { holdings = function() return list end } end
  if n == "combat" then return { fits = function() return true end } end
  error("unexpected include " .. n)
end
wb = { item = function(e) return facts[e] end, log = function() end, equip = function(g, s) put = g .. " " .. s end }
local M = assert(loadfile(BRAINS .. "/raid/fire.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function try(worn, quality, n)
  memory, put = memory or {}, nil
  list = { { guid = "w", entry = worn, worn = true, slot = 7, inventory_type = 8, quality = quality or 3 }, { guid = "f", entry = 1, inventory_type = 8, quality = 3 } }
  return M.dress({ max_health = 4000 })
end
memory = {} expect(try(2) and put == "f 7" and memory.fire_kept[8], "fifteen against fire for five stamina", put)
expect(try(2) and try(2) and not try(2), "refused three times, left")
memory = {} expect(not try(3), "not for sixty stamina")
expect(not try(2, 4), "an epic stays on")
expect(not try(4), "leather is not changed for cloth")
M.off() expect(memory.fire_kept == nil, "where nothing burns the usual choice is back")
if bad > 0 then error(bad .. " wrong") end
