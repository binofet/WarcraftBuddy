-- Warsong Gulch: the match itself, for any policy to include. warsong.lua is
-- the policy that does nothing else; a policy that does other things too
-- (world/resident.lua) queues when it likes and hands each tick over:
--
--   local warsong = include("warsong_play")
--   warsong.queue(obs, hold)   -- join, enter, requeue a long wait; `hold`: not now
--   warsong.play(obs)          -- true: in a Warsong match, and this tick was used
--   warsong.heard(peer, text)  -- from on_message: true if it was team chatter
--   warsong.leave(obs)         -- give up the match or the queue
--   warsong.input(text)        -- duty: log the duty and how many teammates we know
--
-- State lives in memory.warsong; class.lua keeps its own keys in memory.
--
-- Played by every character on both sides the same way.
--
-- Everyone tells the team where it is, how hurt it is and whether it holds
-- the flag, and passes on where it sees the enemy's carrier or a flag on the
-- ground. From that, the state of the two flags (world states) and the
-- classes present, each character works out its own duty, the same way:
--
--   carry   holds the enemy's flag: run it home, wait there if ours is gone
--   escort  stays with our carrier, heals it and fights whoever is on it
--   hunt    goes for the enemy's carrier until our flag is back
--   guard   keeps our flag room
--   attack  goes for the enemy's flag
--
-- A flag on the ground comes before any of these for whoever is near it.

local M = {}
local W     -- memory.warsong, set by each entry point

local function state()
  W = memory.warsong
  if not W then
    W = { goal = nil, queued_at = -100, deaths = 0, told_end = false }
    memory.warsong = W
  end
  W.peers = W.peers or {}     -- Whom to tell things, by name: when last heard from.
  W.team = W.team or {}       -- What each teammate last said of itself, by name.
end

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local WARSONG = 2
-- Each side's places. Standing on `flag` with the enemy's flag scores while
-- our own is home; `hold` is in the same room, off that spot. The flag room
-- is reached by the `tunnel` or by the `ramp` that passes the graveyard. Each
-- is the foot of a way up that the realm's own mesh has (`wb route 489`, 26 Dec:
-- from the ramps' feet 237 and 231 yards to the flag). Below the graveyards
-- themselves there is none: from there the way leads back out to the tunnel.
local BASE = {
  [true] = {    -- Alliance
    flag = { x = 1539.9, y = 1481.4, z = 352.7 }, hold = { x = 1530.0, y = 1478.1, z = 352.0 },
    graveyard = { x = 1415.3, y = 1554.8, z = 343.2 },
    tunnel = { x = 1377.1, y = 1459.6, z = 325.3 }, ramp = { x = 1364.0, y = 1390.9, z = 327.2 },
    rally = { x = 1300.0, y = 1478.0, z = 316.0 },
  },
  [false] = {   -- Horde
    flag = { x = 918.5, y = 1434.0, z = 346.1 }, hold = { x = 928.5, y = 1437.0, z = 345.8 },
    graveyard = { x = 1029.1, y = 1387.5, z = 340.8 },
    tunnel = { x = 1064.3, y = 1461.2, z = 320.0 }, ramp = { x = 1077.3, y = 1542.1, z = 318.6 },
    rally = { x = 1134.0, y = 1462.5, z = 314.0 },
  },
}
-- World states: 1 at home, 2 carried, 3 on the ground.
local FLAG_STATE = { [true] = 2338, [false] = 2339 }
local HOME, CARRIED, GROUND = 1, 2, 3
local STAND = { [179830] = true, [179831] = false }      -- A flag at home, by whose it is.
local DROPPED = { [179785] = true, [179786] = false }    -- A flag on the ground, likewise.
local FLAG_AURA = { [23333] = true, [23335] = true }
local SPEED, RESTORE = 179871, 179904                    -- The rune a character runs over.
local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }
-- Who guards first: classes that hold a room from a distance. Runners last.
local GUARD_ORDER = { [3] = 1, [9] = 2, [5] = 3, [8] = 4, [7] = 5, [1] = 6, [2] = 7, [11] = 8, [4] = 9 }
local GUARDS = 0.3           -- of the team
local ESCORT_HEALERS = 2     -- stay with a carrier who has to wait at home
local ESCORT_FIGHTERS = 1
local PARTY = 4              -- how many cross the middle together
local PATIENCE = 20          -- seconds to wait for them
local STORM = 5              -- how many go together into a room the enemy holds,
local STORM_PATIENCE = 50    -- and how long to wait: long enough for the dead to rise and ride up

local function alliance(race) return ALLIANCE_RACES[race] == true end

