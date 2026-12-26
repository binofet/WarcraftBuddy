-- Eye of the Storm, the match itself: a module, as arathi_play.lua is.
-- eots.lua is the policy that does nothing else.
--
-- Four towers and a flag. A tower is taken by standing near it: every two
-- seconds the server counts the living, unstealthed players of each side
-- within 50 yards of it, and the bar moves to the side with more. The flag
-- lies in the middle; whoever clicks it carries it, and walking it into the
-- centre of a tower we hold scores more the more towers we hold.
--
-- The raid leader is the captain, as in Arathi: everyone tells it once a
-- second where they are and how many enemies they see at the place they are
-- near; it reads who holds what from the world states and tells everyone
-- where to go. A character with no word from a captain picks a tower itself.
--
--   our two towers first, then a third; four when the others are quiet
--   a tower of ours under attack is answered with one more than attack it
--   a flag party stands in the middle, takes the flag and walks it home
--   the carrier does not ride (riding drops the flag) and fights nobody
--
--   local eots = include("eots_play")
--   eots.queue(obs, hold)   -- join, enter, rejoin a long wait
--   eots.play(obs)          -- true in a match, having used the tick
--   eots.heard(peer, text)  -- from on_message: orders, reports, the carrier
--   eots.input(text)        -- 1..4 holds a tower, 5 the flag, go lets go, plan logs
--
-- Its state is memory.eots. It shares memory.goal and memory.focus with
-- combat.lua, as every policy here does.

local M = {}
local E                             -- memory.eots, set at each way in

local function bind()
  memory.eots = memory.eots or { queued_at = -100, deaths = 0 }
  E = memory.eots
  E.team = E.team or {}             -- captain: peer name -> its last report
  E.seen = E.seen or {}             -- captain: place -> enemies last seen there
end

local combat = include("combat")
local quiver = include("quiver")
local busy = combat.busy
local mounted = wb.mounted or function() return false end

local ALLIANCE_RACES = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local HEALER = { [2] = true, [5] = true, [7] = true, [11] = true }
local EYE = 7
local MAP = 566
local FLAG_AURA = 34976             -- Netherstorm Flag, on whoever carries it.
local FLAG_OBJECT = { [184141] = true, [184142] = true }   -- on its stand, dropped
local HOME = {
  [true]  = { x = 2523.7, y = 1596.6 },   -- Alliance
  [false] = { x = 1807.3, y = 1539.4 },   -- Horde
}
-- The towers, at the spot a carrier scores on (a three-yard area trigger).
-- `free`, `alliance`, `horde`: the world state that is 1 while it is so.
-- The fifth place is the flag's stand, in the middle.
local FLAG = 5
local NODES = {
  { name = "fel reaver",    x = 2044.3, y = 1729.7, z = 1190.0, free = 2725, alliance = 2726, horde = 2727 },
  { name = "blood elf",     x = 2048.8, y = 1393.7, z = 1194.5, free = 2722, alliance = 2723, horde = 2724 },
  { name = "draenei ruins", x = 2286.6, y = 1402.4, z = 1197.1, free = 2731, alliance = 2732, horde = 2733 },
  { name = "mage tower",    x = 2284.5, y = 1731.2, z = 1190.0, free = 2728, alliance = 2730, horde = 2729 },
  { name = "flag",          x = 2174.8, y = 1569.1, z = 1160.4 },
}
local TOWERS = 4
-- How many go where when the gates open: the two towers on our side, and the flag.
local START = {
  [true]  = { { 4, 4 }, { 3, 4 }, { FLAG, 4 } },
  [false] = { { 1, 4 }, { 2, 4 }, { FLAG, 4 } },
}
-- Each side starts on a floating rock. The walking map ends at its edge:
-- under it is a ledge that leads nowhere, and under that the ground. Two
-- jumps a player would make: off the rock onto the ledge, off the ledge's end
-- onto the ground. Above `rock` we are on the rock, above `ledge` on the ledge.
local DROP = {
  [true]  = { rock = 1249, ledge = 1232,
              { from = { x = 2492.0, y = 1600.0, z = 1253.5 }, to = { x = 2484.0, y = 1600.0, z = 1244.0 } },
              { from = { x = 2473.3, y = 1607.5, z = 1239.1 }, to = { x = 2462.0, y = 1610.0, z = 1210.3 } } },
  [false] = { rock = 1249, ledge = 1232,
              { from = { x = 1838.7, y = 1536.0, z = 1252.1 }, to = { x = 1847.0, y = 1536.0, z = 1242.3 } },
              { from = { x = 1856.8, y = 1532.5, z = 1238.8 }, to = { x = 1868.0, y = 1532.0, z = 1210.9 } } },
}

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

