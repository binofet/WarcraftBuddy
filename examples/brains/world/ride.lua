-- A ride on a scheduled transport (a zeppelin or a boat) from one dock to
-- another: walk to the dock, wait for the transport that is docked there and
-- stops at the far dock, step aboard, ride, step off at the far dock.
--
--   local ride = include("ride")
--   local route = ride.route(obs, to[, trial]) -- to a map number or a place {map,x,y}; or nil
--                                              (trial: unproven routes too, for an ordered ride)
--   ride.step(obs, route, walk)                -- "going", "waiting", "riding", "there" or "failed"
--
-- Routes are data (ride.ROUTES): two docks, each where one waits on the tower,
-- beside the zeppelin master. Each route runs both ways. The transport itself is
-- found by what wb.transports() says of it, not by its entry: docked (waiting),
-- within boarding reach, and with a stop near the far dock.
--
-- Off unless ride.allow names the character (ride.allow = { Dunbel = true }) or
-- ride.allow is true: the first rides are watched.

local M = {}

-- Where one steps onto a zeppelin, in the ship's own frame: two steps inside the opening of its rail, one on each side (all
-- three are one model; the melee lead, 28 Dec, from the collision models and the stops in the client's data). A dock's
-- `gate`: the place on the platform 1.5 yd before its edge, which reaches into that opening while the ship lies there.
-- `cross`: the way to it from the other side, round the deckhouse and clear of the crew. `sill`: the edge of the deck in the
-- opening, where a boat's rail leaves less room.
local PORT = { -5.0, -2.0, -17.8, cross = { { 1.5, -12.0, -17.9 }, { 1.5, -4.0, -17.9 } } }
local STARBOARD = { -5.0, -14.0, -17.8, cross = { { 1.5, -4.0, -17.9 }, { 1.5, -12.0, -17.9 } } }
-- The boats likewise, of two builds; there the place on the pier is about 1 yd before its edge.
-- Across clear of mast, hatches and cabin; on the elves' boat it is a straight line. Two of the
-- Lady Mehley's sailors walk about on her way across: one may now and then be passed through.
local HUMAN_PORT = { -1.0, 9.0, 6.1, sill = { -1.0, 12.9, 5.9 }, cross = { { -5.0, -6.0, 6.1 }, { -5.0, 6.0, 6.1 } } }          -- The Lady Mehley
local HUMAN_STARBOARD = { -1.0, -9.0, 6.1, sill = { -1.0, -12.9, 5.9 }, cross = { { -5.0, 6.0, 6.1 }, { -5.0, -6.0, 6.1 } } }
local BRAVERY_PORT = { -3.5, 9.0, 6.1, sill = { -3.5, 12.9, 5.8 } }      -- The Bravery: beside the sailor who stands 1.2 yd from HUMAN_PORT
local ELF_PORT = { 3.0, 8.5, 5.0, sill = { 3.0, 10.4, 5.15 }, cross = {} }                                                     -- Elune's Blessing
local ELF_STARBOARD = { 3.0, -8.5, 5.0, sill = { 3.0, -10.4, 5.15 }, cross = {} }

