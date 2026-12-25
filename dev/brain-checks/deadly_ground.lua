-- Ground a policy knows as deadly (artisan.deadly) is not gathered on, and no parcel is carried to a mailbox there
-- or in the other side's town. On 24 Dec seven of sixteen deaths at this work were on ground already closed
-- by the resident's own memory, and one at an enemy town's mailbox (a level-65 guard).
local inc = {}
inc.combat = { fight = function() end }
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/" .. n .. ".lua") or loadfile(BRAINS .. "/world/" .. n .. ".lua"))() end
  return inc[n]
end
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local used, kept, ground, boxes = {}, {}, {}, {}
local none = function() end
wb = setmetatable({ name = "Picker", log = none, items = function() return {} end,
  skills = function() return { { id = 182, value = 1, max = 75 }, { id = 171, value = 1, max = 75 } } end,
  use_object = function(g) used[#used + 1] = g return true, 7 end, kept = function() return kept end, keep = function(k) kept = k return true end,
  ground_levels = function(_, x) local g = ground[x] if g then return g, g end end, xp = function() return 0, 1000 end,
  recipes = function() return {} end, services = function() return {} end, sellers = function() return {} end,
  object_spawns = function(entry) return boxes[entry] or {} end }, { __index = function() return none end })
memory = {}
local artisan = include("artisan")
local supply = include("supply")
local tick = 100
local function obs(extra)
  tick = tick + 1
  local o = { tick = tick, time = 1000 + tick / 4, guid = "1", race = 1, level = 40, map = 0, x = 0, y = 0, z = 0, free_slots = 30, money = 9000,
              objects = {}, units = {}, party = {}, items = {}, errands = {}, presses = {} }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
artisan.input("artisan on")
local plant = { objects = { { guid = "n", name = "Peacebloom", ready = true, distance = 2, x = 1, y = 0, z = 0 } } }

-- No policy has said anything: as before.
expect(supply.deadly(obs(), { x = 1, y = 0 }) == false, "with no word from the policy no ground is deadly", "true")
artisan.deadly = function(_, p) return p.x == 1 end
artisan.step(obs())
artisan.step(obs(plant))
expect(#used == 0, "a plant on deadly ground is left standing", #used)
artisan.deadly = function() return false end
artisan.step(obs(plant))
expect(#used == 1, "and picked once the ground is open again", #used)

-- The post: the nearest box stands in the other side's town, a farther one in ours.
local walked
local function go(_, place) walked = place return "going" end
local function post()
  walked = nil
  memory.supply = nil
  local s = supply.own.store()
  s.jobs[1] = { to = "buyer", entry = 118, count = 5, price = 60, at = 0 }
  supply.deliver(obs(), { made = {}, stat = {} }, go)
  return walked and walked.x
end
boxes[32349] = { { x = 100, y = 0, z = 0, distance = 100 }, { x = 900, y = 0, z = 0, distance = 900 } }
expect(post() == 100, "the nearest mailbox is walked to", post())
ground[100] = 65
expect(post() == 900, "not one where guards above us attack: the next", post())
ground[100] = 30
expect(post() == 100, "creatures below us at a box do not close it", post())
artisan.deadly = function(_, p) return p.x == 100 end
expect(post() == 900, "nor is a box on deadly ground walked to", post())
artisan.deadly = nil
if bad > 0 then error(bad .. " wrong") end
