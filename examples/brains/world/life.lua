-- One tick of an adventurer's life, shared by both factions: what comes
-- first when several things could be done. horde.lua and alliance.lua are
-- this plus their own data.
--
--   life.decide(obs, side)
--
-- side.hubs: list of { map=, x=, y=, z=, from=, to=, name= }, places with quests
--            for levels from..to.
--
-- side.home: race -> where its characters begin.
--
-- State is in memory.life; memory.stats counts what the leads measure.

local M = {}
local class = include("class")
local combat = include("combat")
local quest = include("quest")
local pvp = include("pvp")
local band = include("band")
local company = include("company")
-- In a dungeon with four more: a quest's plant or a hand-in close by (quest.lua).
-- Set here, at the load, so that a run taken up again after a restart has it too.
include("dungeon/chance").inside = function(obs) return include("quest").inside(obs) end
local errands = include("errands")
local mount = include("mount")
local honor = include("honor")
errands.put_by = mount.put_by      -- riding and a mount before other buying
errands.closed = function(obs, place) return quest.contested(obs, place) end   -- no trader in ground closed to us
local travel = include("travel")
local gather = include("gather")

local function store()
  memory.life = memory.life or {}
  memory.stats = memory.stats or { ticks = 0, idle = 0, rest = 0, fight = 0, deaths = 0, stuck = 0 }
  return memory.life
end
-- Who may take a teleport of its own (jump.lua): who is in no party, in no company, on no hand-in trip together.
if travel.jumps then
  travel.jumps().alone = function(obs)
    local trip = type(memory.quest) == "table" and memory.quest.trip
    return #(obs.party or {}) == 0 and not company.on() and not (type(trip) == "table" and (trip.mates or trip.leader))
  end
end

local function walk(obs, place, within)
  local state = travel.to(obs, place, within)
  if state == "stuck" then memory.stats.stuck = memory.stats.stuck + 1 end
  return state
end

-- To a seller for honor (honor.lua): as any long walk of our own, not on a trip of another kind,
-- and not into ground that kills us. A leave from our town on (resident.lua): not begun, and
-- one begun is dropped, lest it draw us back.
local function on_leave(obs)
  local L = store().leave
  return type(L) == "table" and type(L.till) == "number" and obs.tick < L.till
end
local INNKEEPER, REPAIRS = 0x10000, 0x1000
M.honor = { walk = walk,
  -- Whether the seller is in the part we live in anyway: of all inns that would have us the one
  -- nearest to it is the one nearest to us. Or a flight we can pay sets down in that part: Mugfay
  -- flew to Tarren Mill for Hammerfall's seller, Valmir to Theramore for Ashenvale's, and had
  -- thousands of yards left (26 Dec). Asked on the way too, and still true where such a flight lands. No walk over a
  -- continent for a pair of boots (Thrall and Rexxar, 26 Dec). The Deeprun tunnel counts where its
  -- near door is such a place itself: it leads from all the north, and Calgor went 82 minutes on
  -- foot from Arathi to it (26 Dec).
  near = function(obs, place)
    local inns = wb.services and wb.services(INNKEEPER, 0, 64) or {}      -- the nearest to us first
    local function inn_of(at)
      local best, bd
      for _, inn in ipairs(inns) do
        local d = (inn.x - at.x) ^ 2 + (inn.y - at.y) ^ 2
        if not bd or d < bd then best, bd = inn.entry, d end
      end
      return best
    end
    local function reached(to)
      local its = inn_of(to)
      if not its then return false end
      if its == inns[1].entry then return true end
      local flies, land = travel.by_air(obs, to)
      return flies and land ~= nil and inn_of(land) == its
    end
    if reached(place) then return true end
    local into = travel.by_tunnel(obs, place)
    local door = into and travel.tunnel_ends[into].door
    return door ~= nil and reached({ map = place.map, x = door.x, y = door.y, z = door.z }) and not travel.hot(obs, place.map, place.x, place.y)
  end,
  free = function(obs)
    return include("trades").free(obs) and not (memory.mount and memory.mount.trip) and not (memory.quest and memory.quest.trip)
  end,
  shut = function(obs, place)
    return on_leave(obs) or quest.deadly(obs, place) or travel.hot(obs, place.map, place.x, place.y)
  end }

-- Something we wear is worn to nothing, and one who mends is in sight.
local function mender_here(obs)
  local broken = false
  for _, item in ipairs(obs.items or {}) do broken = broken or item.worn and class.broken(item) end
  for _, u in ipairs(broken and obs.units or {}) do
    if not u.dead and not u.hostile and not u.is_player and math.floor((u.npc_flags or 0) / REPAIRS) % 2 == 1 then return true end
  end
  return false
end
M.mender_here = mender_here

-- ---------------------------------------------------------------- death

local SPIRIT_HEALER = 6491

-- errands mends urgently once two deaths have worn the gear; the spirit
-- healer takes as much as two and a half.
local function worn(times)
  memory.errands = memory.errands or {}
  memory.errands.deaths = (memory.errands.deaths or 0) + times
end

-- Whether a spirit healer's place is one to come back to life at: not where
-- we fell before, and not in ground far above us (the spawn data: an enemy
-- town). Dunzin, 26, 24 Dec 22:56-23:01: sent to the healer for a body in
-- fallen ground, it came to life at the graveyard beside the Hillsbrad
-- Fields and was killed there at rest twice; then "dying here again and
-- again" chose the healer in Southshore, and a guard of 45 killed it.
local function healer_safe(obs, p)
  if quest.fallen(obs, { map = obs.map, x = p.x, y = p.y }) then return false end
  local faction = wb.ground_levels and travel.side(obs)
  local _, top
  if faction then _, top = wb.ground_levels(obs.map, p.x, p.y, faction) end
  return not (top and top > obs.level + 4)
end
M.healer_safe = healer_safe   -- for dev/brain-checks/revive.lua

-- The healer to ask (healers.lua), chosen once a death, and again when there was no way to it. Nil: nothing known, the
-- nearest as before. "planning": the ways to them are being planned. A body in a dungeon cannot be gone to: then the nearest.
local function healer_pick(obs, s)
  local c = obs.corpse
  if not c or not c.same_map then return nil end
  local n = 0
  for _ in pairs(type(s.passed) == "table" and s.passed or {}) do n = n + 1 end
  local key = string.format("%d %.0f %.0f %d", obs.map, c.x, c.y, n)
  -- One chosen before the ways were planned (to 28 Dec, 05:22) names none, and the turn back to the body came after six
  -- minutes as before: Bertok, a ghost from 04:51, turned round on its way with the new files loaded. Chosen anew.
  local old = type(s.pick) == "table" and type(s.pick.spot) == "table" and type(s.pick.spot.way) ~= "number"
  if type(s.pick) ~= "table" or s.pick.key ~= key or old then
    if type(s.picking) ~= "table" or s.picking.key ~= key then s.picking = { key = key, ways = {} } end
    local spot, first = include("healers").pick(obs, travel.side(obs), c, s.passed, s.picking.ways)
    if spot == "planning" then return spot end
    s.pick, s.picking = { key = key, spot = spot }, nil
    if spot and first.foe >= obs.level then
      wb.log(string.format("the nearest spirit healer sets us down at %.0f %.0f among creatures of level %d: %s %.0f %.0f, %.0f yd", first.x, first.y, first.foe,
                           spot.down == first and "there all the same, no better one is worth the way:" or "to the one at", spot.x, spot.y, spot.way))
    end
  end
  return type(s.pick.spot) == "table" and s.pick.spot or nil
end

