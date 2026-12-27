-- The place a search looks at next is kept from tick to tick; one chosen round another place is not walked, nor flown, to
-- for this search (world/quest.lua M.explore; Lalhil between Redridge and Duskwood, 27 Dec).
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad, said = 0, {}
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = {}
wb = setmetatable({ name = "Lalhil", log = function(t) said[#said + 1] = t end, spawns = function() return {} end }, { __index = function() return function() end end })
local quest = include("quest")
local asked = {}
local function go(_, p) asked[#asked + 1] = p return "going" end
local function at(t, x, y) return { tick = t, map = 0, x = x, y = y, z = 0, level = 28, moving = true, move_remaining = 50, units = {}, objects = {}, party = {}, items = {}, quests = {}, presses = {}, auras = {} } end
local duskwood, redridge = { map = 0, x = -10516, y = -1263 }, { map = 0, x = -9435, y = -2239 }
local function far(p, a) return math.sqrt((p.x - a.x) ^ 2 + (p.y - a.y) ^ 2) end
quest.explore(at(1, -10516, -1263), go, duskwood, 220)
quest.explore(at(2, -10516, -1263), go, duskwood, 220)
local first = asked[#asked]
expect(first and far(first, duskwood) <= 220, "a search in Duskwood: a place in its ring", first and first.x)
quest.explore(at(3, -10500, -1250), go, duskwood, 220)
expect(asked[#asked] == first and #said == 0, "the same search: on to the same place", #said)
quest.explore(at(4, -10500, -1250), go, duskwood, 380)
expect(asked[#asked] == first and #said == 0, "its ring grown: still", #said)
local n = #asked
for t = 5, 12 do quest.explore(at(t, -9435, -2239), go, redridge, 220) end
local out
for i = n + 1, #asked do if far(asked[i], redridge) > 220 then out = asked[i] end end
expect(#asked > n and not out, "a search in Redridge: only places in its own ring", out and out.x or #asked - n)
expect(#said == 1 and said[1]:find("of another search", 1, true), "said, once", #said)
if bad > 0 then error(bad .. " wrong") end