-- Who has a tower, from our side: "ours", "theirs" or "free".
local function holder(node, mine)
  if not node.free then return "free" end
  if wb.world_state(mine and node.alliance or node.horde) == 1 then return "ours" end
  if wb.world_state(mine and node.horde or node.alliance) == 1 then return "theirs" end
  return "free"
end

local function carrying(obs)
  for _, aura in ipairs(obs.auras) do
    if aura.spell == FLAG_AURA then return true end
  end
  return false
end

-- ------------------------------------------------------------------- death

local function find_guide(obs, mine)
  local want = mine and "Alliance Spirit Guide" or "Horde Spirit Guide"
  for _, unit in ipairs(obs.units) do
    if unit.name == want and unit.distance < 40 then return unit end
  end
end

-- As in Arathi: a request sent the moment we turn ghost is often lost, so
-- ask a second after, again every two seconds until Waiting to Resurrect
-- shows, at a new guide, and after any wait longer than the guide's round.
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
    E.at_guide, E.unguided, E.ghost_since = nil, nil, nil
    return false
  end
  E.ghost_since = E.ghost_since or obs.time
  local guide = find_guide(obs, mine)
  if guide then
    if obs.time - E.ghost_since < 1 then return true end
    local since = obs.time - (E.asked or 0)
    if E.at_guide ~= guide.guid or since > 33 or since < 0 or (since > 2 and not waiting(obs)) then
      if not E.at_guide then E.deaths = E.deaths + 1 end
      E.at_guide, E.asked = guide.guid, obs.time
      wb.spirit_queue(guide.guid)
    end
    E.unguided = nil
    return true
  end
  E.unguided = E.unguided or obs.time
  if obs.time - E.unguided < 5 then return true end
  if obs.corpse and obs.corpse.same_map and obs.tick % 12 == 0 then
    if obs.corpse.distance > 30 then
      if not obs.moving then wb.move_to(obs.corpse.x, obs.corpse.y, obs.corpse.z) end
    elseif obs.corpse.wait <= 0 then
      wb.reclaim()
    end
  end
  return true
end

local LONG_WAIT = 45

function M.queue(obs, hold)
  bind()
  for _, field in ipairs(obs.battlefields) do
    if field.status == "in_progress" then return field end
    if field.status == "invited" then
      if not hold and obs.tick % 8 == 0 then wb.bg_enter(field.type) end
      return nil
    end
    if field.status == "queued" then
      -- The realm looks at the queue only when somebody joins it, leaves it or
      -- drops out of a battle, never by the clock, and with even teams each look
      -- lets in one more a side. A battle that forms at eight a side is filled
      -- to fifteen only by those who wait leaving the queue and joining again.
      if field.time > LONG_WAIT and obs.time - E.queued_at > LONG_WAIT then
        wb.bg_leave(field.type)
        E.queued_at = obs.time - 13
      end
      return nil
    end
  end
  if not hold and obs.time - E.queued_at > 15 then
    wb.bg_join(EYE)
    E.queued_at = obs.time
  end
  return nil
end

-- ------------------------------------------------------------- the captain

-- Seconds to get from a to b: roads wind, and long runs are ridden.
local function travel(a, b)
  local d = apart(a, b) * 1.3
  return d > 90 and d / 10 or d / 7
