-- The Alliance world character: levels from 1 by playing. The tick order and
-- questing are shared with the Horde (life.lua, quest.lua); this file holds
-- what is particular to the Alliance.
--
-- Until those two files are here, a small stand-in below hunts whatever is
-- in reach and does the quests of the givers in view.
--
--   wb ctl <name> brain input rest | go

local class = include("class")
local combat = include("combat")
local travel = include("travel")
local errands = include("errands")

memory = memory or {}
memory.w = memory.w or { givers = {}, skip = {}, opened = {}, spots = {}, count = {} }
local w = memory.w

local function waiting(obs)
  local e = obs.errands[1]
  return e ~= nil and e.stage == "sent" and e.age < 6
end

local function mine(obs, id)
  for _, q in ipairs(obs.quests) do if q.id == id then return q end end
end

local function flag(value, mask) return math.floor((value or 0) / mask) % 2 == 1 end

-- Something we may kill: an enemy, or a wild thing that is nobody's.
local function prey(obs, u)
  if u.dead or u.is_player or u.health <= 1 or u.max_health < 20 or u.npc_flags ~= 0 then return false end
  if flag(u.unit_flags, 2) or flag(u.unit_flags, 0x100) or flag(u.dynamic_flags, 4) then return false end
  if u.level > obs.level + 1 or (w.skip[u.guid] and obs.tick < w.skip[u.guid]) then return false end
  return not class.avoided(obs, u.guid)
end

local function kinds(obs)
  local set, items = {}, false
  for _, q in ipairs(obs.quests) do
    if not q.complete then
      for _, o in ipairs(q.objectives) do
        if not o.done and o.kind == "creature" then set[o.id] = true
        elseif not o.done and o.kind == "item" then items = true end
      end
    end
  end
  return set, items
end

local function choose(obs, set)
  local best, score
  for _, u in ipairs(obs.units) do
    if prey(obs, u) then
      local s = u.distance - (set[u.entry] and 40 or 0) + math.max(u.level - obs.level, 0) * 8
      if u.guid == w.on then s = s - 15 end
      if not best or s < score then best, score = u, s end
    end
  end
  return best
end

-- Whoever is on us comes first, the most hurt of them.
local function attacker(obs)
  local best, least
  for _, u in ipairs(obs.units) do
    if not u.dead and (u.targeting_me or u.guid == obs.attack_target and obs.in_combat) and not u.in_party
       and (u.hostile or not u.is_player) and u.distance < 45 then
      local part = u.health + (u.targeting_me and 0 or 100000)
      if not best or part < least then best, least = u, part end
    end
  end
  return best
end

local function fight(obs, u)
  if w.on ~= u.guid then w.on, w.on_since, w.on_hp = u.guid, obs.tick, u.health end
  if u.health < w.on_hp then w.on_since, w.on_hp = obs.tick, u.health end
  -- Half a minute without hurting it: it cannot be hurt, or not reached.
  if obs.tick - w.on_since > 120 then
    w.skip[u.guid] = obs.tick + 2400
    w.on = nil
    wb.stop_attack()
  end
  combat.fight(obs, u)
  return true
end

local function recover(obs)
  if waiting(obs) then return end
  if not obs.ghost then
    w.count.deaths = (w.count.deaths or 0) + 1
    memory.errands = memory.errands or {}
    memory.errands.deaths = (memory.errands.deaths or 0) + 1
    wb.log("died at level " .. obs.level)
    wb.release()
    return
  end
  local c = obs.corpse
  if not c or not c.same_map then return end
  if c.distance > 30 then travel.to(obs, { x = c.x, y = c.y, z = c.z }, 28)
  elseif c.wait <= 0 then wb.reclaim() end
end

local function loot(obs)
  if obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") then return true end
  if obs.free_slots == 0 then return false end
  for _, u in ipairs(obs.units) do
    if u.lootable and u.distance < 30 and not (w.skip[u.guid] and obs.tick < w.skip[u.guid]) then
      if u.distance > 4.5 then
        w.looting = w.looting and w.looting.guid == u.guid and w.looting or { guid = u.guid, since = obs.tick }
        if obs.tick - w.looting.since > 60 then w.skip[u.guid] = obs.tick + 2400 end
        if not obs.moving then wb.approach(u.guid, 3) end
      elseif obs.moving then
        wb.stop()              -- walking on closes the corpse before anything is out of it
      else
        w.skip[u.guid] = obs.tick + 60
        wb.loot(u.guid)
      end
      return true
    end
  end
  return false
end

local function best_reward(obs, choices)
  local best, score = 0, -1
  for i, entry in ipairs(choices or {}) do
    local s = errands.score(entry, obs)
    if s > score then best, score = i - 1, s end
  end
  return best
end

local function talk(obs)
  for _, u in ipairs(obs.units) do
    if (u.quest == "reward" or u.quest == "offer") and not (w.skip[u.guid] and obs.tick < w.skip[u.guid]) then
      if u.distance > 4.5 then
        if travel.to(obs, u, 3.5) == "stuck" then w.skip[u.guid] = obs.tick + 2400 end
        return true
      end
      if waiting(obs) then return true end
      local d = wb.dialog()
      if w.greeted ~= u.guid or not d or d.npc ~= u.guid then
        w.hellos = w.greeting == u.guid and (w.hellos or 0) + 1 or 1
        w.greeting, w.greeted = u.guid, u.guid
        if w.hellos > 12 then w.skip[u.guid], w.hellos = obs.tick + 1200, 0 end
        wb.quest_hello(u.guid)
        return true
      end
      w.greeted = nil
      local place = { map = obs.map, x = obs.x, y = obs.y, z = obs.z }
      if d.reward then
        wb.log("handing in quest " .. d.reward)
        w.count.quests = (w.count.quests or 0) + 1
        wb.quest_turn_in(u.guid, d.reward, best_reward(obs, d.choices))
        return true
      end
      local id = d.offered
      if id and mine(obs, id) then id = nil end
      for _, q in ipairs(d.quests) do
        local have = mine(obs, q.id)
        if have and have.complete then
          wb.quest_turn_in(u.guid, q.id, 0)
          return true
        elseif q.on_offer and not have then id = id or q.id end
      end
      if id then
        wb.log("taking quest " .. id)
        w.givers[id] = place
        wb.quest_accept(u.guid, id)
        return true
      end
      w.skip[u.guid] = obs.tick + 240
    end
  end
  return false
