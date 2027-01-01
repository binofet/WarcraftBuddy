-- A ride by ship or zeppelin told to the stream (the owner, 27 Dec: "It would be cool to see zeppelin and boat trips").
-- The camera ranking knows the kind "journey". ride.lua asks at the end of every step, whoever rides and what for; lifts
-- and the tram are no rides of ride.lua.
--
--   include("journey").tick(obs, route, how)      -- how: what ride.step answers
--
-- Told in two parts: from the moment we are aboard until shortly before the ship changes the map, and from the other side
-- until we step off. Not from the pier: we wait at the foot of the tower and are on the deck a quarter of a second later,
-- which the picture shows as a jump (the melee lead, Larfay's ride, 28 Dec 01:02:12). Of several aboard one ship only one tells it (a board).
local M = {}

-- true: everybody; or { Name = true, ... }. Else by the client: the zeppelins, looked at on a live ride and right, where it
-- has wb.deck_walk (PR 1891); that one shows the camera its ships, which a client from before PR 1858 does not. A word to a
-- single character goes before that (over_sea.lua): "tell rides on": the zeppelins, for a client between the two; "tell rides
-- all": the boats too, which nobody has seen that way yet; "tell rides off". Kept through a reload, gone with a restart.
M.on = false
M.ZEPPELIN = { [164871] = true, [175080] = true, [176495] = true }
local function wanted(entry)
  if M.on == true or type(M.on) == "table" and M.on[wb.name] then return true end
  local word = memory.tell_rides or rawget(wb, "deck_walk") and "on"
  return word == "all" or word == "on" and M.ZEPPELIN[entry] == true
end
function M.input(text)
  local want = string.match(text, "^tell rides (%a+)$")
  if want ~= "on" and want ~= "all" and want ~= "off" then return false end
  memory.tell_rides = want
  wb.log("rides told to the stream: " .. want)
  return true
end

-- Seconds from the change to the stop, for the stop it goes to: the client's path data, by `wb transport <entry> <ms>` to a
-- tenth of a second (27 Dec). The Purple Princess stays on one map and is set over in the middle of it all the same.
local AFTER = {
  [164871] = { { map = 0, x = 2062, y = 293, s = 33.0 }, { map = 1, x = 1318, y = -4658, s = 23.7 } },         -- The Thundercaller
  [175080] = { { map = 1, x = 1361, y = -4631, s = 40.5 }, { map = 0, x = -12464, y = 232, s = 30.4 } },       -- The Iron Eagle
  [176495] = { { map = 0, x = 2063, y = 235, s = 57.4 }, { map = 0, x = -12407, y = 212, s = 35.9 } },         -- The Purple Princess
  [176231] = { { map = 1, x = -4016, y = -4741, s = 25.5 }, { map = 0, x = -3905, y = -586, s = 30.1 } },      -- The Lady Mehley
  [181646] = { { map = 1, x = 6550, y = 938, s = 23.5 }, { map = 530, x = -4265, y = -11317, s = 37.2 } },     -- Elune's Blessing
  [176310] = { { map = 1, x = 6406, y = 823, s = 28.4 }, { map = 0, x = -8651, y = 1346, s = 29.1 } },         -- The Bravery
  [20808] = { { map = 0, x = -14278, y = 583, s = 25.3 }, { map = 1, x = -1006, y = -3842, s = 30.4 } },       -- The Maiden's Fancy
  [176244] = {},                                                                                               -- Moonspray: no change
}
local BEFORE = 5           -- seconds the first part ends before the change: for the eye, nothing measured
local BOARD = "journey"

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function near(list, dock)          -- the stop by a dock, as ride.lua finds it
  for _, s in ipairs(list or {}) do if s.map == dock.map and apart(s, dock) < 200 then return s end end
end
local function me() return string.lower(wb.name or "") end

-- Somebody else aboard tells it.
local function told(obs, ship, part)
  for _, who in ipairs(wb.posters(BOARD) or {}) do
    local n = who ~= me() and wb.posted(BOARD, who)
    if type(n) == "table" and n.ship == ship and n.part == part and type(n.till) == "number" and n.till > obs.time then return true end
  end
  return false
end

local function over(obs)
  local j = memory.journey
  memory.journey = nil
  if type(j) ~= "table" or not j.till then return end
  wb.post(BOARD, nil)
  if j.till > obs.time then rawget(wb, "show")() end
end

function M.tick(obs, route, how)
  if not rawget(wb, "show") or not obs.time then return end
  if how ~= "riding" then return over(obs) end
  local aboard = wb.riding()
  for _, t in ipairs(wb.transports()) do
    local from, to = near(t.stops, route.from), near(t.stops, route.to)
    if t.map == obs.map and from and to and t.guid == aboard then
      if not wanted(t.entry) then return over(obs) end
      local beyond = obs.map == route.to.map and (route.from.map ~= route.to.map or apart(t, route.to) < apart(t, route.from))
      local part = beyond and "beyond" or "out"
      local j = type(memory.journey) == "table" and memory.journey or {}
      memory.journey = j
      local on = j.seen == obs.tick - 1            -- else what is noted is of a ride broken off
      j.seen = obs.tick
      -- Asked once for each part.
      if j.part == part and j.ship == t.guid and (on or j.till and j.till > obs.time) then return end
      local left = to.arrives_in or 0
      if beyond then
        if (to.leaves_in or 0) < left then return end            -- it lies there: we are stepping off
      else
        local list = AFTER[t.entry]
        local after = near(list, route.to)
        if after then left = left - after.s - BEFORE
        elseif not list then left = from.leaves_in or 0 end      -- a ship not in the list: until it casts off
      end
      if left <= 0 then return end
      j.part, j.ship, j.till = part, t.guid, nil
      if told(obs, t.guid, part) then return end
      j.till = obs.time + left
      wb.post(BOARD, { ship = t.guid, part = part, till = j.till })
      rawget(wb, "show")("journey", left)
      wb.log(string.format("journey: %s, %s, for %.0f s", route.name, part == "out" and "aboard and out" or "on the other side", left))
      return
    end
  end
end

return M