local ASTRANAAR = { name = "Astranaar", map = 1, x = 2828, y = -284, z = 107 }
M.ROUTES = {
  -- proven: the ways ridden once by order through this file and watched
  -- (Thrall): true for both, or "a" or "b" for the one leaving that end. Only
  -- a proven way is taken of a character's own accord, the rest only by the
  -- "ride" input; a way becomes proven only by a PR after its watched ride.
  -- side: "horde", "alliance" or "both" (a neutral boat, Ratchet-Booty Bay),
  -- matched against ride.side, set by the policy. Every route has one; a
  -- route of another side, or of none, is never taken, even by order
  -- (Muradin's Elntok, allowed to ride, set off for the zeppelin).
  { name = "Undercity-Orgrimmar zeppelin", proven = true, side = "horde",
    a = { map = 0, x = 2064, y = 289, z = 97, at = "Zapetta's tower in Tirisfal",
      gate = { x = 2066.8, y = 290.2, z = 97.0, deck = PORT, seen = true, walked = true } },
    b = { map = 1, x = 1331, y = -4649, z = 54, at = "Frezza's tower in Orgrimmar",
      gate = { x = 1319.1, y = -4652.9, z = 53.9, deck = PORT, seen = true, walked = true } } },
  -- Spots on the decks, stood on by Muradin's aw (Elntok rode it by hand,
  -- 23 Dec, 04:05-04:07); the boat (176231) stops 11 and 14 yd off. Proven both
  -- ways by Thrall (#225): Theramore to Menethil by Elntok's ordered ride,
  -- 04:19-04:20; Menethil to Theramore by Elntok's ordered ride, 04:30-04:34
  -- (boarded 04:32:29 first try, off at 613/613), watched as Thrall asked.
  { name = "Menethil-Theramore boat", proven = true, side = "alliance",
    a = { map = 0, x = -3896.0, y = -596.4, z = 5.6, at = "the Menethil pier",
      gate = { x = -3897.4, y = -598.0, z = 5.5, deck = HUMAN_PORT } },
    b = { map = 1, x = -4006.6, y = -4730.7, z = 5.5, at = "the Theramore pier",
      gate = { x = -4006.4, y = -4730.0, z = 5.3, deck = HUMAN_STARBOARD } } },
  -- The Draenei's way off their islands (181646; a loop of 240 s, a minute at
  -- each end). The pier spots are from the navigation data, 15 yd from where the
  -- ship stops, a whole walk to each. Proven both ways by Elngor's ordered rides,
  -- 25 Dec 09:37-09:41, first try at each pier, watched by the Alliance lead.
  { name = "Azuremyst-Auberdine boat", proven = true, side = "alliance",
    a = { map = 530, x = -4265.0, y = -11332.2, z = 5.9, at = "the Azuremyst pier",
      gate = { x = -4261.0, y = -11328.4, z = 5.8, deck = ELF_STARBOARD } },
    b = { map = 1, x = 6544.7, y = 924.3, z = 6.2, at = "the Auberdine pier", round = ASTRANAAR,
      gate = { x = 6544.3, y = 928.0, z = 6.0, deck = ELF_PORT } } },
  -- And on to the Eastern Kingdoms (176310; a loop of 234 s), from another pier
  -- a short walk off. Measured the same way. Proven both ways by Elngor's
  -- ordered rides, 25 Dec 09:59-10:04, the first after 76 s of waiting.
  { name = "Auberdine-Stormwind boat", proven = true, side = "alliance",
    a = { map = 1, x = 6420.4, y = 822.8, z = 6.2, at = "the Auberdine south pier", round = ASTRANAAR,
      gate = { x = 6420.9, y = 822.1, z = 5.8, deck = BRAVERY_PORT } },
    b = { map = 0, x = -8650.2, y = 1331.0, z = 5.6, at = "the Stormwind Harbor pier",
      gate = { x = -8641.7, y = 1334.2, z = 5.7, deck = BRAVERY_PORT } } },
  -- To the south of the Eastern Kingdoms, which nobody reaches on foot from the
  -- Undercity: by Grom'gol to Stranglethorn, Westfall and the Deadmines. The spots
  -- are the zeppelin masters', the stops 13 to 28 yd from them by the client's path
  -- data; each tower has two zeppelins, told apart by where they stop. Proven both
  -- ways by Dunbel's ordered rides, 26 Dec 06:08-06:21: every one boarded at the
  -- first try and set down on the spot; the rides took 118 to 138 s, the longest
  -- wait was 134 s.
  { name = "Orgrimmar-Grom'gol zeppelin", proven = true, side = "horde",
    a = { map = 1, x = 1354.0, y = -4642.6, z = 53.6, at = "Snurk's side of the tower in Orgrimmar",
      gate = { x = 1362.4, y = -4636.3, z = 53.9, deck = PORT, seen = true, walked = true } },
    b = { map = 0, x = -12441.3, y = 215.0, z = 31.3, at = "Nez'raz's side of the tower at Grom'gol",
      gate = { x = -12450.9, y = 218.9, z = 31.6, deck = STARBOARD, seen = true, walked = true } } },
  { name = "Undercity-Grom'gol zeppelin", proven = true, side = "horde",
    a = { map = 0, x = 2054.6, y = 241.7, z = 99.9, at = "Hin Denburg's side of the tower in Tirisfal",
      gate = { x = 2058.0, y = 237.8, z = 99.8, deck = PORT } },
    b = { map = 0, x = -12417.8, y = 208.3, z = 31.3, at = "Squibby's side of the tower at Grom'gol",
      gate = { x = -12408.2, y = 206.8, z = 31.6, deck = PORT } } },
}