local function apart(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- The flag spots and the holds beside them, which can always be walked to: the
-- one nearest to `place` that is not itself the one refused.
local function plain(place)
  local best, least
  for _, side in pairs(BASE) do
    for _, spot in pairs({ side.flag, side.hold }) do
      local gap = apart(spot.x, spot.y, place.x, place.y)
      if gap > 1.5 and (not least or gap < least) then best, least = spot, gap end
    end
  end
  return best
end

-- A point in a side's flag room, `part` of the way from the flag to the hold.
-- The room lies on that side of the flag; behind the flag the floor soon ends.
local function inside(side, part)
  local a, b = BASE[side].flag, BASE[side].hold
  return { x = a.x + (b.x - a.x) * part, y = a.y + (b.y - a.y) * part, z = b.z }
end

local combat = include("combat")

-- Orders the move. A goal refused twice for want of a path is logged and left
-- alone for half a minute.
local function order(obs, place)
  local ok, why = wb.move_to(place.x, place.y, place.z)
  local bad = W.bad
  if ok or not why or not string.find(why, "no path", 1, true) then
    if ok and bad and not bad.till and apart(bad.x, bad.y, place.x, place.y) < 1.5 then W.bad = nil end
    return
  end
  if not bad or bad.till or apart(bad.x, bad.y, place.x, place.y) > 1.5 then
    W.bad = { x = place.x, y = place.y, z = place.z }
    return
  end
  bad.till = obs.time + 30
  wb.log(string.format("no way to %.1f %.1f %.1f from %.1f %.1f %.1f, duty %s: %s", place.x, place.y, place.z or 0,
                       obs.x, obs.y, obs.z, tostring(W.duty), why))
end

-- Runs to a place; true when within `near` yards of it. A place that drifts
-- (a teammate) is planned for again only once it has moved a few yards.
local function go(obs, place, near)
  local bad = W.bad
  if bad and bad.till and obs.time < bad.till and bad.till - obs.time < 60 and
     apart(bad.x, bad.y, place.x, place.y) < 1.5 then
    place, near = plain(place), math.max(near, 3)
  end
  if apart(place.x, place.y, obs.x, obs.y) <= near then return true end
  -- Our own cast under way (a Frostbolt, a heal): a move now breaks it. The
  -- run waits the second or two; the carrier's does not (wsg, 22 Dec
  -- 21:17-21:32: 39 of 138 interrupted casts began moving during the cast,
  -- 11 of 17 Frostbolts).
  if combat.busy(obs) and W.duty ~= "carry" then return false end
  local goal = W.goal
  if not obs.moving or not goal or apart(goal.x, goal.y, place.x, place.y) > 4 then
    order(obs, place)
    W.goal = { x = place.x, y = place.y }
  end
  return false
end

local fight = combat.fight
local class = include("class")

-- What the class has for a run that matters: speed, ways out of roots. True
-- when something is being cast that a step would cancel (Ghost Wolf): order
-- no move this tick. Asked on every tick of the run, standing still or not.
local function hurry(obs, how, place)
  how.remaining = apart(obs.x, obs.y, place.x, place.y)
  return class.travel ~= nil and class.travel(obs, how)
end

local function dead(obs)
  if obs.dead and not obs.ghost then
    if obs.tick % 12 == 0 then wb.release() end
    return true
  end
  if not obs.ghost then
    W.at_guide = nil
    return false
  end
  W.run = nil
  if not W.at_guide then
    for _, unit in ipairs(obs.units) do
      if unit.name and string.find(unit.name, "Spirit Guide", 1, true) and unit.distance < 40 then
        wb.spirit_queue(unit.guid)
        W.at_guide = unit.guid
        W.deaths = W.deaths + 1
        break
      end
    end
  end
  -- The server marks a queued ghost with Waiting to Resurrect (2584). Without
  -- it the request did not take: ask again, and look for the guide afresh.
  if W.at_guide and obs.tick % 40 == 0 then
    local waiting = false
    for _, aura in ipairs(obs.auras) do
      if aura.spell == 2584 then waiting = true end
    end
    if not waiting then
      W.at_guide = nil
      for _, unit in ipairs(obs.units) do
        if unit.name and string.find(unit.name, "Spirit Guide", 1, true) and unit.distance < 40 then
          wb.spirit_queue(unit.guid)
          W.at_guide = unit.guid
          break
        end
      end
    end
  end
  -- A ghost with no guide in sight (it logged in dead, say) takes its body back.
  if not W.at_guide and obs.corpse and obs.corpse.same_map and obs.tick % 12 == 0 then
    if obs.corpse.distance > 30 then
      if not obs.moving then wb.move_to(obs.corpse.x, obs.corpse.y, obs.corpse.z) end
    elseif obs.corpse.wait <= 0 then
      wb.reclaim()
    end
  end
  return true
end

-- Gives up our place in the match or the queue, asking again until it is gone.
function M.leave(obs)
  state()
  for _, field in ipairs(obs.battlefields) do
    local open = field.status == "in_progress" or field.status == "invited" or field.status == "queued"
    if open and obs.time - (W.left_at or -100) > 3 then
      W.left_at = obs.time
      wb.log("benched: leaving, was " .. field.status)
      wb.bg_leave(field.type)
      return
    end
  end
