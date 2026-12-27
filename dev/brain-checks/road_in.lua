-- A town with a `road` (world/life.lua to_town; Shadowprey Village, 27 Dec): from further off than the road lies one
-- walks to the road first, then on; nobody turns back to it from within, and nobody walks to it who can fly there.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
memory = { life = {}, stats = { stuck = 0, idle = 0 } }
wb = setmetatable({ name = "Laxhil", log = function() end, kept = function() return {} end, keep = function() end, transports = function() return {} end,
                    posters = function() return {} end, posted = function() return {} end }, { __index = function() return function() end end })
local life, travel = include("life"), include("travel")
local to, answer, flies = nil, "going", false
travel.to = function(_, p) to = p return answer end
travel.reaches = function() return flies end
assert(loadfile(BRAINS .. "/world/horde.lua"))()
local hub
for _, h in ipairs(include("ride").stones) do if h.name == "Shadowprey Village" then hub = h end end
local function at(x, y, map) return { tick = 100, time = 25, map = map or 1, x = x, y = y, z = 0, level = 33, units = {}, objects = {}, party = {}, quests = {}, items = {}, auras = {} } end
local function name() return to == hub.road and "road" or to == hub and "town" or "?" end
expect(hub.road and hub.road.map == 1, "Shadowprey Village has its road")
life.to_town(at(-1840, -100), hub)
expect(name() == "road", "from Mulgore: to the road first", name())
life.to_town(at(-1177, 618), hub)
expect(name() == "road", "from the ledge: to the road", name())
answer = "there"
expect(life.to_town(at(-25, 1762), hub) == "there" and name() == "town", "at the road: on to the village", name())
answer = "going"
life.to_town(at(100, 1700), hub)
expect(name() == "town", "the road winds away from it: not turned back", name())
life.to_town(at(-1500, 2900), hub)
life.to_town(at(-1840, -100), hub)
expect(name() == "road", "another day, from Mulgore again: by the road again", name())
memory.life = {}
life.to_town(at(-1500, 2000), hub)
expect(name() == "town", "already in Desolace: straight on", name())
flies = true
life.to_town(at(-1840, -100), hub)
expect(name() == "town", "a flight path of ours goes there: no walk to the road", name())
flies, answer = false, "stuck"
life.to_town(at(-1840, -100), hub)
expect(name() == "town", "no way to the road: straight on, as before", name())
answer = "going"
life.to_town(at(2000, 0, 0), hub)
expect(name() == "town", "on another map the road says nothing", name())
life.to_town(at(-1840, -100), { name = "Elsewhere", map = 1, x = 2000, y = 0, z = 0 })
expect(to.name == "Elsewhere", "a town without a road: as before", to.name)
if bad > 0 then error(bad .. " wrong") end