end

-- What this character sees at the place it is near: its number and how many
-- living enemies stand within 50 yards of it. nil away from all of them.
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
  E.team[peer] = { x = x, y = y, class = class, up = up, heard = E.now or 0,
                   node = E.team[peer] and E.team[peer].node }
  if NODES[at] then
    local s = E.seen[at]
    if not s or count >= s.n or E.now - s.at > 2 then E.seen[at] = { n = count, at = E.now } end
  end
end

-- How many enemies to expect at a place. An old sighting fades to a guess.
local function expected(i, state)
  local s = E.seen[i]
  local age = s and E.now - s.at or 999
  if age >= 0 and age < 12 then return s.n end
  if state == "theirs" then return s and age < 40 and math.max(s.n, 1) or 2 end
  return 0
end

-- Hands out the places. Wants are filled in order of urgency, each from the
-- nearest character still free, with a pull towards the job it already has.
local function plan(obs, mine)
  local free, count = {}, 0
  for peer, m in pairs(E.team) do
    local age = E.now - m.heard
    if age > 6 or age < 0 then E.team[peer] = nil
    elseif m.up then free[peer] = m count = count + 1 end
  end
  local states, enemies, held = {}, {}, 0
  for i, node in ipairs(NODES) do
    states[i] = i <= TOWERS and holder(node, mine) or "flag"
    enemies[i] = expected(i, states[i])
    if states[i] == "ours" then held = held + 1 end
  end

  E.need = enemies
  local got, healers = {}, {}
  for i in ipairs(NODES) do got[i], healers[i] = 0, 0 end
  local function fill(i, wanted)
    while got[i] < wanted do
      local best, cost
      for peer, m in pairs(free) do
        local c = travel(m, NODES[i])
        if m.node and m.node ~= i then
          c = c + 10
          -- Leaving a fight at a tower loses it.
          if enemies[m.node] > 0 and apart(m, NODES[m.node]) < 50 then c = c + 15 end
        end
        -- A healer to every group, but not alone and not in pairs.
        if HEALER[m.class] then c = c + ((got[i] == 0 or healers[i] > 0) and 8 or -8) end
        if not cost or c < cost or (c == cost and peer < best) then best, cost = peer, c end
      end
      if not best then return end
      if HEALER[free[best].class] then healers[i] = healers[i] + 1 end
      if free[best].node ~= i then E.moves = (E.moves or 0) + 1 end
      free[best].node = i
      free[best] = nil
      got[i], count = got[i] + 1, count - 1
    end
  end

  -- One pair of eyes on every tower we hold.
  for i = 1, TOWERS do if states[i] == "ours" then fill(i, 1) end end
  -- The opening: our two towers and the flag, while nobody holds them.
  for _, want in ipairs(START[mine]) do
    if want[1] == FLAG then
      if held < 2 then fill(FLAG, want[2]) end
    elseif states[want[1]] == "free" then fill(want[1], want[2]) end
  end
  -- One more than attack it, at every tower we hold.
  for i = 1, TOWERS do
    if states[i] == "ours" and enemies[i] > 0 then fill(i, math.min(enemies[i] + 1, 7)) end
  end
  -- The flag is worth nothing with no tower, and most with many: a party of
  -- three for it once we hold two.
  if held >= 2 then fill(FLAG, 3) end
  -- Short of three towers: the easiest other ones, one at a time, in strength.
  local tried = {}
  local function easiest()
    local best, cost
    for i = 1, TOWERS do
      if states[i] ~= "ours" and not tried[i] then
        local c, n = enemies[i] * 12, 0
        for _, m in pairs(free) do c, n = c + travel(m, NODES[i]) / math.max(count, 1), n + 1 end
        if E.target == i then c = c - 10 end
        if n > 0 and (not cost or c < cost) then best, cost = i, c end
      end
    end
    if best then tried[best] = true end
    return best
  end
  for n = held + 1, 3 do
    local i = easiest()
    if not i then break end
    if n == held + 1 then E.target = i end
    fill(i, math.min(math.max(enemies[i], 1) + 3, 8))
  end
  if held >= 3 then
    for i = 1, TOWERS do if states[i] == "ours" then fill(i, 2) end end
    fill(FLAG, 5)
  end
  -- Nobody is left without a job: the rest thicken the attack, or the towers.
  while count > 0 do
    local i = held < 3 and E.target or nil
    if not i or got[i] >= 9 then
      for k = 1, TOWERS do
        if (states[k] == "ours" or held < 3) and (not i or got[i] >= 9 or got[k] - enemies[k] < got[i] - enemies[i]) then i = k end
      end
    end
    fill(i, got[i] + 1)
  end