local HEARTHSTONE, HEARTH_SPELL = 6948, 8690
local HEARTH_WAIT = 7200                    -- half an hour: Spell.dbc, 8690, category recovery 1,800,000 ms
local function recover(obs)
  local s = store()
  for _, e in ipairs(obs.errands) do
    if e.stage == "sent" and e.age < 5 then return end
  end
  if not obs.ghost then
    if not s.died then
      s.died = true
      -- Dead again so soon: whatever did it stands around the body.
      s.again = s.died_at ~= nil and obs.tick - s.died_at < 1200
      -- Dunnus, 21, died nine times by Syndicate Spies, unseen in their
      -- stealth, getting up by its body each time.
      local spot, near = { x = obs.x, y = obs.y, map = obs.map, at = obs.tick }, 0
      s.spots = s.spots or {}
      for _, p in ipairs(s.spots) do
        if p.map == spot.map and obs.tick - p.at < 2400 and math.abs(p.x - spot.x) + math.abs(p.y - spot.y) < 100 then near = near + 1 end
      end
      table.insert(s.spots, spot)
      if #s.spots > 6 then table.remove(s.spots, 1) end
      -- Twice within a hundred yards in ten minutes: the body lies in their
      -- camp, so the healer, at any level (Tirion's residents: a third of all
      -- deaths were such repeats).
      s.again3 = near >= 1
      s.died_at, s.died_map, s.unanswered, s.passed = obs.tick, obs.map, nil, nil
      -- Within five minutes and 150 yards of where the healer set us down,
      -- the second time in half an hour: that graveyard is no place to rise.
      local up = s.healer_up
      if type(up) == "table" and up.map == obs.map and obs.tick >= up.at and obs.tick - up.at < 1200 and
         math.sqrt((up.x - obs.x) ^ 2 + (up.y - obs.y) ^ 2) < 150 then
        local b = s.healer_fell
        if type(b) == "table" and b.map == up.map and obs.tick >= b.at and obs.tick - b.at < 7200 and
           math.abs(b.x - up.x) + math.abs(b.y - up.y) < 100 then
          s.healer_bad = { map = up.map, x = up.x, y = up.y, at = obs.tick }
        end
        s.healer_fell = { map = up.map, x = up.x, y = up.y, at = obs.tick }
      end
      s.healer_up = nil
      -- A hearthstone broken off by the fight that killed us is not spent.
      if s.hearth_at and wb.cooldown and (wb.cooldown(HEARTH_SPELL) or 1) <= 0 then s.hearth_at, s.hearth_again, s.leaving = nil, nil, nil end
      s.falls = s.falls or {}
      table.insert(s.falls, obs.tick)
      if #s.falls > 3 then table.remove(s.falls, 1) end
      memory.stats.deaths = memory.stats.deaths + 1
      worn(1)
      -- Three or more round us when we fell, of any level: no getting up
      -- among them, and their spot stays closed a while (Dunnus, 27, died five
      -- times in an hour at the Hillsbrad farm, 23 Dec).
      local mob = 0
      for _, unit in ipairs(obs.units) do
        if unit.hostile and not unit.dead and not unit.is_player and
           math.sqrt((unit.x - obs.x) ^ 2 + (unit.y - obs.y) ^ 2) < 20 then mob = mob + 1 end
      end
      s.mob = mob >= 3 and mob or nil
      -- Whoever stood on us when we fell, where it stood: one in stealth is
      -- not seen from the body (Duntok, 29, killed by a Wildthorn Lurker of
      -- 29, got up by the body and was killed again there, twice, 23 Dec).
      s.killers = {}
      for _, unit in ipairs(obs.units) do
        if unit.hostile and not unit.dead and not unit.is_player and #s.killers < 4 and
           math.sqrt((unit.x - obs.x) ^ 2 + (unit.y - obs.y) ^ 2) < 15 then
          s.killers[#s.killers + 1] = { guid = unit.guid, x = unit.x, y = unit.y }
        end
      end
      quest.fell(obs, mob, s.by_players, s.lone_loss)
      s.lone_loss = nil
      -- No combat flag here: the dead are never in combat, so it says nothing.
      local fl = s.flight_hurt
      local flight = ""
      if fl and obs.tick - fl.at < 40 then
        local h = {}
        if fl.dazed then h[#h + 1] = "dazed" end
        if fl.slowed then h[#h + 1] = "slowed" end
        flight = " in flight" .. (#h > 0 and (" (" .. table.concat(h, ", ") .. ")") or "")
      end
      wb.log(string.format("died at level %d at %d %.0f %.0f %.0f%s", obs.level, obs.map, obs.x, obs.y, obs.z, flight))
    end
    wb.release()
    return
  end
  s.ghost_at = s.ghost_at or obs.tick
  local corpse = obs.corpse
  -- Seven minutes a ghost: take the spirit healer. Up to level ten that leaves
  -- no sickness, but it wears the gear by a quarter: only when the body is far
  -- or lies where we were just killed twice.
  -- Settled once: on the way to one of the two the distances change.
  if s.far == nil and corpse then s.far = corpse.distance > 400 end
  -- Dead again soon after: whatever did it stands by the body. Up to level 20 the
  -- healer's sickness lasts minutes, cheaper than a third death there.
  -- A body inside a dungeon is not to be had from outside: the server names a point over its door, and a "take it back"
  -- there is never answered. 89 newcomers' deaths in dungeons to 26 Dec: up the hill to that point, six or seven
  -- minutes a ghost, then back to the healer they had begun beside; Ransyn found no way back and asked for five
  -- hours. So the healer at once; and if the way to one is no way, the next nearest, each once.
  -- (After a restart only the missing answer tells it.)
  local elsewhere = s.unanswered or type(s.died_map) == "number" and s.died_map ~= obs.map
  -- In broken gear and killed by creatures: not up beside them with half our health and a weapon that is none, where the
  -- healer sets us down on better ground. It wears the gear by a quarter, which broken gear has not; the sickness is sat
  -- out. Fenbel (46, all ten pieces broken) rose by its body among the coyotes of the Badlands and was killed by them five
  -- times from 10:57 to 11:10 on 29 Dec. All logs to that day, over level 20, nine deaths and more since the last repair, the
  -- healer's ground over 150 yd from the body: dead again within half an hour 5,894 of 9,315 up by the body, 3,791 of 7,745
  -- by the healer. From 75 to 150 yd the two do not differ by more than chance (594 of 898, 526 of 842): by the body, as
  -- before. Asked once a death.
  local gear = memory.errands
  if not s.ruin_asked and corpse and corpse.same_map and not elsewhere and not s.by_players and not s.no_healer and not s.crowded and
     type(gear) == "table" and (gear.broken or gear.ragged) then
    local near = healer_pick(obs, s)
    if near == "planning" then return end
    s.ruin_asked = true
    near = near and near.down
    if near and math.sqrt((near.x - corpse.x) ^ 2 + (near.y - corpse.y) ^ 2) > 150 and healer_safe(obs, near) then
      wb.log("in broken gear, and killed by creatures: not up beside them, to the spirit healer")
      s.crowded = true
    end
  end
  local long = elsewhere or obs.tick - s.ghost_at > 1600 or (obs.level <= 20 and s.again) or s.again3 or s.crowded or
               (obs.level <= 10 and (s.far or (memory.errands and memory.errands.broken)))
  s.seeking = long and (s.seeking or obs.tick) or nil
  -- Six minutes after the healer without reaching it: four to the body, then
  -- the healer again. (A minute was too short for a healer 755 yards off:
  -- Dunhil turned back 268 short each time, a ghost for over an hour.)
  -- And the time its way takes on top: Sortok turned back three times on one of eleven minutes (28 Dec).
  local on = type(s.pick) == "table" and type(s.pick.spot) == "table" and type(s.pick.spot.way) == "number" and s.pick.spot.way or 0
  local try = 1440 + on * 4 / (type(obs.run_speed) == "number" and obs.run_speed > 0 and obs.run_speed or 7)
  local lost = not elsewhere and s.seeking and (obs.tick - s.seeking) % (try + 960) > try and corpse and corpse.same_map
  -- Whichever healer a ghost takes, the server sets it down at the graveyard
  -- nearest its BODY, of those of the zone the ghost stands in (healers.lua). The walk to one far from where we
  -- keep dying brought nobody away: chosen 6,501 times, put back 2,195 times
  -- and more, 650 to 1,250 yards each (logs to 25 Dec). So the nearest. And
  -- where that graveyard itself is what kills us (Gernus, 31, set down among
  -- grizzlies of 56 in the Western Plaguelands, 24 deaths from noon to 12:43):
  -- up by the body instead, on its far side, for half an hour.
  local hb = s.healer_bad
  if type(hb) == "table" and not elsewhere and corpse and corpse.same_map and hb.map == obs.map and obs.tick >= hb.at and obs.tick - hb.at < 7200 and
     math.sqrt((corpse.x - hb.x) ^ 2 + (corpse.y - hb.y) ^ 2) < 300 and not s.no_healer then
    s.no_healer, s.healer_shut = true, true
    wb.log("the graveyard here is what kills us: up by the body")
  end
  local pick
  if long and not lost and not s.no_healer then
    pick = healer_pick(obs, s)
    if pick == "planning" then return end
  end
  if (long or not corpse or not corpse.same_map) and not lost then
    for _, unit in ipairs(obs.units) do
      -- One in sight that is not the one chosen (its spawn point, 30 yards) is passed by.
      if unit.spirit_healer and (s.healer_tries or 0) < 8 and not s.no_healer and
         (not pick or math.sqrt((unit.x - pick.x) ^ 2 + (unit.y - pick.y) ^ 2) < 30) then
        if unit.distance > 4 then
          if not obs.moving then wb.approach(unit.guid, 3) end
        elseif obs.tick - (s.healer_at or -99) > 20 then
          s.healer_at, s.healer_tries = obs.tick, (s.healer_tries or 0) + 1
          wb.spirit_healer(unit.guid)
          if s.healer_tries == 1 then worn(2) end
        end
        return
      end
    end
    -- None in view: it takes a moment to appear; else go to where one stands.
    if obs.tick - s.ghost_at < 20 then return end
    local passed, n = elsewhere and type(s.passed) == "table" and s.passed or {}, 1
    for _ in pairs(passed) do n = n + 1 end
    local spot = pick or nil
    for _, h in ipairs(not pick and wb.spawns and wb.spawns(SPIRIT_HEALER, n) or {}) do
      if not passed[string.format("%.0f %.0f", h.x, h.y)] then spot = h break end
    end
    if spot and (s.healer_tries or 0) < 8 and not s.no_healer then
      if walk(obs, { map = obs.map, x = spot.x, y = spot.y, z = spot.z }, 4) == "going" then return end
      if elsewhere then
        passed[string.format("%.0f %.0f", spot.x, spot.y)] = true
        s.passed = passed
        wb.log(string.format("no way to the spirit healer at %.0f %.0f: the next one", spot.x, spot.y))
        return
      end
      s.no_healer = true
    end
  end
  if not corpse or not corpse.same_map then return end
  -- Within 34 yards, as the reach of 39 counts height too (Dundan stood 37
  -- yards off and 19 below its body for twenty minutes, refused each time).
  if corpse.distance > 30 and not (s.spot and corpse.distance < 34) then
    if walk(obs, { map = obs.map, x = corpse.x, y = corpse.y, z = corpse.z }, 28) == "stuck" then s.ghost_at = obs.tick - 1601 end
    return
  end
  if corpse.wait > 0 then return end
  -- No healer to be had, or ten minutes a ghost: up by the body whatever
  -- stands there (Duntok, 22, a ghost for fifty minutes between the two).
  -- Killed by players, the ten minutes do not count (Thrall, 24 Dec): the
  -- wait by the body and the healer go on, and only half an hour a ghost
  -- ends it, so that none stays one for ever where no healer can be reached.
  local only_body = s.no_healer or (s.healer_tries or 0) >= 8 or obs.tick - s.ghost_at > (s.by_players and 7200 or 2400)
  if only_body and not s.body_said then
    s.body_said = true
    wb.log(s.healer_shut and "the healer left out: up by the body" or "no spirit healer to be had: up by the body")
  end
  -- Get up away from whatever killed us, as far as the reach of 38 yards allows.
  -- A killer not in sight now is taken to stand where it stood, for five
  -- minutes after the death: unseen in stealth, or just past our view.
  local unseen = {}
  if type(s.killers) == "table" and s.died_at and obs.tick - s.died_at < 1200 then
    local seen = {}
    for _, unit in ipairs(obs.units) do seen[unit.guid] = true end
    for _, k in ipairs(s.killers) do
      if type(k) == "table" and k.x and k.y and not seen[k.guid] then unseen[#unseen + 1] = k end
    end
  end
  -- Killed by players: the ghost looks before it gets up (Thrall, 24 Dec).
  -- Duntok rose by its body 82 s after players killed it and died to the
  -- same ones 30 yd on. With players of the other side within 60 yd of the
  -- body it waits: they leave, or the ghost's seven minutes run out and the
  -- healer's sickness is taken over a third death.
  -- Sixty yards and one look were not enough (hw, 24 Dec, 17:40-18:41: ten
  -- deaths to players in the hour). Dunnus (30) waited 27 s and 35 s, got
  -- up when the player stepped out of sight, and was killed by the same one
  -- (38, then 36) within two minutes both times. Now: no player of the
  -- other side in sight at any distance for a full minute since the last
  -- one seen, and twenty seconds by the body where none was seen at all.
  -- A body in ground far above us (an enemy town's guards, by the spawn
  -- data) is not waited by and not risen at: the healer, now. Dunhil's body
  -- lay in Southshore twice; it waited for the players to step out of sight,
  -- rose among the guards of 45 and was dead in six seconds (24 Dec). This
  -- look came only after the wait for players.
  if s.by_players and not only_body and not s.ground_said and wb.ground_levels then
    local faction = travel.side(obs)
    local _, top
    if faction then _, top = wb.ground_levels(obs.map, corpse.x, corpse.y, faction) end
    s.ground_said = true                    -- asked once a death, here or below
    if top and top > obs.level + 4 then
      wb.log(string.format("the body lies among creatures of level %d: to the spirit healer", top))
      s.crowded = true
      return
    end
  end
  if s.by_players and not only_body then
    s.at_body = s.at_body or obs.tick
    local foes = 0
    for _, unit in ipairs(obs.units) do
      if unit.hostile and not unit.dead and unit.is_player then foes = foes + 1 end
    end
    if foes > 0 then s.foe_seen = obs.tick end
    for _, unit in ipairs(obs.units) do          -- where the last one stood: we get up and walk off away from there
      if unit.hostile and not unit.dead and unit.is_player and unit.x then s.foe_at = { x = unit.x, y = unit.y } break end
    end
    local quiet = s.foe_seen and obs.tick - s.foe_seen >= 240 or (not s.foe_seen and obs.tick - s.at_body >= 80)
    if not quiet then
      if foes > 0 and not s.foes_said then
        s.foes_said = true
        wb.log(string.format("%d of the other side in sight of the body: waiting as a ghost until a minute passes without one", foes))
      end
      if obs.moving then wb.stop() end
      return
    end
    if s.foes_said and not s.quiet_said then
      s.quiet_said = true
      wb.log(string.format("a minute with none of the other side in sight: getting up after %.0f s by the body", (obs.tick - s.at_body) / 4))
    end
  end
  local function clear(x, y)
    local least = 99
    for _, unit in ipairs(obs.units) do
      -- Players count only after a death to players: then we rise at the
      -- edge of the reach farthest from them.
      if unit.hostile and not unit.dead and (not unit.is_player or s.by_players) then
        least = math.min(least, math.sqrt((unit.x - x) ^ 2 + (unit.y - y) ^ 2))
      end
    end
    for _, k in ipairs(unseen) do least = math.min(least, math.sqrt((k.x - x) ^ 2 + (k.y - y) ^ 2)) end
    return least
  end
  if #unseen > 0 and not s.unseen_said then
    s.unseen_said = true
    wb.log(string.format("what killed us is not in sight: up away from where it stood (%d)", #unseen))
  end
  -- The body lies where we fell twice at this level, or were killed among
  -- three or more just now (quest.fallen): the healer, not up in their camp.
  -- Dunzin, 26, rose by its body in the Hillsbrad Fields, marked "too
  -- dangerous" at that death, and was killed among four on the way out six
  -- minutes later (24 Dec 21:06, 21:12). Asked once a death.
  if not only_body and not s.crowded and not s.fallen_asked then
    s.fallen_asked = true
    -- Only when the nearest healer's place is a better one than the body's:
    -- over 150 yd from it and safe (healer_safe). Else up by the body.
    local near = healer_pick(obs, s)
    if near then near = near.down elseif near == nil then near = wb.spawns and (wb.spawns(SPIRIT_HEALER, 1) or {})[1] end
    if near and quest.fallen(obs, { map = obs.map, x = corpse.x, y = corpse.y }) and
       math.sqrt((near.x - corpse.x) ^ 2 + (near.y - corpse.y) ^ 2) > 150 and healer_safe(obs, near) then
      wb.log("the body lies where we fell before: to the spirit healer")
      s.crowded = true
      return
    end
  end
  -- Three or more hostiles within 20 yd of the body, of any level: the healer
  -- (Thrall, 23 Dec). Unless there is no healer to be had.
  if not only_body and not s.crowded then
    local round = 0
    for _, unit in ipairs(obs.units) do
      if unit.hostile and not unit.dead and not unit.is_player and
         math.sqrt((unit.x - corpse.x) ^ 2 + (unit.y - corpse.y) ^ 2) < 20 then round = round + 1 end
    end
    if round >= 3 then
      wb.log(string.format("%d hostile within 20 yd of the body: to the spirit healer", round))
      s.crowded = true
      return
    end
  end
  -- Up by the body after all where we died twice: at the edge of the reach,
  -- the side with the most room, not in their camp again.
  -- Killed by players: never beside the body, but at the point of the reach
  -- farthest from where the last of them was seen (Thrall, 24 Dec).
  local from = s.by_players and type(s.foe_at) == "table" and s.foe_at or nil
  if not s.spot and (clear(obs.x, obs.y) < 25 or (only_body and s.again3) or (s.by_players and (from or clear(obs.x, obs.y) < 99))) then
    local around = {}
    local ring = from and 32 or 26
    for i = 0, 11 do
      local x, y = corpse.x + ring * math.cos(i * math.pi / 6), corpse.y + ring * math.sin(i * math.pi / 6)
      around[#around + 1] = { x = x, y = y, room = from and math.sqrt((x - from.x) ^ 2 + (y - from.y) ^ 2) or clear(x, y) }
    end
    table.sort(around, function(a, b) return a.room > b.room end)
    s.spot = { at = obs.tick }
    for i = 1, 3 do
      if wb.move_to(around[i].x, around[i].y, corpse.z) then break end
    end
    return
  end
  if s.spot and obs.moving and obs.tick - s.spot.at < 80 then return end
  -- The ground round the body far above us (wb.ground_levels, from the spawn
  -- data, sees the stealthed too: Dunnus by Syndicate Spies of 36): the healer.
  if not only_body and not s.ground_said and wb.ground_levels then
    -- Our side, by race (travel.side; nil when it cannot tell): Tirion's residents set no side, and an Alliance one
    -- was judged as the Horde, its own guards "creatures of level 45" (Muradin, 23 Dec).
    local faction = travel.side(obs)
    local _, top
    if faction then _, top = wb.ground_levels(obs.map, corpse.x, corpse.y, faction) end
    if top and top > obs.level + 4 then
      s.ground_said = true
      wb.log(string.format("the body lies among creatures of level %d: to the spirit healer", top))
      s.crowded = true
      return
    end
  end
  if s.spot and obs.level <= 10 and clear(obs.x, obs.y) < 12 then      -- No room anywhere: the healer after all.
    s.again = true
    return
  end
  -- Older, still among them: a minute for them to wander off, then the
  -- healer. Dunnus (21) got up in Masophet's pack at half health and died
  -- again within half a minute.
  if not only_body and s.spot and obs.level > 10 and clear(obs.x, obs.y) < 15 then
    s.spot.crowd = s.spot.crowd or obs.tick
    if obs.tick - s.spot.crowd < 240 then
      if obs.moving then wb.stop() end
      return
    end
    wb.log("no room to get up by the body: to the spirit healer")
    s.crowded = true
    return
  end
  if obs.moving then wb.stop() end
  for _, e in ipairs(obs.errands) do
    if e.kind == "reclaim" and e.stage == "unknown" and (e.age or 0) < (obs.tick - math.max(s.ghost_at, s.unanswered or 0)) / 4 then
      s.unanswered, s.passed, s.no_healer, s.healer_tries = obs.tick, nil, nil, nil
      wb.log("asked for our body and no answer: it does not lie here: to a spirit healer")
      return
    end
  end
  wb.reclaim()
end

M.recover = recover   -- for dev/brain-checks/revive.lua

-- Three deaths in ten minutes: this is no place for us. The hearthstone, once an hour.
-- Everything held: wb.items() has no limit; obs.items stops at 64 (Thrall,
-- 24 Dec: Nixwick could not find the pick it carried). Once a tick.
local holdings_obs, holdings_list
local function holdings(obs)
  if not wb.items then return obs.items or {} end
  -- One wb.items a tick for the whole policy (Muradin, #647: each file's
  -- own holdings() called it, four times a tick at about 100 us): the first
  -- to ask leaves the list on the observation and the others take it.
  if obs.held then return obs.held end
  if holdings_obs ~= obs then
    local all = wb.items()
    if type(all) ~= "table" then return obs.items or {} end
    holdings_obs, holdings_list = obs, all
  end
  obs.held = holdings_list
  return holdings_list
end
M.holdings = holdings   -- for dev/brain-checks/held_shared.lua

local function escape(obs)
  local s = store()
  if s.leaving then
    if obs.tick - s.leaving < 56 and not obs.in_combat then return true end    -- Ten seconds' cast, and the trip.
    s.leaving = nil
    -- Interrupted: we are still here, so it is not spent.
    -- Once more then, and no oftener: it may not be ready, whatever we believe.
    if math.abs(obs.x - s.left_x) + math.abs(obs.y - s.left_y) < 100 and not s.hearth_again then
      s.hearth_at, s.falls, s.hearth_again = nil, s.fallen, true
    else
      s.hearth_again = nil
    end
    return false
  end
  -- Ten minutes within thirty yards, more than half of it idle: every way
  -- from here refused (Dunsyn, 19, 23 Dec: 47 minutes at 2427 -2955 in
  -- Ashenvale, each way out "crosses ground of level 25-32: not taken").
  local st = s.stay
  if not st or math.abs(obs.x - st.x) + math.abs(obs.y - st.y) > 30 or obs.map ~= st.map or obs.tick < st.tick then
    st = { x = obs.x, y = obs.y, map = obs.map, tick = obs.tick, idle = memory.stats.idle }
    s.stay = st
  end
  local stranded = obs.tick - st.tick > 2400 and memory.stats.idle - st.idle > (obs.tick - st.tick) / 2
  -- Not on watch, answering a call or resting at the inn (Tirion's
  -- residents: a watcher stands five quiet minutes at a post, a fight
  -- resets it, and twice that is ten minutes), nor within 100 yd of the
  -- hearthstone's home, where it would only spend the cooldown.
  if stranded then
    local rally = memory.rally and include("rally")
    local hm, hx, hy
    if wb.home then hm, hx, hy = wb.home() end
    if (rally and rally.watching) or memory.rally and memory.rally.defending or memory.resting or company.on() or      -- (waiting for the others)
       (hm == obs.map and hx and math.sqrt((hx - obs.x) ^ 2 + (hy - obs.y) ^ 2) < 100) then
      stranded = false
    end
  end
  if stranded and not st.said then
    st.said = true
    wb.log("stood ten minutes with nowhere to go: the hearthstone home")
  end
  -- Driven off a place by players (driven_off) with no way out on foot and no
  -- ride: home, when that is another place. Elnhil, 29, whose home was Auberdine,
  -- was run about Ratchet for three hours without a point of experience: every
  -- way out led through ground of level 36 (25 Dec).
  local out = false
  local gone = s.leave
  if type(gone) == "table" and gone.driven and (gone.to == false or gone.noway) and not s.ride and wb.home then
    local hm, hx, hy = wb.home()
    out = hm ~= nil and hx ~= nil and (hm ~= obs.map or (hx - obs.x) ^ 2 + (hy - obs.y) ^ 2 > 1500 ^ 2)
  end
  if not stranded and not out and (not s.falls or #s.falls < 3 or obs.tick - s.falls[1] > 2400) or obs.in_combat then return false end
  if s.hearth_at and obs.tick - s.hearth_at < HEARTH_WAIT or wb.cooldown(HEARTH_SPELL) > 0 then return false end
  -- On our way out by a ride or a leave: home is what we are leaving (Dunmir,
  -- bound for the zeppelin, took the stone back to Tarren Mill, 25 Dec 04:44).
  if not out and memory.life and (memory.life.ride or type(memory.life.leave) == "table") then return false end
  -- Home where players killed us twice this hour: not there (Duntok's
  -- hearthstone took it back to Tarren Mill, 14:44, 24 Dec).
  do
    local hm, hx, hy
    if wb.home then hm, hx, hy = wb.home() end
    if hm == obs.map and hx and quest.contested(obs, { x = hx, y = hy }) then return false end
  end
  if obs.moving then
    wb.stop()
    return true
  end
  -- The stone is refused on a mount (server reason 64), and both tries were
  -- spent so: Hosnus stood 35 minutes and more on a ledge in Eversong with its
  -- stone in its bags (25 Dec).
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  for _, item in ipairs(holdings(obs)) do
    if item.entry == HEARTHSTONE then
      wb.log("taking the hearthstone home" .. (out and ": driven off, and no way out on foot" or ""))
      s.leaving, s.hearth_at, s.fallen, s.falls, s.stay = obs.tick, obs.tick, s.falls, nil, nil
      s.left_x, s.left_y = obs.x, obs.y
      memory.quest.goal = nil
      wb.use_item(item.guid)
      return true
    end
  end
  return false
end

M.escape = escape   -- for dev/brain-checks/revive.lua

-- ---------------------------------------------------------------- fighting

local function tag(obs, unit)          -- Forget a fight in which nothing happens.
  local s = store()
  -- Out of reach, and we neither walk nor cast: it stands where we cannot get at it.
  s.dull = (obs.moving or obs.casting_spell or unit.distance < 8) and 0 or (s.dull or 0) + 1
  -- Refused as a bad target twice, unhurt so far: a friend, or not to be fought.
  local last = obs.presses[1]
  if last and last.id ~= s.judged then
    s.judged = last.id
    if s.foe == unit.guid and last.stage == "failed" and last.reason == 12 then s.bad = (s.bad or 0) + 1 end
  end
  if s.foe ~= unit.guid then
    s.foe, s.since, s.health, s.dull, s.bad = unit.guid, obs.tick, unit.health, 0, 0
  elseif unit.health < s.health then
    s.since, s.health, s.dull, s.bad = obs.tick, unit.health, 0, 0
  elseif (s.bad or 0) >= 2 or s.dull > 24 or obs.tick - s.since > (unit.distance < 8 and 60 or 120) then
    memory.quest.wrong[unit.guid] = obs.tick + 1200
    s.foe = nil
    wb.stop_attack()
    return false
  end
  return true
end

-- Whoever is on us, the one we are already fighting first, then the weakest.
local function attacker(obs)
  local best, least
  local s = store()
  if s.hp and obs.health < s.hp then s.hurt_at = obs.tick end
  s.hp = obs.health
  local hurting = s.hurt_at and obs.tick - s.hurt_at < 20
  for _, unit in ipairs(obs.units) do
    if not unit.dead and not unit.is_player and unit.distance < 45 and
       (unit.targeting_me or unit.guid == obs.attack_target) and
       (obs.in_combat or (hurting and unit.targeting_me and unit.distance < 10)) then
      -- Hurt by one at our side counts even when the combat flag says otherwise
      -- (Elnnus walked on, hit for 30 s, and died "out of combat").
      if not obs.in_combat and obs.tick - (s.flag_said or -999) > 240 then
        s.flag_said = obs.tick                 -- Evidence for the harness: once a minute at most.
        wb.log(string.format("hurt by %s (%s, %.0f yd, targeting us) while in_combat is false; health %d/%d",
                             unit.name or "?", unit.guid, unit.distance, obs.health, obs.max_health))
      end
      local wrong = memory.quest.wrong[unit.guid]
      -- One we got nowhere with is left alone, unless it is what is hurting us.
      if not (wrong and obs.tick < wrong) or (hurting and unit.targeting_me and unit.distance < 8) then
        local score = unit.health + unit.distance * 3 - (unit.guid == store().foe and 40 or 0)
        if not best or score < least then best, least = unit, score end
      end
    end
  end
  return best
end

-- How strong a creature is for one of us alone: an elite as if five levels
-- higher. Knucklerot and Luzran, elites of 21 on the roads of the Ghostlands,
-- were among the killers in 489 of the newcomers' deaths; 195 of those were 19
-- or 20, to whom they counted as creatures of their own level (25 Dec).
local ranks = {}
local function might(unit)
  local elite = ranks[unit.entry]
  if elite == nil then
    local c = wb.creature and wb.creature(unit.entry)
    elite = c and (c.rank or 0) >= 1 and c.rank <= 3 or false
    if c then ranks[unit.entry] = elite end
  end
  return unit.level + (elite and 5 or 0)
end
M.might = might

-- A dreaded one that walks about, within 80 yd of what we would attack: it
-- comes by in the middle of the fight. 195 of the 489 died fighting something
-- else. One that stands where it stood is no reason (a camp's own guard).
local WALKS = 80
local function walker_near(obs, unit)
  local s = store()
  local seen = type(s.walkers) == "table" and s.walkers or {}
  s.walkers = seen
  if s.walkers_at ~= obs.tick then
    s.walkers_at, s.walker = obs.tick, nil
    local dread = quest.dread(obs)
    if next(dread) then
      for guid, w in pairs(seen) do if obs.tick < w.at or obs.tick - w.at > 2400 then seen[guid] = nil end end
      local on
      for _, u in ipairs(obs.units) do
        if dread[u.entry] and not u.dead and not u.is_player and u.x and might(u) >= obs.level + 3 then
          local w = seen[u.guid]
          if not w then w = { x = u.x, y = u.y } seen[u.guid] = w end
          w.at = obs.tick
          if not w.walks and (u.x - w.x) ^ 2 + (u.y - w.y) ^ 2 > 64 then w.walks = true end
          if w.walks then on = on or {} on[#on + 1] = u end
        end
      end
      s.walker = on
    end
  end
  for _, u in ipairs(s.walker or {}) do
    if u.guid ~= unit.guid and unit.x and (u.x - unit.x) ^ 2 + (u.y - unit.y) ^ 2 < WALKS ^ 2 then return u end
  end
end

local function engage(obs, unit)
  -- Not attackable (0x2), immune to players (0x100) or not selectable
  -- (0x2000000): a vendor's display mounts, say. Whatever chose it, pass it by.
  local f = unit.unit_flags
  if not unit.is_player and (math.floor(f / 2) % 2 == 1 or math.floor(f / 256) % 2 == 1 or math.floor(f / 33554432) % 2 == 1) then
    memory.quest.wrong[unit.guid] = obs.tick + 2400
    return false
  end
  -- (A company on its hunt goes for such a one: company.lua.)
  if not unit.targeting_me and might(unit) >= obs.level + 3 and not company.hunting() and quest.dread(obs)[unit.entry] then return false end
  if not company.hunting() and not obs.in_combat and not unit.targeting_me and not unit.is_player then
    local by = walker_near(obs, unit)
    if by then
      local s = store()
      if not s.walker_said or obs.tick < s.walker_said or obs.tick - s.walker_said > 480 then
        s.walker_said = obs.tick
        wb.log(string.format("no fight begun: %s (%d) walks by, %.0f yd off", by.name or "?", by.level, by.distance or 0))
      end
      return false
    end
  end
  if not tag(obs, unit) then return false end
  -- The class files close in only from a standstill, so a route walked before
  -- the fight would carry us on through the creature's neighbours. Stop when it
  -- begins, and whenever we are getting further from it.
  local s = store()
  if obs.moving then
    local fresh = not s.engaged or obs.tick - s.engaged > 2 or s.engaged_on ~= unit.guid
    if fresh or (s.engaged_at and unit.distance > s.engaged_at + 0.5) then
      s.halts = (s.halts or 0) + 1
      wb.stop()
    end
  end
  s.engaged, s.engaged_on, s.engaged_at = obs.tick, unit.guid, unit.distance
  -- A caster out of mana, or too young for any spell its class file knows,
  -- presses nothing: after three seconds of that, close in and swing.
  local last = obs.presses[1]
  if unit.distance > 40 or not s.fought or obs.tick - s.fought > 8 or (last and last.id ~= s.press) then
    s.quiet, s.press = obs.tick, last and last.id
  end
  s.fought = obs.tick
  -- Nor is one quiet that cannot act: ten seconds in its own Ice Block, and it swung its staff until fifteen
  -- were over (the newcomers' mages, 26 and 27 Dec 2026: 20 of 26 killed after a block launched nothing after it).
  if obs.casting_spell or unit.distance > 36 or class.helpless and class.helpless(obs) then s.quiet = obs.tick end
  -- With a broken weapon the server refuses every strike but still lets us swing.
  local bare = memory.errands and memory.errands.broken and (obs.class == 1 or obs.class == 2 or obs.class == 3 or obs.class == 4)
  -- Nor one that fights in arm's reach: it swings all the while, and without a press it waits for its energy or rage.
  -- Sinister Strike asks 45 energy and 10 come back a second, so a rogue was set aside for twelve seconds in the middle
  -- of its fights, without a strike or Evasion, at up to 100 energy (Kissyn, rogue 23, recording of 28 Dec 2026: 17 of
  -- 63 seconds in melee; Korvash, 16, killed after ten such seconds).
  if bare or obs.tick - s.quiet > 12 and not (class.at_hand and class.at_hand()) then
    if obs.tick - s.quiet > 60 then s.quiet = obs.tick end        -- Give the class another go now and then.
    if obs.attack_target ~= unit.guid then wb.attack(unit.guid) end
    if unit.distance > 4 then
      if not obs.moving then wb.approach(unit.guid, 2.5) end
    elseif not obs.moving and math.abs(unit.bearing or 0) > 0.3 then
      wb.face_unit(unit.guid)
    end
    return true
  end
  if class.fight(obs, unit) then return true end
  combat.fight(obs, unit)
  return true
end

local function loot(obs)
  local s = store()
  if obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") and obs.loot.age < 5 then
    s.loot_why = "window-" .. obs.loot.stage
    return true
  end
  s.looted = s.looted or {}
  -- The corpse keeps its sparkle for a moment after it has been emptied (or
  -- another's claim refused): once answered, leave it be.
  local last = obs.loot
  -- obs.free_slots counts a quiver's slots too: a loot that ends with nothing
  -- taken and something left says the bags are full, until something is gone.
  local packed = 0                       -- The backpack itself, slots 23 to 38.
  for _, item in ipairs(holdings(obs)) do
    if item.bag == 255 and item.slot >= 23 and item.slot <= 38 then packed = packed + 1 end
  end
  if last and last.stage == "done" and (last.left or 0) > 0 and (last.taken or 0) == 0 and last.id ~= s.full_id and
     packed >= 16 and (#(obs.party or {}) == 0 or obs.free_slots <= 2) then
    -- (In a group what is left may be under a roll, or another's: Fexnus called
    -- its bags full with nine slots free at the first roll, 25 Dec.)
    s.full_id = last.id
    if not memory.bags_full then wb.log("bags full, though free_slots says " .. obs.free_slots) end
    memory.bags_full = #holdings(obs)
  end
  if memory.bags_full then
    -- All we hold, not obs.items: that list ends at 64, so for one with 66 things it did not grow shorter when one was
    -- sold, and the bags stayed "full" with room in them (25 Dec, Malfurion). A mark of 64 may be from before that was changed.
    local n = #holdings(obs)
    if memory.bags_full == 64 and n > 64 then memory.bags_full = n end
    if n < memory.bags_full then memory.bags_full = nil end
  end
  if last and last.guid and (last.stage == "failed" or last.stage == "done" and (last.left == 0 or (s.looted[last.guid] or 0) >= 2)) then
    s.looted[last.guid] = 9
  end
  for _, unit in ipairs(obs.units) do
    -- Twenty seconds for one corpse at most: one in deep water may never be reached.
    s.loot_from = s.loot_from or {}
    if unit.lootable and unit.distance < 30 and not s.loot_from[unit.guid] then s.loot_from[unit.guid] = obs.tick end
    if unit.lootable and unit.distance < 30 and (s.looted[unit.guid] or 0) < 3 and obs.tick - s.loot_from[unit.guid] > 80 then
      s.looted[unit.guid] = 9
      wb.log("leaving a corpse we cannot reach")
      if obs.moving then wb.stop() end
    end
    if unit.lootable and unit.distance < 30 and (s.looted[unit.guid] or 0) < 3 then
      if unit.distance > 4 then
        s.loot_why = "walk"
        if not obs.moving then
          s.looted[unit.guid] = (s.looted[unit.guid] or 0) + 0.5
          wb.approach(unit.guid, 3)
        end
      elseif obs.moving then
        wb.stop()
      else
        s.loot_why = "ask"
        s.looted[unit.guid] = (s.looted[unit.guid] or 0) + 1
        wb.loot(unit.guid)
      end
      return true
    end
  end
  return false
end

-- ---------------------------------------------------------------- one tick

-- Out of Quel'Thalas when no town on it is for us any more: the orb of
-- translocation in Silvermoon to the Undercity's ruins (Dunnus, 21, at 733 xp an
-- hour in the Ghostlands).
-- Dunnus's trip, watched with Thrall: map 530 to 0 in two seconds (13:22).
local ORB = { entry = 184502, map = 530, x = 10032, y = -7000, z = 61 }
local function outgrown(obs, side)
  if obs.map ~= ORB.map or include("outland").there(obs) then return false end      -- (from Outland nobody walks to it)
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == obs.map and obs.level <= hub.to then return false end
  end
  return true
end
local function leave_by_orb(obs, side, walk)
  local s = memory.life
  if obs.map ~= ORB.map then s.orb_at, s.orb_failed, s.orb_said = nil, nil, nil end    -- Each trip afresh (Dunnus, hearthed back).
  if s.orb_failed or obs.in_combat or not outgrown(obs, side) then return false end
  -- The orb is the Horde's. Draenei past 20 (no town of theirs is left on that
  -- map) walked for it from their islands, at the sea, for hours, and nothing
  -- after this in the tick had a turn: 84 characters, one of them 56,829 of
  -- 80,160 ticks (25 Dec).
  if (side.faction or travel.side and travel.side(obs)) == "alliance" then return false end
  if not s.orb_said then s.orb_said = true wb.log("no town here for us: to the orb in Silvermoon") end
  local d = math.sqrt((ORB.x - obs.x) ^ 2 + (ORB.y - obs.y) ^ 2)
  if d > 6 then return walk(obs, ORB, 4) == "going" end
  for _, o in ipairs(obs.objects or {}) do
    if o.entry == ORB.entry then
      if obs.moving then wb.stop() return true end
      -- Once only: nothing within twenty seconds, and we walk off and say so.
      if not s.orb_at then
        s.orb_at = obs.tick
        local ok, id = wb.use_object(o.guid)
        wb.log("using the orb to the Undercity (errand " .. tostring(id or ok) .. ")")
      elseif obs.tick - s.orb_at > 80 then
        local said = ""
        for _, e in ipairs(obs.errands or {}) do
          if e.guid == o.guid then said = string.format(" (errand %s %s code %s)", tostring(e.id), tostring(e.stage), tostring(e.code)) end
        end
        wb.log("the orb did nothing in twenty seconds" .. said .. ": not again")
        s.orb_failed = true
        return false
      end
      return true
    end
  end
  return false
end

-- The end of the Deeprun tunnel to go in at for a town; nil when it is not on the way there.
local function beyond(obs, hub) return travel.by_tunnel and travel.by_tunnel(obs, hub) or nil end
-- To a town by its way point, when it has one and we are not yet near it:
-- passed once, straight on from there.
local function to_town(obs, hub)
  local s = memory.life
  s.via = s.via or {}
  local v = hub.via
  local d = math.sqrt((hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2)
  if beyond(obs, hub) then s.through = hub.name elseif s.through ~= hub.name then s.through = nil end
  if v and v.map == obs.map and d > 1000 and s.via[hub.name] ~= obs.map then
    if walk(obs, v, 25) == "going" then return "going" end
    s.via[hub.name] = obs.map      -- There, or no way to it: straight on.
  end
  -- hub.road: the road into its country, walked by whoever comes from further off than that lies, where no flight path
  -- of ours sets down by the place. Unlike `via` it says nothing for the way out. Passed once; near the place it is forgotten.
  local r = hub.road
  if r and r.map == obs.map and hub.map == obs.map then
    if d <= 1000 then s.via[hub.name] = nil
    elseif s.via[hub.name] ~= obs.map and not (travel.reaches and travel.reaches(obs, hub)) then
      if d > math.sqrt((hub.x - r.x) ^ 2 + (hub.y - r.y) ^ 2) and walk(obs, r, 25) == "going" then return "going" end
      s.via[hub.name] = obs.map      -- passed, nearer than it, or no way to it: straight on, however the road winds
    end
  end
  return walk(obs, hub, 25)
end

M.to_town = to_town   -- for dev/brain-checks/road_in.lua

-- A far place (horde.lua, alliance.lua: hub.far) is out of reach beyond 8,000
-- yd on foot, unless a flight path we know sets us down by it and one starts
-- within 3,000 yd of us (travel.reaches, #731; travel.to then flies it).
local FAR_HUB, FLIGHT_START = 8000, 3000
local function too_far(obs, hub, d)
  if not hub.far or d <= FAR_HUB then return false end
  if not travel.reaches then return true end
  local by, start = travel.reaches(obs, hub)
  return not (by and start and start <= FLIGHT_START)
end
M.too_far = too_far   -- for dev/brain-checks/leave_zone.lua

-- Out of a town's country by its own way in. A hub's `via` is the point its
-- safe road passes (Tarren Mill's lies in Silverpine: the straight way runs
-- over the Alterac foothills, level 36 to 41). Coming in, to_town walks by
-- it; going out toward a place beyond it, the same holds. Dunzin, 26, left
-- Tarren Mill for Brill, 2,591 yd: travel.lua found the straight way to
-- cross ground of 41, tried three ways round, and refused it within two
-- seconds (25 Dec 00:00). `mem` keeps whether the point is passed. True
-- while walking to it. The point is taken when the place is nearer from it,
-- or when going by it is under twice the straight way: Tarren Mill's point
-- on the road west is further from Brill than the town is, and still the way.
local function out_by_via(obs, side, target, mem)
  -- Passed, or no way to it: not asked again for ten minutes, and after that
  -- only from the town's side of it (the test below). Dunmir passed Tarren
  -- Mill's point, took its hearthstone back to the town, and its walk to the
  -- tower was refused the straight way (25 Dec 04:44). An older `true` from
  -- before a reload is asked again.
  local done = mem.via_done
  if type(done) == "number" and obs.tick >= done and obs.tick - done < 2400 then return false end
  local gap = math.sqrt((target.x - obs.x) ^ 2 + (target.y - obs.y) ^ 2)
  for _, hub in ipairs(side.hubs or {}) do
    local v = hub.via
    -- A point that says which places it serves (via.north_of: those with a
    -- greater x) is taken for these and no others. Measured by distance alone,
    -- Tarren Mill's was skipped for the tower from 350 yd east of the town
    -- (Duntok, 12,500 idle ticks in the hour to 06:57) and taken for Kargath,
    -- far south (Dunnus, ten minutes the wrong way, 25 Dec 06:34).
    local serves
    if v and v.north_of then
      -- And only from the town's side: nearer the town than the point is.
      serves = target.x > v.north_of and
               (hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2 < (hub.x - v.x) ^ 2 + (hub.y - v.y) ^ 2
    elseif v then
      serves = math.sqrt((target.x - v.x) ^ 2 + (target.y - v.y) ^ 2) < gap - 300 or
               math.sqrt((v.x - obs.x) ^ 2 + (v.y - obs.y) ^ 2) + math.sqrt((target.x - v.x) ^ 2 + (target.y - v.y) ^ 2) < 2 * gap
    end
    if v and v.map == obs.map and hub.map == obs.map and target.map == obs.map and
       math.abs(hub.x - obs.x) < 1500 and math.abs(hub.y - obs.y) < 1500 and
       math.sqrt((v.x - obs.x) ^ 2 + (v.y - obs.y) ^ 2) > 400 and serves then
      -- A point before it (via.first), for those who would reach the way
      -- point by worse ground than the town does: from south of Tarren Mill
      -- the client's route to the road point runs through Southshore, whose
      -- guards are 45 (Duntok and Dunmir, refused, 25 Dec 05:17). Passed once
      -- in ten minutes, and only from further off the way point than it is.
      local f = v.first
      local fd = type(mem.via_first) == "number" and obs.tick >= mem.via_first and obs.tick - mem.via_first < 2400
      if f and not fd and f.map == obs.map and
         math.sqrt((v.x - obs.x) ^ 2 + (v.y - obs.y) ^ 2) > math.sqrt((v.x - f.x) ^ 2 + (v.y - f.y) ^ 2) + 100 then
        if walk(obs, f, 40) == "going" then return true end
        mem.via_first = obs.tick           -- there, or no way to it: on to the way point
      end
      if walk(obs, v, 40) == "going" then return true end
      break
    end
  end
  mem.via_done = obs.tick                -- there, no way to it, or none applies
  return false
end
M.out_by_via = out_by_via   -- for dev/brain-checks/leave_zone.lua

-- Never without water (Joel): how much drink a mana user should carry, more
-- the farther its next goal lies from the nearest town (a vendor), and the
-- floor handed to errands.lua (errands.drink_floor) to buy up to.
local MANA = { [2] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }
local function drink_floor(obs, side)
  if not MANA[obs.class] then return 0 end
  local q = memory.quest or {}
  local goal = q.goal or q.graze
  local far = 0
  if goal and goal.map == obs.map then
    local least
    for _, hub in ipairs(side.hubs or {}) do
      if hub.map == obs.map then
        local d = math.sqrt((hub.x - goal.x) ^ 2 + (hub.y - goal.y) ^ 2)
        if not least or d < least then least = d end
      end
    end
    far = least or 0
  end
  return math.min(6 + math.floor(far / 100), 20)
end

-- Ganked (Tirion's rally.lua calls for help): three enemy players to one of
-- us or worse, by count or by summed levels: no stand, a run to the nearest
-- town guard or innkeeper of ours, else the nearest town, while the call goes out.
-- Guards seen, for the run line's "nearest guard": in sight now, or seen
-- before on this map (Thrall, 23 Dec: is a guard worth preferring to a far
-- refuge?). One a 40-yard cell, looked for every two seconds.
-- Guards seen survive a process restart in the kept table (wb.keep, under
-- k.life.guards; other files' keys are left as they are). Tirion, 23 Dec:
-- across the 20:21 restart, runs to a guard fell from 25 to 11 and calls
-- over 1,000 yd rose from 42 to 133. Read once, each entry checked; written at
-- most once a minute, only when a guard was added: places only, whole yards.
local function guards_load(s)
  s.guards_loaded = true
  s.guards = s.guards or {}
  if not wb.kept then return end
  local k = wb.kept()
  local kept = type(k) == "table" and type(k.life) == "table" and type(k.life.guards) == "table" and k.life.guards or {}
  local n = 0
  for _ in pairs(s.guards) do n = n + 1 end
  for key, g in pairs(kept) do
    if n >= 400 then break end
    if type(key) == "string" and type(g) == "table" and type(g.map) == "number" and type(g.x) == "number" and
       type(g.y) == "number" and (g.z == nil or type(g.z) == "number") and not s.guards[key] then
      s.guards[key] = { map = g.map, x = g.x, y = g.y, z = g.z }
      n = n + 1
    end
  end
  s.guard_count = n
end

local function guards_keep(obs, s)
  if not (s.guards_dirty and wb.keep and wb.kept) or obs.tick - (s.guards_kept or -9999) < 240 then return end
  local k = wb.kept()
  if type(k) ~= "table" then k = {} end
  k.life = type(k.life) == "table" and k.life or {}
  local out = {}
  for key, g in pairs(s.guards) do
    out[key] = { map = g.map, x = math.floor(g.x + 0.5), y = math.floor(g.y + 0.5), z = g.z and math.floor(g.z + 0.5) }
  end
  k.life.guards = out
  if pcall(wb.keep, k) then s.guards_dirty = nil end
  s.guards_kept = obs.tick
end

local function guards_seen(obs, s)
  if not s.guards_loaded then guards_load(s) end
  guards_keep(obs, s)
  if obs.tick % 8 ~= 0 then return end
  s.guards = s.guards or {}
  for _, u in ipairs(obs.units) do
    if not u.is_player and not u.dead and u.hostile == false and (u.level or 0) >= 55 and u.x then
      local key = obs.map .. ":" .. math.floor(u.x / 40) .. ":" .. math.floor(u.y / 40)
      if not s.guards[key] then
        s.guard_count = (s.guard_count or 0) + 1
        if s.guard_count > 400 then s.guards, s.guard_count = {}, 1 end
        s.guards[key] = { map = obs.map, x = u.x, y = u.y, z = u.z }
        s.guards_dirty = true
      end
    end
  end
end

local function nearest_guard(obs, s)
  local best
  for _, u in ipairs(obs.units) do
    if not u.is_player and not u.dead and u.hostile == false and (u.level or 0) >= 55 and (not best or u.distance < best) then best = u.distance end
  end
  for _, g in pairs(s.guards or {}) do
    if g.map == obs.map then
      local d = math.sqrt((g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2)
      if not best or d < best then best = d end
    end
  end
  return best and string.format(", nearest guard %.0f yd", best) or ", no guard known"
end
-- A point `far` yards straight away from (fx, fy), or turned 60 or 120
-- degrees to either side when the straight way ends in ground far above us
-- (the spawn data: an enemy town and its guards). Dunhil, off "away from
-- them" from -450 -479, went straight into Southshore (24 Dec). Asked when
-- a way off is chosen, not each tick.
local function off_from(obs, fx, fy, far)
  local dx, dy = obs.x - fx, obs.y - fy
  local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
  dx, dy = dx / d, dy / d
  local faction = wb.ground_levels and travel.side(obs)
  for _, turn in ipairs({ 0, 60, -60, 120, -120 }) do
    local a = math.rad(turn)
    local x = obs.x + (dx * math.cos(a) - dy * math.sin(a)) * far
    local y = obs.y + (dx * math.sin(a) + dy * math.cos(a)) * far
    local _, top
    if faction then _, top = wb.ground_levels(obs.map, x, y, faction) end
    if not top or top <= obs.level + 4 then return x, y, turn end
  end
  return obs.x + dx * far, obs.y + dy * far, 0
end
M.off_from = off_from   -- for dev/brain-checks/revive.lua

-- The same as a point we can stand on: turned as above, 300 yards off, then 150,
-- then 80, the first whose ground is walkable (wb.walkable, 40 yd up and down;
-- nil also where the client has no map yet) and not far above us. At our own
-- height 300 yards off the point lay in the hill or the air: of 237 such runs
-- in an hour 234 had "no way", and 33 residents died within a minute of one
-- (Tirion, 25 Dec). `after`: the ones up to there were refused.
local TURNS, REACHES = { 0, 60, -60, 120, -120 }, { 300, 150, 80 }
local function spot_off(obs, fx, fy, after)
  local dx, dy = obs.x - fx, obs.y - fy
  local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
  dx, dy = dx / d, dy / d
  local faction = wb.ground_levels and travel.side(obs)
  local i = 0
  for _, far in ipairs(REACHES) do
    for _, turn in ipairs(TURNS) do
      i = i + 1
      if i > (after or 0) then
        local a = math.rad(turn)
        local x, y, z = wb.walkable(obs.x + (dx * math.cos(a) - dy * math.sin(a)) * far, obs.y + (dx * math.sin(a) + dy * math.cos(a)) * far, obs.z, 40)
        -- Moved aside by the search, it must still be off from them.
        if x and y and (x - fx) ^ 2 + (y - fy) ^ 2 > (d + far / 4) ^ 2 then
          local top
          if faction then top = select(2, wb.ground_levels(obs.map, x, y, faction)) end
          if not top or top <= obs.level + 4 then return { x = x, y = y, z = z or obs.z, i = i } end
        end
      end
    end
  end
end
M.spot_off = spot_off   -- for dev/brain-checks/run_off.lua

-- Resurrection Sickness on us: three-quarters of our strength gone.
local function sick(obs)
  for _, a in ipairs(obs.auras or {}) do if a.spell == 15007 then return true end end
  return false
end
M.sick = sick

-- Driven off twelve times in ten minutes: the ground is theirs for now, though
-- we live. Its 1,500 yd are closed for the hour and we leave the zone
-- (leave_zone), as after deaths. Elnhil (29) ran from three and more players of
-- about 19 by Ratchet 197 times in an hour, to a guard and back, died once in
-- all and gained nothing for two hours (25 Dec). Not for one with a home to
-- keep (side.towns: a resident), nor when rally.lua says run.
local DRIVEN, DRIVEN_IN = 12, 2400
local function driven_off(obs, side, level)
  local s = memory.life
  if side.towns or type(s.leave) == "table" then return end
  local d = type(s.driven) == "table" and s.driven or {}
  if #d > 0 and (d[#d] > obs.tick or d.map ~= obs.map) then d = {} end
  d.map = obs.map
  d[#d + 1] = obs.tick
  if #d > DRIVEN then table.remove(d, 1) end
  s.driven = d
  if #d < DRIVEN or obs.tick - d[1] > DRIVEN_IN then return end
  s.driven = nil
  local from, near
  for _, hub in ipairs(side.hubs or {}) do
    local far = hub.map == obs.map and (hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2
    if far and far < 1500 ^ 2 and (not near or far < near) then from, near = hub, far end
  end
  quest.contest(obs, obs.x, obs.y, 1500, 14400)
  s.leave = { till = obs.tick + 14400, map = obs.map, from = from and from.name, level = level,
              driven = true, x = obs.x, y = obs.y }
  wb.log(string.format("driven off %d times in ten minutes near %s: leaving it for the hour", DRIVEN, from and from.name or string.format("%.0f %.0f", obs.x, obs.y)))
end

local function flee(obs, side)
  if obs.map ~= 0 and obs.map ~= 1 and obs.map ~= 530 then return false end    -- the open world only
  guards_seen(obs, memory.life)
  if memory.rally and memory.rally.defending then return false end              -- answering a call: stand
  if pvp.protected(obs) then memory.life.fleeing = nil return false end         -- where no player can touch another
  -- Sick, any enemy player within 80 yd is one on us, before it strikes, and
  -- we are outclassed by it whatever its level: Duntok, 30, sat out its
  -- sickness by Hammerfall, a player of 33 came, and it fought at a quarter
  -- of its strength and died (24 Dec 23:06).
  local ill = sick(obs)
  local foes, levels, friends, top = 0, 0, 1, 0
  for _, u in ipairs(obs.units) do
    if u.is_player and not u.dead then
      if u.hostile and (u.targeting_me or (u.distance < 30 and obs.in_combat) or (ill and u.distance < 80)) then     -- not a band passing by
        foes, levels, top = foes + 1, levels + u.level, math.max(top, u.level)
      elseif u.hostile == false and u.distance < 40 then
        friends = friends + 1
      end
    end
  end
  local s = memory.life
  -- rally.lua's plan says run (Tirion, #190: defenders too few to win): to its
  -- refuge, or a guard on the way, whatever the odds we see ourselves.
  local run = memory.rally and memory.rally.run
  if run and run.map ~= obs.map then run = nil end
  -- One on us when rally says run still runs: Tirion's split, 23 Dec, 13:33-
  -- 14:57 on 180 residents, standing died 49% of calls (42/86) and running 39%
  -- (40/103); no window favoured standing, and 50 of 88 standers fell under
  -- 25% and ran anyway. The arm is gone; running stays the rule.
  -- One player four or more levels over us is reason enough, from the first
  -- hit: the sum above lets a single 70 on a 36 through, and residents so
  -- caught fought and were dead in a median 17 s (Jaina, Thrall, 23 Dec).
  local outclassed = top >= obs.level + pvp.OVER or (ill and foes > 0)
  -- Caught short by a player: struck while low on mana (a mana user under
  -- 30%), under half health, or sitting to eat or drink. Judged in the first
  -- two seconds of their being on us, then held twenty seconds. Jaina, via
  -- Thrall, 22:35-23:15: 34 deaths to players within 20 s, 27 of them to one
  -- player, 10 caught resting; one player alone was never fled, so a caster
  -- caught sitting fought on an empty bar and Blink, Frost Nova, Ghost Wolf
  -- and Travel Form were never asked for.
  if foes == 0 then
    s.player_on = nil
  else
    s.player_on = s.player_on or obs.tick
    if obs.tick - s.player_on <= 8 and not (s.short_until and obs.tick < s.short_until) then
      local resting = memory.errands and type(memory.errands.resting) == "table"
      local why = resting and "caught resting" or pvp.low(obs)
      if why then
        s.short_until = obs.tick + 80
        wb.log(string.format("caught short by a player (level %d): %s", top, why))
      end
    end
  end
  local short = s.short_until ~= nil and obs.tick < s.short_until and foes > 0
  if not run and not outclassed and not short and (foes == 0 or (foes < 3 * friends and levels < 3 * obs.level * friends)) then
    if s.fleeing then s.fleeing = nil wb.log("no longer outnumbered") end
    return false
  end
  local to
  for _, u in ipairs(obs.units) do      -- Guards stand far above any quester: 55 and up.
    if not u.is_player and not u.dead and u.hostile == false and u.distance < 300 and
       (u.level >= 55 or math.floor((u.npc_flags or 0) / 65536) % 2 == 1) and (not to or u.distance < to.distance) then to = u end
  end
  -- Not to a town closed to us for its players (Thrall, 24 Dec): Dunnus ran
  -- for Tarren Mill six times in the hour it was closed to it. The next
  -- nearest guards, another town, or simply away from them.
  local function shut(place) return quest.contested(obs, place) end
  if not to and run and not shut(run) then
    to = { x = run.x, y = run.y, z = run.z, map = run.map, name = run.name or "the refuge",
           distance = math.sqrt((run.x - obs.x) ^ 2 + (run.y - obs.y) ^ 2) }
    -- The refuge over 600 yd off and a guard seen before within 300: to the
    -- guard (Thrall's bound). Tirion, 23 Dec 19:35-20:15, refuge runs that
    -- died by the nearest guard known: refuge 600-1000 with a guard 400+ off
    -- 23/47, 300-600 with one 200-400 off 6/57; runs to a guard 0/34. On
    -- arriving the guard is in sight: run to it by the guard branch above,
    -- and within 8 yd we stand and fight beside it, not past it.
    -- A spot with no way to it (off the walkable ground: on a ledge, in a
    -- building) is not asked again for an hour (Tirion, 21:35-22:15: 59 "no
    -- way to run to a guard seen before", the same five asking every 2 s).
    if to.distance > 600 then
      local best
      local noway = type(s.guards_noway) == "table" and s.guards_noway or {}
      for key, g in pairs(s.guards or {}) do
        if g.map == obs.map and not (noway[key] and obs.tick < noway[key]) and not shut(g) then
          local d = math.sqrt((g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2)
          if d < 300 and (not best or d < best.distance) then best = { x = g.x, y = g.y, z = g.z or obs.z, map = g.map, name = "a guard seen before", distance = d, key = key, refuge = to } end
        end
      end
      if best then to = best end
    end
  end
  if not to then
    for _, hub in ipairs(side.hubs or {}) do
      if hub.map == obs.map and not shut(hub) then
        local d = math.sqrt((hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2)
        if not to or d < to.distance then to = { x = hub.x, y = hub.y, z = hub.z, map = hub.map, distance = d, name = hub.name } end
      end
    end
  end
  -- Nowhere of ours but a closed town, or the nearest is over 600 yd and we
  -- stand in closed ground: 300 yd straight away from the nearest of them.
  if (not to or to.distance > 600) and shut(obs) then
    local near
    for _, u in ipairs(obs.units) do
      if u.is_player and u.hostile and not u.dead and u.x and (not near or u.distance < near.distance) then near = u end
    end
    -- One point, kept till we are there, half a minute is over or they stand
    -- nearer to it than we: reckoned anew from where we stood each time, the
    -- run went to and fro. Looked for once in two seconds at most.
    local w = near and wb.walkable and (type(s.off) == "table" and s.off or {})
    if w then
      local function gap(a) return math.sqrt((a.x - w.x) ^ 2 + (a.y - w.y) ^ 2) end
      local old = not w.at or obs.tick < w.at or obs.tick - w.at >= 120
      local done = w.x and (old or w.map ~= obs.map or w.refused or gap(obs) < 15 or gap(near) < gap(obs))
      if (not w.x or done) and (old or obs.tick - w.at >= 8 or w.refused) then
        local spot = spot_off(obs, near.x, near.y, not old and w.refused and w.i or nil)
        w = spot or {}
        w.at, w.map = obs.tick, obs.map
        s.off = w
      end
      if w.x then to = { x = w.x, y = w.y, z = w.z, map = obs.map, distance = math.max(gap(obs), 8), off = w, name = "away from them (the town is closed to us)" } end
    end
    if near and not (w and w.x) then
      -- Which way is chosen once in ten seconds (off_from asks the spawn data).
      local w = s.away
      if type(w) ~= "table" or obs.tick < w.at or obs.tick - w.at >= 40 then
        local _, _, turn = off_from(obs, near.x, near.y, 300)
        w = { at = obs.tick, turn = turn }
        s.away = w
      end
      local dx, dy = obs.x - near.x, obs.y - near.y
      local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
      local a = math.rad(w.turn or 0)
      dx, dy = (dx * math.cos(a) - dy * math.sin(a)) / d, (dx * math.sin(a) + dy * math.cos(a)) / d
      to = { x = obs.x + dx * 300, y = obs.y + dy * 300, z = obs.z, map = obs.map, distance = 300, name = "away from them (the town is closed to us)" }
    end
  end
  if not to then return false end
  -- Outclassed alone (no rally plan, not caught short, not outnumbered) and
  -- nothing of ours within 600 yd: stand and fight here. Tirion, 00:35-01:15,
  -- outclassed runs with no guard within 100 yd, died within 90 s: refuge
  -- 300-600 yd 7/75 (9%), over 600 yd 24/49 (49%); slowed made no difference.
  if outclassed and not run and not short and not (foes >= 3 * friends or levels >= 3 * obs.level * friends)
     and to.distance > 600 then
    if not s.stood_out or obs.tick - s.stood_out > 80 then
      wb.log(string.format("outclassed by a player of level %d, %d over us: %s %.0f yd off, too far to run: standing",
        top, top - obs.level, to.name or "refuge", to.distance) .. nearest_guard(obs, s))
    end
    s.stood_out = obs.tick
    if s.fleeing then s.fleeing = nil end
    return false
  end
  -- Dazed (1604) or slowed below a walker's run speed, for Tirion's join:
  -- on the run line, and on the death line if we fall in flight.
  local hurt = {}
  for _, a in ipairs(obs.auras or {}) do
    if a.spell == 1604 then hurt[#hurt + 1] = "dazed" break end
  end
  if obs.run_speed and obs.run_speed > 0 and obs.run_speed < 6.6 then hurt[#hurt + 1] = "slowed" end
  local tag = #hurt > 0 and (" (" .. table.concat(hurt, ", ") .. ")") or ""
  s.flight_hurt = s.flight_hurt and obs.tick - (s.flight_hurt.at or 0) < 120 and s.flight_hurt or { at = obs.tick }
  for _, h in ipairs(hurt) do s.flight_hurt[h] = true end
  s.flight_hurt.at = obs.tick
  if not s.fleeing or obs.tick - s.fleeing > 80 or (tag ~= "" and tag ~= s.flight_tag) then
    s.fleeing, s.flight_tag = obs.tick, tag
    if not run then driven_off(obs, side, foes > 0 and math.floor(levels / foes) or obs.level) end
    wb.log(string.format("%s: running to %s, %.0f yd" .. tag, run and (foes > 0 and string.format("rally says run, %d on us (levels %d)", foes, levels) or "rally says run (none on us now)")
      or outclassed and not (foes >= 3 * friends or levels >= 3 * obs.level * friends) and string.format("outclassed by a player of level %d, %d over us", top, top - obs.level)
      or short and not (foes >= 3 * friends or levels >= 3 * obs.level * friends) and string.format("caught short by %d player%s (level %d)", foes, foes == 1 and "" or "s", top)
      or string.format("outnumbered by %d players (levels %d)", foes, levels), to.name or "?", to.distance) .. nearest_guard(obs, s))
  end
  if to.distance < 8 then return false end      -- Among the guards: fight beside them.
  -- A flight not touched for ten seconds is over: the next is new and says
  -- how it goes (Tirion, 23 Dec: 94 of 702 run calls had no mode line, a
  -- flight kept from an earlier call to the same refuge).
  if s.flight and obs.tick - (s.flight.seen or s.flight.at) > 40 then s.flight = nil end
  -- Slowed, dazed or rooted in flight: the class's way out first (class.lua
  -- M.escape: a potion, a racial, the class's own), one press a tick. 131 of
  -- 206 deaths in flight were slowed, caught within 24-28 yd (Tirion, 23 Dec).
  local dazed, slowed = false, obs.run_speed and obs.run_speed > 0 and obs.run_speed < 6.6 or false
  for _, a in ipairs(obs.auras or {}) do if a.spell == 1604 then dazed = true break end end
  -- Struck by a player: the class's way out from the first blow, not only
  -- once a slow lands (Tirion, 23 Dec: players killed some residents in a
  -- median 17 s, before any slow; Thrall asked Varian and Jaina for this).
  local struck = false
  if obs.in_combat then
    for _, u in ipairs(obs.units) do
      if u.is_player and u.hostile and not u.dead and u.targeting_me then struck = true break end
    end
  end
  if (dazed or slowed or obs.rooted or struck) and class.escape then
    local chaser, n = nil, 0
    -- Players on us, and creatures with us as their target: a daze comes
    -- from a creature hitting us from behind (Thrall, 23 Dec).
    for _, u in ipairs(obs.units) do
      if u.hostile and not u.dead and (u.targeting_me or (u.is_player and (u.distance or 99) < 30)) then
        n = n + 1
        if not chaser or (u.distance or 99) < (chaser.distance or 99) then chaser = u end
      end
    end
    local before = memory.pressed_at
    -- Nobody on us (a snare outlasting its caster): nothing to break from, and
    -- the class files read the chaser (9 errors in hunter, paladin, rogue and
    -- warrior after 17:47, "attempt to index local 'chaser'": Tirion, 23 Dec).
    if chaser and class.escape(obs, chaser, { rooted = obs.rooted or false, dazed = dazed, slowed = slowed, struck = struck, foes = n }) then
      local spell = memory.pressed_at == obs.tick and before ~= obs.tick and memory.pressed_spell
      -- Logged once a spell a flight: ten quiet seconds start a new one.
      if not s.broke or obs.tick - s.broke.at > 40 or obs.tick < s.broke.at then s.broke = { spells = {} } end
      s.broke.at = obs.tick
      if spell and not s.broke.spells[spell] then
        s.broke.spells[spell] = true
        local f = wb.spell and wb.spell(spell)
        wb.log("breaking free: " .. tostring(f and f.name or spell) .. (chaser and (chaser.is_player and " (from a player)" or " (from a creature)") or ""))
      end
      if s.flight then s.flight.seen = obs.tick end
      return true
    end
  end
  if to.guid then
    local how = "to " .. (to.name or "a guard")
    if not s.flight or s.flight.how ~= how then wb.log("running " .. how .. " (a guard)") end
    s.flight = { at = obs.tick, seen = obs.tick, ok = true, how = how }
    if not obs.moving then wb.approach(to.guid, 4) end
    return true
  end
  if s.flight then s.flight.seen = obs.tick end
  -- A flight goes by the harness's own route, straight: travel's care for
  -- high ground refused the way and the runner stood and fought where it was
  -- (Bargor, 36, 23 Dec: "the way to -857 -571 crosses ground of level 45:
  -- not taken", its stuck count rising every tick; Tirion: 289 of 290 run
  -- deaths within a few yards of where the run began). Asked again every two
  -- seconds, as the attackers move.
  local f = s.flight
  -- Asked again every two seconds even while moving, as #305 had it: after
  -- #306 held one plan for the whole run, run calls died in every distance
  -- band (Tirion, 23 Dec: 150-300 yd 7% to 27%, 300-600 19% to 28%, 600-
  -- 1000 35% to 54%; runs that started at once 21% to 42%). A test window.
  if f and f.ok and obs.tick >= f.at and obs.tick - f.at < 8 and (obs.moving or obs.tick - f.at < (f.planning and 8 or 3)) then return true end
  -- wb.move_to answers nil, "planning: ..." while a route is worked out off the
  -- loop and the walk begins a moment later: that is a yes (as raid, quest,
  -- errands and travel read it), not "no way" (Thrall, 23 Dec: 2,366 such
  -- answers read as refusals in 15:33-16:13). A build after 1efbb17 says true, 2.
  local function planning(why) return type(why) == "string" and string.find(why, "planning", 1, true) ~= nil end
  -- Two yeses to the refuge that never set us moving: the plan failed off
  -- the loop. The step away instead.
  local stalls = f and f.ok and not obs.moving and f.how == "to " .. (to.name or "?") and (f.stalls or 0) + 1 or 0
  local ok, why
  if stalls < 2 then ok, why = wb.move_to(to.x, to.y, to.z) else why = "no route came" end
  local planned = ok == true and why == 2 or not ok and planning(why)
  if planned then ok = true end
  -- A guard seen before with no way to it: that spot closed for an hour, and
  -- the refuge asked at once, not a fight here.
  -- First the nearest walkable point within 25 yd of it (wb.walkable, where the
  -- binary has it): the guard stood on a ledge or in a building, and the spot
  -- kept is off the mesh (Tirion, 22:35-23:15: closed spots all in Tarren
  -- Mill and Refuge Pointe). Kept there for the next run, said.
  if not ok and to.key and to.refuge and wb.walkable and not (type(why) == "string" and string.find(why, "server is moving us", 1, true)) then
    local x, y, z = wb.walkable(to.x, to.y, to.z, 25)
    if x and y and (math.abs(x - to.x) > 0.5 or math.abs(y - to.y) > 0.5 or math.abs((z or to.z) - to.z) > 0.5) then
      local ok2, why2 = wb.move_to(x, y, z)
      local planned2 = ok2 == true and why2 == 2 or not ok2 and planning(why2)
      if ok2 or planned2 then
        wb.log(string.format("the guard seen at %.0f %.0f is off the walkable ground: to %.0f %.0f %.0f, %.0f yd aside", to.x, to.y, x, y, z or to.z,
          math.sqrt((x - to.x) ^ 2 + (y - to.y) ^ 2)))
        local g = s.guards and s.guards[to.key]
        if type(g) == "table" then g.x, g.y, g.z = x, y, z or g.z end
        s.guards_dirty = true
        to = { x = x, y = y, z = z, map = to.map, name = to.name, distance = to.distance }
        ok, why, planned = true, why2, planned2
      end
    end
  end
  if not ok and to.key and to.refuge and not (type(why) == "string" and string.find(why, "server is moving us", 1, true)) then
    s.guards_noway = type(s.guards_noway) == "table" and s.guards_noway or {}
    s.guards_noway[to.key] = obs.tick + 14400
    wb.log(string.format("no way to the guard seen at %.0f %.0f (%s): not asked for an hour", to.x, to.y, tostring(why or "no reason given")))
    to = to.refuge
    ok, why = wb.move_to(to.x, to.y, to.z)
    planned = ok == true and why == 2 or not ok and planning(why)
    if planned then ok = true end
  end
  if not ok and to.off and not (type(why) == "string" and string.find(why, "server is moving us", 1, true)) then to.off.refused = true end   -- the next point, next time
  local how = "to " .. (to.name or "?")
  local shoved = type(why) == "string" and string.find(why, "server is moving us", 1, true) ~= nil
  if not ok and foes == 0 and not shoved then
    -- No way there and nobody on us: forty yards straight away from them.
    -- With someone on us it died every time (13 of 13, 17:01-17:41, 11 of
    -- them "the server is moving us": charged or knocked back mid-step):
    -- fight instead (Thrall, 23 Dec).
    local ax, ay, n = 0, 0, 0
    for _, u in ipairs(obs.units) do
      if u.is_player and u.hostile and not u.dead and u.x and (u.distance or 99) < 40 then ax, ay, n = ax + u.x, ay + u.y, n + 1 end
    end
    if n > 0 then
      local dx, dy = obs.x - ax / n, obs.y - ay / n
      local len = math.sqrt(dx * dx + dy * dy)
      if len < 1 then dx, dy, len = 1, 0, 1 end
      ok, why = wb.move_to(obs.x + 40 * dx / len, obs.y + 40 * dy / len, obs.z)
      planned = ok == true and why == 2 or not ok and planning(why)
      if planned then ok = true end
      how = "away from them"
    end
  end
  if not f or f.how ~= how or f.ok ~= (ok and true or false) then
    wb.log(ok and ("running " .. how) or ("no way to run " .. how .. ": " .. tostring(why or "no reason given") .. ": fighting here"))
  end
  s.flight = { at = obs.tick, seen = obs.tick, ok = ok and true or false, how = how, planning = planned and true or nil, stalls = stalls }
  return ok and true or false
end

-- "seen towns last on", "seen towns last off": a trial (27 Dec). A town by which one of ours saw an enemy player this hour
-- is closed to rides since 25 Dec, when ten shared what they saw. Two thousand do now: from 05:25 to 06:25 on 27 Dec 247
-- newcomers were refused one, and about ten set out. With it such a town comes last, as for a move by land (leave_zone).
local LAST_OF_ALL = 1000         -- over any difference of levels: only an order, no measure
function M.input(text)
  local want = string.match(text, "^seen towns last (o[nf]+)$")
  if want ~= "on" and want ~= "off" then return false end
  memory.life = memory.life or {}
  memory.life.seen_last = want == "on"
  if rawget(wb, "kept") and rawget(wb, "keep") then      -- outlives a restart, as the switch in over_sea.lua
    local k = wb.kept()
    k = type(k) == "table" and k or {}
    k.seen_last = want == "on"
    wb.keep(k)
  end
  wb.log("towns with enemy players seen: " .. (want == "on" and "last" or "never") .. " for a ride")
  return true
end

-- The switch as last told, read back once after a restart.
local function seen_last()
  local s = memory.life
  if s.seen_last == nil and not s.seen_read then
    s.seen_read = true
    local k = rawget(wb, "kept") and wb.kept()
    if type(k) == "table" and type(k.seen_last) == "boolean" then
      s.seen_last = k.seen_last
      if s.seen_last then wb.log("towns with enemy players seen: last for a ride, as before the restart") end
    end
  end
  return s.seen_last == true
end

-- Whether every town of ours on this map is for lower levels than ours (the Draenei's isles past 20).
local function towns_outgrown(obs, side)
  local any = false
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == obs.map then
      if obs.level <= hub.to then return false end
      any = true
    end
  end
  return any
end

-- Our towns on this map all looked round at about our level and nothing left
-- to do, while another map, reached by a transport (ride.lua), has a town of
-- our level not yet looked round: ride there (Dunbel, 17, three windows at 0 xp
-- in Silverpine and Tirisfal; the Barrens are full of quests for 17).
local function worked_out(obs, side, stalled)
  local seen = stalled and {} or memory.life.surveyed or {}
  local ride = include("ride")
  -- Across water on this same map: a boat within the map reaches it sooner
  -- than we would walk (Teldrassil to Auberdine, both Kalimdor; Muradin).
  local function across(hub)
    local r = hub.map == obs.map and ride.route(obs, hub)
    return r and r.from.map == r.to.map
  end
  for _, hub in ipairs(side.hubs or {}) do
    if not stalled and hub.map == obs.map and not across(hub) and obs.level >= hub.from and obs.level <= hub.to and obs.level >= (seen[hub.name] or -9) + 3 then return nil end
  end
  -- Only a map a ride reaches from here (Tranquillien is on map 530: the orb, not a ride).
  -- The town whose levels fit ours best, here or there (the middle of its
  -- range nearest our level): stalled at 17 in Silverpine, Ratchet (15-22)
  -- over the Sepulcher (10-20); a ride only when the best is across the sea,
  -- a tie going to the other side (where we stalled is no better).
  -- Where every town of the map is for lower levels than ours, nothing is to be had by staying: then a seen one comes last
  -- too, not never. Bexgor and Puxgor (33, 32) came to the Draenei's isles for their riding lesson at 07:23 and
  -- 06:31 on 27 Dec, and were still there at 05:30 the next day: Nijel's Point was refused them every hour as seen.
  -- Nor for one in broken gear that earns nothing here (stalled) and so cannot have it mended: Kulnus (31) in Dustwallow, whose
  -- creatures are of 36 and over, gained nothing from 05:01 to 10:03 on 29 Dec, died 12 times and had 47 copper, while
  -- Refuge Pointe was refused it every hour as seen. Not for everybody stalled: 1,146 newcomers were refused a ride so.
  local e = memory.errands
  local ruined = stalled and type(e) == "table" and (e.broken or e.ragged) and true or false
  local always = ruined or towns_outgrown(obs, side)
  local trial = seen_last()
  local last = always or trial
  local function fit(hub) return math.abs((hub.from + hub.to) / 2 - obs.level) + (last and M.sighted(obs, hub) and LAST_OF_ALL or 0) end
  local here_best, there_best, there_hub
  local function weigh()
    here_best, there_best, there_hub = nil, nil, nil
    for _, hub in ipairs(side.hubs or {}) do
      if obs.level >= hub.from and obs.level <= hub.to and obs.level >= (seen[hub.name] or -9) + 3 then
        if hub.map == obs.map and not across(hub) then
          if not here_best or fit(hub) < here_best then here_best = fit(hub) end
        -- Never across the sea to a town where one of ours saw an enemy player
        -- this hour: Dunzin, 27, stalled in the Barrens, was taken to Tarren
        -- Mill while four of ours were leaving it, and made its home there (25
        -- Dec 05:50).
        elseif (not there_best or fit(hub) < there_best) and ride.route(obs, hub) then
          if last or not M.sighted(obs, hub) then there_best, there_hub = fit(hub), hub
          elseif not here_best or fit(hub) <= here_best then
            -- Said once an hour a town, to count whom this holds back (Thrall).
            local said = memory.life.passed_over or {}
            memory.life.passed_over = said
            if not said[hub.name] or obs.tick < said[hub.name] or obs.tick - said[hub.name] >= 14400 then
              said[hub.name] = obs.tick
              wb.log(string.format("no ride to %s%s: one of ours saw an enemy player by it this hour", hub.name, trial and " but for the trial" or ""))
            end
          end
        end
      end
    end
  end
  -- On trial, whom the rule would have refused is said all the same, by the rule itself: the two halves are held against each
  -- other from that moment on (tools/seen_towns_trial.py reads both lines).
  if trial and not always then
    last = false
    weigh()
    last = true
  end
  weigh()
  if there_best and (not here_best or there_best <= here_best) then
    if there_best >= LAST_OF_ALL then wb.log(string.format("a ride to %s, though one of ours saw an enemy player by it this hour", there_hub.name)) end
    return there_hub
  end
  if there_best or here_best then return nil end
  return M.by_two_rides(obs, side)
end
-- No town for our level on this map, nor on one a single ride reaches: the far
-- dock of a ride from which a second ride reaches one, as a place to ride to
-- (onward: the second is not made to wait, ride_away). Draenei past 20: their
-- boat ends at Auberdine (10 to 20), and no town of ours on Kalimdor takes
-- them before 30; the next boat goes to the Eastern Kingdoms (25 Dec).
function M.by_two_rides(obs, side)
  local ride = include("ride")
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == obs.map and obs.level >= hub.from and obs.level <= hub.to then return nil end
  end
  -- Looked for once a minute, not on each tick that has nothing to do.
  local s = memory.life
  if type(s.two_at) == "number" and obs.tick >= s.two_at and obs.tick - s.two_at < 240 then return nil end
  s.two_at = obs.tick
  local best, least
  for _, r in ipairs(ride.ROUTES) do
    for _, way in ipairs({ { r.a, r.b }, { r.b, r.a } }) do
      local from, far = way[1], way[2]
      if from.map == obs.map and far.map ~= obs.map then
        local first = ride.route(obs, far)
        for _, hub in ipairs(first and first.to.map == far.map and side.hubs or {}) do
          if hub.map ~= obs.map and hub.map ~= far.map and obs.level >= hub.from and obs.level <= hub.to and
             ride.route(first.to, hub) and (seen_last() or not M.sighted(obs, hub) or towns_outgrown(obs, side)) then
            local off = math.abs((hub.from + hub.to) / 2 - obs.level) + (M.sighted(obs, hub) and LAST_OF_ALL or 0)
            if not best or off < least then
              best, least = { name = hub.name, map = far.map, x = first.to.x, y = first.to.y, z = first.to.z, onward = true }, off
            end
          end
        end
      end
    end
  end
  if best and least >= LAST_OF_ALL then wb.log(string.format("a ride on to %s, though one of ours saw an enemy player by it this hour", best.name)) end
  return best
end
M.worked_out = worked_out   -- for dev/brain-checks/ride_not_to_held.lua
local function ride_away(obs, side)
  local ride = include("ride")
  if not ride.allowed() or obs.in_combat then return false end
  -- Under a twentieth of a level in forty minutes is stalled, whatever quests
  -- are held (Dunbel, 17, held quest 369 and skinned for an hour: 88 xp).
  local s = memory.life
  local have, need = 0, 1
  if wb.xp then have, need = wb.xp() end
  have, need = have or 0, need or 1
  if not s.xp_at or obs.level ~= s.xp_level or have < (s.xp_seen or 0) then s.xp_seen, s.xp_at, s.xp_level = have, obs.tick, obs.level end
  if obs.tick - s.xp_at > 9600 then
    s.stalled = have - s.xp_seen < need / 20
    if s.stalled then quest.reopen() end
    s.xp_seen, s.xp_at = have, obs.tick
  end
  local stalled = s.stalled
  if not memory.life.ride then
    if ride.resting(obs) then return false end
    -- Two hours on a map after a ride, and the walk to town done, before the
    -- next: Dunbel, stalled in Silverpine at 17, rode to Orgrimmar, was
    -- called stalled again on the walk to the Crossroads (the forty minutes
    -- began before the ride) and rode straight back, then again.
    if s.landed or (s.rode_at and obs.tick >= s.rode_at and obs.tick - s.rode_at < 28800) then return false end
    -- Landed half way (by_two_rides): on, whatever quest of this map is held;
    -- for an hour, then this map is as any other.
    local through = type(s.through) == "table" and s.through.map == obs.map and obs.tick >= s.through.at and obs.tick - s.through.at < 14400
    local paid = not through and include("over_sea").choose(obs, side)      -- finished quests taken over there
    if not paid and not stalled and not through and quest.at_hand(obs) > 0 then return false end
    local to_hub = not paid and worked_out(obs, side, stalled)    -- the town; ride.route picks the dock nearest it
    local route = paid or to_hub and ride.route(obs, to_hub)
    if not route then return false end
    memory.life.ride = route
    route.onward = to_hub and to_hub.onward
    wb.log(paid and "to the " .. route.name or string.format("%s: to the %s%s", stalled and "no experience in forty minutes" or "nothing left here for us", route.name,
                         to_hub.onward and ", and on from there for " .. to_hub.name or ""))
  end
  local route = memory.life.ride
  if not route then memory.ride = nil return false end
  if include("over_sea").fallen(obs, route) then memory.life.ride, memory.ride = nil, nil return false end
  -- To the dock by the town's own way out, as a leave walks (out_by_via).
  if type(route.from) == "table" and route.from.x and obs.map == route.from.map and not (wb.riding and wb.riding()) and
     out_by_via(obs, side, route.from, route) then return true end
  local state = ride.step(obs, route, walk)
  if state == "there" then
    s.landed, s.landed_said, s.landed_stuck, s.rode_at = obs.tick, nil, nil, not route.onward and obs.tick or nil
    s.through = route.onward and { map = obs.map, at = obs.tick } or nil
    if route.hand_in then s.landed = nil else M.moved(obs, route.name) end      -- there and back: no new home
    if not route.onward then include("over_sea").landed(obs, route, M.next_hub(obs, side, nil, true), side.towns ~= nil) end
    s.xp_seen, s.xp_at, s.xp_level, s.stalled = have, obs.tick, obs.level, nil   -- a new map, a new count
  end
  if state == "there" or state == "failed" then memory.life.ride, s.stalled = nil, nil return false end
  return true
end

-- The "ride [map]" input: a ride now, to that map (default: the other end of
-- the first route from here), or to the dock nearest a place { map, x, y }, for a
-- watched first ride. Returns what it did.
function M.ride_now(obs, to_map)
  local ride = include("ride")
  if not obs then return "no observation yet" end
  if not ride.allowed() then return "not allowed to ride" end
  if not to_map then
    for _, r in ipairs(ride.ROUTES) do
      if r.a.map == obs.map then to_map = r.b.map break end
      if r.b.map == obs.map then to_map = r.a.map break end
    end
  end
  local route = to_map and ride.route(obs, to_map, true)     -- an order may try an unproven route
  if not route then return "no route from map " .. tostring(obs.map) .. " to " .. (type(to_map) == "table" and string.format("%d %.0f %.0f", to_map.map, to_map.x, to_map.y) or tostring(to_map)) end
  memory.ride, memory.life.ride = nil, route
  memory.life.landed = nil                   -- just off another ride: this one first, not the walk to town
  wb.log("asked to ride: to the " .. route.name .. ", from " .. route.from.at)
  return "riding the " .. route.name
end

-- Enemy players seen, by town, shared between our characters (a board:
-- one entry each, { seen = { [town] = obs.time } }). Posted at most once in
-- five minutes; a town is "sighted" for an hour after any of ours saw one
-- within 1,500 yd of it.
local FOES = "foesseen"
local function sight(obs, side)
  local s = memory.life
  -- Looked for once in two seconds, not each tick (Thrall: the tick is dear).
  if obs.tick % 8 ~= 0 then return end
  if not (wb.post and type(obs.time) == "number") or (s.sight_at and obs.tick >= s.sight_at and obs.tick - s.sight_at < 1200) then return end
  local any = false
  for _, u in ipairs(obs.units) do if u.is_player and u.hostile and not u.dead then any = true break end end
  if not any then return end
  s.sight_at = obs.tick
  s.sights = type(s.sights) == "table" and s.sights or {}
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == obs.map and math.abs(hub.x - obs.x) < 1500 and math.abs(hub.y - obs.y) < 1500 then s.sights[hub.name] = obs.time end
  end
  for name, at in pairs(s.sights) do if type(at) ~= "number" or obs.time - at > 3600 then s.sights[name] = nil end end
  wb.post(FOES, { seen = s.sights })
end
local function sighted(obs, hub)
  if not (wb.posters and wb.posted and type(obs.time) == "number") then return false end
  local s = memory.life
  if type(s.sighted) ~= "table" or obs.tick < s.sighted.at or obs.tick - s.sighted.at > 240 then
    local set = {}
    for _, name in ipairs(wb.posters(FOES) or {}) do
      local e = wb.posted(FOES, name)
      for town, at in pairs(type(e) == "table" and type(e.seen) == "table" and e.seen or {}) do
        if type(at) == "number" and obs.time - at < 3600 and obs.time >= at then set[town] = true end
      end
    end
    s.sighted = { at = obs.tick, set = set }
  end
  return s.sighted.set[hub.name] == true
end
M.sight, M.sighted = sight, sighted   -- for dev/brain-checks/leave_zone.lua

-- Leaving a zone for the hour (Thrall, 24 Dec): its town closed for players
-- five or more levels over us. hw, 18:51-19:51: thirteen deaths to players
-- of 35 to 41 in Hillsbrad, six of ten characters, and those shut out stood
-- idle a third of the hour. To a town chosen from the data: on this map,
-- outside the closed ground, where none of ours saw an enemy player this
-- hour; one whose levels fit ours first (two under its range will do), else
-- any town of ours: out the far side rather than standing. True while on
-- the way.
-- Within 1,500 yd of the town we leave for, the way is asked once: true when it
-- is only part of a way and ends over 300 yd short of the town; "planning" while
-- worked out (half a minute at most). So near, the planner does not run out of
-- search: whole ways of 2,100 yd are found. Revantusk Village lies under the
-- Hinterlands cliffs: from Hammerfall the way ends on a shelf 634 yd short, and
-- four residents walked to that one spot and stuck (25 Dec).
local function ends_short(obs, L)
  local to = L.to
  if L.looked == to.name or not rawget(wb, "path") or (to.x - obs.x) ^ 2 + (to.y - obs.y) ^ 2 > 1500 ^ 2 then return false end
  local route, no = wb.path(to.x, to.y, to.z or obs.z)
  if not route and no and string.find(no, "planning", 1, true) then
    if type(L.look_at) ~= "number" or obs.tick < L.look_at then L.look_at = obs.tick end
    if obs.tick - L.look_at < 120 then return "planning" end
  end
  L.looked, L.look_at = to.name, nil
  local last = route and route.partial and route.points and route.points[#route.points]
  return last and (last[1] - to.x) ^ 2 + (last[2] - to.y) ^ 2 > 300 ^ 2 or false
end

local function leave_zone(obs, side)
  local s = memory.life
  -- The towns to leave for: side.towns where a policy gives one (Tirion's
  -- residents: side.hubs is the one inn a resident lives by, and with only
  -- that no other town was ever found), else side.hubs as for the questers.
  local towns = side.towns or side.hubs or {}
  local L = s.leave
  if type(L) ~= "table" or type(L.till) ~= "number" or obs.tick < L.till - 14400 or L.map ~= obs.map then
    s.leave = nil
    return false
  end
  -- Out by the hearthstone (escape): what is near home is ours to choose again.
  if L.driven and L.x and s.hearth_at and s.hearth_at > L.till - 14400 and (obs.x - L.x) ^ 2 + (obs.y - L.y) ^ 2 > 1500 ^ 2 then
    s.leave = nil
    return false
  end
  if obs.tick >= L.till then
    -- The hour is up. Held still (an enemy player seen by it this hour, by
    -- any of ours): away for another, its ground closed again. Dunzin's hour
    -- ended at 20:55 with the players still there; it went back for the inn
    -- and died four times more (24 Dec).
    local from
    for _, hub in ipairs(side.hubs or {}) do if hub.name == L.from then from = hub end end
    for _, hub in ipairs(towns) do if hub.name == L.from then from = hub end end
    if not (from and sighted(obs, from)) then
      s.leave = nil
      return false
    end
    L.till = obs.tick + 14400
    quest.contest(obs, from.x, from.y, 1500, 14400)
    -- Chosen anew: where we were sent may be shut since, or was never found.
    -- The tries too: kept, the first town refused in the new hour ended it.
    L.to, L.there, L.skip, L.via_done, L.tries = nil, nil, nil, nil, nil
    wb.log(string.format("%s is held still: away for another hour", L.from))
  end
  if obs.in_combat or L.there then return false end
  if L.to == nil then
    -- A town where one of ours saw an enemy player this hour comes after
    -- every town where none did, and is not ruled out: with the residents
    -- posting too, every town on the map was ruled out and Dunhil stayed to
    -- die three times round Southshore (24 Dec).
    -- So does one we left ourselves for players in the last four hours, seen
    -- or not: Tartok had moved from Tarren Mill to Hammerfall, was killed
    -- there three times, and was sent back to Tarren Mill (Tirion, 25 Dec).
    -- Nor does it count as suiting us: a ride to another map comes first.
    s.left_towns = type(s.left_towns) == "table" and s.left_towns or {}
    if L.from then s.left_towns[L.from] = obs.tick end
    local best, rank, suits, again
    for _, hub in ipairs(towns) do
      local before = s.left_towns[hub.name]
      before = type(before) == "number" and obs.tick >= before and obs.tick - before < 57600
      local d = math.sqrt((hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2)
      if hub.map == obs.map and hub.name ~= L.from and not quest.contested(obs, hub) and not (L.skip and L.skip[hub.name]) and
         not too_far(obs, hub, d) then
        local fits = obs.level >= hub.from and obs.level <= hub.to and 0 or (obs.level >= hub.from - 2 and obs.level <= hub.to and 1 or 2)
        local r = (sighted(obs, hub) and 1000000 or 0) + (before and 1000000 or 0) + fits * 100000 + d
        if not best or r < rank then best, rank, suits, again = hub, r, fits < 2 and not before, before end
      end
    end
    -- No town left here that suits our level (every one closed, or no way
    -- to it): a town on another map that a ride reaches, when its levels are
    -- nearer ours than the best left here. Dunhil, 30, Tarren Mill held and
    -- no way round to Hammerfall, stood 10,107 of 14,400 ticks with only
    -- the Sepulcher (10 to 20) to go to (24 Dec 22:23). The game has places
    -- for every level: nobody has to live where it is held (the owner).
    if best and not suits then
      local ride = include("ride")
      local here = again and 1e9 or math.abs((best.from + best.to) / 2 - obs.level)
      local there, route, least
      for _, hub in ipairs(ride.allowed() and not s.ride and towns or {}) do
        local r = hub.map ~= obs.map and ride.route(obs, hub)
        local off = r and math.abs((hub.from + hub.to) / 2 - obs.level)
        if r and off < here and (not least or off < least) then there, route, least = hub, r, off end
      end
      if route then
        s.ride = route
        L.to = false
        wb.log(string.format("players of level %d hold %s and no town here suits level %d: to the %s, for %s", L.level or 0, L.from or "the town", obs.level, route.name, there.name))
        return false
      end
    end
    L.to = best or false
    if best then
      wb.log(string.format("players of level %d hold %s: leaving for %s, %.0f yd, for the hour", L.level or 0, L.from or "the town", best.name,
                           math.sqrt((best.x - obs.x) ^ 2 + (best.y - obs.y) ^ 2)))
    else
      -- No town of ours here at all: a town on another map a ride reaches,
      -- the one whose levels are nearest ours (ride.lua; ride_away steers).
      local ride = include("ride")
      local there, route, least
      for _, hub in ipairs(ride.allowed() and not s.ride and towns or {}) do
        local r = hub.map ~= obs.map and ride.route(obs, hub)
        local off = r and math.abs((hub.from + hub.to) / 2 - obs.level)
        if r and (not least or off < least) then there, route, least = hub, r, off end
      end
      if route then s.ride = route end
      wb.log(route and string.format("players of level %d hold %s and no other town of ours is on this map: to the %s, for %s", L.level or 0, L.from or "the town", route.name, there.name)
                    or string.format("players of level %d hold %s and no other town of ours is free on this map", L.level or 0, L.from or "the town"))
    end
  end
  if not L.to then return false end
  if out_by_via(obs, side, L.to, L) then return true end
  local short = ends_short(obs, L)
  if short == "planning" then
    if obs.moving then wb.stop() end
    return true
  end
  local state = short and "short" or to_town(obs, L.to)
  if state == "going" then return true end
  wb.log(string.format("leaving %s: %s %s", L.from or "the town", state == "there" and "at" or short and "the way ends short of" or "no way on to", L.to.name))
  if state ~= "there" and (L.tries or 0) < 3 then
    -- No way to it: not that one; another is chosen, or the ride.
    L.skip = type(L.skip) == "table" and L.skip or {}
    L.skip[L.to.name], L.to, L.tries, L.via_done = true, nil, (L.tries or 0) + 1, nil
    return false
  end
  L.there, L.noway = true, state ~= "there" or nil
  M.moved(obs, L.from)
  return false
end

-- Our town is held, its ground closed to us for the hour, and there is no town to leave for and no ride we can get to:
-- then the closing keeps us from all there is, and every hour again while players are seen there. Asked only when nothing
-- else was found to do, so it is opened. They may drive us off again; that closes it anew. Corwell (level 1 and 2, a
-- priest), driven off at Goldshire, was sent to the boat, refused the way to it for ground of level 6, and stood from 18:38
-- on 31 Dec to 09:24, 43,000 of 62,000 seconds of its life, with a finished quest for Northshire in its log: 1,500 yards
-- round Goldshire hold Northshire too.
function M.no_way_out(obs)
  local s = store()
  local L = s.leave
  if type(L) ~= "table" or L.to ~= false or s.ride then return false end
  s.leave = nil
  quest.reopen_contested(obs)
  wb.log(string.format("no way out of the ground held by players near %s, and nothing to do in it: open to us again", L.from or "here"))
  return true
end

M.leave_zone = leave_zone   -- for dev/brain-checks/leave_zone.lua
M.leave_by_orb = leave_by_orb   -- for dev/brain-checks/orb.lua

-- With `calm` (just off a ride) a town where ours saw an enemy player this
-- hour comes after every other; not in general, or all would pace between two.
-- A town we did not reach: ten minutes. When travel's judge refused the way for
-- ground over us a second time at the same level (the first may lie in where we
-- started: Dungor was refused from Ratchet), until we have gained one, four hours
-- at most: the ground does not change, we do. Duntok (30) set out for Freewind Post again and again
-- through ground of 35 before it, went thousands of yards off to hunt between,
-- and gained nothing in an hour (25 Dec).
local HOT_HUB = 57600
-- A town beyond the Deeprun tunnel whose way from the far door is over ground too high for us:
-- not gone through for again at this level. Rezshan and Narmik (5) went twice for Kharanos and
-- were refused at Ironforge both times, some 24 minutes of their first hour (26 Dec).
-- hot_across: town -> the level we had. It closes the crossing only: on that side already, the
-- town is judged as any other.
local function shut_beyond(obs, hub)
  local h = type(memory.life.hot_across) == "table" and memory.life.hot_across[hub.name]
  return type(h) == "number" and obs.level <= h and beyond(obs, hub) ~= nil
end
local function shut(obs, hub, why)
  local L = memory.life
  L.hot_across = type(L.hot_across) == "table" and L.hot_across or {}
  L.hot_across[hub.name] = obs.level
  wb.log(string.format("%s: %s; not through the tunnel for it at level %d", hub.name, why, obs.level))
end
-- Judged before the crossing, once for a town and level, and only where a town as good lies on
-- this side: the first way may be hot and one round it fair (47 of 83 for Lakeshire, to 26 Dec).
-- True when the crossing is off. The answer takes a moment; we walk on to the door meanwhile.
local function hot_beyond(obs, side, hub)
  local into = beyond(obs, hub)
  local L, t = memory.life, type(memory.travel) == "table" and memory.travel.tunnel
  -- By the tunnel now, not by a flight (travel.lua has weighed the two).
  if not into or type(t) ~= "table" or t.air or t.x ~= hub.x or t.y ~= hub.y or not (hub.z and wb.path_from and wb.ground_levels and travel.hottest and travel.tunnel_ends) then return false end
  local key = hub.name .. " " .. obs.level
  -- A place gone to for its quests (quest_places.lua) has no levels of its own to weigh a town here against: it is
  -- judged always, for there is other work on this side; and refused, it stays so at this level. (Raxgor, Kulbel, Juxdan
  -- and Hexgor failed here on every tick, 26 Dec 18:01.)
  local place = type(hub.to) ~= "number"
  if place and shut_beyond(obs, hub) then return true end
  if L.judged_across == key then return false end
  local as_good = place
  for _, h in ipairs(not place and side.hubs or {}) do
    if h.map == obs.map and obs.level >= h.from and obs.level <= h.to and h.to >= hub.to and not beyond(obs, h) then as_good = true break end
  end
  if not as_good then return false end
  local door = travel.tunnel_ends[into == "south" and "north" or "south"].door
  local way, why = wb.path_from(door.x, door.y, door.z, hub.x, hub.y, hub.z)
  if not way and type(why) == "string" and string.find(why, "planning", 1, true) then return false end
  L.judged_across = key
  if not way then return false end
  local x, y, high = travel.hottest({ map = door.map, x = door.x, y = door.y, level = obs.level, race = obs.race }, way.points, hub)
  if not x then return false end
  shut(obs, hub, string.format("ground of level %d at %.0f %.0f beyond the tunnel", high, x, y))
  return true
end
local function not_reached(obs, hub)
  local L = memory.life
  L.hubs = L.hubs or {}
  L.hubs[hub.name] = obs.tick + 2400
  -- travel.lua's own refusal of this goal (as quest.lua reads it); it holds there for ten minutes.
  local tv = memory.travel
  local r = type(tv) == "table" and tv.too_hot
  if type(r) == "table" and r.map == obs.map and math.abs(r.x - hub.x) < 40 and math.abs(r.y - hub.y) < 40 and obs.tick >= r.at and obs.tick - r.at < 2400 then
    L.hot_hubs = type(L.hot_hubs) == "table" and L.hot_hubs or {}
    if L.through == hub.name and not beyond(obs, hub) then shut(obs, hub, "refused after the crossing") end
    local h = L.hot_hubs[hub.name]
    local again = type(h) == "table" and h.level == obs.level and obs.tick >= h.at and obs.tick - h.at < HOT_HUB
    L.hot_hubs[hub.name] = { at = obs.tick, level = obs.level, twice = again }
    if again then wb.log(string.format("no way to %s for level %d, twice refused: not before the next", hub.name, obs.level)) end
  end
  L.through = nil
end
local function too_hot(obs, hub)
  local h = type(memory.life.hot_hubs) == "table" and memory.life.hot_hubs[hub.name]
  return type(h) == "table" and h.twice and obs.level <= h.level and obs.tick >= h.at and obs.tick - h.at < HOT_HUB
end
-- A new town within NEW_TOWN yards is gone to. Once on the way it stays the goal
-- a good way past that line, and before one that is only a little nearer: the
-- 4,000 yards were a line to pace on. Loxbel, Pelnus, Noxnus, Rendan and Mulsyn
-- stood in Loch Modan 4,013 to 4,020 yd from Lakeshire, Nexmir, Voxzin and Zoldan
-- in Lakeshire as far from Thelsamar: a step nearer and the town was the goal, a
-- step back a quest, up to 460 ways asked for in two minutes (25 Dec).
local NEW_TOWN, PAST_IT, HELD_FOR = 4000, 800, 1200   -- yards, yards, ticks since we last walked to it
local function bound_for(obs, hub)
  local b = memory.life.bound
  return type(b) == "table" and b.name == hub.name and b.map == obs.map and type(b.at) == "number" and
         obs.tick >= b.at and obs.tick - b.at < HELD_FOR
end
-- The town a leave on now took us from, with another to go to: Tartok, sent from Tarren Mill to Brill, flew back to it as the
-- only town it knew, and was sent off again, ten times in two hours (Tirion, 27 Dec). With nowhere else to go it is still ours.
local function town_left(obs, hub)
  local L = memory.life and memory.life.leave
  return type(L) == "table" and L.from == hub.name and L.to ~= false and L.map == obs.map and type(L.till) == "number" and
         obs.tick < L.till and obs.tick >= L.till - 14400
end
local function next_hub(obs, side, new, calm)
  local best, least
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == obs.map and obs.level >= hub.from and obs.level <= hub.to then
      local d = math.sqrt((hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2)
      local tired = memory.life.hubs and memory.life.hubs[hub.name]
      local seen = new and (memory.life.surveyed or {})[hub.name]
      -- A far place only within 8,000 yd or by a flight (too_far).
      if not (tired and obs.tick < tired) and (calm or not town_left(obs, hub)) and not too_hot(obs, hub) and not shut_beyond(obs, hub) and not (seen and obs.level < seen + 3) and not (new and d > NEW_TOWN + (bound_for(obs, hub) and PAST_IT or 0)) and not too_far(obs, hub, d) then
        local cost = d + (calm and sighted(obs, hub) and 1000000 or 0) - (new and bound_for(obs, hub) and PAST_IT or 0)
        if not best or cost < least then best, least = hub, cost end
      end
    end
  end
  return best
end
-- Whether a walk to `hub`, with no quest to do, would only be a round of towns
-- we know: looked round at about our level, while a town of our level is within
-- 1,500 yd of us. Then creatures of our level here instead. Dunsyn (21, no
-- quest left) was sent between Ratchet, Camp Taurajo and Splintertree every
-- ten minutes, now by wind rider: six flights, 2,580 copper, 699 experience
-- in the hour to 08:10 (25 Dec).
-- Once it says stay, it holds for half an hour wherever the hunt leads: the
-- 1,500 yards were a line to pace on. Elnsyn stood 1,499.5 yd from Menethil for
-- twenty minutes and more, the hunting ground on the one side and the town on
-- the other, a new way each half second (aw, 25 Dec).
-- (Not when we are carried off, by a stone or a flight: from there as before.)
local HUNT_FOR, HUNT_WITHIN = 7200, 3000
-- By a town of our level: the hunt begins here, for half an hour from the last time we were.
local function base(obs, side)
  for _, h in ipairs(side.hubs or {}) do
    if h.map == obs.map and obs.level >= h.from and obs.level <= h.to and
       (h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 < 1500 ^ 2 then
      memory.life.hunting = { map = obs.map, x = obs.x, y = obs.y, at = obs.tick }
      return true
    end
  end
  return false
end
local function rounds(obs, side, hub)
  local L = memory.life
  local seen = (L.surveyed or {})[hub.name]
  if not (seen and obs.level < seen + 3) then return false end
  if base(obs, side) then return true end
  -- With a ground or a search on this map chosen: however far. 3,000 yards were a line too: Ardhil's grounds in Arathi
  -- lie 3,900 from Menethil; each landing at Refuge Pointe was answered by the flight back, 28 flights in the hour to
  -- 23:25 and nothing hunted (26 Dec). Without one we were carried off, by a stone or a flight: within the line only.
  local h = L.hunting
  local q = type(memory.quest) == "table" and memory.quest or {}
  local function bound(g) return type(g) == "table" and g.map == obs.map and type(g.x) == "number" and type(g.y) == "number" end
  return type(h) == "table" and h.map == obs.map and obs.tick >= h.at and obs.tick - h.at < HUNT_FOR and
         ((h.x - obs.x) ^ 2 + (h.y - obs.y) ^ 2 < HUNT_WITHIN ^ 2 or bound(q.graze) or bound(q.look))
end
M.next_hub = next_hub       -- for ride_away, above it
M.rounds = rounds       -- for dev/brain-checks/ride_not_to_held.lua
M.not_reached = not_reached   -- for dev/brain-checks/hot_hub.lua
M.hot_beyond, M.to_town = hot_beyond, to_town   -- for dev/brain-checks/beyond_tunnel.lua
M.next_hub = next_hub   -- for dev/brain-checks/ride_not_to_held.lua

-- A move of house (the lead, 25 Dec; the owner: players change their inn as
-- their questing ground moves). One who has left a place by a ride or a leave
-- binds at the first inn of the new place: Dunhil left Tarren Mill by
-- zeppelin, stood stuck in the Barrens, and its hearthstone took it back to
-- the town it had left. Only for a side with `moves_house` (horde.lua; a
-- resident's inn is its own affair, resident.lua). Kept: the home we had when
-- we left, so that a home changed since ends it. Others call it at the end of
-- a crossing of theirs (alliance.lua, the Moonspray); without the flag it
-- does nothing.
function M.moved(obs, from)
  local side = M.side
  if not (side and side.moves_house and wb.home) then return end
  local m, x, y = wb.home()
  if not m then return end
  store().moved = { from = from, at = obs.tick, map = m, x = x, y = y }
end

-- In a town of our level whose inn is not our home: make it home, so the
-- hearthstone brings us back here and not to the start (Dunhil, hearthed to
-- Camp Narache from the Barrens, died five times walking back). A refusal
-- or no answer: the town waits twenty minutes.
local function settle(obs, side)
  if not (wb.bind and wb.home) then return false end
  local s = store()
  s.settled = s.settled or {}
  local job = s.settling
  if job then
    -- The receipt settles within half a second and newer errands push it out
    -- of the four kept: read it on each tick while it is there.
    for _, e in ipairs(obs.errands) do
      if e.kind == "bind" and (not job.id or e.id >= job.id) then
        job.id = e.id                                   -- wb.bind answers true, not the errand's id.
        job.said = string.format("errand %d %s code %d", e.id, e.stage, e.code)
      end
    end
    if obs.tick - job.at < 40 then return true end      -- Ten seconds for the server's answer.
    s.settling = nil
    local said = job.said or "no receipt"
    local m, x, y = wb.home()
    if m == job.hub.map and x and math.abs(x - job.hub.x) + math.abs(y - job.hub.y) < 300 then
      wb.log("home is now " .. job.hub.name .. (job.note or "") .. " (" .. said .. ")")
      s.moved = nil
    else
      s.settled[job.hub.name] = obs.tick + 4800
      wb.log("could not make " .. job.hub.name .. " home (" .. said .. ")")
    end
    return false
  end
  if obs.in_combat then return false end
  if include("over_sea").away() then return false end      -- over the sea for a hand-in: the stone is the way back
  local m, hx, hy = wb.home()
  if not m then return false end
  -- Home already a town of our level on this map: keep it (Dunmir made Ratchet
  -- home, then the Crossroads again four minutes later). Across the sea it is
  -- no home: Dunbel, three hours in the Barrens still bound to the Sepulcher,
  -- hearthed out of the Sludge Fen back to Silverpine.
  -- Moved (M.moved): the first friendly innkeeper within 60 yd, whatever the
  -- town's levels, while home is still the one we left. Looked for once in
  -- eight ticks; an hour at most.
  local mv = side.moves_house and s.moved
  if type(mv) == "table" then
    if type(mv.at) ~= "number" or obs.tick < mv.at or obs.tick - mv.at > 14400 or
       mv.map ~= m or math.abs(hx - (mv.x or 1e9)) + math.abs(hy - (mv.y or 1e9)) > 50 then
      s.moved, mv = nil, nil
    end
  end
  if type(mv) == "table" and (mv.inn or obs.tick % 8 == 0) then
    local inn
    for _, unit in ipairs(obs.units) do
      if not unit.is_player and not unit.dead and not unit.hostile and math.floor((unit.npc_flags or 0) / 65536) % 2 == 1 and
         (mv.inn and unit.guid == mv.inn or not mv.inn and unit.distance <= 60) and
         not (m == obs.map and math.abs(hx - unit.x) + math.abs(hy - unit.y) < 300) and
         obs.tick >= (s.settled[unit.name or "the inn"] or 0) and (not inn or unit.distance < inn.distance) then inn = unit end
    end
    mv.inn = inn and inn.guid or nil
    if inn then
      if inn.distance > 4 then
        if not obs.moving then wb.approach(inn.guid, 3) end
        return true
      end
      if obs.moving then wb.stop() return true end
      -- The town's levels with it, to count homes made above our level
      -- (Muradin: the stone then takes us to a doorstep we may be boxed in at).
      local note = ""
      for _, hub in ipairs(side.hubs or {}) do
        if hub.map == obs.map and math.abs(hub.x - inn.x) + math.abs(hub.y - inn.y) < 300 then
          note = string.format(", %s, levels %d to %d, we are %d", hub.name, hub.from, hub.to, obs.level)
        end
      end
      local name = inn.name or "the inn"
      local ok, why = wb.bind(inn.guid)
      wb.log("moving house" .. (mv.from and (" from " .. tostring(mv.from)) or "") .. ": home at " .. name .. (ok and "" or (": refused, " .. tostring(why))))
      s.settling = { hub = { name = name, map = obs.map, x = inn.x, y = inn.y }, at = obs.tick, note = note,
                     said = not ok and ("refused: " .. tostring(why)) or nil }
      mv.inn = nil
      return true
    end
  end
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == m and m == obs.map and obs.level >= hub.from and obs.level <= hub.to and math.abs(hx - hub.x) + math.abs(hy - hub.y) < 300 and
       not (side.moves_house and type(s.leave) == "table" and s.leave.from == hub.name) then return false end
  end
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == obs.map and obs.level >= hub.from and obs.level <= hub.to
       and math.abs(hub.x - obs.x) < 120 and math.abs(hub.y - obs.y) < 120
       and not (m == hub.map and math.abs(hx - hub.x) + math.abs(hy - hub.y) < 300)
       and obs.tick >= (s.settled[hub.name] or 0) then
      local inn
      for _, unit in ipairs(obs.units) do
        if not unit.is_player and not unit.dead and math.floor((unit.npc_flags or 0) / 65536) % 2 == 1
           and (not inn or unit.distance < inn.distance) then inn = unit end
      end
      if not inn then return false end
      if inn.distance > 4 then
        if not obs.moving then wb.approach(inn.guid, 3) end
        return true
      end
      if obs.moving then wb.stop() return true end
      local ok, why = wb.bind(inn.guid)
      wb.log("making " .. hub.name .. " home at " .. (inn.name or "the inn") .. (ok and "" or (": refused, " .. tostring(why))))
      s.settling = { hub = hub, at = obs.tick, said = not ok and ("refused: " .. tostring(why)) or nil }
      return true
    end
  end
  return false
end

M.settle = settle   -- for dev/brain-checks/move_house.lua

-- The first time in a town, and again three levels later: gather its quests
-- before leaving with the first one.
-- No quest to do where we are: to where there are some for us (quest_places.lua, by the published quest data).
-- Looked for once a minute. A resident keeps to its own town (side.towns: resident.lua's to say).
function M.seek_quests(obs, side)
  local s = store()
  if side.towns or obs.in_combat or type(s.leave) == "table" or type(s.quest_place) == "table" then return false end
  if type(s.places_at) == "number" and obs.tick >= s.places_at and obs.tick - s.places_at < 240 then return false end
  s.places_at = obs.tick
  local places = include("quest_places")
  local place, wider = places.best(obs), places.wider(obs)
  if wider then wb.log("most quests for us, wherever: " .. wider) end
  if not place then return false end
  place.deaths = memory.stats.deaths or 0
  s.quest_place = place
  wb.log(string.format("no quest to do here: to %s, %.0f yd: %d for us there, %d to hand in", place.name,
                       math.sqrt((place.x - obs.x) ^ 2 + (place.y - obs.y) ^ 2), place.n, place.ends))
  return true
end
-- Once set out for it is gone to, whatever work comes in reach on the way, and each giver there asked.
function M.quest_place(obs, side)
  local s = store()
  local p = s.quest_place
  if type(p) ~= "table" then return nil end
  if p.map ~= obs.map or side.towns or type(p.x) ~= "number" or type(p.y) ~= "number" or type(s.leave) == "table" then s.quest_place = nil return nil end
  local places = include("quest_places")
  -- Killed on the way: given up, and left for longer each time (Dunhil, 35, for the Badlands: killed by the guards of
  -- Dun Algaz and a player, risen, and at the same pass again, 26 Dec).
  local deaths = memory.stats.deaths or 0
  if not p.there and deaths > (type(p.deaths) == "number" and p.deaths or deaths) then
    s.quest_place = nil
    wb.log(string.format("killed on the way to %s: %.0f minutes without its quests", p.name or "the place", places.vain(obs, p) / 240))
    return nil
  end
  p.deaths = type(p.deaths) == "number" and p.deaths or deaths
  if not p.there then
    local state = not hot_beyond(obs, side, p) and to_town(obs, p) or "stuck"
    if state == "going" then return "travel" end
    if state ~= "there" then
      s.quest_place = nil
      wb.log(string.format("no way to %s for its quests: %.0f minutes without", p.name or "the place", places.vain(obs, p) / 240))
      return nil
    end
    p.there, p.had = true, #obs.quests
    places.seed(obs, p)
  end
  if quest.look_round(obs, walk) then return "quest" end
  s.quest_place = nil
  local missing = places.done(obs, p)
  -- Nothing taken and nothing handed in: not chosen again the next minute (Dunsyn carried five finished ones about Taurajo).
  if #obs.quests == p.had then places.vain(obs, p) end
  wb.log(string.format("looked round %s: %d quests in the log, %d when we came; %d not to be had", p.name or "the place", #obs.quests, p.had or 0, missing))
  return nil
end

local function survey(obs, side)
  local s = store()
  s.surveyed = s.surveyed or {}
  if not s.survey then
    for _, hub in ipairs(side.hubs or {}) do
      if hub.map == obs.map and obs.level >= hub.from and obs.level <= hub.to and
         obs.level >= (s.surveyed[hub.name] or -9) + 3 and math.abs(hub.x - obs.x) < 60 and math.abs(hub.y - obs.y) < 60 then
        s.survey = { hub = hub, till = obs.tick + 960 }
        s.surveyed[hub.name] = obs.level
        wb.log("looking round " .. hub.name)
      end
    end
  end
  if not s.survey then return false end
  if obs.tick < s.survey.till and quest.survey(obs, walk, s.survey.hub, 100) then return true end
  s.survey = nil
  return false
end

-- Broken gear and no money to mend it: earn some where creatures are weaker than
-- we are; the young on the ground they began on. With a finished quest in the log, which pays too, ten minutes, and then
-- the quests have their turn for as long. Without one they brought nothing: Rakfay (48, 27 Dec) killed none in the turns of
-- the quests at 17:12, 17:32 and one at 18:52, two or three in each of its own.
-- What carries coin is not looked for: a beast of 40 to 49 has none, but what it drops sells for 1,006 copper in the middle,
-- where a humanoid's coin and goods come to 819 (the public loot tables).
local function earn(obs, side)
  if not (memory.errands and (memory.errands.broken or memory.errands.ragged)) then return false end
  local s = store()
  if not s.earning or obs.tick - s.earning >= 4800 then s.earning = obs.tick end
  if obs.tick - s.earning > 2400 then
    for _, q in ipairs(obs.quests or {}) do if q.complete and not q.failed then return false end end
  end
  local game = quest.game(obs)
  if game and engage(obs, game) then return true end
  if quest.graze(obs, walk, true) then return true end
  local home = side.home and side.home[obs.race]
  if not home or home.map ~= obs.map or obs.level > 5 then return false end
  local off = math.abs(home.x - obs.x) + math.abs(home.y - obs.y)
  if off > 500 then s.homing = true elseif off < 150 then s.homing = nil end     -- Once on the way, all the way.
  if s.homing then
    if walk(obs, home, 60) == "going" then return true end
    s.homing = nil
  end
  return quest.explore(obs, walk, home, 300)
end
M.earn = earn          -- for dev/brain-checks/earn_away.lua

-- A step away from the nearest hostile within 40 yd that could hurt us, or from `from`: to a place 50 yd off, chosen
-- once and walked to. It was "50 yd from the nearest", asked anew each tick: between two of them every step made the
-- other the nearest. Five sick ones stood in Redridge with a Blackrock Sentry at 36.6 yd and one at 36.9 and turned
-- about up to 40 times in ten seconds, on the owner's stream (26 Dec, 16:28).
-- The place is the one of eight that lies clearest of all in sight; none clearer than here: we stay.
local STEP, TOLD = 50, 8          -- yards; ticks without a call after which the walk is no longer ours (as shun's)
local function dangers(obs, from)
  local list, near = { from }, from
  for _, unit in ipairs(obs.units) do
    if unit ~= from and unit.x and unit.hostile and not unit.dead and not unit.is_player and unit.level >= obs.level - 8 then
      list[#list + 1] = unit
      if not from and unit.distance < 40 and (not near or unit.distance < near.distance) then near = unit end
    end
  end
  return list, near
end
local function clear_of(list, x, y)
  local least = math.huge
  for _, u in ipairs(list) do least = math.min(least, math.sqrt((u.x - x) ^ 2 + (u.y - y) ^ 2)) end
  return least
end
-- On to the place chosen: true while under way. Looked at again on the way: one that has come in sight nearer to
-- the place than we are to any, and it is let go (a camp 52 yd ahead, first seen at 45, was walked up to).
local function on_off(obs, s, who)
  local h = s.off_to
  if type(h) ~= "table" or h.who ~= who or h.map ~= obs.map or type(h.x) ~= "number" or type(h.y) ~= "number" or type(h.last) ~= "number" or
     obs.tick < h.last or obs.tick - h.last > TOLD then return false end
  local list = dangers(obs)
  -- (An enemy player we walk off from counts, as when the place was chosen; dangers() has no players.)
  for _, u in ipairs(obs.units) do if u.guid == who and u.x and u.is_player then list[#list + 1] = u end end
  if clear_of(list, h.x, h.y) < clear_of(list, obs.x, obs.y) then s.off_to = nil return false end
  h.last = obs.tick
  local how = walk(obs, { map = h.map, x = h.x, y = h.y, z = h.z or obs.z }, 5)
  if how == "going" then return true end
  s.off_to = nil
  s.off_try = how == "stuck" and (type(s.off_try) == "number" and s.off_try or 0) + 1 or nil      -- the next best place then
  return false
end
local function away(obs, from)
  local s = store()
  local who = from and from.guid or "all"
  local list, near = dangers(obs, from)
  local h = s.off_to
  -- (One that has since come nearer to the place than we are to any: another place.)
  if type(h) == "table" and type(h.x) == "number" and type(h.y) == "number" and clear_of(list, h.x, h.y) < clear_of(list, obs.x, obs.y) then s.off_to = nil end
  if on_off(obs, s, who) then return true end
  if not near then return false end
  local dx, dy = obs.x - near.x, obs.y - near.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 1 then dx, dy, d = 1, 0, 1 end
  local here, places = clear_of(list, obs.x, obs.y), {}
  for i, turn in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
    local a = math.rad(turn)
    local x = obs.x + (dx * math.cos(a) - dy * math.sin(a)) / d * STEP
    local y = obs.y + (dx * math.sin(a) + dy * math.cos(a)) / d * STEP
    local clear = clear_of(list, x, y)
    if clear > here and (not from or clear_of({ from }, x, y) > d) then places[#places + 1] = { x = x, y = y, clear = clear, i = i } end
  end
  if #places == 0 then return false end
  table.sort(places, function(a, b) if a.clear ~= b.clear then return a.clear > b.clear end return a.i < b.i end)
  -- One is asked for a tick; no way there: the next best the next time.
  local p = places[(type(s.off_try) == "number" and s.off_try or 0) % #places + 1]
  s.off_to = { who = who, map = obs.map, x = p.x, y = p.y, z = obs.z, last = obs.tick }
  return on_off(obs, s, who)
end
M.away = away       -- for dev/brain-checks/about_turns.lua

-- Risen after a death to creatures, by the body or by the spirit healer: to ground where none of them
-- live, and only then rest, loot or summon. Desfay (25) was killed by a Felmusk Rogue, got up, rested
-- 20 yd off and was killed by a Felmusk Shadowstalker of the same camp after 28 s (26 Dec, 14:58); of
-- 18,734 defeats by a single creature at full health in our logs 3,447 were followed by another death
-- within ten minutes and 150 yd, half of them within 152 s. The graveyard of Hillsbrad lies 14 yd from
-- its Footmen: seven deaths of hw in three hours. The camp is every creature that would attack our side
-- by the spawn data (wb.ground_levels, 75 yd round a point), those far below us left out as in away().
-- The nearest such ground, away from the killer first; looked for a ring a tick, no further than our
-- nearest town, and where there is none we rest here as before. True while looking or walking.
local RING = 75                           -- yards: wb.ground_levels takes the square of 50 yd asked and its neighbours (spawns.h)
-- Yards to it at most: half healed, a long walk through them kills more often than resting where we stand. Dead within
-- five minutes of setting out, by the way there, all logs of 26 Dec: under 300 yd 255 of 1,619 (16 in a hundred), from
-- 300 on 240 of 633 (38); of those who found no way and rested there, 50 of 242 (21).
local OFF_CAMP = 300
function M.off_camp(obs, s)
  local r = s.camp_rose
  if type(r) ~= "table" then return false end
  local faction = wb.ground_levels and travel.side(obs)
  if not faction or r.map ~= obs.map or type(r.at) ~= "number" or obs.tick < r.at then s.camp_rose = nil return false end
  if obs.in_combat then return false end
  local function held(x, y)
    local _, top = wb.ground_levels(obs.map, x, y, faction)
    return top ~= nil and top >= obs.level - 8
  end
  if not held(obs.x, obs.y) then
    if r.to then wb.log(string.format("off their ground after %.0f s: now to rest", (obs.tick - r.at) / 4)) end
    s.camp_rose = nil
    return false
  end
  if not r.to then
    if not r.ring then
      r.ring, r.ox, r.oy, r.far = 0, obs.x, obs.y, math.huge
      for _, hub in ipairs(M.side and M.side.hubs or {}) do
        if hub.map == obs.map then r.far = math.min(r.far, math.sqrt((hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2)) end
      end
      if r.far == math.huge then s.camp_rose = nil return false end
      for _, u in ipairs(obs.units) do    -- by the healer it is those in sight there, not the one by our body
        if u.hostile and not u.dead and not u.is_player and (not r.near or u.distance < r.near) then r.near, r.x, r.y = u.distance, u.x, u.y end
      end
    end
    r.ring = r.ring + 1
    if r.ring * RING >= math.min(r.far, OFF_CAMP) then
      wb.log(string.format("no ground without them within %.0f yd: resting here", math.min(r.far, OFF_CAMP)))
      s.camp_rose = nil
      return false
    end
    local toward = math.atan2(r.oy - r.y, r.ox - r.x)
    for _, turn in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
      local a = toward + math.rad(turn)
      local x, y = r.ox + r.ring * RING * math.cos(a), r.oy + r.ring * RING * math.sin(a)
      if not held(x, y) then
        local z
        x, y, z = wb.walkable(x, y, obs.z, 40)
        if x and y and not held(x, y) then
          r.to = { map = obs.map, x = x, y = y, z = z or obs.z }
          wb.log(string.format("up again on their ground: %.0f yd off to %.0f %.0f before any rest", r.ring * RING, x, y))
          break
        end
      end
    end
    if not r.to then return true end
  end
  if walk(obs, r.to, 8) == "stuck" then
    wb.log("no way off their ground: resting here")
    s.camp_rose = nil
    return false
  end
  return true
end

-- What off_camp starts from, on the tick we are up again; nil for no such walk. On a company's hunt
-- one up by the body stays: its companions stand there, and rest there with it (Tirion, 26 Dec). By
-- the spirit healer it is alone, on a hunt too.
function M.camp_rise(obs, s)
  local k = not s.by_players and type(s.killers) == "table" and s.killers[1]
  if type(k) ~= "table" or not k.x or not k.y then return nil end
  local healer = type(s.healer_up) == "table" and s.healer_up.at == obs.tick
  if company.hunting() and not healer then return nil end
  return { at = obs.tick, map = obs.map, x = k.x, y = k.y }
end

-- Risen after a death to players: ground first, not food (Thrall, 24 Dec).
-- Dunnus (30) rose at half health, sat down to eat where it had died and was
-- killed "while rest" by the same player within two minutes, twice in an
-- hour. For two minutes after getting up: 150 yd from where the last of
-- them was seen, and only then rest. True while walking off. A fight that
-- comes to us is fought (this stands behind flee, pvp and engage).
function M.ground_first(obs, s)
  local r = s.pvp_rose
  if type(r) ~= "table" or not r.at or obs.tick < r.at or obs.tick - r.at > 2400 or r.map ~= obs.map then s.pvp_rose = nil return false end
  if r.done or obs.in_combat or obs.tick - r.at > 480 then return false end
  local dx, dy = obs.x - r.x, obs.y - r.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d >= 150 then
    r.done = true
    wb.log("150 yd from where the players were: now to rest")
    return false
  end
  if not r.said or not r.tx then            -- (not r.tx: one risen before this was loaded)
    r.tx, r.ty = off_from(obs, r.x, r.y, 170)
    if r.said then return true end
    r.said = true
    wb.log(string.format("up after a death to players: 150 yd off from %.0f %.0f before any rest", r.x, r.y))
  end
  if walk(obs, { map = obs.map, x = r.tx, y = r.ty, z = obs.z }, 8) ~= "going" then
    r.done = true
    wb.log("no way 150 yd off: resting here")
    return false
  end
  return true
end

-- Not down to eat or drink with an enemy player in sight within 40 yd: off
-- away from them first (10 of 34 quick deaths to players came at rest,
-- Jaina via Thrall, 23 Dec). True while walking off.
local function rest_off(obs, s)
  local need = obs.health < 0.8 * math.max(obs.max_health, 1) or
               (obs.power_type == 0 and (obs.max_power or 0) > 0 and obs.power < 0.6 * obs.max_power) or
               (memory.errands and type(memory.errands.resting) == "table")
  if need and not obs.in_combat then
    -- Once off, the whole way: let go at 40 yards, a rest away from a creature stepped back toward the player.
    if s.rest_off and on_off(obs, s, s.rest_off) then s.rest_off_at = obs.tick return true end
    local near
    -- For ten minutes after players killed us, one in sight at any distance.
    local wary = type(s.pvp_rose) == "table" and obs.tick >= s.pvp_rose.at and obs.tick - s.pvp_rose.at < 2400
    local reach = wary and 100 or 40
    for _, u in ipairs(obs.units) do
      if u.is_player and u.hostile and not u.dead and (u.distance or 99) < reach and (not near or u.distance < near.distance) then near = u end
    end
    -- Already by a guard (within 30 yd) or at our inn (within 100, where
    -- errands rests and does not walk there): stay; walking off would leave it.
    if near then
      for _, u in ipairs(obs.units) do
        if not u.is_player and not u.dead and u.hostile == false and (u.level or 0) >= 55 and (u.distance or 99) < 30 then near = nil break end
      end
    end
    if near and wb.home then
      local hm, hx, hy = wb.home()
      if hm == obs.map and hx and hy and math.sqrt((hx - obs.x) ^ 2 + (hy - obs.y) ^ 2) < 100 then near = nil end
    end
    if near and away(obs, near) then
      if s.rest_off ~= near.guid or obs.tick - (s.rest_off_at or -999) > 480 then
        wb.log(string.format("an enemy player in sight (level %d, %.0f yd): moving off before resting", near.level or 0, near.distance))
      end
      s.rest_off, s.rest_off_at = near.guid, obs.tick
      return true
    end
  end
  return false
end
M.rest_off = rest_off   -- for dev/brain-checks/caught_short.lua

-- A dreaded one in sight and still above us: out of its way, once: to the place chosen (away), the whole
-- way there though it is over 45 yards by then, and then on with our work, its kind let be on this ground
-- for ten minutes. True while walking off. It was let be only after a minute or two of going off and
-- coming back: Luxhil gained nothing from 12:00 to 12:28 by a Thistlefur Shaman at 44 yd (25 Dec), and
-- let go at 45, the work took one step back in and we turned about up to 38 times in ten seconds (26 Dec).
-- Only what attacks at sight (unit.hostile): a turtle that killed one who struck it, or a friend's imp of
-- the same entry as an enemy's, does nothing to one who walks by.
local SHUN_GROUND = 80
local function shun(obs)
  local s = store()
  if s.shun_on then
    if on_off(obs, s, s.shun_on) then return true end
    s.shun_on = nil
  end
  local dread = quest.dread(obs)
  s.shun_kind = type(s.shun_kind) == "table" and s.shun_kind or {}
  for _, unit in ipairs(obs.units) do
    local rest = dread[unit.entry] and s.shun_kind[unit.entry]
    local let = rest and obs.tick >= rest.at and obs.tick - rest.at < 2400 and rest.map == obs.map and
                (rest.x - obs.x) ^ 2 + (rest.y - obs.y) ^ 2 < (2 * SHUN_GROUND) ^ 2
    if dread[unit.entry] and not let and unit.hostile and not unit.dead and unit.distance < 45 and might(unit) >= obs.level + 3 then
      if s.shun_try ~= unit.entry then s.shun_try, s.off_try = unit.entry, nil end
      local off = away(obs, unit)
      if not off and type(s.off_try) == "number" and s.off_try < 8 then return false end      -- another of the eight places the next tick
      s.shun_kind[unit.entry], s.shun_try = { at = obs.tick, map = obs.map, x = obs.x, y = obs.y }, nil
      wb.log(string.format("keeping off %s (%d), %.0f yd%s", unit.name or "?", unit.level, unit.distance, off and "" or ": no way off, on with our work"))
      if off then s.shun_on = unit.guid return true end
    end
  end
  return false
end

-- Resurrection Sickness: away from the nearest hostile, then sat down and
-- waited out (see the call in live). True while it lasts.
-- Set down by the healer in a land far over us: home by the stone rather than
-- wait there and walk out through it. Dunhil, 32, among the bears of 41 at the
-- edge of Feralas: three times killed within minutes of getting up, ten minutes'
-- sickness each, 381 xp in the hour, and the stone ready (25 Dec).
-- Looked at when the wait begins and once a minute after (the stone may be cooling).
-- A graveyard is a bare spot: nothing at all stands within 50 yd of that one,
-- and all about it are 41. So the ground 130 yd off is asked, on eight sides.
local function sick_far_over(obs, s)
  if travel.homing(obs) then return true end
  if s.sick_look and obs.tick >= s.sick_look and obs.tick - s.sick_look < 240 then return false end
  s.sick_look = obs.tick
  local faction = wb.ground_levels and travel.side(obs)
  local n, least = 0, nil
  for i = 0, faction and 7 or -1 do
    local a = i * math.pi / 4
    local _, top = wb.ground_levels(obs.map, obs.x + 130 * math.cos(a), obs.y + 130 * math.sin(a), faction)
    if type(top) == "number" and top - obs.level > 5 then n, least = n + 1, math.min(least or top, top) end
  end
  return n >= 5 and travel.home(obs, string.format("sick, with creatures of level %d and over on %d of 8 sides", least, n))
end

-- Fishing (fishing.lua, Malfurion), for one who was told "hobby on" (horde.lua). Told so, it
-- goes once for the lesson and the pole and fishes out that half hour ("fish now"); after
-- that it fishes where it has to wait anyway: sick. Kept over a restart.
function M.hobby(text)
  local s = store()
  local to = text == "on" and "learn" or text == "learnt" or nil
  if to == "learn" then include("fishing").input("fish now") else include("fishing").input("fish off") end
  s.hobby, s.hobby_left, s.fished = to or false, nil, nil
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  k.life = type(k.life) == "table" and k.life or {}
  k.life.hobby = to ~= nil or nil
  if wb.keep then wb.keep(k) end
  return "hobby: " .. text
end

local function has_hobby(s)
  if s.hobby == nil then
    local k = wb.kept and wb.kept()
    s.hobby = type(k) == "table" and type(k.life) == "table" and k.life.hobby == true
  end
  return s.hobby
end

local function no_grave(obs) return function(p) return not quest.deadly(obs, p) end end

-- The half hour of the lesson; true when it used the tick.
local function learns(obs, s)
  if has_hobby(s) ~= "learn" or obs.in_combat then return false end
  local fishing = include("fishing")
  local on, left = fishing.time(obs)
  -- (Its next hour by the clock is not ours: there more is left than a moment ago.)
  if not on or s.hobby_left and left > s.hobby_left then wb.log(M.hobby("learnt")) return false end
  s.hobby_left = left
  return fishing.step(obs, { left = left, safe = no_grave(obs) })
end

-- While we wait; true when it used the tick.
local function fishes(obs, s)
  if has_hobby(s) ~= true then return false end
  local fishing, o = include("fishing"), { safe = no_grave(obs) }
  if not (fishing.may(obs, o) and fishing.hobby(obs, o)) then s.fished = nil return false end
  s.fished = obs.tick
  return true
end

-- Something begun that a pause would put off: a walk, a trip, a ride, an errand, a leave, a company.
local function begun(obs, s)
  local function trip(t) return type(t) == "table" and t.trip ~= nil end
  return obs.moving or s.leave or s.ride or s.landed or s.retreat or s.hobby == "learn" or company.on() or trip(memory.quest) or
         trip(memory.class_trip) or trip(memory.mount) or type(memory.errands) == "table" and (memory.errands.job or memory.errands.far)
end

-- In a capital, when the errands there are done: ten minutes in town, once an hour (city.lua).
local function in_city(obs, s, begin)
  local city = include("world/city")
  if city.on() and (company.on() or s.leave) then city.leave(obs) return false end
  if not city.step(obs, walk, { free = begin and not begun(obs, s), worked = s.doing == "errand" }) then return false end
  if s.xp_at then s.xp_at = s.xp_at + 1 end              -- no part of the forty minutes without experience (ride_away)
  return true
end
M.in_city = in_city        -- for dev/brain-checks/city.lua

-- In a town with docks (docks.lua: Booty Bay), when all there is to do in it is done: ten minutes with a line in the water,
-- then on, and none for fifty. Nobody comes for it, and nothing begun is put off: no walk, trip, ride, order or company.
local function by_docks(obs, s, begin)
  local docks = include("world/docks")
  if begin and not docks.on() then
    if begun(obs, s) then return false end
  elseif not docks.on() then return false
  elseif company.on() then docks.leave(obs) return false end
  return docks.step(obs, { keep = errands.repair_estimate(obs), safe = no_grave(obs) })
end
M.by_docks = by_docks      -- for dev/brain-checks/docks.lua

local function sit_out(obs, s)
  for _, a in ipairs(obs.auras or {}) do
    if a.spell == 15007 then
      -- Not among those that killed us (Duntok sat down by the raptors and
      -- died in 5 s): away from the nearest hostile first.
      if away(obs) then s.sick_sat = nil return true end
      local at_it = s.fished and obs.tick - s.fished == 1           -- the steps to the water are no stop
      if obs.moving and not at_it then wb.stop() s.sick_sat = nil return true end
      if not obs.moving and sick_far_over(obs, s) then s.sick_sat = nil return true end
      if fishes(obs, s) then s.sick_sat = nil return true end
      if obs.tick - (s.sick_said or -9999) > 2400 then
        s.sick_said = obs.tick
        wb.log("sitting out Resurrection Sickness")
      end
      -- Sat down, once each time the wait begins (wb.sit, where the binary has
      -- it): a wait that reads as a wait, not as stuck. The server stands us
      -- up when we move or are hit; a step away or a stop begins a new wait.
      if wb.sit and not s.sick_sat then
        s.sick_sat = obs.tick
        wb.sit()
      end
      return true
    end
  end
  s.sick_sat = nil
  if s.fished then s.fished = nil include("fishing").stop(obs) end
  return false
end
M.sit_out = sit_out   -- for dev/brain-checks/sick_sit.lua

-- Driven off, and nobody has hurt us: out of there before anything else, not
-- to a guard in the place that is closed to us and back again. flee comes first
-- in the tick, and those players stood round Elnhil and did not strike: the
-- closed town sent it out and the guard brought it in, every few seconds.
local function slip_out(obs, side)
  local s = memory.life
  local L = s.leave
  if type(L) ~= "table" or not L.driven or obs.in_combat or sick(obs) or obs.health < 0.9 * math.max(obs.max_health or 1, 1) or
     (memory.rally and (memory.rally.run or memory.rally.defending)) then return false end
  for _, u in ipairs(obs.units) do
    if u.is_player and u.hostile and not u.dead and u.targeting_me and u.level >= obs.level + pvp.OVER then return false end     -- outclassed: flee
  end
  if s.leaving then return escape(obs) end                 -- the stone's cast under way
  if s.ride and ride_away(obs, side) then return true end
  if leave_zone(obs, side) then return true end
  if s.ride and ride_away(obs, side) then return true end
  return s.leave ~= nil and escape(obs)
end
M.slip_out = slip_out

local function live(obs, side)
  local s = store()
  quest.save(obs)
  if obs.dead or obs.ghost then recover(obs) return "dead" end
  if s.died then s.revived = obs.tick end
  if s.died and (s.healer_tries or 0) > 0 and s.healer_at and obs.tick - s.healer_at < 40 then
    s.healer_up = { map = obs.map, x = obs.x, y = obs.y, at = obs.tick }
  end
  -- Killed by creatures: up from here and off their ground before we rest (M.off_camp).
  if s.died then s.camp_rose = M.camp_rise(obs, s) end
  if s.died then s.died, s.ghost_at, s.healer_tries, s.no_healer, s.seeking, s.far, s.spot = nil, nil, nil, nil, nil, nil, nil s.fallen_asked, s.died_map, s.unanswered, s.passed, s.pick = nil, nil, nil, nil, nil end
  s.crowded, s.ground_said, s.body_said, s.unseen_said, s.healer_shut, s.ruin_asked = nil, nil, nil, nil, nil, nil
  if s.by_players then
    local at = type(s.foe_at) == "table" and s.foe_at or obs
    s.pvp_rose = { at = obs.tick, map = obs.map, x = at.x, y = at.y }
  end
  s.by_players, s.foes_said, s.foe_seen, s.at_body, s.quiet_said, s.foe_at = nil, nil, nil, nil, nil, nil
  if include("lifts").aboard(obs) then return "travel" end           -- on a lift: only off it again
  -- In rags, with the money and a mender to go to: nothing is begun before that, no ride away, no company, no quest.
  local rags = errands.mending(obs)
  if (not rags or s.leaving) and slip_out(obs, side) then return "travel" end
  if flee(obs, side) then return "travel" end
  if company.fight(obs, engage) then return "fight" end        -- one target for all of a company (company.lua)
  if pvp.step(obs, walk) then return "fight" end
  local foe = attacker(obs)
  if foe and engage(obs, foe) then return "fight" end
  if M.ground_first(obs, s) then return "travel" end
  if obs.in_combat then
    -- In combat with nobody in view on us: carry on with the last one, else step away.
    for _, unit in ipairs(obs.units) do
      if unit.guid == s.foe and not unit.dead and engage(obs, unit) then return "fight" end
    end
  end
  local friend = not rags and not sick(obs) and band.assist(obs)        -- sick, we help nobody: a quarter of our strength
  if friend and (memory.quest.wrong[friend.guid] or 0) < obs.tick and engage(obs, friend) then return "fight" end
  if not rags and band.close(obs, walk) then return "travel" end
  if not rags and band.meet(obs, walk) then return "travel" end
  -- A dreaded one in sight and still above us: out of its way before anything else.
  -- (Where even the graveyard kills us, the hearthstone before that.)
  local hb = s.healer_bad
  if type(hb) == "table" and obs.tick >= hb.at and obs.tick - hb.at < 7200 and not obs.in_combat and escape(obs) then return "rest" end
  if not obs.in_combat and not company.hunting() and shun(obs) then return "travel" end
  if escape(obs) then return "rest" end
  -- A ride under way or set: before loot, errands and the rest (Dunbel tried a
  -- vending machine on Zapetta's tower and stuck there 50 s before boarding;
  -- aboard, errands weighed the zeppelin's own vending machines).
  if include("outland").on() and wb.riding and wb.riding() and include("outland").step(obs, walk) then return "travel" end      -- its ship, no stray one
  if not memory.life.ride and include("ride").stray(obs) then return "travel" end
  if (memory.life.ride and not rags or (wb.riding and wb.riding())) and ride_away(obs, side) then return "travel" end
  -- Just off a ride: to the nearest town of our level before anything else
  -- (Dunbel stepped off in Orgrimmar and spent twenty minutes on grey boars
  -- and a holiday quest in Durotar, 594 xp/h, with the Crossroads 2,600 yd off).
  -- Not on the way to a mount: Dundan, 32 gold, off the zeppelin in Orgrimmar
  -- by its riding trainer, was sent to Freewind Post (25 Dec).
  if not rags and not obs.in_combat and include("over_sea").step(obs, walk) then return "travel" end      -- finished ones first (over_sea.lua)
  if s.landed and mount.bound(obs) then s.landed, s.landed_said, s.landed_stuck = nil, nil, nil end
  if s.landed and not rags and not obs.in_combat then
    local hub = next_hub(obs, side, nil, true)
    if not hub or obs.tick - s.landed > 7200 or (math.abs(hub.x - obs.x) < 120 and math.abs(hub.y - obs.y) < 120) then
      s.landed = nil
    else
      if not s.landed_said then s.landed_said = true wb.log("off the ride: to " .. hub.name) end
      -- An inn on the way, after a move (M.moved): home first.
      if (s.moved or s.settling) and side.moves_house and settle(obs, side) then return "errand" end
      -- Only there, or long stuck, ends it: one "stuck" (a bend, a wall)
      -- dropped Dunbel's walk to the Crossroads after six minutes.
      local state = to_town(obs, hub)
      if state ~= "there" and (state ~= "stuck" or (s.landed_stuck or 0) < 120) then
        if state == "stuck" then s.landed_stuck = (s.landed_stuck or 0) + 1 end
        return "travel"
      end
      s.landed, s.landed_stuck = nil, nil
    end
  end
  -- Just back on our feet by the body, half healed: those that killed us
  -- stand round it (Dundan and Dunhil died again within a minute, looting).
  -- Step away and heal before looting or anything else.
  local fresh = s.revived and obs.tick - s.revived < 480 and obs.health < 0.9 * obs.max_health
  if M.off_camp(obs, s) then return "travel" end
  if fresh and away(obs) then return "rest" end
  -- A rogue that vanished out of a fight a moment ago: away from what it fled, not to a body beside it (class.lua).
  if class.slip and class.slip(obs) then return "rest" end
  -- A line in the water is seen to first: the bite is gone in seconds.
  if s.hobby and not obs.in_combat and include("fishing").busy(obs) and (learns(obs, s) or fishes(obs, s)) then return "fish" end
  if by_docks(obs, s) then return "fish" end
  if in_city(obs, s) then return "town" end
  if not fresh and loot(obs) then return "loot" end
  if gather.step(obs) then s.loot_why = "skin-" .. (memory.gather.why or "?") return "loot" end
  if rest_off(obs, s) then return "rest" end
  if errands.rest(obs) then return "rest" end
  if not obs.in_combat and combat.upkeep(obs) then return "upkeep" end
  -- A hunter's beast or a warlock's demon: tamed, called or revived by class.lua.
  if not obs.in_combat and combat.pet_errand(obs) then return "upkeep" end
  if company.go(obs, walk) then return "quest" end
  if not rags and not (memory.errands and memory.errands.broken) and quest.deliver(obs, walk) then return "quest" end
  -- Before errands too: Dunbel walked to a mender sick, in broken gear, and a
  -- bear of 12 killed it at 16. Resurrection Sickness: three-quarters of our strength gone for up to ten
  -- minutes. Out fighting in it, we die and take it again (Dundan, 18, seven
  -- deaths in twenty minutes round the Crossroads at 179 health). Sit it out.
  if sit_out(obs, s) then return "rest" end
  -- Of 58 and more, to Hellfire (outland.lua): fed, mended and well, for it is a long way on foot.
  if not rags and include("outland").step(obs, walk) then return "travel" end
  if rags and errands.step(obs, quest.keep(obs), 100) then return "errand" end
  local first = mount.nearly(obs)
  if first and mount.step(obs, walk) then return "errand" end      -- before the money goes to a class trainer beside ours
  -- A walk to an honor seller, once begun, is seen through before the errands: Urkbel, 49, in broken gear with two
  -- silver, was called back to a mender three times in 24 minutes, once from over a thousand yards out (26 Dec).
  -- But by a mender on the way it stops, where something is worn to nothing.
  if honor.away() and not mender_here(obs) and honor.step(obs, M.honor) then return "errand" end
  if errands.step(obs, quest.keep(obs), quest.in_town(obs) and 900 or 100) then return "errand" end
  if honor.step(obs, M.honor) then return "errand" end      -- what battlegrounds earned, spent on gear
  if not first and mount.step(obs, walk) then return "errand" end      -- riding and a mount of our own
  if learns(obs, s) then return "fish" end
  if by_docks(obs, s, true) then return "fish" end
  if in_city(obs, s, true) then return "town" end
  if include("first_walk").step(obs, walk) then return "travel" end      -- too timid for anything there is
  if earn(obs, side) then return "earn" end
  local prey = quest.target(obs)
  if prey and prey.distance < 45 and engage(obs, prey) then return "fight" end
  if settle(obs, side) then return "errand" end
  if survey(obs, side) then return "quest" end
  -- Little to do, and a town for us not yet looked round: go there first.
  sight(obs, side)
  if leave_zone(obs, side) then return "travel" end
  if leave_by_orb(obs, side, walk) then return "travel" end
  if ride_away(obs, side) then return "travel" end
  local way = M.quest_place(obs, side)
  if way then return way end
  local town = quest.at_hand(obs) < 4 and next_hub(obs, side, true)
  if town then
    local state = not hot_beyond(obs, side, town) and to_town(obs, town)
    if state == "going" then s.bound = { name = town.name, map = obs.map, at = obs.tick } return "travel" end
    s.bound = nil
    not_reached(obs, town)
  end
  -- Whatever stands alone by the way is experience too.
  local game = quest.game(obs)
  if game and game.distance < (quest.searching(obs) and 25 or 30) and game.level >= obs.level - 2 and engage(obs, game) then return "fight" end
  if include("class_trip").step(obs, walk) then return "quest" end
  -- (Asked here too: a search begun in town never comes as far as rounds. Wynbel flew Menethil-Thelsamar 24 times so.)
  if obs.tick % 20 == 0 then base(obs, side) end
  if quest.step(obs, walk) then return "quest" end
  if M.seek_quests(obs, side) then return "travel" end
  local hub = next_hub(obs, side)
  if hub and not rounds(obs, side, hub) then
    local state = not hot_beyond(obs, side, hub) and to_town(obs, hub)
    if state == "going" then return "travel" end
    not_reached(obs, hub)
  end
  -- No way to creatures of our level twice in ten minutes: walled in where we
  -- stand (Dunsyn, 15, by Pyrewood: every spot behind a closed place, 24 times
  -- stuck in twenty minutes). Back to a town of our level, and afresh from there.
  local nw = memory.quest and memory.quest.no_way
  if nw and nw.prev and nw.last - nw.prev < 2400 and not s.retreat then
    nw.prev = nil
    local hub = next_hub(obs, side)
    if hub then
      s.retreat = { hub = hub, till = obs.tick + 2400 }
      wb.log("walled in twice: back to " .. hub.name)
    end
  end
  if s.retreat then
    if obs.tick < s.retreat.till and walk(obs, s.retreat.hub, 25) == "going" then return "travel" end
    s.retreat = nil
    quest.fresh(obs)
  end
  local game = quest.game(obs)
  if game and engage(obs, game) then return "fight" end
  -- Nothing of our level within reach (Elnmir, walled in on Teldrassil until
  -- the boat works): weaker creatures, down to the last that still give
  -- anything. One band at a time; our own level again every two minutes.
  local bands = { false, true, "deep" }
  if not s.band or obs.tick - (s.band_at or 0) > 480 then s.band, s.band_at = 1, obs.tick end
  if quest.graze(obs, walk, bands[s.band] or nil) then return "explore" end
  if s.band < #bands then s.band = s.band + 1 return "explore" end
  -- Explore round the nearest known spawn of a creature that still gives
  -- something, not round the ledge we stand on: after a restart the spots
  -- are relearned there (Elnmir, 0 xp on Teldrassil's ledges). Again every ten minutes.
  if not s.anchor or obs.tick - (s.anchor_at or 0) > 2400 then
    s.anchor_at = obs.tick
    s.anchor = { x = obs.x, y = obs.y, z = obs.z }
    local grey = obs.level - 5 - math.floor(obs.level / 10)
    local least
    for entry, spots in pairs((memory.quest or {}).spots or {}) do
      if spots.level and spots.level > grey and spots.level <= obs.level + 1 then
        for _, p in ipairs(wb.spawns and wb.spawns(entry, 4) or {}) do
          local d = math.sqrt((p.x - obs.x) ^ 2 + (p.y - obs.y) ^ 2)
          if (p.map == nil or p.map == obs.map) and d > 100 and d < 1500 and (not least or d < least) then
            s.anchor, least = { x = p.x, y = p.y, z = p.z }, d
          end
        end
      end
    end
    if least then wb.log(string.format("exploring round known creatures at %.0f %.0f", s.anchor.x, s.anchor.y)) end
  end
  if not quest.explore(obs, walk, s.anchor, 400) then M.no_way_out(obs) end
  return "explore"
end

M.ride_away = ride_away   -- for dev/brain-checks/player_falls.lua

-- Says in the log, next tick, what is wanted and why each creature near is or is not prey.
function M.why()
  store().why = true
end

-- How the fight we are in began and who is in it, for the log when it kills us.
-- In a fight with us. "hostile" is only what attacks at sight: the wolves, boars, kobolds
-- and undead of the starting valleys are neutral to us, and no fight with them was ever
-- counted (Narmik, Northshire, 26 Dec: 5,500 ticks of fighting and a death, 0 won, 0 lost).
-- Those count once they fight (unit flag "in combat"). A player only as an enemy.
local function on_us(u)
  if not u.targeting_me or u.dead then return false end
  return u.hostile or not u.is_player and math.floor((u.unit_flags or 0) / 0x80000) % 2 == 1
end

local function witness(obs)
  local s = store()
  if obs.dead or obs.ghost then
    local f = s.fight
    if f and f.most then
      wb.log(string.format("killed%s: level %d with %d%% health, %d%% power, while %s%s; %.0f s; %s at %d:%.0f,%.0f; others at%s; came %s",
        f.players and " by players" or "", obs.level, f.hp, f.mp, f.doing, f.pulled and " (we pulled)" or "", (obs.tick - f.at) / 4, f.most, obs.map, f.x, f.y, f.others or " none", table.concat(f.joins or {}, " ")))
      -- The last presses, for a death that makes no sense (Dundan, 17, to a quilboar of 7).
      local last = {}
      local ps = obs.presses or {}
      for i = math.max(1, #ps - 7), #ps do
        local p = ps[i]
        local row = p.spell and wb.spell(p.spell)
        last[#last + 1] = string.format("%s:%s%s", row and row.name or p.spell or "?", p.stage or "?", p.reason_name and p.reason_name ~= "" and ("/" .. p.reason_name) or "")
      end
      wb.log("last presses: " .. (#last > 0 and table.concat(last, " ") or "none"))
    end
    if f and f.n > 0 then quest.fought(obs, false, f.n) end
    s.felled = f and { by = f.clevel, players = f.players } or s.felled      -- the strongest of those creatures (over_sea.lua)
    -- One creature, and we began the fight whole: the ground is too much for us (quest.lua fell). A quarter of our
    -- strength in the sickness says nothing of the ground.
    s.lone_loss = f and f.n == 1 and not f.players and f.hp >= 100 and not f.sick or nil
    for entry, b in pairs(f and f.big or {}) do quest.dreaded(obs, entry, b.name, b.level) end
    -- Twice killed by players near a town (Tarren Mill, among Tirion's
    -- residents): another town of our level for an hour.
    if f and f.players then
      s.by_players = true          -- for the ghost (recover): it looks before it gets up
      if f.x and f.y and not s.foe_at then s.foe_at = { x = f.x, y = f.y } end
      -- Laid to the nearest town of ours within 1,500 yd, the ground a closure
      -- covers (it was 800 yd a side: Duntok fell to players 854 and 578 yd
      -- from Tarren Mill within three minutes and only one counted, 25 Dec).
      -- The nearest only, so that a death between two towns counts once.
      local near, near_d = nil, 1500
      for _, hub in ipairs(M.side and M.side.hubs or {}) do
        local d = hub.map == obs.map and math.sqrt((hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2) or 1e9
        if d < near_d then near, near_d = hub, d end
      end
      -- Not when an inn of theirs (side.theirs, resident.lua) is nearer to
      -- where we fell than our town: Southshore and Tarren Mill lie 840 yd
      -- apart, and one who dies raiding the other's door has no reason to
      -- leave a home nobody holds (Tirion, 25 Dec).
      for _, inn in ipairs(near and M.side and type(M.side.theirs) == "table" and M.side.theirs or {}) do
        if type(inn) == "table" and inn.map == obs.map and inn.x and inn.y and
           math.sqrt((inn.x - obs.x) ^ 2 + (inn.y - obs.y) ^ 2) < near_d then near = nil break end
      end
      for _, hub in ipairs(M.side and M.side.hubs or {}) do
        if hub == near then
          -- Two within the hour (Thrall: two days apart is no reason to leave;
          -- a slow killer still counts). Kept as the ticks of those deaths; an
          -- older count (a number) from before a reload is started afresh.
          s.pvp_deaths = type(s.pvp_deaths) == "table" and s.pvp_deaths or {}
          local times = type(s.pvp_deaths[hub.name]) == "table" and s.pvp_deaths[hub.name] or {}
          for i = #times, 1, -1 do
            if type(times[i]) ~= "number" or obs.tick - times[i] > 14400 or times[i] > obs.tick then table.remove(times, i) end
          end
          times[#times + 1] = obs.tick
          s.pvp_deaths[hub.name] = times
          -- Three within the hour to players of any level: leave too (Thrall,
          -- 25 Dec; the owner: nobody has to keep living where they have a
          -- reason not to, and one or two deaths to equals is play). Residents
          -- die mostly to the other side's residents of their own level: 31
          -- "killed twice" lines against 2 leaves in an hour. Its own count,
          -- since the one above begins again at two.
          s.pvp_thrice = type(s.pvp_thrice) == "table" and s.pvp_thrice or {}
          local all = type(s.pvp_thrice[hub.name]) == "table" and s.pvp_thrice[hub.name] or {}
          for i = #all, 1, -1 do
            if type(all[i]) ~= "number" or obs.tick - all[i] > 14400 or all[i] > obs.tick then table.remove(all, i) end
          end
          all[#all + 1] = obs.tick
          s.pvp_thrice[hub.name] = all
          local thrice = #all >= 3
          if #times >= 2 then
            s.hubs = s.hubs or {}
            s.hubs[hub.name] = obs.tick + 14400
            s.pvp_deaths[hub.name] = {}
            -- Its ground too, not only the town: quests there wait the hour.
            -- 1,500 yd, not 800: Dunnus died to players 887 and 964 yd from
            -- Tarren Mill within its closed hour, grazing just past the edge.
            quest.contest(obs, hub.x, hub.y, 1500, 14400)
            -- Killers five or more levels over us: no edge of this ground is
            -- ours for the hour. Leave the zone (leave_zone, below).
            if (f.plevel or 0) >= obs.level + 5 then
              s.leave = { till = obs.tick + 14400, map = obs.map, from = hub.name, level = f.plevel }
            end
            wb.log("killed by players twice near " .. hub.name .. ": another town for an hour")
          end
          if thrice then
            s.pvp_thrice[hub.name] = {}
            -- A leave already on from this town is left as it is (its hour
            -- renews itself while the town is held); one from another town
            -- moves here, where we are dying now (Rexxar: Duntok left Tarren
            -- Mill for Hammerfall and was killed there).
            if type(s.leave) ~= "table" or s.leave.from ~= hub.name then
              s.hubs = s.hubs or {}
              s.hubs[hub.name] = obs.tick + 14400
              quest.contest(obs, hub.x, hub.y, 1500, 14400)
              s.leave = { till = obs.tick + 14400, map = obs.map, from = hub.name, level = f.plevel or obs.level }
              wb.log("killed by players three times within the hour near " .. hub.name .. ": leaving it for the hour")
            end
          end
        end
      end
    end
    s.fight = nil
    return
  end
  if not obs.in_combat then
    if s.fight and s.fight.n > 0 then quest.fought(obs, true, s.fight.n) end
    s.fight = nil
    return
  end
  local f = s.fight
  if not f then
    f = { at = obs.tick, sick = sick(obs) or nil, doing = s.doing or "?", hp = 100 * obs.health / math.max(obs.max_health, 1), n = 0,
          mp = 100 * obs.power / math.max(obs.max_power, 1), x = obs.x, y = obs.y, pulled = s.foe and s.fought and obs.tick - s.fought < 8 }
    -- How far the others stood when it began: from the one we pulled, else from us.
    local first = obs
    for _, a in ipairs(obs.units) do
      if f.pulled and a.guid == s.foe then first = a end
    end
    for _, b in ipairs(obs.units) do
      if b.hostile and not b.dead and not b.is_player and b.guid ~= first.guid then
        local d = math.sqrt((first.x - b.x) ^ 2 + (first.y - b.y) ^ 2)
        if d < 60 then f.others = (f.others or "") .. string.format(" %.0f", d) end
      end
    end
    local g = memory.quest.goal
    if g then f.doing = string.format("%s to %s, %.0f yd", f.doing, g.key, math.sqrt((g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2)) end
    s.fight = f
  end
  -- When each one came: seconds in, yards we had moved, yards it was from us,
  -- our health and that of the one we fought, in percent.
  f.known, f.joins = f.known or {}, f.joins or {}
  for _, u in ipairs(obs.units) do
    if u.targeting_me and not u.dead and not u.is_player and not f.known[u.guid] and #f.joins < 9 then
      f.known[u.guid] = true
      local first = 0
      for _, a in ipairs(obs.units) do
        if a.guid == s.foe then first = 100 * a.health / math.max(a.max_health, 1) end
      end
      f.joins[#f.joins + 1] = string.format("%.0fs/%.0f/%.0f/%.0f/%.0f", (obs.tick - f.at) / 4,
        math.sqrt((f.x - obs.x) ^ 2 + (f.y - obs.y) ^ 2), u.distance, 100 * obs.health / math.max(obs.max_health, 1), first)
    end
  end
  local by = {}
  for _, u in ipairs(obs.units) do
    if on_us(u) then
      by[#by + 1] = (u.name or u.entry) .. " " .. u.level .. (u.is_player and " (player)" or "")
      if u.is_player then f.players, f.plevel = true, math.max(f.plevel or 0, u.level or 0) else f.clevel = math.max(f.clevel or 0, u.level or 0) end
    end
    -- One far above us on us: if we die, it is dreaded (Son of Arugal, 20, on Dunsyn at 15).
    if on_us(u) and not u.is_player and might(u) >= obs.level + 4 then
      f.big = f.big or {}
      f.big[u.entry] = { name = u.name, level = u.level }
    end
  end
  if #by > f.n then f.n, f.most = #by, #by .. ": " .. table.concat(by, ", ") end
end
M.witness = witness   -- for dev/brain-checks/pvp_window.lua

-- " idle_on=quest/round:120,errand:40", most first; empty with none yet.
local function idle_on(n)
  local list = {}
  for why, t in pairs(n.idle_on or {}) do list[#list + 1] = { why, t } end
  if #list == 0 then return "" end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  local out = {}
  for i = 1, math.min(#list, 6) do out[i] = list[i][1] .. ":" .. list[i][2] end
  return " idle_on=" .. table.concat(out, ",")
end

function M.decide(obs, side)
  local s = store()
  M.side = side
  include("errands").drink_floor = drink_floor(obs, side)
  quest.home = side.home
  if not s.wear then                             -- Nothing known of the gear yet: have it seen to.
    s.wear = true
    worn(2)
  end
  quest.see(obs)
  errands.see(obs)
  if s.why then
    s.why = nil
    quest.explain(obs)
  end
  if company.look(obs) then return end           -- a dungeon run began: nothing of ours any more (chance.lua)
  band.step(obs)
  witness(obs)
  local doing = quest.surface(obs) and "quest" or live(obs, side)      -- (up for air: before a fight, too)
  local n = memory.stats
  n.ticks = n.ticks + 1
  if wb.xp then                                  -- Experience gained so far, over the levels.
    local have, need = wb.xp()
    if need > 0 then
      if s.xp and s.xp_need == need then n.xp = (n.xp or 0) + math.max(have - s.xp, 0)
      elseif s.xp then n.xp = (n.xp or 0) + math.max(s.xp_need - s.xp, 0) + have end
      s.xp, s.xp_need = have, need
      include("over_sea").note(obs, n.xp or 0)
    end
  end
  n[doing] = (n[doing] or 0) + 1
  -- Idle: neither moving, fighting, casting nor resting for over two seconds;
  -- at a merchant or a corpse, where answers take a moment, for over five.
  if obs.moving or obs.in_combat or obs.casting_spell or doing == "rest" or doing == "dead" or doing == "fish" or doing == "town" then
    s.still = 0
  else
    s.still = (s.still or 0) + 1
    if s.still > ((doing == "errand" or doing == "loot") and 20 or 8) then
      n.idle = n.idle + 1
      -- What the standing waits on, for the stat line (Thrall: Dungor, Dunsyn,
      -- Dunnus and Dunzin stood 450-500 ticks an hour on 23 Dec).
      local busy = doing == "quest" and memory.quest and memory.quest.busy or doing == "loot" and s.loot_why or nil
      local why = busy and (doing .. "/" .. busy) or doing
      n.idle_on = n.idle_on or {}
      n.idle_on[why] = (n.idle_on[why] or 0) + 1
    end
  end
  if doing ~= s.doing then s.doing = doing end
  if obs.tick % 240 == 0 then                    -- A line a minute, for whoever is measuring.
    wb.log(string.format("stat level=%d xp=%d quests=%d deaths=%d money=%d ticks=%d idle=%d rest=%d fight=%d quest=%d errand=%d loot=%d explore=%d travel=%d dead=%d stuck=%d log=%d doing=%s at=%d:%.0f,%.0f,%.0f",
      obs.level, n.xp or 0, memory.quest.done, n.deaths, obs.money, n.ticks, n.idle, n.rest or 0, n.fight or 0, n.quest or 0,
      n.errand or 0, n.loot or 0, n.explore or 0, n.travel or 0, n.dead or 0, n.stuck, #obs.quests, doing,
      obs.map, obs.x, obs.y, obs.z) .. idle_on(n))
  end
end

M.flee = flee      -- for the brain checks

-- The nearest guard known: in sight now, or seen before on this map (the
-- memory flee keeps). { x, y, z, distance, guid (in sight only) } or nil.
-- For errands.rest too (Muradin's "rest by a guard", after #356's window).
function M.nearest_guard(obs)
  local best
  for _, u in ipairs(obs.units) do
    if not u.is_player and not u.dead and u.hostile == false and (u.level or 0) >= 55 and u.distance and
       (not best or u.distance < best.distance) then
      best = { x = u.x, y = u.y, z = u.z, distance = u.distance, guid = u.guid }
    end
  end
  local noway = memory.life and type(memory.life.guards_noway) == "table" and memory.life.guards_noway or {}
  for key, g in pairs(memory.life and memory.life.guards or {}) do
    if g.map == obs.map and not (noway[key] and obs.tick < noway[key]) then
      local d = math.sqrt((g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2)
      if not best or d < best.distance then best = { x = g.x, y = g.y, z = g.z, distance = d } end
    end
  end
  return best
end
M.ride_away = ride_away     -- for dev/brain-checks/flee.lua
M.settle = settle
M.shun = shun      -- for dev/brain-checks/flee.lua
M.walker_near = walker_near   -- for dev/brain-checks/elites.lua
M.engage = engage
M.loot = loot      -- for dev/brain-checks/loot_rolled.lua
return M