end

-- Longer than a whole match (27 minutes): nobody waits for one seat longer than that.
local LONG_WAIT = 1800

function M.queue(obs, hold)
  state()
  W.now, W.guid = obs.time, obs.guid
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" then return field end
    if field.status == "invited" then
      if not hold and obs.tick % 8 == 0 then wb.bg_enter(field.type) end
      return nil
    end
    if field.status == "queued" then
      -- The queue is first come, first served, and the realm looks at it again
      -- whenever somebody joins it, leaves it or leaves a running battle. Leaving
      -- and joining again gives up our place, so only a very long wait is
      -- answered that way (until 25 Dec it was every 45 s).
      if field.time > LONG_WAIT and obs.time - W.queued_at > LONG_WAIT then
        wb.bg_leave(field.type)
        W.queued_at = obs.time - 13
      end
      return nil
    end
  end
  if not hold and obs.time - W.queued_at > 15 then
    wb.bg_join(WARSONG)
    W.queued_at = obs.time
  end
  return nil
end

-- ------------------------------------------------------------ what we know

local function flag_aura(auras)
  for _, aura in ipairs(auras or {}) do
    if FLAG_AURA[aura.spell] then return true end
  end
  return false
end

-- A build without wb.group has a wb.tell_party that reaches only four members.
-- There the team keeps its own address book: those four, whoever we hear from, and
-- the names they pass on. A name nobody answers to is dropped.
local function tell_team(text)
  if wb.group then wb.tell_party(text) return end
  for name in pairs(W.peers) do wb.tell(name, text) end
end