end

local function lead(obs, mine)
  plan(obs, mine)
  for peer, m in pairs(E.team) do
    if m.node and (m.told ~= m.node or E.now - (m.told_at or 0) > 3) then
      local need = E.need and E.need[m.node] or 0
      if peer == wb.name then E.order = { node = m.node, need = need, at = E.now }
      else wb.tell(peer, "go " .. m.node .. " " .. need) end
      m.told, m.told_at = m.node, E.now
    end
  end
end

-- Once a second: tell the captain how things are, or be the captain. A
-- carrier tells everyone where it is, so that the flag party walks with it.
local function report(obs, mine, carry)
  E.now = obs.time
  local number = tonumber(string.sub(obs.guid, -2), 16) or 0
  if (obs.tick + number) % 4 ~= 0 then return end
  if carry then wb.tell_party(string.format("flag %d %d", obs.x, obs.y)) end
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

function M.heard(peer, text)
  bind()
  local node, need = string.match(text, "^go (%d+) (%d+)$")
  if node then
    if NODES[tonumber(node)] then
      E.order = { node = tonumber(node), need = tonumber(need), at = E.now or 0 }
    end
    return
  end
  local fx, fy = string.match(text, "^flag (%-?%d+) (%-?%d+)$")
  if fx then
    E.carrier = { peer = peer, x = tonumber(fx), y = tonumber(fy), at = E.now or 0 }
    return
  end
  local x, y, class, up, at, count = string.match(text, "^at (%-?%d+) (%-?%d+) (%d+) (%d) (%d) (%d+)$")
  if x and E.now then
    hear(peer, tonumber(x), tonumber(y), tonumber(class), up == "1", tonumber(at), tonumber(count))
  end
end

local DETOUR = 30   -- seconds spent at another tower before trying again

-- Where to be. Without a captain: a tower that is not ours, spread by guid
-- so that a leaderless side does not run in one pack.
local function told_node(obs, mine)
  local order = E.order
  if order and obs.time - order.at < 12 and obs.time >= order.at then return order.node end
  local number = tonumber(string.sub(obs.guid, -2), 16) or 0
  if not E.own_choice or obs.tick % 40 == 0 then
    E.own_choice = number % TOWERS + 1
    for k = 0, TOWERS - 1 do
      local i = (number + k) % TOWERS + 1
      if holder(NODES[i], mine) ~= "ours" then E.own_choice = i break end
    end
  end
  return E.own_choice
end

-- The same, but for a while elsewhere when the place had too many enemies for
-- those of us who came (see gather).
local function my_node(obs, mine)
  if E.fixed then return E.fixed end
  local place, d = told_node(obs, mine), E.detour
  if d and d.from == place and obs.time < d.till and obs.time >= d.till - DETOUR then return d.node end
  E.detour = nil
  return place
end

-- ----------------------------------------------------------- the way down

local HIDING = { [1784] = true, [5215] = true }   -- Stealth, Prowl