M.allow = M.allow or {}
M.side = M.side           -- "horde" or "alliance": set by the policy; unset takes only "both"

-- The furthest the walks at both ends of a ride may come to, straight lines
-- added, for a ride of our own accord. The Horde's longest that serves is
-- Hammerfall to Freewind Post, 12,000 yd; from Elwynn or Loch Modan by Theramore
-- to Auberdine it is 17,300 and 14,500 (while no other boat is proven).
local WALKS = 12500

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Places to walk by when a tower lies beyond one route (horde.lua: the hubs).
M.stones = M.stones or {}
local SPAN = 3000      -- Under six tiles of 533 yd: the longest route the harness plans.
local function within_span(a, b) return math.abs(a.x - b.x) < SPAN and math.abs(a.y - b.y) < SPAN end
local function stone_for(obs, to)
  local best, cost
  for _, st in ipairs(M.stones) do
    if st.map == obs.map and within_span(obs, st) and within_span(st, to) then
      local c = apart(obs, st) + apart(st, to)
      if not best or c < cost then best, cost = st, c end
    end
  end
  return best
end
M.stone_for = stone_for
-- Another way round when the straight one is refused: by a place nearer the
-- dock than we are, yet well off both, so that it is another way. From Tarren
-- Mill the straight way to Zapetta's tower runs through ground of level 34 to 41
-- and is not taken; by the Sepulcher there is one (nine refusals of nine, hw,
-- 25 Dec 05:17-09:26, half an hour lost to each).
local function way_round(obs, to)
  local best, cost
  for _, st in ipairs(M.stones) do
    if st.map == obs.map and within_span(obs, st) and within_span(st, to) and apart(obs, st) > 500 and
       apart(st, to) > 500 and apart(st, to) < apart(obs, to) then
      local c = apart(obs, st) + apart(st, to)
      if not best or c < cost then best, cost = st, c end
    end
  end
  -- Nothing nearer: by the dock's own `round`, where the land lets one through at all. From Felwood and Winterspring no way
  -- leads straight down to Auberdine: it ends at a cliff, 6282 -573, 1,477 yd short. By Astranaar it is whole (6,259 and
  -- 4,452 yd; the path data). Bargor and Sorsyn, both 58, stood at that cliff on 1 Jan 2027.
  if not best and to.round and to.round.map == obs.map and apart(obs, to.round) > 500 then best = to.round end
  return best
end

local function store()
  memory.ride = memory.ride or {}
  return memory.ride
end

-- The Eastern Kingdoms are two lands to one on foot: from Elwynn no whole way
-- north was found, nor from Loch Modan or Dun Morogh south to Stormwind (the
-- Alliance lead's routes on the navigation data, 25 Dec; no proof there is
-- none). The line runs through the Burning Steppes. A dock is of use only from
-- its own side, and only for a place on it. So with Teldrassil and the rest of
-- Kalimdor: an island (Darkshore's dry land ends at x 8055, Rut'theran's boat
-- stops at 8534). Without it those of 5 to 11 stalled in Goldshire or Azure
-- Watch rode for Dolanaar and would have stood in Auberdine (Muradin's trial
-- of worked_out with every boat proven, 25 Dec).
local LINE = { [0] = -8000, [1] = 8300 }
-- Map 530: the draenei's isles, Quel'Thalas and Outland, by the empty gaps in the spawn data (resident.lua, land). From
-- Outland the pier on Azuremyst was a way off for whoever asks for a map and no place.
local function isle(y) return y < -9289 and 1 or y < -2771 and 2 or 3 end
function M.other_land(dock, p)
  if dock.map == 530 and p.map == 530 and dock.y and p.y then return isle(dock.y) ~= isle(p.y) end
  local line = dock.map == p.map and LINE[dock.map]
  return line ~= nil and line ~= false and p.x ~= nil and (dock.x < line) ~= (p.x < line)