local function address_book(obs)
  if wb.group then return end
  for _, member in ipairs(obs.party or {}) do
    if member.name and member.online ~= false then
      local name = string.lower(member.name)
      W.peers[name] = W.peers[name] or obs.time
    end
  end
  if (obs.tick + (tonumber(string.sub(obs.guid, -2), 16) or 0)) % 32 ~= 0 then return end
  local names = {}
  for name, heard in pairs(W.peers) do
    if obs.time - heard > 40 or obs.time < heard then W.peers[name] = nil else names[#names + 1] = name end
  end
  tell_team("names " .. table.concat(names, " "))
end

-- Tells the team where we are. Twice a second for a carrier, less for others.
local function report(obs, carrying)
  local every = carrying and 2 or 6
  if (obs.tick + (tonumber(string.sub(obs.guid, -2), 16) or 0)) % every ~= 0 then return end
  local hp = (obs.dead or obs.ghost) and 0 or obs.health / math.max(obs.max_health, 1)
  tell_team(string.format("at %s %d %.1f %.1f %.1f %.2f %d", obs.guid, obs.class, obs.x, obs.y, obs.z, hp,
                              carrying and 1 or 0))
end


-- Remembers a sighting and passes it on, unless the team has just heard one.
local function sighted(obs, what, thing)
  local old = W[what]
  if not old or obs.time - old.at > 0.9 then
    tell_team(string.format("%s %.1f %.1f %.1f", what, thing.x, thing.y, thing.z))
    W[what] = { x = thing.x, y = thing.y, z = thing.z, at = obs.time }
  end
end

-- A teammate who holds the flag and does not say so is a human player: whoever
-- sees them tells the rest, so that they get an escort like any other carrier.
local function befriend(obs, unit)
  local old = W.friend
  if old and old.guid == unit.guid and obs.time - old.at <= 0.9 then return end
  local hp = unit.health / math.max(unit.max_health, 1)
  tell_team(string.format("friend %s %.1f %.1f %.1f %.2f", unit.guid, unit.x, unit.y, unit.z, hp))
  W.friend = { guid = unit.guid, x = unit.x, y = unit.y, z = unit.z, hp = hp, carry = true, at = obs.time }
end

-- Everyone on the team heard from lately, ourselves included, in an order
-- all of them agree on.
local function roster(obs, carrying)
  local all = { { guid = obs.guid, class = obs.class, x = obs.x, y = obs.y, z = obs.z, carry = carrying, me = true,
                  hp = obs.health / math.max(obs.max_health, 1) } }
  for name, mate in pairs(W.team) do
    if obs.time - mate.at > 12 or obs.time < mate.at then W.team[name] = nil else all[#all + 1] = mate end
  end
  table.sort(all, function(a, b)
    local ka, kb = GUARD_ORDER[a.class] or 10, GUARD_ORDER[b.class] or 10
    if ka ~= kb then return ka < kb end
    return a.guid < b.guid
  end)
  return all
end

-- What we should be doing. `ours` and `theirs` are the states of the flags.
local function duty_of(obs, team, carrier, ours, theirs, mine)
  local guards, healers, me_guard = 0, 0, false
  for _, mate in ipairs(team) do mate.guard = nil end
  local wanted = math.floor(#team * GUARDS)
  for _, mate in ipairs(team) do
    if guards < wanted and not (HEALER[mate.class] and healers > 0) then
      guards = guards + 1
      if HEALER[mate.class] then healers = healers + 1 end
      mate.guard = true
      if mate.me then me_guard = true end
    end
  end
  if carrier then
    if ours == HOME then return me_guard and "guard" or "escort" end
    -- Both flags are out. Nobody scores until ours is back, so nearly all of
    -- us go and get it; the carrier keeps the few who are closest to it.
    local close = {}
    for _, mate in ipairs(team) do
      if mate ~= carrier and mate.hp > 0 then close[#close + 1] = mate end
    end
    table.sort(close, function(a, b)
      local da, db = apart(a.x, a.y, carrier.x, carrier.y), apart(b.x, b.y, carrier.x, carrier.y)
      if da ~= db then return da < db end
      return a.guid < b.guid
    end)
    local h, f = 0, 0
    for _, mate in ipairs(close) do
      local healer = mate.class == 5 or mate.class == 7
      local kept = healer and h < ESCORT_HEALERS or not healer and f < ESCORT_FIGHTERS
      if kept then
        if healer then h = h + 1 else f = f + 1 end
        if mate.me then return "escort" end
      end
    end
    return "hunt"
  end
  if ours == CARRIED or ours == GROUND then
    -- The guards go after it, and so does whoever is on our half already.
    local thief = W.thief
    if me_guard then return "hunt" end
    if thief and obs.time - thief.at < 6 and apart(obs.x, obs.y, thief.x, thief.y) < 90 then return "hunt" end
    if apart(obs.x, obs.y, BASE[mine].flag.x, BASE[mine].flag.y) < 220 then return "hunt" end
    return "attack"
  end
  return me_guard and "guard" or "attack"
end

-- ------------------------------------------------------------- getting about

-- Which way the team goes in and out this minute and a half: everyone works
-- out the same answer, so an attack arrives together, and by another way than
-- the last one.
local function route(obs, field, salt)
  return math.floor(field.time / 90 + salt) % 2 == 0 and "tunnel" or "ramp"
end

-- To a side's flag room by the given ways out of the one base and into the
-- other. True when within `near` of `place` (by default, the flag itself).
-- A stage passed stays passed until the next run (a death, the other side, the
-- flag room we set out from), and so does the way out. Judged anew each tick, a
-- way on that swung back over the line sent us back to the stage: 241 turns in
-- 64 seconds at one spot (lab2, 26 Dec).
local ROOM = 45     -- attack's own "in their room"
local function run_to(obs, side, out, into, place, near)
  local from, to = BASE[not side], BASE[side]
  local way = side and 1 or -1            -- The Alliance base lies at the high end of x.
  local run = W.run
  if not run or run.side ~= side or run.stage > 1 and apart(obs.x, obs.y, from.flag.x, from.flag.y) < ROOM then
    run = { side = side, stage = 1, out = out }
    W.run = run
  end
  -- Just back from the dead: the way past the graveyard is right there.
  if apart(obs.x, obs.y, from.graveyard.x, from.graveyard.y) < 45 then run.out = "ramp" end
  local first, second = from[run.out], to[into]
  if run.stage == 1 and (first.x - obs.x) * way > 8 then go(obs, first, 6) return false end
  if run.stage < 3 and (second.x - obs.x) * way > 8 then run.stage = 2 go(obs, second, 6) return false end
  run.stage = 3
  return go(obs, place or to.flag, near or 3)
end

-- Into the enemy's flag room, then to our own spot in it. True once we are
-- there: whoever has been at the flag goes back to it only after leaving the
-- room. Asked anew each tick, the flag and the spot took turns (a check that
-- walks it, 26 Dec: a turn every tick, dev/brain-checks/battleground_turns.lua).
local function lurk(obs, field, mine, near)
  local flag = BASE[not mine].flag
  if apart(obs.x, obs.y, flag.x, flag.y) > ROOM then W.lurking = nil end
  if not W.lurking then
    W.lurking = run_to(obs, not mine, route(obs, field, 0), route(obs, field, 1), nil, near) or nil
  end
  return W.lurking == true
end

-- Crossing one at a time only feeds the other side. Those bound for the enemy
-- base meet on our side of the middle and go on once enough of them are
-- there, everyone who can come has, or the wait has been long enough. True
-- while waiting.
local function rally(obs, team, mine, storm)
  local place, way = BASE[mine].rally, mine and -1 or 1
  local past = (obs.x - place.x) * way
  if past < -60 then W.rallied, W.waiting = nil, nil return false end      -- not there yet
  if past > 25 or W.rallied then W.rallied = W.rallied or obs.time return false end
  local here, coming = 1, 0
  for _, mate in ipairs(team) do
    if not mate.me and not mate.carry and (storm or mate.hp > 0 and not mate.guard) then
      local gap = apart(mate.x, mate.y, obs.x, obs.y)
      if gap < 40 and mate.hp > 0 then here = here + 1
      elseif (mate.x - place.x) * way < 0 then coming = coming + 1 end
    end
  end
  W.waiting = W.waiting or obs.time
  if here >= (storm and STORM or PARTY) or coming == 0 or obs.time - W.waiting > (storm and STORM_PATIENCE or PATIENCE) then
    W.rallied, W.waiting = obs.time, nil
    return false
  end
  go(obs, combat.spot(obs, place, 8), 3)
  return true
end

-- Whether a fight met on the way is worth having: they are on us or on a
-- teammate beside us, or there are at least as many of us here as of them.
local function worth(obs, mine)
  local near, us, them = {}, 1, 0
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 and unit.distance < 30 then
      if alliance(unit.race) == mine then us = us + 1 near[unit.guid] = true else them = them + 1 end
    end
  end
  return function(foe)
    return foe.targeting_me or foe.distance < 10 or near[foe.target] or (us >= them and foe.distance < 25)
  end
end

local function indoors(obs)
  for _, side in pairs(BASE) do
    if apart(obs.x, obs.y, side.flag.x, side.flag.y) < 75 then return true end
    -- The tunnel between the flag room and its mouth.
    local lo, hi = math.min(side.tunnel.x, side.flag.x), math.max(side.tunnel.x, side.flag.x)
    if obs.x > lo - 5 and obs.x < hi and math.abs(obs.y - side.tunnel.y) < 22 then return true end
  end
  return false
end

-- A rune worth stepping aside for: speed on a run, restoration when hurt.
-- One that is used up can still be seen, so a detour ends on arrival or after
-- a few seconds, and there is no other for a while.
local function rune(obs, hurt)
  if W.runes_after and obs.time < W.runes_after and W.runes_after - obs.time < 120 then return false end
  for _, object in ipairs(obs.objects) do
    if (object.entry == SPEED and object.distance < 18) or (object.entry == RESTORE and hurt and object.distance < 45) then
      W.detour = W.detour or obs.time
      if go(obs, object, 0.5) or obs.time - W.detour > 8 then break end
      return true
    end
  end
  if W.detour then W.runes_after, W.detour = obs.time + 45, nil end
  return false
end

-- A flag near enough to deal with: pick up theirs, send ours home.
local function flag_work(obs, mine, carrying, theirs)
  for _, object in ipairs(obs.objects) do
    local whose = DROPPED[object.entry]
    if whose ~= nil then
      sighted(obs, whose == mine and "ours" or "theirs", object)
    elseif STAND[object.entry] == not mine and theirs == HOME then
      whose = not mine
    end
    local reach = carrying and 20 or 45
    if whose ~= nil and object.distance < reach and not (carrying and whose ~= mine) then
      if object.distance > 4 then
        if whose == mine and not carrying and hurry(obs, { chasing = true }, object) then return true end
        go(obs, object, 1.5)
      else
        if wb.mounted and wb.mounted() then wb.dismount() end
        if obs.tick % 2 == 0 then wb.use_object(object.guid) end
        if object.distance > 2 and not obs.moving then go(obs, object, 1) end
      end
      return true
    end
  end
  return false
end

-- Heals one teammate: the class file sees nobody else to heal.
local function mend(obs, unit)
  if unit.health / math.max(unit.max_health, 1) > 0.9 then return false end
  return combat.support(setmetatable({ units = { unit } }, { __index = obs }))
end

-- Heals whoever needs it, `first` before the others. For a healer in a fight
-- with no enemy in its own reach: upkeep is for quiet times, and `fight` needs
-- somebody to fight.
local function aid(obs, first)
  return first and mend(obs, first) or combat.support(obs)
end

-- ------------------------------------------------------------------ duties

local function carry(obs, field, mine, ours, foes)
  local base = BASE[mine]
  local home = apart(obs.x, obs.y, base.flag.x, base.flag.y)
  local hp = obs.health / math.max(obs.max_health, 1)
  if home > 25 and hurry(obs, { carrying = true }, base.flag) then return end
  if ours == HOME then
    W.held = nil
    -- On the spot and nothing happened: the server scores on stepping in, so
    -- step out and in again.
    if home < 3 then
      W.stood = W.stood or obs.time
      if obs.time - W.stood > 1.5 then W.out = obs.time W.stood = nil end
    end
    if W.out and obs.time - W.out < 2 then go(obs, base.hold, 2) return end
    if home > 60 and rune(obs, hp < 0.5) then return end
    run_to(obs, mine, W.way or "tunnel", route(obs, field, 1))
    return
  end
  W.stood, W.out = nil, nil
  if home > 60 and rune(obs, hp < 0.5) then return end
  if home > 25 then run_to(obs, mine, W.way or "tunnel", route(obs, field, 1), base.hold, 3) return end
  -- Waiting for our flag to come back: hold the room, and stay in it.
  local enemy = foes(28)
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  go(obs, base.hold, 3)
end

-- Where a carrier on the move will be by the time we get there: along its way
-- from the report before to the last, at most LEAD yards on. A carrier heard
-- from only once, or standing, is where it was.
local LEAD = 15
local function ahead(carrier, gap)
  local dt = carrier.px and carrier.at - carrier.pat
  if not dt or dt < 0.2 or dt > 3 then return carrier end
  local vx, vy = (carrier.x - carrier.px) / dt, (carrier.y - carrier.py) / dt
  local speed = math.sqrt(vx * vx + vy * vy)
  if speed < 2 or speed > 12 then return carrier end
  local lead = math.min(gap / 7 * speed, LEAD) / speed
  return { x = carrier.x + vx * lead, y = carrier.y + vy * lead, z = carrier.z }
end

local function escort(obs, field, mine, carrier, foes, units)
  local unit = units[carrier.guid]
  local gap = apart(obs.x, obs.y, carrier.x, carrier.y)
  if unit and gap < 40 and HEALER[obs.class] and mend(obs, unit) then return end
  if gap > (HEALER[obs.class] and 15 or 28) then
    -- Run for where the carrier will be, not where it was: running for where
    -- it was, at its own speed, never catches it up (lab1, 23 Dec: on the way
    -- home the Alliance carrier ran 7.2 yd/s, the teammates not with it 5.5-6.8,
    -- most of them behind).
    local place = ahead(carrier, gap)
    if gap > 40 and hurry(obs, { chasing = true }, place) then return end
    go(obs, place, 5)
    return
  end
  -- Whoever is on the carrier, then whoever is near it.
  local enemy = foes(30, function(foe)
    return foe.target == carrier.guid or foe.targeting_me or apart(foe.x, foe.y, carrier.x, carrier.y) < 22
  end)
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  go(obs, combat.spot(obs, carrier, 7), 3)
end

-- A thief we cannot hit from here: the class gave up on it for sight, or the
-- server's map puts a wall between us (wsg at 60, 24 Dec: a caster stood
-- twelve minutes casting at a carrier behind a wall, 439 refusals for sight).
local HIDDEN_WAIT = 60   -- seconds hidden in its own base before we go in only with company
local function hidden(obs, unit)
  if class.avoided and class.avoided(obs, unit.guid) then return true end
  return wb.sight ~= nil and wb.sight(unit.guid) == false
end

-- The nearest teammate who could come in with us, and how far.
local function partner(obs, team)
  local best, gap = nil, math.huge
  for _, mate in ipairs(team or {}) do
    if not mate.me and not mate.carry and mate.hp > 0 then
      local d = apart(obs.x, obs.y, mate.x, mate.y)
      if d < gap then best, gap = mate, d end
    end
  end
  return best, gap
end

-- A hidden thief: walk the way to it, pressing nothing. One that has stood in
-- its own base out of our sight for a minute is gone in for only with a
-- teammate beside us; with nobody near, back to the rally on our side, where
-- the hunters gather and go in together.
local function stalk(obs, mine, thief_unit, team)
  local h = W.hidden
  if not h or h.guid ~= thief_unit.guid or obs.time < h.since then
    h = { guid = thief_unit.guid, since = obs.time }
    W.hidden = h
  end
  local room = BASE[not mine].flag
  if apart(thief_unit.x, thief_unit.y, room.x, room.y) < 110 and obs.time - h.since > HIDDEN_WAIT then
    local mate, gap = partner(obs, team)
    if not mate or gap > 60 then go(obs, BASE[mine].rally, 8) return end
    if gap > 12 then go(obs, mate, 4) return end
  end
  if thief_unit.distance > 25 and hurry(obs, { chasing = true }, thief_unit) then return end
  go(obs, thief_unit, 3)
end

local function hunt(obs, field, mine, thief_unit, foes, team)
  if thief_unit and hidden(obs, thief_unit) then stalk(obs, mine, thief_unit, team) return end
  W.hidden = nil
  if thief_unit then
    -- Nearer than this we are fighting it, and a druid would drop the form to cast.
    if thief_unit.distance > 25 and hurry(obs, { chasing = true }, thief_unit) then return end
    fight(obs, thief_unit)
    return
  end
  local seen = W.ours and obs.time - W.ours.at < 4 and W.ours or
               W.thief and obs.time - W.thief.at < 6 and W.thief
  local enemy = foes(30, worth(obs, mine))
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  -- Out in the open, run it down. Behind its own doors its whole team is
  -- with it, and whoever goes in alone only dies: go in together.
  local room = BASE[not mine].flag
  if seen and apart(seen.x, seen.y, room.x, room.y) > 110 and apart(obs.x, obs.y, seen.x, seen.y) < 200 then
    if hurry(obs, { chasing = true }, seen) then return end
    go(obs, seen, 3)
    return
  end
  if team and rally(obs, team, mine, true) then return end
  if seen and apart(obs.x, obs.y, seen.x, seen.y) < 100 then go(obs, seen, 3) return end
  if lurk(obs, field, mine, 8) then
    enemy = foes(40)
    if enemy then fight(obs, enemy) else go(obs, combat.spot(obs, inside(not mine, 0.8), 7), 3) end
  end
end

local function guard(obs, field, mine, foes)
  local flag = BASE[mine].flag
  local enemy = foes(45, function(foe) return apart(foe.x, foe.y, flag.x, flag.y) < 70 end)
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  if apart(obs.x, obs.y, flag.x, flag.y) > 25 then run_to(obs, mine, "tunnel", "tunnel", nil, 8) return end
  -- Walk from one of our own spots in the room to another now and then.
  local turn = math.floor(obs.time / 12) % 3
  go(obs, combat.spot(obs, inside(mine, 0.4 + turn * 0.3), 4), 3)
end

local function attack(obs, field, mine, foes, team)
  local flag = BASE[not mine].flag
  local there = apart(obs.x, obs.y, flag.x, flag.y)
  -- On the way, only fights worth having; in their room, anyone.
  local fair = worth(obs, mine)
  local enemy = foes(30, function(foe) return there < ROOM or fair(foe) end)
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  if there > 60 and not obs.in_combat and rune(obs, obs.health < obs.max_health * 0.5) then return end
  if rally(obs, team, mine) then return end
  if lurk(obs, field, mine, 6) then
    go(obs, combat.spot(obs, inside(not mine, 0.8), 7), 3)
  end
end

-- Team chatter: where each of us is, sightings of flags and carriers.
function M.heard(peer, text)
  state()
  local now = W.now or 0
  -- We only learn our own name by being on somebody's list: it is the peer
  -- who says our guid.
  if peer == W.name then return true end
  local names = string.match(text, "^names (.*)")
  if names or string.match(text, "^at %x+ ") or string.match(text, "^friend ") or
     string.match(text, "^thief ") or string.match(text, "^ours ") or string.match(text, "^theirs ") then
    W.peers[peer] = now
  end
  if names then
    for name in string.gmatch(names, "%S+") do
      if name ~= W.name then W.peers[name] = W.peers[name] or now end
    end
    return true
  end
  local guid, class, x, y, z, hp, carry = string.match(text, "^at (%x+) (%d+) (%S+) (%S+) (%S+) (%S+) (%d)")
  if guid == W.guid and guid then
    W.name, W.peers[peer], W.team[peer] = peer, nil, nil
  elseif guid then
    local was = W.team[peer]
    W.team[peer] = { guid = guid, class = tonumber(class), x = tonumber(x), y = tonumber(y), z = tonumber(z),
                          hp = tonumber(hp), carry = carry == "1", at = now }
    -- The report before, for which way and how fast a carrier is going.
    if was and was.guid == guid and now > was.at then
      W.team[peer].px, W.team[peer].py, W.team[peer].pat = was.x, was.y, was.at
    end
  end
  if guid then return true end
  local held_by, fx, fy, fz, fhp = string.match(text, "^friend (%x+) (%S+) (%S+) (%S+) (%S+)")
  if held_by then
    W.friend = { guid = held_by, x = tonumber(fx), y = tonumber(fy), z = tonumber(fz), hp = tonumber(fhp),
                      carry = true, at = now }
    return true
  end
  local what
  what, x, y, z = string.match(text, "^(%a+) (%S+) (%S+) (%S+)")
  if what == "thief" or what == "ours" or what == "theirs" then
    W[what] = { x = tonumber(x), y = tonumber(y), z = tonumber(z), at = now }
    return true
  end
  return false
end

local function match(obs, field)
  local winner = wb.match_ended()
  if winner then
    if not W.told_end then
      wb.log("match over: " .. winner .. " won")
      W.told_end = obs.time
    elseif obs.time - W.told_end > 20 then
      wb.bg_leave(field.type)
      W.told_end = obs.time
    end
    W.thief, W.ours, W.theirs = nil, nil, nil
    return
  end
  W.told_end = false

  local mine = alliance(obs.race)
  local carrying = flag_aura(obs.auras)
  address_book(obs)
  report(obs, carrying)
  if dead(obs) then return end

  -- Mounting drops the flag, and is refused indoors. The class engine mounts
  -- when a long run lies ahead: tell it there is none.
  if carrying or indoors(obs) then obs.move_remaining = 0 end
  if carrying then memory.mounting = nil end

  -- The gates are shut until the battle starts.
  if apart(obs.x, obs.y, BASE[mine].flag.x, BASE[mine].flag.y) < 70 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then
        combat.upkeep(obs)
        return
      end
    end
  end

  local ours, theirs = wb.world_state(FLAG_STATE[mine]) or HOME, wb.world_state(FLAG_STATE[not mine]) or HOME
  if ours == 0 then ours = HOME end
  if theirs == 0 then theirs = HOME end
  if ours ~= GROUND then W.ours = nil end
  if ours ~= CARRIED then W.thief = nil end
  if theirs ~= CARRIED or carrying then W.friend = nil end

  local units, thief_unit, seen_friend = {}, nil, nil
  for _, unit in ipairs(obs.units) do
    units[unit.guid] = unit
    if ours == CARRIED and unit.is_player and not unit.dead and unit.health > 1 and alliance(unit.race) ~= mine and
       (flag_aura(unit.auras) or flag_aura(wb.auras(unit.guid))) then
      thief_unit = unit
      sighted(obs, "thief", unit)
    elseif theirs == CARRIED and not carrying and unit.is_player and not unit.dead and unit.health > 1 and
           alliance(unit.race) == mine and (flag_aura(unit.auras) or flag_aura(wb.auras(unit.guid))) then
      seen_friend = unit
    end
  end

  if flag_work(obs, mine, carrying, theirs) then return end

  local function foes(range, wanted)
    return combat.pick(obs, function(unit)
      return unit.is_player and alliance(unit.race) ~= mine and (not wanted or wanted(unit))
    end, range)
  end

  if carrying then W.duty = "carry" return carry(obs, field, mine, ours, foes) end
  -- The way we came in is the way out, if we end up with the flag.
  W.way = route(obs, field, 1)

  local team, carrier = roster(obs, carrying), nil
  for _, mate in ipairs(team) do
    if mate.carry and theirs == CARRIED then carrier = mate end
  end
  if not carrier and theirs == CARRIED then
    if seen_friend then befriend(obs, seen_friend) end
    local friend = W.friend
    if friend and obs.time >= friend.at and obs.time - friend.at < 6 then carrier = friend end
  end
  -- The thief within reach is everybody's target.
  W.in_sight = thief_unit ~= nil and thief_unit.distance < 45
  if W.in_sight then W.duty = "hunt" return hunt(obs, field, mine, thief_unit, foes, team) end

  local duty = duty_of(obs, team, carrier, ours, theirs, mine)
  W.duty = duty
  if obs.in_combat and HEALER[obs.class] and aid(obs, duty == "escort" and units[carrier.guid]) then return end
  if duty == "escort" then escort(obs, field, mine, carrier, foes, units)
  elseif duty == "hunt" then hunt(obs, field, mine, thief_unit, foes, team)
  elseif duty == "guard" then guard(obs, field, mine, foes)
  else attack(obs, field, mine, foes, team) end
end

-- The field of the Warsong match we are in, if any.
local function current(obs)
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" and field.type == WARSONG and field.map == obs.map then return field end
  end
  return nil
end

-- Writes the duty down at each change, with what it was chosen from: the two
-- flags and how many teammates we know of. The duty lives in memory only, and no
-- recording holds it; with "match over" these lines say which duties were
-- played in which state of a match and how it ended. The values duty_of
-- chooses by (GUARDS, ESCORT_HEALERS, ESCORT_FIGHTERS, PARTY, PATIENCE, STORM,
-- STORM_PATIENCE, the 220 yards of "our half") were set by hand and never
-- measured: these lines are what they will be measured with. A hunt that
-- duty_of did not choose, but the thief's coming within reach, reads "hunt (in
-- sight)"; to the rest of the play both are "hunt".
local FLAG_WORD = { [HOME] = "home", [CARRIED] = "carried", [GROUND] = "ground" }
local function note_duty(obs)
  local duty = W.duty
  if duty == "hunt" and W.in_sight then duty = "hunt (in sight)" end
  if duty == W.duty_told then return end
  local mine = alliance(obs.race)
  local ours, theirs = wb.world_state(FLAG_STATE[mine]) or HOME, wb.world_state(FLAG_STATE[not mine]) or HOME
  local known = 0
  for _ in pairs(W.team) do known = known + 1 end
  wb.log(string.format("duty %s, was %s: ours %s, theirs %s, %d known", tostring(duty), tostring(W.duty_told),
                       FLAG_WORD[ours] or "home", FLAG_WORD[theirs] or "home", known))
  W.duty_told = duty
end

function M.play(obs)
  state()
  W.now, W.guid = obs.time, obs.guid
  local field = current(obs)
  if not field then return false end
  match(obs, field)
  -- A match's end forgets the duty, so that the next one begins with a line.
  if W.told_end then W.duty, W.duty_told = nil, nil else note_duty(obs) end
  return true
end

-- What we are doing and how many teammates we know of, for a log line.
function M.duty()
  state()
  local n = 0
  for _ in pairs(W.team) do n = n + 1 end
  return W.duty, n
end

-- `duty` logs the above.
function M.input(text)
  if text == "duty" then
    local duty, known = M.duty()
    wb.log(string.format("duty %s, %d known", tostring(duty), known))
  end
end

return M