-- True while we are still on the starting rock or its ledge, having used the
-- tick to get one step further down.
local function descend(obs, mine)
  local drop = DROP[mine]
  if apart(obs, HOME[mine]) > 90 or obs.z <= drop.ledge then
    E.hop = nil
    return false
  end
  local hop = obs.z > drop.rock and drop[1] or drop[2]
  -- In the air, or just landed: nothing to press.
  if E.hop and obs.time - E.hop < 4 and obs.time >= E.hop then return true end
  if apart(obs, hop.from) > 1.5 then
    go(obs, hop.from, 1.5)
    return true
  end
  if mounted() then wb.dismount() return true end
  if obs.moving then wb.stop() return true end
  -- A jump may be no faster than we run, and hiding slows us below what this
  -- one needs: rogues stood here for whole matches (25 Dec).
  for _, aura in ipairs(obs.auras) do
    if HIDING[aura.spell] then wb.cancel_aura(aura.spell) return true end
  end
  wb.jump(hop.to.x, hop.to.y, hop.to.z)
  E.hop, memory.goal = obs.time, nil
  return true
end

-- ------------------------------------------------------------- at a place

-- The tower to go to in place of one we are too few for: near, and rather one
-- that is not theirs.
local function another(obs, place, from, mine)
  local best, cost
  for i = 1, TOWERS do
    if i ~= place and i ~= from then
      local c = apart(obs, NODES[i]) + (holder(NODES[i], mine) == "theirs" and 150 or 0)
      if not cost or c < cost then best, cost = i, c end
    end
  end
  return best
end

-- Two in three of our deaths were outnumbered ones (eight matches, 25 Dec).
-- Short of a place with enemies at it, wait until as many of us are here as
-- there are of them; when they have not come in twenty seconds, go to another
-- tower and leave this one for later. Never in alone because time ran out.
local function gather(obs, place, away, mine)
  if away > 85 or away < 52 then return false end
  local node, order = NODES[place], E.order
  local friends, foes = 1, 0
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 then
      if alliance(unit.race) == mine then
        if unit.distance < 35 or apart(unit, node) < 45 then friends = friends + 1 end
      else
        -- Somebody is on us: that fight comes first, wherever it is.
        if unit.targeting_me and unit.distance < 40 then return false end
        if apart(unit, node) < 50 then foes = foes + 1 end
      end
    end
  end
  if order and order.node == place and obs.time - order.at < 12 then foes = math.max(foes, order.need or 0) end
  if friends >= math.min(foes, 7) then return false end
  local g = E.gather
  if not g or g.node ~= node.name or obs.time - g.at > 45 or obs.time < g.at then
    g = { node = node.name, at = obs.time }
    E.gather = g
  end
  if obs.time - g.at > 20 then
    -- Told by hand to be here: then here it is.
    if E.fixed then return false end
    local from = E.detour and E.detour.from or place
    E.detour = { from = from, node = another(obs, place, from, mine), till = obs.time + DETOUR }
    E.gather = nil
    E.detours = (E.detours or 0) + 1
    wb.log(string.format("%d of us for %d at %s: to %s instead", friends, foes, node.name, NODES[E.detour.node].name))
  end
  if obs.moving then wb.stop() memory.goal = nil end
  return true
end

-- Nothing to fight: walk a beat close round the place. Being there is what
-- takes a tower and what keeps it.
local function patrol(obs, node)
  local beat = E.beat
  if not beat or beat.node ~= node.name or (not obs.moving and obs.time >= beat.till) or obs.time < beat.at then
    local n = (beat and beat.n or tonumber(string.sub(obs.guid, -2), 16) or 0) + 1
    local r = 5 + n * 7 % 9
    beat = { node = node.name, n = n, at = obs.time, till = obs.time + 1 + n % 2,
             x = node.x + r * math.cos(n * 2.39996), y = node.y + r * math.sin(n * 2.39996), z = node.z }
    E.beat = beat
    wb.move_to(beat.x, beat.y, beat.z)
    memory.goal = { x = beat.x, y = beat.y }
  end
end

-- The flag, if it lies where we can see it.
local function flag_object(obs)
  for _, object in ipairs(obs.objects) do
    if FLAG_OBJECT[object.entry] then return object end
  end