end

local function gather(obs)
  for _, o in ipairs(obs.objects) do
    if o.marked and o.ready and obs.free_slots > 0 and not (w.opened[o.guid] and obs.tick < w.opened[o.guid]) then
      if o.distance > 4 then
        if travel.to(obs, o, 3) == "stuck" then w.opened[o.guid] = obs.tick + 1200 end
      elseif not combat.busy(obs) then
        w.opened[o.guid] = obs.tick + 40
        wb.use_object(o.guid)
      end
      return true
    end
  end
  return false
end

-- Remembers where there was something to hunt, on a coarse grid.
local function note(obs, set)
  if obs.tick % 20 ~= 0 then return end
  for _, u in ipairs(obs.units) do
    if prey(obs, u) then
      local key = u.entry .. ":" .. math.floor(u.x / 40) .. ":" .. math.floor(u.y / 40)
      if not w.spots[key] then w.spots[key] = { map = obs.map, x = u.x, y = u.y, z = u.z, entry = u.entry, level = u.level, at = 0 } end
    end
  end
  for _, s in pairs(w.spots) do
    if travel.distance(obs, s) < 25 then s.at = obs.tick end
  end
end

local function wander(obs, set)
  local goal = w.goal
  if not goal then
    local score
    for _, s in pairs(w.spots) do
      if s.map == obs.map and s.level <= obs.level + 1 and s.level >= obs.level - 4 then
        local v = travel.distance(obs, s) - (set[s.entry] and 300 or 0) - math.min(obs.tick - s.at, 2400) / 8
        if not goal or v < score then goal, score = s, v end
      end
    end
    if not goal or travel.distance(obs, goal) < 20 then
      -- Nowhere known: strike out, turning a little each time.
      w.turn = (w.turn or tonumber(string.sub(obs.guid, -4), 16)) + 1
      local a = w.turn * 2.39996
      goal = { map = obs.map, x = obs.x + 90 * math.cos(a), y = obs.y + 90 * math.sin(a), z = obs.z, entry = 0, at = 0, loose = true }
    end
    w.goal, w.goal_at = goal, obs.tick
  end
  local how = travel.to(obs, goal, 15)
  if how ~= "going" or obs.tick - w.goal_at > (goal.loose and 100 or 800) then
    goal.at, w.goal = obs.tick, nil
  end
end

-- What each tick was spent on, for `brain input report`. A tick is idle when
-- the body stood still for over two seconds with nothing under way.
local function measure(obs)
  local n = w.count
  n.ticks = (n.ticks or 0) + 1
  local e = memory.errands
  local busy = obs.moving or obs.in_combat or obs.casting_spell or obs.dead or obs.ghost or (e and (e.resting or e.job))
  w.still = not busy and (w.still or 0) + 1 or 0
  if w.still > 8 then n.idle = (n.idle or 0) + 1 end
  if obs.dead or obs.ghost then n.dead = (n.dead or 0) + 1 end
  if e and e.resting then n.rest = (n.rest or 0) + 1 end
  if e and e.job then n.errand = (n.errand or 0) + 1 end
  if obs.in_combat then n.combat = (n.combat or 0) + 1 end
  if obs.free_slots == 0 then n.full = (n.full or 0) + 1 end
end

function decide(obs)
  if memory.resting then return end
  measure(obs)
  w.last = { level = obs.level, money = obs.money }
  if obs.dead or obs.ghost then return recover(obs) end
  if w.level ~= obs.level then
    wb.log(string.format("level %d after %d quests, %d deaths, %d copper", obs.level, w.count.quests or 0, w.count.deaths or 0, obs.money))
    w.level = obs.level
  end
  if obs.pending_invite then wb.accept_invite() end
  errands.see(obs)
  local set = kinds(obs)
  note(obs, set)
  local foe = attacker(obs)
  if foe then return fight(obs, foe) end
  if not obs.in_combat then
    if loot(obs) or errands.rest(obs) or combat.upkeep(obs) then return end
    if errands.step(obs, {}) or talk(obs) or gather(obs) then return end
  end
  for _, q in ipairs(obs.quests) do
    local g = w.givers[q.id]
    if q.complete and g and not (g.skip and obs.tick < g.skip) then
      local how = travel.to(obs, g, 6)
      if how == "going" then return end
      g.skip = obs.tick + 400
    end
  end
  local u = choose(obs, set)
  if u then return fight(obs, u) end
  wander(obs, set)
end

function on_input(text)
  if text == "rest" then
    memory.resting = true
    wb.stop() wb.stop_attack()
  elseif text == "go" then memory.resting = nil
  elseif text == "report" then
    local n, out = w.count, {}
    for _, k in ipairs({ "ticks", "combat", "rest", "errand", "idle", "dead", "full", "deaths", "quests" }) do
      out[#out + 1] = k .. "=" .. (n[k] or 0)
    end
    wb.log(string.format("report level=%d money=%d %s", w.last.level, w.last.money, table.concat(out, " ")))
  else error("unknown input: " .. text) end
end