end

function M.allowed()
  return M.allow == true or (type(M.allow) == "table" and M.allow[wb.name] == true)
end

-- A route (from, to) from this map toward `to`: a map number (the nearest
-- dock leaving for that map), or a place { map, x, y } (the route whose far dock
-- lies nearest it). A route may stay on one map (Rut'theran-Auberdine, both on
-- Kalimdor): to a place, taken only when the ride brings us nearer it than we
-- stand; to a map number, never. Several routes may join two maps (Theramore
-- to Menethil, Auberdine to Stormwind): the far dock nearest the place wins.
function M.route(obs, to, trial)
  if not (wb.transports and wb.board and wb.alight and wb.riding) then return nil end
  local place = type(to) == "table" and to or nil
  local to_map = place and place.map or to
  local best, least
  for _, r in ipairs(M.ROUTES) do
    local ours = r.side == "both" or (r.side ~= nil and r.side == M.side)
    for _, way in ipairs(ours and { { r.a, r.b, "a" }, { r.b, r.a, "b" } } or {}) do
      local from, far = way[1], way[2]
      if (r.proven == true or r.proven == way[3] or trial) and from.map == obs.map and far.map == to_map and
         (trial or not (M.other_land(from, obs) or place and M.other_land(far, place))) then
        local cost = apart(obs, from) + (place and apart(far, place) or 0)
        local same = from.map == far.map
        if (not same or (place and cost < apart(obs, place))) and (trial or not place or cost <= WALKS) and (not best or cost < least) then
          best, least = { name = r.name, from = from, to = far }, cost
        end
      end
    end
  end
  return best
end

-- The docked transport within reach that stops by `to`.
local function docked(obs, to)
  for _, t in ipairs(wb.transports()) do
    if t.waiting and t.map == obs.map and apart(t, obs) < 75 then
      for _, stop in ipairs(t.stops or {}) do
        if stop.map == to.map and apart(stop, to) < 200 then return t end
      end
    end
  end
end

-- After a failed ride none is chosen for half an hour: asked before the choice.
-- Dunzin's was made anew on each tick from 09:32, 1,047 lines in six minutes.
function M.resting(obs)
  local till = memory.ride and memory.ride.failed_till
  return till ~= nil and obs.tick < till and till - obs.tick <= 7200
end

-- We wait at the dock's `gate`, board into the opening of the rail and step off to the gate, where that has been `seen` to be
-- right: the Thundercaller's two (Kissyn, 28 Dec 01:28 to 01:32) and the Iron Eagle's (Sirnus, 02:05 to 02:08), looked at in a
-- client by the melee lead. At the others only
-- one told "on deck" (over_sea.lua), until a passenger has got across there. (Without a gate wb.board puts us beside one of
-- the crew, and that was the galley of the Bravery.) Memory may hold a dock from before this rule: one without a gate.
local function gate(dock)
  local g = dock.gate
  return type(g) == "table" and type(g.deck) == "table" and (g.seen or memory.on_deck == true) and g or nil
end

