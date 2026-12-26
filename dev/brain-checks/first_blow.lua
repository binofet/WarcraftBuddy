-- Who begins a fight between players (world/pvp.lua): the log says it, and one of a company on its
-- way to a dungeon never does.
local company, said, fights = false, {}, 0
local inc = { class = { avoided = function() return false end, fight = function() fights = fights + 1 return true end },
              company = { on = function() return company end } }
function include(n) return assert(inc[n], n) end
memory = {}
wb = { log = function(t) said[#said + 1] = t end, stop_attack = function() end, move_to = function() return true end }
local pvp = assert(loadfile(BRAINS .. "/world/pvp.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local tick = 0
local function meet(on_us, level)
  tick = tick + 1
  return pvp.step({ tick = tick, x = 0, y = 0, z = 0, level = 20, health = 500, max_health = 500, in_combat = on_us, party = {},
    units = { { guid = "p" .. (level or 20), is_player = true, hostile = true, dead = false, level = level or 20, health = 500, max_health = 500,
                distance = 20, x = 20, y = 0, targeting_me = on_us } } })
end
expect(meet(false) and fights == 1 and #said == 1 and said[1]:find("we begin", 1, true), "alone, of our own level: fought, and said that we begin", said[1])
meet(false)
expect(#said == 1, "said once", #said)
meet(true, 21)
expect(said[2] and said[2]:find("it is on us", 1, true), "one that has struck us: said so", said[2])
company, fights = true, 0
expect(meet(false, 19) == false and fights == 0, "in a company: not begun", fights)
expect(meet(true, 19) and fights == 1, "in a company, struck: fought", fights)
if bad > 0 then error(bad .. " wrong") end
