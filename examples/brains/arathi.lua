-- Arathi Basin, played by every character on both sides from this one file.
--
-- The raid leader is the captain. Everyone tells it once a second where they
-- are and how many enemies they see at the base they are near; it reads who
-- holds what from the world states, decides how many each base needs, and
-- tells everyone where to go. A character with no word from a captain picks
-- a base by itself.
--
--   three bases are the goal: hold what we have, then take the easiest others
--   an assault on a base of ours is answered with one more than attack it
--   a taker (Opening, eight seconds) is hit by everyone who can reach them
--   on the road we ride past fights that are not at a base
--
--   wb ctl <name> brain use lua:/path/to/arathi.lua
--   wb ctl <name> brain input rest | go | 1..5 (hold that base)
--   wb ctl <name> brain input bench (leave the battle and the queue, until go)

memory = memory or {}
memory.queued_at = memory.queued_at or -100
memory.deaths = memory.deaths or 0
memory.team = memory.team or {}     -- captain: peer name -> its last report
memory.seen = memory.seen or {}     -- captain: base -> enemies last seen there

local combat = include("combat")
local busy = combat.busy
local mounted = wb.mounted or function() return false end

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }
local ARATHI = 3
local OPENING = 21651               -- What taking a banner looks like from outside.
local HOME = {
  [true]  = { x = 1285.8, y = 1281.5 },   -- Alliance
  [false] = { x = 686.0,  y = 683.2 },    -- Horde
}
-- `state`: the world state that is 1 while the Alliance holds the base; the
-- next three are Horde holds, Alliance is taking, Horde is taking.
local NODES = {
  { name = "stables",     x = 1166.8, y = 1200.1, z = -56.7,  state = 1767 },
  { name = "blacksmith",  x = 977.0,  y = 1046.6, z = -44.8,  state = 1782 },
  { name = "farm",        x = 806.2,  y = 874.3,  z = -56.0,  state = 1772 },
  { name = "lumber mill", x = 856.1,  y = 1148.9, z = 11.2,   state = 1792 },
  { name = "gold mine",   x = 1146.9, y = 848.2,  z = -110.9, state = 1787 },
}
-- How many go where when the gates open; the first is the side's own base.
local START = {
  [true]  = { { 1, 2 }, { 2, 5 }, { 4, 5 }, { 5, 3 } },
  [false] = { { 3, 2 }, { 2, 5 }, { 4, 5 }, { 5, 3 } },
}
-- A base's banner changes kind with its owner.
local BANNER_OF = { [180058] = true, [180059] = true, [180060] = false, [180061] = false }
local NEUTRAL = { [180087] = true, [180088] = true, [180089] = true, [180090] = true, [180091] = true }

local function alliance(race) return ALLIANCE_RACES[race] == true end

