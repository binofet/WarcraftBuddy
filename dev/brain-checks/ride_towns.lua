-- Where a stalled one of the Alliance rides, by alliance.lua's own towns and
-- every boat proven (world/life.lua's choice, world/ride.lua's routes).
local quiet = { __index = function() return function() end end }
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
wb = setmetatable({ name = "Fongor", log = function() end, transports = function() return {} end, posters = function() return {} end }, quiet)
memory = { life = {}, stats = {}, travel = {} }
-- alliance.lua among stand-ins, for the towns it hands to life.decide.
local side
local stand = { life = setmetatable({ decide = function(_, s) side = s end }, quiet),
                class = setmetatable({ taming = function() return false end }, quiet),
                travel = setmetatable({ flying = function() return false end, island = function() return false end }, quiet) }
function include(n) stand[n] = stand[n] or setmetatable({}, quiet) return stand[n] end
assert(loadfile(BRAINS .. "/world/alliance.lua"))()
local towns = decide
-- The real choice.
local inc = {}
function include(n)
  if inc[n] == nil then inc[n] = assert(loadfile(BRAINS .. "/world/" .. n .. ".lua") or loadfile(BRAINS .. "/" .. n .. ".lua"))() end
  return inc[n]
end
local life, ride = include("life"), include("ride")
ride.allow, ride.side = true, "alliance"
for _, r in ipairs(ride.ROUTES) do r.proven = true end
local places = { Goldshire = { 0, -9465, 65 }, Kharanos = { 0, -5605, -480 }, Thelsamar = { 0, -5378, -2974 }, Dolanaar = { 1, 9823, 966 }, ["Azure Watch"] = { 530, -4185, -12510 } }
local function goes(from, level)
  local p = places[from]
  local obs = { tick = 1001, time = 100250, map = p[1], x = p[2], y = p[3], z = 0, level = level, units = {}, objects = {}, items = {}, quests = {},
                party = {}, presses = {}, errands = {}, auras = {} }
  memory = { life = {}, stats = {}, travel = {} }
  towns(obs)
  if not side or #side.hubs < 4 then error("no towns from alliance.lua") end
  local to = life.worked_out(obs, side, true)
  return to and to.name
end
for _, c in ipairs({ { "Goldshire", 6 }, { "Goldshire", 8 }, { "Goldshire", 11 }, { "Azure Watch", 8 }, { "Dolanaar", 8 }, { "Dolanaar", 15 },
                     { "Kharanos", 8 }, { "Thelsamar", 15 }, { "Goldshire", 15, "Auberdine" }, { "Azure Watch", 15, "Auberdine" }, { "Azure Watch", 23, "Darkshire" } }) do
  local got = goes(c[1], c[2])
  expect(got == c[3], string.format("%s at %d: %s", c[1], c[2], c[3] and "to " .. c[3] or "no ride"), got)
end
if bad > 0 then error(bad .. " wrong") end