end

-- Whether it is for us to pick the flag up: no enemy is on us, and nobody of
-- ours whom no enemy is on stands nearer to it.
local function should_take(obs, flag, mine)
  local held_up = {}
  for _, unit in ipairs(obs.units) do
    if unit.is_player and unit.target and not unit.dead and alliance(unit.race) ~= mine then held_up[unit.target] = true end
  end
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 then
      if alliance(unit.race) == mine then
        if apart(unit, flag) + 2 < flag.distance and not held_up[unit.guid] then return false end
      elseif unit.targeting_me and unit.distance < 30 then return false end
    end
  end
  return true
end

-- An enemy with the flag on its back, in sight. Looked for a few times a
-- second, and only near the middle or by the flag party: it costs a question
-- to the world model for each enemy.
local function their_carrier(obs, mine)
  if obs.tick % 4 ~= 0 then return E.thief and obs.time - E.thief.at < 2 and E.thief.guid or nil end
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.distance < 60 and alliance(unit.race) ~= mine then
      for _, aura in ipairs(wb.auras and wb.auras(unit.guid) or {}) do
        if aura.spell == FLAG_AURA then
          E.thief = { guid = unit.guid, at = obs.time }
          return unit.guid
        end
      end
    end
  end
  E.thief = nil
end

-- With the flag: to the nearest tower of ours, and into its centre. With no
-- tower of ours, to where the captain sends most of us.
local function carry(obs, mine)
  local best, cost
  for i = 1, TOWERS do
    if holder(NODES[i], mine) == "ours" then
      local c = apart(obs, NODES[i]) + (E.need and E.need[i] or 0) * 40
      if not cost or c < cost then best, cost = i, c end
    end
  end
  local node = NODES[best or (E.target and E.target <= TOWERS and E.target) or (mine and 4 or 1)]
  local away = apart(obs, node)
  if not best then
    -- Nothing to score at yet: wait among our own, short of the centre.
    E.inside = nil
    if away > 12 then go(obs, combat.spot(obs, node, 8), 3) end
    return
  end
  -- Stepping out, to walk in again: the client reports walking in only once,
  -- and that was before the tower was ours, or was lost on the way.
  local out = E.out
  if out and obs.time < out.till and obs.time >= out.at and apart(obs, node) < 5 then
    if not obs.moving then wb.move_to(out.x, out.y, node.z) end
    return
  end
  E.out = nil
  if away > 1.5 then
    E.inside = nil
    go(obs, node, 1.5)
    return
  end
  -- In the centre and still carrying after three seconds.
  E.inside = E.inside or obs.time
  if obs.time - E.inside > 3 then
    local a = (tonumber(string.sub(obs.guid, -2), 16) or 0) * 2.39996
    E.out = { x = node.x + 7 * math.cos(a), y = node.y + 7 * math.sin(a), at = obs.time, till = obs.time + 4 }
    wb.move_to(E.out.x, E.out.y, node.z)
    memory.goal, E.inside = nil, nil
  end
end