local function apart(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

local function go(obs, place, near)
  if apart(obs, place) <= near then return true end
  local goal = memory.goal
  if not obs.moving or not goal or goal.x ~= place.x or goal.y ~= place.y then
    wb.move_to(place.x, place.y, place.z)
    memory.goal = { x = place.x, y = place.y }
  end
  return false
end

-- Who has a base, from our side: "ours", "taking" (ours in a minute),
-- "losing" (theirs in a minute), "theirs" or "free".
local function holder(node, mine)
  local own, foe = mine and 0 or 1, mine and 1 or 0
  if wb.world_state(node.state + own) == 1 then return "ours" end
  if wb.world_state(node.state + foe) == 1 then return "theirs" end
  if wb.world_state(node.state + 2 + own) == 1 then return "taking" end
  if wb.world_state(node.state + 2 + foe) == 1 then return "losing" end
  return "free"
end

-- ------------------------------------------------------------------- death

local function find_guide(obs, mine)
  local want = mine and "Alliance Spirit Guide" or "Horde Spirit Guide"
  for _, unit in ipairs(obs.units) do
    if unit.name == want and unit.distance < 40 then return unit end
  end
end

-- A request sent the moment we turn ghost is often lost, so ask a second
-- after that, and again every two seconds until the Waiting to Resurrect aura
-- shows. The aura alone is not enough: when the base changes hands its ghosts
-- are moved to another graveyard and dropped from the queue with the aura
-- still on. So ask again when the guide is a new one, and after any wait
-- longer than the guide's thirty-second round.
local function waiting(obs)
  for _, aura in ipairs(obs.auras) do
    if aura.spell == 2584 then return true end
  end
  return false
end

local function dead(obs, mine)
  if obs.dead and not obs.ghost then
    if obs.tick % 12 == 0 then wb.release() end
    return true
  end
  if not obs.ghost then
    memory.at_guide, memory.unguided, memory.ghost_since = nil, nil, nil
    return false
  end
  memory.ghost_since = memory.ghost_since or obs.time
  local guide = find_guide(obs, mine)
  if guide then
    if obs.time - memory.ghost_since < 1 then return true end
    local since = obs.time - (memory.asked or 0)
    if memory.at_guide ~= guide.guid or since > 33 or since < 0 or (since > 2 and not waiting(obs)) then
      if not memory.at_guide then memory.deaths = memory.deaths + 1 end
      memory.at_guide, memory.asked = guide.guid, obs.time
      wb.spirit_queue(guide.guid)
    end
    memory.unguided = nil
    return true
  end
  -- Just moved to another graveyard: its guide takes a moment to show.
  memory.unguided = memory.unguided or obs.time
  if obs.time - memory.unguided < 5 then return true end
  if obs.corpse and obs.corpse.same_map and obs.tick % 12 == 0 then
    -- A ghost with no guide in sight (it logged in dead, say) takes its body back.
    if obs.corpse.distance > 30 then
      if not obs.moving then wb.move_to(obs.corpse.x, obs.corpse.y, obs.corpse.z) end
    elseif obs.corpse.wait <= 0 then
      wb.reclaim()
    end
  end
  return true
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
    wb.bg_join(ARATHI)
    memory.queued_at = obs.time
  end
  return nil
end

-- ------------------------------------------------------------- the captain

-- Seconds to get from a to b: roads wind, and long runs are ridden.
local function travel(a, b)
  local d = apart(a, b) * 1.3
  return d > 90 and d / 10 or d / 7
end

-- What this character sees at the base it is near: base number and how many
-- living enemies stand within 50 yards of its banner. nil away from bases.
local function sighting(obs, mine)
  for i, node in ipairs(NODES) do
    if apart(obs, node) < 55 then
      local n = 0
      for _, unit in ipairs(obs.units) do
        if unit.is_player and not unit.dead and unit.health > 1 and alliance(unit.race) ~= mine and
           apart(unit, node) < 50 then n = n + 1 end
      end
      return i, n
    end
  end
end

local function hear(peer, x, y, class, up, at, count)
  memory.team[peer] = { x = x, y = y, class = class, up = up, heard = memory.now or 0,
                        node = memory.team[peer] and memory.team[peer].node }
  if NODES[at] then
    -- Everyone at a base reports; the most anybody sees within two seconds counts.
    local s = memory.seen[at]
    if not s or count >= s.n or memory.now - s.at > 2 then memory.seen[at] = { n = count, at = memory.now } end
  end
end

-- How many enemies to expect at a base. An old sighting fades to a guess.
local function expected(i, state)
  local s = memory.seen[i]
  local age = s and memory.now - s.at or 999
  if age >= 0 and age < 12 then return s.n end
  if state == "theirs" or state == "losing" then return s and age < 40 and math.max(s.n, 1) or 2 end
  return 0
end

-- Hands out the bases. Wants are filled in order of urgency, each from the
-- nearest character still free, with a pull towards the job it already has.
local function plan(obs, mine)
  local free, count = {}, 0
  for peer, m in pairs(memory.team) do
    local age = memory.now - m.heard
    if age > 6 or age < 0 then memory.team[peer] = nil
    elseif m.up then free[peer] = m count = count + 1 end
  end
  local states, enemies, held = {}, {}, 0
  for i, node in ipairs(NODES) do
    states[i] = holder(node, mine)
    enemies[i] = expected(i, states[i])
    if states[i] == "ours" or states[i] == "taking" then held = held + 1 end
  end

  memory.need = enemies
  local got, healers = {}, {}
  for i in ipairs(NODES) do got[i], healers[i] = 0, 0 end
  -- Raises the number at base i to `wanted`, as far as there are people.
  local function fill(i, wanted)
    while got[i] < wanted do
      local best, cost
      for peer, m in pairs(free) do
        local c = travel(m, NODES[i])
        if m.node and m.node ~= i then
          c = c + 10
          -- Leaving a fight at a base loses it.
          if enemies[m.node] > 0 and apart(m, NODES[m.node]) < 50 then c = c + 15 end
        end
        -- A healer to every group, but not alone and not in pairs.
        if HEALER[m.class] then c = c + ((got[i] == 0 or healers[i] > 0) and 8 or -8) end
        if not cost or c < cost or (c == cost and peer < best) then best, cost = peer, c end
      end
      if not best then return end
      if HEALER[free[best].class] then healers[i] = healers[i] + 1 end
      if free[best].node ~= i then memory.moves = (memory.moves or 0) + 1 end
      free[best].node = i
      free[best] = nil
      got[i], count = got[i] + 1, count - 1
    end
  end

  -- One pair of eyes on everything we hold.
  for i, s in ipairs(states) do if s == "ours" or s == "taking" then fill(i, 1) end end
  -- The opening: every base nobody has touched yet gets its party.
  for _, want in ipairs(START[mine]) do
    if states[want[1]] == "free" then fill(want[1], want[2]) end
  end
  -- A base being taken from us has a minute left: the most urgent job there is.
  for i, s in ipairs(states) do if s == "losing" then fill(i, math.min(enemies[i] + 2, 7)) end end
  -- One more than attack it, at every base we hold.
  for i, s in ipairs(states) do
    if (s == "ours" or s == "taking") and enemies[i] > 0 then fill(i, math.min(enemies[i] + 1, 7)) end
  end
  -- Short of three: the easiest other bases, one at a time, in strength.
  local tried = {}
  local function easiest()
    local best, cost
    for i, s in ipairs(states) do
      if (s == "theirs" or s == "free") and not tried[i] then
        local c, n = enemies[i] * 12, 0
        for _, m in pairs(free) do c, n = c + travel(m, NODES[i]) / math.max(count, 1), n + 1 end
        if memory.target == i then c = c - 10 end
        if n > 0 and (not cost or c < cost) then best, cost = i, c end
      end
    end
    if best then tried[best] = true end
    return best
  end
  for n = held + 1, 3 do
    local i = easiest()
    if not i then break end
    if n == held + 1 then memory.target = i end
    fill(i, math.min(math.max(enemies[i], 1) + 3, 8))
  end
  -- Holding three: two at each. Only when all of them have been quiet for a
  -- while does whoever is left over go for a weak fourth, in strength.
  local quiet = held >= 3
  for i, s in ipairs(states) do
    if s == "losing" or ((s == "ours" or s == "taking") and enemies[i] > 0) then quiet = false end
  end
  memory.quiet = quiet and (memory.quiet or memory.now) or nil
  if held >= 3 then
    for i, s in ipairs(states) do if s == "ours" or s == "taking" then fill(i, 2) end end
    if quiet and memory.now - memory.quiet > 15 then
      local i = easiest()
      if i and count >= enemies[i] + 2 then fill(i, enemies[i] + 3) end
    end
  end
  -- Nobody is left without a job: the rest thicken the attack, or the bases.
  while count > 0 do
    local i = held < 3 and memory.target or nil
    if not i or got[i] >= 9 then
      for k, s in ipairs(states) do
        if ((s ~= "theirs" and s ~= "free") or held < 3) and (not i or got[i] >= 9 or got[k] - enemies[k] < got[i] - enemies[i]) then i = k end
      end
    end
    fill(i, got[i] + 1)
  end
end

local function lead(obs, mine)
  plan(obs, mine)
  for peer, m in pairs(memory.team) do
    if m.node and (m.told ~= m.node or memory.now - (m.told_at or 0) > 3) then
      local need = memory.need and memory.need[m.node] or 0
      if peer == wb.name then memory.order = { node = m.node, need = need, at = memory.now }
      else wb.tell(peer, "go " .. m.node .. " " .. need) end
      m.told, m.told_at = m.node, memory.now
    end
  end
end

-- Once a second: tell the captain how things are, or be the captain.
local function report(obs, mine)
  memory.now = obs.time
  local number = tonumber(string.sub(obs.guid, -2), 16) or 0
  if (obs.tick + number) % 4 ~= 0 then return end
  local up = not obs.dead and not obs.ghost
  local at, count = sighting(obs, mine)
  if not up then at = nil end
  if obs.is_leader then
    hear(wb.name, obs.x, obs.y, obs.class, up, at or 0, count or 0)
    lead(obs, mine)
    return
  end
  for _, member in ipairs(obs.party) do
    if member.is_leader then
      wb.tell(string.lower(member.name), string.format("at %d %d %d %d %d %d", obs.x, obs.y, obs.class,
                                                       up and 1 or 0, at or 0, count or 0))
      return
    end
  end
end

function on_message(peer, text)
  local node, need = string.match(text, "^go (%d+) (%d+)$")
  if node then
    if NODES[tonumber(node)] then
      memory.order = { node = tonumber(node), need = tonumber(need), at = memory.now or 0 }
    end
    return
  end
  local x, y, class, up, at, count = string.match(text, "^at (%-?%d+) (%-?%d+) (%d+) (%d) (%d) (%d+)$")
  if x and memory.now then
    hear(peer, tonumber(x), tonumber(y), tonumber(class), up == "1", tonumber(at), tonumber(count))
  end
end

-- Where to be. Without a captain: the nearest base that is not safely ours,
-- spread by guid so that a leaderless side does not run in one pack.
local function my_node(obs, mine)
  if memory.fixed then return memory.fixed end
  local order = memory.order
  if order and obs.time - order.at < 12 and obs.time >= order.at then return order.node end
  local number = tonumber(string.sub(obs.guid, -2), 16) or 0
  if not memory.own_choice or obs.tick % 40 == 0 then
    memory.own_choice = number % #NODES + 1
    for k = 0, #NODES - 1 do
      local i = (number + k) % #NODES + 1
      if holder(NODES[i], mine) ~= "ours" then memory.own_choice = i break end
    end
  end
  return memory.own_choice
end

-- ------------------------------------------------------------- at a base

local function banner(obs, node)
  for _, object in ipairs(obs.objects) do
    if (BANNER_OF[object.entry] ~= nil or NEUTRAL[object.entry]) and apart(object, node) < 25 then return object end
  end
end

-- An enemy with a hand on a banner, near enough to be stopped.
local function taker(obs, mine)
  local best
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.casting_spell == OPENING and not unit.dead and alliance(unit.race) ~= mine and
       unit.distance < 50 and (not best or unit.distance < best.distance) then best = unit end
  end
  return best
end

-- Whether it is for us to take this banner now: nobody of ours is at it
-- already, no enemy is on us, and we are the nearest whom no enemy is on.
local function should_take(obs, flag, mine)
  local friends, foes, held_up = 1, 0, {}
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.target and not unit.dead and alliance(unit.race) ~= mine then held_up[unit.target] = true end
  end
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 then
      local d = apart(unit, flag)
      if alliance(unit.race) == mine then
        if unit.casting_spell == OPENING and d < 10 then return false end
        if d < 35 then friends = friends + 1 end
        if d + 2 < flag.distance and not unit.casting_spell and not held_up[unit.guid] then return false end
      else
        if unit.targeting_me and unit.distance < 30 then return false end
        if d < 35 then foes = foes + 1 end
      end
    end
  end
  return foes == 0 or friends > foes
end

-- Arriving one by one is how a side loses to fewer enemies. Short of a base
-- with enemies at it, wait for company: until as many of us are here as there
-- are of them (four at most), or twelve seconds have gone by.
local function gather(obs, node, away, mine)
  local need = memory.order and math.min(memory.order.need or 0, 4) or 0
  if away > 85 or away < 60 or need < 2 or obs.in_combat then return false end
  local g = memory.gather
  if not g or g.node ~= node.name or obs.time - g.at > 45 or obs.time < g.at then
    g = { node = node.name, at = obs.time }
    memory.gather = g
  end
  if obs.time - g.at > 12 then return false end
  local friends = 1
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 and alliance(unit.race) == mine and
       (unit.distance < 35 or apart(unit, node) < 45) then friends = friends + 1 end
  end
  if friends >= need then return false end
  if obs.moving then wb.stop() memory.goal = nil end
  return true
end

-- Nothing to fight and nothing to take: walk a beat around the banner, over
-- the healing buff when hurt.
local function patrol(obs, node)
  if obs.health < obs.max_health * 0.6 then
    for _, object in ipairs(obs.objects) do
      if object.name == "Food Buff" and object.ready and object.distance < 45 and object.distance > 1 then
        if not obs.moving or not memory.goal or memory.goal.x ~= object.x then go(obs, object, 1) end
        return
      end
    end
  end
  local beat = memory.beat
  if not beat or beat.node ~= node.name or (not obs.moving and obs.time >= beat.till) or obs.time < beat.at then
    local n = (beat and beat.n or tonumber(string.sub(obs.guid, -2), 16) or 0) + 1
    local r = 5 + n * 7 % 9
    beat = { node = node.name, n = n, at = obs.time, till = obs.time + 1 + n % 2,
             x = node.x + r * math.cos(n * 2.39996), y = node.y + r * math.sin(n * 2.39996), z = node.z }
    memory.beat = beat
    wb.move_to(beat.x, beat.y, beat.z)
    memory.goal = { x = beat.x, y = beat.y }
  end
end

-- Benched, to free a place for somebody else: out of the battle and the queue.
local function sit_out(obs)
  if obs.time - (memory.left_at or -100) < 5 then return end
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" or field.status == "invited" or field.status == "queued" then
      wb.bg_leave(field.type)
      memory.left_at = obs.time
      return
    end
  end
end

function decide(obs)
  if memory.benched then return sit_out(obs) end
  if memory.resting then return end
  -- A hunter with no pet gets one before the next match.
  local hold = obs.map ~= 529 and combat.pet_errand(obs)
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
    memory.gather, memory.moves = nil, nil
    memory.order, memory.target, memory.team, memory.seen, memory.beat = nil, nil, {}, {}, nil
    return
  end
  memory.told_end = false
  local mine = alliance(obs.race)
  report(obs, mine)
  if dead(obs, mine) then return end
  if obs.casting_spell == OPENING then return end   -- Taking a banner: stand still.

  local function foe(unit) return unit.is_player and alliance(unit.race) ~= mine end
  local stop = taker(obs, mine)
  if stop then
    memory.focus = stop.guid
    return combat.fight(obs, stop)
  end

  if not obs.in_combat and combat.upkeep(obs) then return end
  if obs.casting_spell then return end

  -- The gates are shut until the battle starts.
  if apart(obs, HOME[mine]) < 70 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then return end
    end
  end

  local node = NODES[my_node(obs, mine)]
  local away = apart(obs, node)
  if away > 50 then
    -- On the road: only somebody who is on us, or in our face, is worth it.
    local riding = mounted()
    local enemy = combat.pick(obs, function(unit)
      return foe(unit) and not riding and (unit.targeting_me or unit.distance < 12)
    end, 25)
    if enemy then return combat.fight(obs, enemy) end
    if not gather(obs, node, away, mine) then go(obs, node, 4) end
    return
  end

  local flag = banner(obs, node)
  if flag and BANNER_OF[flag.entry] ~= mine and should_take(obs, flag, mine) then
    if flag.distance > 4 then
      if not obs.moving or memory.goal then wb.approach(flag.guid, 2) memory.goal = nil end
    elseif mounted() then wb.dismount()
    elseif obs.moving then wb.stop()
    elseif not busy(obs) then wb.use_object(flag.guid) end
    return
  end

  local enemy = combat.pick(obs, function(unit) return foe(unit) and apart(unit, node) < 45 end, 45)
  if enemy then return combat.fight(obs, enemy) end
  if obs.in_combat and combat.support(obs) then return end
  if away > 18 then go(obs, combat.spot(obs, node, 8), 4) return end
  patrol(obs, node)
end

function on_input(text)
  if text == "rest" then memory.resting = true wb.stop() wb.stop_attack()
  elseif text == "bench" then memory.benched, memory.left_at = true, nil wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting, memory.benched, memory.fixed = false, false, nil
  elseif tonumber(text) and NODES[tonumber(text)] then memory.fixed = tonumber(text)
  elseif text == "plan" and next(memory.team) then
    wb.log("orders changed so far: " .. (memory.moves or 0))
    for i, node in ipairs(NODES) do
      local who, s = "", memory.seen[i]
      for peer, m in pairs(memory.team) do if m.node == i and m.up then who = who .. " " .. peer end end
      wb.log(node.name .. ": enemies " .. (s and s.n .. " (" .. math.floor(memory.now - s.at) .. "s ago)" or "?") .. who)
    end
  end
end
