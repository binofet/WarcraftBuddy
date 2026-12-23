-- talents.lua: a tank and a healer fill their own trees, everyone else the
-- damage tree, and a reset clears what was given up before.
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local points, asked = 51, nil
wb = setmetatable({ talent_points = function() return points end, learn_talent = function(id) asked = id end,
  talents = function()
    local t = {}
    for tab = 1, 3 do for row = 0, 2 do t[#t + 1] = { id = tab * 10 + row, tab = tab, row = row, col = 0, rank = 0, max_rank = 5, requires = 0, requires_ranks = 0 } end end
    return t
  end }, { __index = function() return function() end end })
local function first(class, role)
  local talents = assert(loadfile(BRAINS .. "/talents.lua"))()
  memory, asked, talents.role = {}, nil, role
  talents.spend({ class = class, tick = 100 })
  return asked and math.floor(asked / 10), talents
end
expect(first(1) == 1, "a warrior fills Arms", first(1))
expect(first(1, "tank") == 3, "a warrior who tanks, Protection", first(1, "tank"))
expect(first(11, "tank") == 2, "a druid who tanks, Feral", first(11, "tank"))
expect(first(11, "healer") == 3, "a druid who heals, Restoration", first(11, "healer"))
expect(first(5, "healer") == 2, "a priest who heals, Holy", first(5, "healer"))
expect(first(8, "damage") == 3, "a mage stays Frost", first(8, "damage"))
local _, talents = first(1, "tank")
memory.talent_banned, memory.talent_last = { [30] = true }, { id = 30, points = 0, tries = 3 }
asked = nil
talents.spend({ class = 1, tick = 200 })
expect(asked == 30, "after a reset nothing is given up any more", asked)
if bad > 0 then error("failed: " .. bad) end