-- One tick of a match. True when we are in one (playing it, or leaving it
-- once it is over) and the tick was used; false anywhere else.
function M.play(obs)
  bind()
  local field
  for _, f in ipairs(obs.battlefields) do
    if f.status == "in_progress" and f.map == obs.map and obs.map == MAP then field = f end
  end
  if not field then quiver.away(E) return false end

  local winner = wb.match_ended()
  if winner then
    if not E.told_end then
      wb.log("match over: " .. winner .. " won")
      quiver.over(obs, E)
      E.told_end = obs.time
    elseif obs.time - E.told_end > 20 then
      wb.bg_leave(field.type)
      E.told_end = obs.time
    end
    E.gather, E.moves, E.carrier, E.thief, E.hop, E.inside, E.out, E.detour, E.detours = nil, nil, nil, nil, nil, nil, nil, nil, nil
    E.order, E.target, E.team, E.seen, E.beat = nil, nil, {}, {}, nil
    return true
  end
  E.told_end = false
  quiver.tick(obs, E)
  local mine = alliance(obs.race)
  local carry_it = carrying(obs)
  report(obs, mine, carry_it)
  if dead(obs, mine) then return true end

  local function foe(unit) return unit.is_player and alliance(unit.race) ~= mine end

  if carry_it then
    -- Riding drops the flag. The class library rides when a long way is left.
    obs.move_remaining = 0
    if obs.casting_spell then return true end
    carry(obs, mine)
    return true
  end

  if not obs.in_combat and combat.upkeep(obs) then return true end
  if obs.casting_spell then return true end

  -- The gates are shut until the battle starts; then the way is down.
  if apart(obs, HOME[mine]) < 90 then
    for _, object in ipairs(obs.objects) do
      if object.type == 0 and object.ready and object.distance < 45 then return true end
    end
    if descend(obs, mine) then return true end
  end

  local place = my_node(obs, mine)
  local node = NODES[place]
  local away = apart(obs, node)

  -- The flag party, and anyone the flag lies close to.
  local flag = flag_object(obs)
  if flag and (place == FLAG or flag.distance < 15) and flag.distance < 60 and should_take(obs, flag, mine) then
    if flag.distance > 4 then
      if not obs.moving or memory.goal then wb.approach(flag.guid, 2) memory.goal = nil end
    elseif mounted() then wb.dismount()
    elseif obs.moving then wb.stop()
    elseif not busy(obs) and obs.tick % 2 == 0 then wb.use_object(flag.guid) end
    return true
  end
  if place == FLAG then
    local thief = their_carrier(obs, mine)
    if thief then
      for _, unit in ipairs(obs.units) do
        if unit.guid == thief then
          memory.focus = thief
          combat.fight(obs, unit)
          return true
        end
      end
    end
    -- Our carrier is on its way home: the party walks with it.
    local c = E.carrier
    if c and obs.time - c.at < 4 and obs.time >= c.at then
      local enemy = combat.pick(obs, function(unit) return foe(unit) and apart(unit, c) < 35 end, 40)
      if enemy then combat.fight(obs, enemy) return true end
      if apart(obs, c) > 8 then go(obs, { x = c.x, y = c.y, z = obs.z }, 5) end
      return true
    end
  end

  if away > 50 then
    -- On the road: only somebody who is on us, or in our face, is worth it.
    local riding = mounted()
    local enemy = combat.pick(obs, function(unit)
      return foe(unit) and not riding and (unit.targeting_me or unit.distance < 12)
    end, 25)
    if enemy then combat.fight(obs, enemy) return true end
    if not gather(obs, place, away, mine) then go(obs, node, 4) end
    return true
  end

  local enemy = combat.pick(obs, function(unit) return foe(unit) and apart(unit, node) < 45 end, 45)
  if enemy then combat.fight(obs, enemy) return true end
  if obs.in_combat and combat.support(obs) then return true end
  if away > 18 then go(obs, combat.spot(obs, node, 8), 4) return true end
  patrol(obs, node)
  return true
end

-- `wb ctl <name> brain input 1..4` holds that tower, 5 the flag; "go" lets
-- go; "plan" logs the captain's picture. True when the text was one of these.
function M.input(text)
  bind()
  if text == "go" then E.fixed = nil return false end
  if tonumber(text) and NODES[tonumber(text)] then E.fixed = tonumber(text) return true end
  if text == "plan" then
    if next(E.team) then
      wb.log("orders changed so far: " .. (E.moves or 0))
      for i, node in ipairs(NODES) do
        local who, s = "", E.seen[i]
        for peer, m in pairs(E.team) do if m.node == i and m.up then who = who .. " " .. peer end end
        wb.log(node.name .. ": enemies " .. (s and s.n .. " (" .. math.floor(E.now - s.at) .. "s ago)" or "?") .. who)
      end
    end
    return true
  end
  return false
end

return M
