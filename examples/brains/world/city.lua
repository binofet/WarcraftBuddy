-- A while in the city after the errand (the owner, 31 Dec 2026: "I want to see more people in cities"). 621 different
-- residents were in a capital between 08:00 and 09:00 that day, and half of the visits to a big one were over in two or
-- three minutes: nothing kept them. So who has had business in a capital of its own side and is done with it goes to the
-- inn and passes ten minutes there, once an hour (Thrall's numbers, that day): a chair, the fire, a walk past the bank and
-- the auction house. Where it stands and what it does there is hangout.lua's.
--
--   local city = include("world/city")
--   city.step(obs, walk, o)    -- true when it used the tick. o: free (true: nothing is begun, it may begin now),
--                              -- worked (true: this tick or the last went to an errand)
--   city.on()                  -- at it?
--   city.leave(obs)            -- something better to do
--
-- Elsewhere a tick costs a few comparisons, and hangout.lua is loaded only once somebody stays.
local M = {}

local STAY, EVERY = 600, 3600                            -- seconds
-- The capitals: the innkeeper's place and how far from it the farthest trader stands (published spawn data, rounded up).
-- below: the Undercity only, not the ruins on top of it.
local CITIES = {
  { name = "Stormwind", side = "alliance", map = 0, x = -8867.8, y = 673.7, z = 98, r = 630 },
  { name = "Ironforge", side = "alliance", map = 0, x = -4840.7, y = -857.1, z = 502, r = 470 },
  { name = "Darnassus", side = "alliance", map = 1, x = 10127.9, y = 2224.8, z = 1328.8, r = 590 },
  { name = "the Exodar", side = "alliance", map = 530, x = -3746.4, y = -11696.1, z = -105.8, r = 570 },
  { name = "Orgrimmar", side = "horde", map = 1, x = 1634, y = -4439.4, z = 15.8, r = 460 },
  { name = "the Undercity", side = "horde", map = 0, x = 1635.4, y = 223.3, z = -43, r = 350, below = 0 },
  { name = "Thunder Bluff", side = "horde", map = 1, x = -1300.3, y = 38.5, z = 129.3, r = 430 },
  { name = "Silvermoon", side = "horde", map = 530, x = 9565.7, y = -7222.8, z = 16.4, r = 460 },
}
M.CITIES = CITIES
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }

local function here(obs)
  local side = ALLIANCE[obs.race] and "alliance" or "horde"
  for _, c in ipairs(CITIES) do
    if c.map == obs.map and c.side == side and (obs.x - c.x) ^ 2 + (obs.y - c.y) ^ 2 <= c.r ^ 2 and not (c.below and obs.z > c.below) then return c end
  end
end

function M.on() return type(memory.city) == "table" and memory.city.since ~= nil end

function M.leave(obs)
  local d = memory.city
  if not M.on() then return end
  wb.log(string.format("city: on again from %s after %.0f s", tostring(d.name), obs.time - d.since))
  d.since, d.there, d.worked = nil, nil, nil
  local h = memory.hangout
  if type(h) == "table" and h.sits then
    h.sits = nil
    if wb.stand then wb.stand() end
  end
  include("world/hangout").leave()
end

function M.step(obs, walk, o)
  local d = memory.city
  if not obs.time then return false end
  if M.on() then
    local over = obs.time - d.since
    if over < 0 or over >= STAY or obs.map ~= d.map or #(obs.party or {}) > 0 or obs.in_combat or obs.dead or obs.ghost then
      M.leave(obs)
      return false
    end
    local hangout = include("world/hangout")
    if not d.there then
      local how = walk(obs, d.inn, 8)
      if how ~= "there" and how ~= "stuck" then return true end
      -- There; or no way to it, then where we are. This is the middle of what follows.
      d.there = true
      hangout.leave()
      if type(memory.hangout) == "table" then memory.hangout.base = nil end
      wb.log(string.format("city: in %s, %s", d.name, how == "there" and "at the inn" or "no way to the inn, so here"))
    end
    hangout.step(obs)
    return true
  end
  local c = here(obs)
  if not c then
    if type(d) == "table" then d.worked = nil end
    return false
  end
  if o.worked then
    if type(d) ~= "table" then d = {} memory.city = d end
    d.worked = c.name
  end
  if not o.free or type(d) ~= "table" or d.worked ~= c.name or obs.moving or #(obs.party or {}) > 0 then return false end
  if type(d.last) == "number" and obs.time >= d.last and obs.time - d.last < EVERY then return false end
  d.name, d.map, d.inn, d.since, d.last, d.there = c.name, c.map, { map = c.map, x = c.x, y = c.y, z = c.z }, obs.time, obs.time, nil
  wb.log("city: the errands in " .. c.name .. " are done: some time in town")
  return true
end

return M
