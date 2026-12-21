-- Warsong Gulch, played by every character on both sides from this one file.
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
--
--   wb ctl <name> brain use lua:/path/to/warsong.lua
--   wb ctl <name> brain input rest | bench | bench now | go
--
-- `bench` makes room for a human player: play a running match to its end, then
-- stay out of the queue until `go`. `bench now` leaves a running match too,
-- which the server answers with Deserter: no queueing for a quarter of an hour.
-- `rest` stands still where it is.

memory = memory or { resting = false, goal = nil, queued_at = -100, deaths = 0, told_end = false }
memory.peers = memory.peers or {}     -- Whom to tell things, by name: when last heard from.
memory.team = memory.team or {}       -- What each teammate last said of itself, by name.

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local WARSONG = 2
-- Each side's places. Standing on `flag` with the enemy's flag scores while
-- our own is home; `hold` is in the same room, off that spot. The flag room
-- is reached by the `tunnel` or by the `ramp` that passes the graveyard.
local BASE = {
  [true] = {    -- Alliance
    flag = { x = 1539.9, y = 1481.4, z = 352.7 }, hold = { x = 1530.0, y = 1478.1, z = 352.0 },
    graveyard = { x = 1415.3, y = 1554.8, z = 343.2 },
    tunnel = { x = 1377.1, y = 1459.6, z = 325.3 }, ramp = { x = 1337.7, y = 1535.1, z = 313.4 },
    rally = { x = 1300.0, y = 1478.0, z = 316.0 },
  },
  [false] = {   -- Horde
    flag = { x = 918.5, y = 1434.0, z = 346.1 }, hold = { x = 928.5, y = 1437.0, z = 345.8 },
    graveyard = { x = 1029.1, y = 1387.5, z = 340.8 },
    tunnel = { x = 1064.3, y = 1461.2, z = 320.0 }, ramp = { x = 1085.1, y = 1366.2, z = 319.8 },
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
local FRAIL = { [5] = true, [7] = true, [8] = true, [9] = true }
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

-- Orders the move. A goal refused twice for want of a path is logged and left
-- alone for half a minute.
local function order(obs, place)
  local ok, why = wb.move_to(place.x, place.y, place.z)
  local bad = memory.bad
  if ok or not why or not string.find(why, "no path", 1, true) then
    if ok and bad and not bad.till and apart(bad.x, bad.y, place.x, place.y) < 1.5 then memory.bad = nil end
    return
  end
  if not bad or bad.till or apart(bad.x, bad.y, place.x, place.y) > 1.5 then
    memory.bad = { x = place.x, y = place.y, z = place.z }
    return
  end
  bad.till = obs.time + 30
  wb.log(string.format("no way to %.1f %.1f %.1f from %.1f %.1f %.1f, duty %s: %s", place.x, place.y, place.z or 0,
                       obs.x, obs.y, obs.z, tostring(memory.duty), why))
end

-- Runs to a place; true when within `near` yards of it. A place that drifts
-- (a teammate) is planned for again only once it has moved a few yards.
local function go(obs, place, near)
  local bad = memory.bad
  if bad and bad.till and obs.time < bad.till and bad.till - obs.time < 60 and
     apart(bad.x, bad.y, place.x, place.y) < 1.5 then
    place, near = plain(place), math.max(near, 3)
  end
  if apart(place.x, place.y, obs.x, obs.y) <= near then return true end
  local goal = memory.goal
  if not obs.moving or not goal or apart(goal.x, goal.y, place.x, place.y) > 4 then
    order(obs, place)
    memory.goal = { x = place.x, y = place.y }
  end
  return false
end

local combat = include("combat")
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
    memory.at_guide = nil
    return false
  end
  if not memory.at_guide then
    for _, unit in ipairs(obs.units) do
      if unit.name and string.find(unit.name, "Spirit Guide", 1, true) and unit.distance < 40 then
        wb.spirit_queue(unit.guid)
        memory.at_guide = unit.guid
        memory.deaths = memory.deaths + 1
        break
      end
    end
  end
  -- The server marks a queued ghost with Waiting to Resurrect (2584). Without
  -- it the request did not take: ask again, and look for the guide afresh.
  if memory.at_guide and obs.tick % 40 == 0 then
    local waiting = false
    for _, aura in ipairs(obs.auras) do
      if aura.spell == 2584 then waiting = true end
    end
    if not waiting then
      memory.at_guide = nil
      for _, unit in ipairs(obs.units) do
        if unit.name and string.find(unit.name, "Spirit Guide", 1, true) and unit.distance < 40 then
          wb.spirit_queue(unit.guid)
          memory.at_guide = unit.guid
          break
        end
      end
    end
  end
  -- A ghost with no guide in sight (it logged in dead, say) takes its body back.
  if not memory.at_guide and obs.corpse and obs.corpse.same_map and obs.tick % 12 == 0 then
    if obs.corpse.distance > 30 then
      if not obs.moving then wb.move_to(obs.corpse.x, obs.corpse.y, obs.corpse.z) end
    elseif obs.corpse.wait <= 0 then
      wb.reclaim()
    end
  end
  return true
end

-- Gives up our place in the match or the queue, asking again until it is gone.
local function leave(obs)
  for _, field in ipairs(obs.battlefields) do
    local open = field.status == "in_progress" or field.status == "invited" or field.status == "queued"
    if open and obs.time - (memory.left_at or -100) > 3 then
      memory.left_at = obs.time
      wb.log("benched: leaving, was " .. field.status)
      wb.bg_leave(field.type)
      return
    end
  end
end

local function queue(obs, hold)
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" then return field end
    if field.status == "invited" then
      if not hold and obs.tick % 8 == 0 then wb.bg_enter(field.type) end
      return nil
    end
    if field.status == "queued" then
      -- This realm only fills a running battle when someone joins the queue,
      -- so a long wait is answered by leaving it and joining again.
      if field.time > 45 and obs.time - memory.queued_at > 45 then
        wb.bg_leave(field.type)
        memory.queued_at = obs.time - 13
      end
      return nil
    end
  end
  if not hold and obs.time - memory.queued_at > 15 then
    wb.bg_join(WARSONG)
    memory.queued_at = obs.time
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
  for name in pairs(memory.peers) do wb.tell(name, text) end
end

local function address_book(obs)
  if wb.group then return end
  for _, member in ipairs(obs.party or {}) do
    if member.name and member.online ~= false then
      local name = string.lower(member.name)
      memory.peers[name] = memory.peers[name] or obs.time
    end
  end
  if (obs.tick + (tonumber(string.sub(obs.guid, -2), 16) or 0)) % 32 ~= 0 then return end
  local names = {}
  for name, heard in pairs(memory.peers) do
    if obs.time - heard > 40 or obs.time < heard then memory.peers[name] = nil else names[#names + 1] = name end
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

function on_message(peer, text)
  local now = memory.now or 0
  -- We only learn our own name by being on somebody's list: it is the peer
  -- who says our guid.
  if peer == memory.name then return end
  memory.peers[peer] = now
  local names = string.match(text, "^names (.*)")
  if names then
    for name in string.gmatch(names, "%S+") do
      if name ~= memory.name then memory.peers[name] = memory.peers[name] or now end
    end
    return
  end
  local guid, class, x, y, z, hp, carry = string.match(text, "^at (%x+) (%d+) (%S+) (%S+) (%S+) (%S+) (%d)")
  if guid == memory.guid and guid then
    memory.name, memory.peers[peer], memory.team[peer] = peer, nil, nil
  elseif guid then
    memory.team[peer] = { guid = guid, class = tonumber(class), x = tonumber(x), y = tonumber(y), z = tonumber(z),
                          hp = tonumber(hp), carry = carry == "1", at = now }
  end
  if guid then return end
  local held_by, fx, fy, fz, fhp = string.match(text, "^friend (%x+) (%S+) (%S+) (%S+) (%S+)")
  if held_by then
    memory.friend = { guid = held_by, x = tonumber(fx), y = tonumber(fy), z = tonumber(fz), hp = tonumber(fhp),
                      carry = true, at = now }
    return
  end
  local what
  what, x, y, z = string.match(text, "^(%a+) (%S+) (%S+) (%S+)")
  if what == "thief" or what == "ours" or what == "theirs" then
    memory[what] = { x = tonumber(x), y = tonumber(y), z = tonumber(z), at = now }
  end
end

-- Remembers a sighting and passes it on, unless the team has just heard one.
local function sighted(obs, what, thing)
  local old = memory[what]
  if not old or obs.time - old.at > 0.9 then
    tell_team(string.format("%s %.1f %.1f %.1f", what, thing.x, thing.y, thing.z))
    memory[what] = { x = thing.x, y = thing.y, z = thing.z, at = obs.time }
  end
end

-- A teammate who holds the flag and does not say so is a human player: whoever
-- sees them tells the rest, so that they get an escort like any other carrier.
local function befriend(obs, unit)
  local old = memory.friend
  if old and old.guid == unit.guid and obs.time - old.at <= 0.9 then return end
  local hp = unit.health / math.max(unit.max_health, 1)
  tell_team(string.format("friend %s %.1f %.1f %.1f %.2f", unit.guid, unit.x, unit.y, unit.z, hp))
  memory.friend = { guid = unit.guid, x = unit.x, y = unit.y, z = unit.z, hp = hp, carry = true, at = obs.time }
end

-- Everyone on the team heard from lately, ourselves included, in an order
-- all of them agree on.
local function roster(obs, carrying)
  local all = { { guid = obs.guid, class = obs.class, x = obs.x, y = obs.y, z = obs.z, carry = carrying, me = true,
                  hp = obs.health / math.max(obs.max_health, 1) } }
  for name, mate in pairs(memory.team) do
    if obs.time - mate.at > 12 or obs.time < mate.at then memory.team[name] = nil else all[#all + 1] = mate end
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
    local thief = memory.thief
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
local function run_to(obs, side, out, into, place, near)
  local from, to = BASE[not side], BASE[side]
  local way = side and 1 or -1            -- The Alliance base lies at the high end of x.
  -- Just back from the dead: the ramp is right there.
  if apart(obs.x, obs.y, from.graveyard.x, from.graveyard.y) < 45 then out = "ramp" end
  local first, second = from[out], to[into]
  if (first.x - obs.x) * way > 8 then go(obs, first, 6) return false end
  if (second.x - obs.x) * way > 8 then go(obs, second, 6) return false end
  return go(obs, place or to.flag, near or 3)
end

-- Crossing one at a time only feeds the other side. Those bound for the enemy
-- base meet on our side of the middle and go on once enough of them are
-- there, everyone who can come has, or the wait has been long enough. True
-- while waiting.
local function rally(obs, team, mine, storm)
  local place, way = BASE[mine].rally, mine and -1 or 1
  local past = (obs.x - place.x) * way
  if past < -60 then memory.rallied, memory.waiting = nil, nil return false end      -- not there yet
  if past > 25 or memory.rallied then memory.rallied = memory.rallied or obs.time return false end
  local here, coming = 1, 0
  for _, mate in ipairs(team) do
    if not mate.me and not mate.carry and (storm or mate.hp > 0 and not mate.guard) then
      local gap = apart(mate.x, mate.y, obs.x, obs.y)
      if gap < 40 and mate.hp > 0 then here = here + 1
      elseif (mate.x - place.x) * way < 0 then coming = coming + 1 end
    end
  end
  memory.waiting = memory.waiting or obs.time
  if here >= (storm and STORM or PARTY) or coming == 0 or obs.time - memory.waiting > (storm and STORM_PATIENCE or PATIENCE) then
    memory.rallied, memory.waiting = obs.time, nil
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
  if memory.runes_after and obs.time < memory.runes_after and memory.runes_after - obs.time < 120 then return false end
  for _, object in ipairs(obs.objects) do
    if (object.entry == SPEED and object.distance < 18) or (object.entry == RESTORE and hurt and object.distance < 45) then
      memory.detour = memory.detour or obs.time
      if go(obs, object, 0.5) or obs.time - memory.detour > 8 then break end
      return true
    end
  end
  if memory.detour then memory.runes_after, memory.detour = obs.time + 45, nil end
  return false
end

-- Whether we are the one to take their flag off its stand: whoever is nearest
-- to it, those who can live with it before the healers and cloth. Everyone
-- else fights: seven people reaching for one flag is seven not fighting.
local function taker(obs, team, flag)
  local function worth_it(class, x, y) return apart(x, y, flag.x, flag.y) + (FRAIL[class] and 25 or 0) end
  local ours = worth_it(obs.class, obs.x, obs.y)
  for _, mate in ipairs(team) do
    if not mate.me and mate.hp > 0 and not mate.carry then
      local theirs = worth_it(mate.class, mate.x, mate.y)
      if theirs < ours - 1 or (math.abs(theirs - ours) <= 1 and mate.guid < obs.guid) then return false end
    end
  end
  return true
end

-- A flag near enough to deal with: pick up theirs, send ours home.
local function flag_work(obs, mine, carrying, theirs, team)
  for _, object in ipairs(obs.objects) do
    local whose = DROPPED[object.entry]
    if whose ~= nil then
      sighted(obs, whose == mine and "ours" or "theirs", object)
    elseif STAND[object.entry] == not mine and theirs == HOME and
           (object.distance < 5 or taker(obs, team, object)) then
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

-- ------------------------------------------------------------------ duties

local function carry(obs, field, mine, ours, foes)
  local base = BASE[mine]
  local home = apart(obs.x, obs.y, base.flag.x, base.flag.y)
  local hp = obs.health / math.max(obs.max_health, 1)
  if home > 25 and hurry(obs, { carrying = true }, base.flag) then return end
  if ours == HOME then
    memory.held = nil
    -- On the spot and nothing happened: the server scores on stepping in, so
    -- step out and in again.
    if home < 3 then
      memory.stood = memory.stood or obs.time
      if obs.time - memory.stood > 1.5 then memory.out = obs.time memory.stood = nil end
    end
    if memory.out and obs.time - memory.out < 2 then go(obs, base.hold, 2) return end
    if home > 60 and rune(obs, hp < 0.5) then return end
    run_to(obs, mine, memory.way or "tunnel", route(obs, field, 1))
    return
  end
  memory.stood, memory.out = nil, nil
  if home > 60 and rune(obs, hp < 0.5) then return end
  if home > 25 then run_to(obs, mine, memory.way or "tunnel", route(obs, field, 1), base.hold, 3) return end
  -- Waiting for our flag to come back: hold the room, and stay in it.
  local enemy = foes(28)
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  go(obs, base.hold, 3)
end

local function escort(obs, field, mine, carrier, foes, units)
  local unit = units[carrier.guid]
  local gap = apart(obs.x, obs.y, carrier.x, carrier.y)
  if unit and gap < 40 and HEALER[obs.class] and mend(obs, unit) then return end
  if gap > (HEALER[obs.class] and 15 or 28) then go(obs, carrier, 5) return end
  -- Whoever is on the carrier, then whoever is near it.
  local enemy = foes(30, function(foe)
    return foe.target == carrier.guid or foe.targeting_me or apart(foe.x, foe.y, carrier.x, carrier.y) < 22
  end)
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  go(obs, combat.spot(obs, carrier, 7), 3)
end

local function hunt(obs, field, mine, thief_unit, foes, team)
  if thief_unit then
    -- Nearer than this we are fighting it, and a druid would drop the form to cast.
    if thief_unit.distance > 25 and hurry(obs, { chasing = true }, thief_unit) then return end
    fight(obs, thief_unit)
    return
  end
  local seen = memory.ours and obs.time - memory.ours.at < 4 and memory.ours or
               memory.thief and obs.time - memory.thief.at < 6 and memory.thief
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
  if run_to(obs, not mine, route(obs, field, 0), route(obs, field, 1), nil, 8) then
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
  local enemy = foes(30, function(foe) return there < 45 or fair(foe) end)
  if enemy then fight(obs, enemy) return end
  if not obs.in_combat and combat.upkeep(obs) then return end
  if there > 60 and not obs.in_combat and rune(obs, obs.health < obs.max_health * 0.5) then return end
  if rally(obs, team, mine) then return end
  if run_to(obs, not mine, route(obs, field, 0), route(obs, field, 1), nil, 6) then
    go(obs, combat.spot(obs, inside(not mine, 0.8), 7), 3)
  end
end

function decide(obs)
  memory.now, memory.guid = obs.time, obs.guid
  if memory.benched then
    local playing = false
    for _, field in ipairs(obs.battlefields) do playing = playing or field.status == "in_progress" end
    if memory.benched == "now" or not playing then return leave(obs) end
  end
  if memory.resting then return end
  -- A hunter with no pet tames one before the next match.
  local hold = obs.map ~= 489 and combat.pet_errand(obs)
  local field = queue(obs, hold)
  if not field or obs.map ~= field.map then return end

  local winner = wb.match_ended()
  if winner then
    if not memory.told_end then
      wb.log("match over: " .. winner .. " won")
      memory.told_end = obs.time
    elseif obs.time - memory.told_end > 20 then
      wb.bg_leave(field.type)
      memory.told_end = obs.time
    end
    memory.thief, memory.ours, memory.theirs = nil, nil, nil
    return
  end
  memory.told_end = false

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
  if ours ~= GROUND then memory.ours = nil end
  if ours ~= CARRIED then memory.thief = nil end
  if theirs ~= CARRIED or carrying then memory.friend = nil end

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

  local team, carrier = roster(obs, carrying), nil
  if flag_work(obs, mine, carrying, theirs, team) then return end

  local function foes(range, wanted)
    return combat.pick(obs, function(unit)
      return unit.is_player and alliance(unit.race) ~= mine and (not wanted or wanted(unit))
    end, range)
  end

  if carrying then memory.duty = "carry" return carry(obs, field, mine, ours, foes) end
  -- The way we came in is the way out, if we end up with the flag.
  memory.way = route(obs, field, 1)

  for _, mate in ipairs(team) do
    if mate.carry and theirs == CARRIED then carrier = mate end
  end
  if not carrier and theirs == CARRIED then
    if seen_friend then befriend(obs, seen_friend) end
    local friend = memory.friend
    if friend and obs.time >= friend.at and obs.time - friend.at < 6 then carrier = friend end
  end
  -- The thief within reach is everybody's target.
  if thief_unit and thief_unit.distance < 45 then memory.duty = "hunt" return hunt(obs, field, mine, thief_unit, foes) end

  local duty = duty_of(obs, team, carrier, ours, theirs, mine)
  memory.duty = duty
  if duty == "escort" then escort(obs, field, mine, carrier, foes, units)
  elseif duty == "hunt" then hunt(obs, field, mine, thief_unit, foes, team)
  elseif duty == "guard" then guard(obs, field, mine, foes)
  else attack(obs, field, mine, foes, team) end
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "bench" then memory.benched, memory.left_at = "after", nil
  elseif text == "bench now" then memory.benched, memory.left_at = "now", nil wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting, memory.benched = false, false
  elseif text == "duty" then
    wb.log(string.format("duty %s, %d known", tostring(memory.duty), (function() local n = 0 for _ in pairs(memory.team) do n = n + 1 end return n end)()))
  end
end