-- On foot aboard, over the deck and ashore, as a player goes, where the client can (wb.deck_walk, PR 1891) where
-- the walk has been looked at (`walked`: Kissyn, 28 Dec 01:52 to 01:54, and Sirnus) or for one told "on deck": each answers
-- like the plain call, or nil when there is no such way and the plain call is to be used.
local function flat(out, p) out[#out + 1], out[#out + 2], out[#out + 3] = p[1], p[2], p[3] end
local function on_foot(g) return g and (g.walked or memory.on_deck == true) and rawget(wb, "deck_walk") and rawget(wb, "deck") and rawget(wb, "deck_offset") end
local function walk_aboard(obs, t, by)
  if not on_foot(by) or apart(obs, by) > 2 then return nil end
  local x, y, z = wb.deck_offset(t.guid, obs.x, obs.y, obs.z)
  if not x then return nil end
  local way = { x, y, z }
  if by.deck.sill then flat(way, by.deck.sill) end
  flat(way, by.deck)
  return wb.board(t.guid, unpack(way))
end
-- Where on deck we are for the far dock: "there" in its opening, "across" in the one we came in by, on the other side with a
-- known way over; nil: elsewhere.
local AT = 3               -- yards: the two openings of a deck lie 12 and more apart, the walk ends on the spot itself
local function on_deck(route, to)
  local x, y = wb.deck()
  local function by(d) return x and math.sqrt((x - d[1]) ^ 2 + (y - d[2]) ^ 2) <= AT end
  if by(to.deck) then return "there" end
  local from = gate(route.from)
  return from and to.deck.cross and by(from.deck) and "across" or nil
end
local function walk_ashore(route, to, guid)
  if not on_foot(to) then return nil end
  local place = on_deck(route, to)
  local x, y, z = wb.deck_offset(guid, to.x, to.y, to.z)
  if not place or not x then return nil end
  local way = {}
  if place == "across" then for _, p in ipairs(to.deck.cross) do flat(way, p) end end
  flat(way, to.deck)
  if to.deck.sill then flat(way, to.deck.sill) end
  flat(way, { x, y, z })
  return wb.alight(to.x, to.y, to.z, unpack(way))
end

local lifts                -- loaded from the dungeon folder too, as journey.lua below
local function on_a_lift(obs, guid)
  for _, t in ipairs(wb.transports()) do
    if t.guid == guid and t.lift then
      if not lifts then
        local ok, found = pcall(include, "lifts")
        lifts = ok and type(found) == "table" and found.aboard and found or include("world/lifts")
      end
      lifts.aboard(obs)
      return true
    end
  end
  return false
end

local function step(obs, route, walk)
  local r = store()
  if r.failed_till and obs.tick < r.failed_till then return "failed" end
  if r.name ~= route.name or r.to_map ~= route.to.map then
    r.name, r.to_map, r.stage, r.since, r.tries = route.name, route.to.map, "going", obs.tick, 0
    r.round, r.rounded, r.foot, r.no_gate = nil, nil, nil, nil
  end
  local riding = wb.riding()
  -- A lift on the way to the dock carries us too, and is no ship: two residents stood on the Great Lift for hours, taken for
  -- riding (28 Dec, the residents' lead). Off it at a landing, then on.
  if riding and on_a_lift(obs, riding) then return "going" end
  if riding then
    if r.stage ~= "riding" then
      r.stage, r.since, r.sailed, r.around = "riding", obs.tick, nil, nil
      wb.log(string.format("aboard the %s at %d %.0f %.0f %.0f", route.name, obs.map, obs.x, obs.y, obs.z))
    end
    if rawget(wb, "deck") and select(4, wb.deck()) then return "riding" end            -- on the way aboard, across or ashore: a stop would end it
    if obs.moving then wb.stop() end
    -- Over the deck while it still sails, once the map has changed (which would end a walk): it lies there a minute, but so
    -- we stand at the opening when it comes to rest.
    local off = obs.map == route.to.map and route.from.map ~= route.to.map and gate(route.to)
    if on_foot(off) and not r.crossed and on_deck(route, off) == "across" then
      r.crossed = true
      local way = {}
      for _, p in ipairs(off.deck.cross) do flat(way, p) end
      flat(way, off.deck)
      local ok, why = wb.deck_walk(unpack(way))
      wb.log("over the deck of the " .. route.name .. (ok and "" or (": refused, " .. tostring(why))))
      if ok then return "riding" end
    end
    -- At the far dock: step off onto the tower.
    if obs.map == route.to.map and apart(obs, route.to) < 80 then
      for _, t in ipairs(wb.transports()) do
        if t.guid == riding and t.waiting then
          local at = gate(route.to) or route.to
          local ok, why
          -- On foot once; whatever comes in its way, the plain step after that.
          if at.deck and not r.ashore then r.ashore = true ok, why = walk_ashore(route, at, riding) end
          if ok == nil then ok, why = wb.alight(at.x, at.y, at.z) end
          if obs.tick - (r.alight_said or -999) > 20 then
            r.alight_said = obs.tick
            wb.log("stepping off at " .. route.to.at .. (ok and "" or (": refused, " .. tostring(why))))
          end
        end
      end
    end
    -- One full round and still aboard: off where we came on, by the plain step, and choose anew. Naxfay (28 Dec, 02:19) stood
    -- on the deck here and not at the server's: the ship went over the sea and back 33 times and took nobody along.
    for _, t in ipairs(wb.transports()) do
      if t.guid == riding then
        if not t.waiting or t.map and t.map ~= obs.map or obs.map ~= route.from.map or apart(t, route.from) >= 80 then r.sailed = true
        elseif r.sailed and r.stage == "riding" then
          local at = gate(route.from) or route.from
          local ok, why = wb.alight(at.x, at.y, at.z)
          if obs.tick - (r.alight_said or -999) > 20 then
            r.alight_said = obs.tick
            wb.log("a full round and still aboard: off at " .. route.from.at .. (ok and "" or (": refused, " .. tostring(why))))
          end
          if ok then r.around = true end
        end
      end
    end
    -- A loop and a half without arriving: something is wrong; say so once.
    if obs.tick - r.since > 4 * 600 and not r.long_said then
      r.long_said = true
      wb.log(string.format("riding the %s for ten minutes, at %d %.0f %.0f %.0f", route.name, obs.map, obs.x, obs.y, obs.z))
    end
    return "riding"
  end
  if r.stage == "riding" then         -- Off it: where are we?
    r.stage = "off"
    wb.log(string.format("off the %s at %d %.0f %.0f %.0f%s", route.name, obs.map, obs.x, obs.y, obs.z,
      obs.map == route.to.map and apart(obs, route.to) < 40 and "" or " (not at " .. route.to.at .. ")"))
    if r.around then                              -- not the same ship again at once: half an hour, as when it cannot be boarded
      r.around, r.failed_till = nil, obs.tick + 7200
      return "failed"
    end
  end
  -- On the far map is there; on a boat within one map, only off it or by the far dock.
  if obs.map == route.to.map and (route.from.map ~= route.to.map or r.stage == "off" or apart(obs, route.to) < 80) then
    memory.ride = nil
    return "there"
  end
  -- To the tower and up it, then wait beside the master. By the height too: by the ground plan alone the foot of the
  -- tower was near enough, and most waited there, 40 yd under the platform, and were set on the deck from the grass
  -- (1,298 of 1,436 lines from Zapetta's tower at height 55 to 59, she stands at 97; Larfay, 28 Dec 01:02). The stairs
  -- are on the walking map, at all three towers. 12 yd of height, as travel.lua's walk takes for there.
  local high = route.from.z and obs.z and math.abs(route.from.z - obs.z) >= 12
  -- To step over a gate one stands at it: 2 yd, for a walk that ends within 1.5 (as travel.lua's to a portal).
  local by = gate(route.from)
  if apart(obs, route.from) > 25 or not r.foot and (high or by and apart(obs, by) > 2 or not by and apart(obs, route.from) > 12) then
    r.stage = "going"
    -- Beyond one route's reach (six tiles a side), by a stone within reach of
    -- both: Dundan and Dunhil at Camp Taurajo had "no way" to Frezza's tower.
    local stone = not within_span(obs, route.from) and stone_for(obs, route.from)
    if stone then
      if r.stone ~= stone.name then r.stone = stone.name wb.log("to " .. route.from.at .. " by " .. (stone.name or "a way point")) end
      if walk(obs, stone, 25) == "going" then return "going" end
    end
    if r.round then
      if walk(obs, r.round, 25) == "going" then return "going" end
      r.round = nil                    -- There, or no way there either: the dock once more.
    end
    if by and not r.no_gate then                 -- Refused once, not asked again for this ride: two goals a tick undo each other.
      local how = walk(obs, { map = route.from.map, x = by.x, y = by.y, z = by.z }, 1.5)
      if how == "going" then return "going" end
      r.no_gate = how ~= "there" or nil
    end
    if (not by or apart(obs, route.from) > 25 or high) and walk(obs, route.from, 6) == "going" then return "going" end
    if apart(obs, route.from) > 25 then
      local by = not r.rounded and way_round(obs, route.from)
      if by then
        r.rounded, r.round = true, { name = by.name, map = by.map, x = by.x, y = by.y, z = by.z }
        wb.log("no straight way to " .. route.from.at .. ": round by " .. (by.name or "a way point"))
        return "going"
      end
      r.rounded = nil
      wb.log("no way to " .. route.from.at .. ": not riding for half an hour")
      r.failed_till = obs.tick + 7200
      return "failed"
    end
    -- By the ground plan we are there: no way up for this once, so from the foot, as before.
    if by and not high and apart(obs, by) > 2 then r.foot = true wb.log(string.format("no way to the gate of %s: waiting %.0f yd from it", route.from.at, apart(obs, by))) end
    if high then r.foot = true wb.log(string.format("no way up to %s: waiting at height %.0f, not %.0f", route.from.at, obs.z, route.from.z)) end
  end
  if r.stage ~= "waiting" then
    r.stage, r.since = "waiting", obs.tick
    wb.log("waiting at " .. route.from.at .. " for the " .. route.name)
  end
  if obs.moving then wb.stop() end
  local t = docked(obs, route.to)
  if t and obs.tick - (r.board_at or -999) > 20 then
    r.board_at, r.tries = obs.tick, r.tries + 1
    local spot = by and by.deck
    if spot then wb.log(string.format("onto the deck of the %s, at %.1f %.1f %.1f on it", route.name, spot[1], spot[2], spot[3])) end
    local ok, why
    if by then ok, why = walk_aboard(obs, t, by) end
    if ok == nil then
      if spot then ok, why = wb.board(t.guid, spot[1], spot[2], spot[3]) else ok, why = wb.board(t.guid) end
    end
    r.crossed, r.ashore = nil, nil
    wb.log("boarding the " .. route.name .. (ok and "" or (": refused, " .. tostring(why))))
    if r.tries >= 4 then
      wb.log("could not board the " .. route.name .. " four times: not riding for half an hour")
      r.failed_till = obs.tick + 7200
      return "failed"
    end
  end
  -- Two loops without boarding (a zeppelin loop is a few minutes).
  if obs.tick - r.since > 4 * 900 then
    wb.log("no " .. route.name .. " to board in fifteen minutes: not riding for half an hour")
    r.failed_till = obs.tick + 7200
    return "failed"
  end
  return "waiting"
end

local function calls_at(t, dock)
  for _, stop in ipairs(t.stops or {}) do if stop.map == dock.map and apart(stop, dock) < 200 then return true end end
  return false
end
-- Aboard one of our ships with no ride in hand (the memory was emptied on the way): off at the next stop, whichever it is, by
-- the plain step. True while aboard. Naxfay was left so on 28 Dec, 04:51, and looked for quests from the deck.
function M.stray(obs)
  local guid = wb.riding and wb.riding()
  if not guid or not (wb.transports and wb.alight) then return false end
  for _, t in ipairs(wb.transports()) do
    if t.guid == guid then
      for _, route in ipairs(M.ROUTES) do
        if calls_at(t, route.a) and calls_at(t, route.b) then
          local s = store()
          if s.stray ~= guid then s.stray = guid wb.log("aboard the " .. route.name .. " with no ride in hand: off at the next stop") end
          if obs.moving and not (rawget(wb, "deck") and select(4, wb.deck())) then wb.stop() end
          for _, dock in ipairs(t.waiting and { route.a, route.b } or {}) do
            if dock.map == obs.map and (not t.map or t.map == obs.map) and apart(t, dock) < 80 then
              local at = gate(dock) or dock
              local ok, why = wb.alight(at.x, at.y, at.z)
              if ok then s.stray = nil end
              if ok or obs.tick - (s.alight_said or -999) > 20 then
                s.alight_said = obs.tick
                wb.log("stepping off at " .. dock.at .. (ok and "" or (": refused, " .. tostring(why))))
              end
              break
            end
          end
          return true
        end
      end
    end
  end
  return false
end

-- The stream is told of it (journey.lua). (Loaded from the dungeon folder too: crossing.lua.)
local told
function M.step(obs, route, walk)
  local how = step(obs, route, walk)
  if not told then
    local ok, found = pcall(include, "journey")
    told = ok and type(found) == "table" and found or include("world/journey")
  end
  told.tick(obs, route, how)
  return how
end

return M
