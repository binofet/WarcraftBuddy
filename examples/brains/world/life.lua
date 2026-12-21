-- One tick of an adventurer's life, shared by both factions: what comes
-- first when several things could be done. horde.lua and alliance.lua are
-- this plus their own data.
--
--   life.decide(obs, side)
--
-- side.hubs: list of { map=, x=, y=, z=, from=, to=, name=, race= }, places with quests
--            for levels from..to (race: only for characters of that race).
--
-- side.mates: guid -> name of our other characters, to group up with when they meet.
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

local function optional(name)
  local ok, module = pcall(include, name)
  return ok and type(module) == "table" and module or nil
end
local errands = optional("errands")
local travel = optional("travel")

local function store()
  memory.life = memory.life or {}
  memory.stats = memory.stats or { ticks = 0, idle = 0, rest = 0, fight = 0, walk = 0, deaths = 0, kills = 0, stuck = 0 }
  return memory.life
end

-- ---------------------------------------------------------------- walking

-- Heights to try when the ground is not where we guessed: a place taken from
-- a map or a grid has none of its own.
local HEIGHTS = { 0 }
for i = 1, 14 do HEIGHTS[2 * i], HEIGHTS[2 * i + 1] = 11 * i, -11 * i end

local function walk(obs, place, within)
  if travel then return travel.to(obs, place, within) end
  local s = store()
  if place.map and place.map ~= obs.map then return "stuck" end
  local gap = math.sqrt((place.x - obs.x) ^ 2 + (place.y - obs.y) ^ 2)
  if gap <= within then
    s.walk = nil
    return "there"
  end
  local w = s.walk
  if not w or math.abs(w.x - place.x) + math.abs(w.y - place.y) > 1 then
    w = { x = place.x, y = place.y, try = 0, best = gap, at = obs.tick }
    s.walk = w
  end
  if gap < w.best - 3 then w.best, w.at = gap, obs.tick end
  if obs.tick - w.at > 240 then                 -- A minute without getting nearer.
    s.walk = nil
    memory.stats.stuck = memory.stats.stuck + 1
    return "stuck"
  end
  if obs.moving then w.started = true return "going" end
  if w.asked and obs.tick - w.asked < 3 then return "going" end   -- The route may still be being planned.
  if w.started then
    -- It ran and stopped short: an interruption, or as near as the ground allows.
    w.started, w.legs = false, (w.legs or 0) + 1
    if w.legs > 6 then
      s.walk = nil
      return "stuck"
    end
  end
  for _ = 1, 3 do
    w.try = w.try + 1
    local up = HEIGHTS[w.try]
    if not up then
      s.walk = nil
      return "stuck"
    end
    local ok, why = wb.move_to(place.x, place.y, (place.z or obs.z) + up)
    if ok or (why and string.find(why, "planning", 1, true)) then
      if ok then w.try = w.try - 1 end          -- This height works: use it again.
      w.asked = obs.tick
      return "going"
    end
  end
  return "going"
end
M.walk = walk

-- ---------------------------------------------------------------- death

local SPIRIT_HEALER = 6491

-- errands mends urgently once two deaths have worn the gear; the spirit
-- healer takes as much as two and a half.
local function worn(times)
  memory.errands = memory.errands or {}
  memory.errands.deaths = (memory.errands.deaths or 0) + times
end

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
      s.died_at = obs.tick
      s.falls = s.falls or {}
      table.insert(s.falls, obs.tick)
      if #s.falls > 3 then table.remove(s.falls, 1) end
      memory.stats.deaths = memory.stats.deaths + 1
      worn(1)
      wb.log("died at level " .. obs.level)
    end
    wb.release()
    return
  end
  s.ghost_at = s.ghost_at or obs.tick
  local corpse = obs.corpse
  -- Seven minutes a ghost: take the spirit healer. Up to level ten that leaves
  -- no sickness, so a long walk back is not worth it either.
  local long = obs.tick - s.ghost_at > 1600 or (obs.level <= 10 and (s.again or corpse and corpse.distance > 150))
  if long or not corpse or not corpse.same_map then
    for _, unit in ipairs(obs.units) do
      if unit.spirit_healer and (s.healer_tries or 0) < 8 then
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
    local spot = wb.spawns and (wb.spawns(SPIRIT_HEALER, 1) or {})[1]
    if spot and (s.healer_tries or 0) < 8 and not s.no_healer then
      if walk(obs, { map = obs.map, x = spot.x, y = spot.y, z = spot.z }, 4) == "going" then return end
      s.no_healer = true
    end
  end
  if not corpse or not corpse.same_map then return end
  if corpse.distance > 30 then
    if walk(obs, { map = obs.map, x = corpse.x, y = corpse.y, z = corpse.z }, 28) == "stuck" then s.ghost_at = obs.tick - 1601 end
    return
  end
  -- Take the body back away from whatever killed us, as far as the reach allows.
  if corpse.wait <= 0 then
    if obs.moving then wb.stop() end
    wb.reclaim()
  end
end

-- Three deaths in ten minutes: this is no place for us. The hearthstone, once an hour.
local HEARTHSTONE = 6948
local function escape(obs)
  local s = store()
  if s.leaving then
    if obs.tick - s.leaving < 56 and not obs.in_combat then return true end    -- Ten seconds' cast, and the trip.
    s.leaving = nil
    return false
  end
  if not s.falls or #s.falls < 3 or obs.tick - s.falls[1] > 2400 or obs.in_combat then return false end
  if s.hearth_at and obs.tick - s.hearth_at < 14400 then return false end
  if obs.moving then
    wb.stop()
    return true
  end
  for _, item in ipairs(obs.items) do
    if item.entry == HEARTHSTONE then
      wb.log("taking the hearthstone home")
      s.leaving, s.hearth_at, s.falls, s.walk = obs.tick, obs.tick, nil, nil
      memory.quest.goal = nil
      wb.use_item(item.guid)
      return true
    end
  end
  return false
end

-- ---------------------------------------------------------------- fighting

local function tag(obs, unit)          -- Forget a fight in which nothing happens.
  local s = store()
  if s.foe ~= unit.guid then
    s.foe, s.since, s.health = unit.guid, obs.tick, unit.health
  elseif unit.health < s.health then
    s.since, s.health = obs.tick, unit.health
  elseif obs.tick - s.since > (unit.distance < 8 and 60 or 120) then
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
       (unit.targeting_me or unit.guid == obs.attack_target) and obs.in_combat then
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

local function engage(obs, unit)
  if not tag(obs, unit) then return false end
  -- A caster out of mana, or too young for any spell its class file knows,
  -- presses nothing: after three seconds of that, close in and swing.
  local s = store()
  local last = obs.presses[1]
  if unit.distance > 40 or not s.fought or obs.tick - s.fought > 8 or (last and last.id ~= s.press) then
    s.quiet, s.press = obs.tick, last and last.id
  end
  s.fought = obs.tick
  if obs.casting_spell or unit.distance > 36 then s.quiet = obs.tick end
  if obs.tick - s.quiet > 12 then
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
  if obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") and obs.loot.age < 5 then return true end
  s.looted = s.looted or {}
  -- The corpse keeps its sparkle for a moment after it has been emptied (or
  -- another's claim refused): once answered, leave it be.
  local last = obs.loot
  if last and last.guid and (last.stage == "failed" or last.stage == "done" and (last.left == 0 or (s.looted[last.guid] or 0) >= 2)) then
    s.looted[last.guid] = 9
  end
  for _, unit in ipairs(obs.units) do
    if unit.lootable and unit.distance < 30 and (s.looted[unit.guid] or 0) < 3 then
      if unit.distance > 4 then
        if not obs.moving then
          s.looted[unit.guid] = (s.looted[unit.guid] or 0) + 0.5
          wb.approach(unit.guid, 3)
        end
      elseif obs.moving then
        wb.stop()
      else
        s.looted[unit.guid] = (s.looted[unit.guid] or 0) + 1
        wb.loot(unit.guid)
      end
      return true
    end
  end
  return false
end

-- ---------------------------------------------------------------- rest

local HEALTH_REGEN, MANA_REGEN = 84, 85          -- What food and drink do, as auras.

local function rest(obs)
  if errands and errands.rest then return errands.rest(obs) end
  local s = store()
  local hp = obs.health / math.max(obs.max_health, 1)
  local mana = obs.power_type == 0 and obs.power / math.max(obs.max_power, 1) or 1
  if hp >= 0.95 and mana >= 0.8 then s.resting = false end
  if hp < 0.7 or mana < 0.35 then s.resting = true end
  if not s.resting then return false end
  if obs.moving then wb.stop() return true end
  for _, item in ipairs(obs.items) do
    local facts = item.use_spell and wb.spell(item.use_spell)
    if facts and (item.required_level or 0) <= obs.level then
      for i = 1, 3 do
        local want = facts.auras[i] == HEALTH_REGEN and hp < 0.8 or facts.auras[i] == MANA_REGEN and mana < 0.7
        if want and (not s.ate or obs.tick - (s.ate[item.entry] or -999) > 100) then
          s.ate = s.ate or {}
          s.ate[item.entry] = obs.tick
          wb.use_item(item.guid)
          return true
        end
      end
    end
  end
  return true
end

-- ---------------------------------------------------------------- a trainer, until errands does it

local function train(obs)
  if errands then return false end
  local s = store()
  s.no_trainer = s.no_trainer or {}
  if (s.trained_at or 0) >= obs.level then return false end
  for _, unit in ipairs(obs.units) do
    if unit.trainer and not s.no_trainer[unit.entry] then
      if unit.distance > 4 then
        if not obs.moving then wb.approach(unit.guid, 3) end
        s.near = s.near or obs.tick
        if obs.tick - s.near > 200 then s.no_trainer[unit.entry], s.near = true, nil end
        return true
      end
      s.near = nil
      local list = wb.trainer_spells()
      if list and list.npc == unit.guid and s.asked == unit.guid then
        local ours, short = 0, false
        local money = obs.money
        for _, spell in ipairs(list.spells) do
          ours = ours + 1
          if spell.state == "available" then
            if spell.cost <= money then
              wb.log("learning " .. (spell.name or spell.spell))
              wb.learn(spell.spell)
              money = money - spell.cost
            else
              short = true
            end
          end
        end
        s.asked = nil
        if ours == 0 then s.no_trainer[unit.entry] = true else s.trained_at = obs.level end
        return true
      end
      if s.asked ~= unit.guid then
        s.asked, s.asked_at = unit.guid, obs.tick
        wb.trainer(unit.guid)
      elseif obs.tick - s.asked_at > 20 then      -- Another class's trainer does not answer.
        s.no_trainer[unit.entry], s.asked = true, nil
      end
      return true
    end
  end
  return false
end

-- ---------------------------------------------------------------- one tick

local function next_hub(obs, side, new)
  local best, least
  for _, hub in ipairs(side.hubs or {}) do
    if hub.map == obs.map and obs.level >= hub.from and obs.level <= hub.to then
      local d = math.sqrt((hub.x - obs.x) ^ 2 + (hub.y - obs.y) ^ 2)
      local tired = memory.life.hubs and memory.life.hubs[hub.name]
      local seen = new and (memory.life.surveyed or {})[hub.name]
      if not (tired and obs.tick < tired) and not (seen and obs.level < seen + 3) and not (new and d > 1500) and (not best or d < least) then best, least = hub, d end
    end
  end
  return best
end

-- The first time in a town, and again three levels later: gather its quests
-- before leaving with the first one.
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

local function live(obs, side)
  local s = store()
  if obs.dead or obs.ghost then recover(obs) return "dead" end
  if s.died then s.died, s.ghost_at, s.walk, s.healer_tries, s.no_healer = nil, nil, nil, nil, nil end
  if pvp.step(obs, walk) then return "fight" end
  local foe = attacker(obs)
  if foe and engage(obs, foe) then return "fight" end
  if obs.in_combat then
    -- In combat with nobody in view on us: carry on with the last one, else step away.
    for _, unit in ipairs(obs.units) do
      if unit.guid == s.foe and not unit.dead and engage(obs, unit) then return "fight" end
    end
  end
  local friend = band.assist(obs)
  if friend and (memory.quest.wrong[friend.guid] or 0) < obs.tick and engage(obs, friend) then return "fight" end
  if escape(obs) then return "rest" end
  if loot(obs) then return "loot" end
  if rest(obs) then return "rest" end
  if not obs.in_combat and combat.upkeep(obs) then return "upkeep" end
  if errands and errands.step(obs, quest.keep(obs), quest.in_town(obs) and 900 or 100) then return "errand" end
  if train(obs) then return "errand" end
  local prey = quest.target(obs)
  if prey and prey.distance < 45 and engage(obs, prey) then return "fight" end
  if survey(obs, side) then return "quest" end
  -- Little to do, and a town for us not yet looked round: go there first.
  local town = quest.at_hand(obs) < 4 and next_hub(obs, side, true)
  if town then
    local state = walk(obs, town, 25)
    if state == "going" then return "travel" end
    s.hubs = s.hubs or {}
    s.hubs[town.name] = obs.tick + 2400
  end
  if quest.searching(obs) then
    local game = quest.game(obs)
    if game and game.distance < 25 and engage(obs, game) then return "fight" end
  end
  if quest.step(obs, walk) then return "quest" end
  local hub = next_hub(obs, side)
  if hub then
    local state = walk(obs, hub, 25)
    if state == "going" then return "travel" end
    s.hubs = s.hubs or {}
    s.hubs[hub.name] = obs.tick + 2400
  end
  local game = quest.game(obs)
  if game and engage(obs, game) then return "fight" end
  s.anchor = s.anchor or { x = obs.x, y = obs.y, z = obs.z }
  quest.explore(obs, walk, s.anchor, 400)
  return "explore"
end

-- Says in the log, next tick, what is wanted and why each creature near is or is not prey.
function M.why()
  store().why = true
end

function M.decide(obs, side)
  local s = store()
  quest.home = side.home
  if not s.wear then                             -- Nothing known of the gear yet: have it seen to.
    s.wear = true
    worn(2)
  end
  quest.see(obs)
  if errands and errands.see then errands.see(obs) end
  if s.why then
    s.why = nil
    quest.explain(obs)
  end
  band.step(obs, side.mates)
  local doing = live(obs, side)
  local n = memory.stats
  n.ticks = n.ticks + 1
  n[doing] = (n[doing] or 0) + 1
  -- Idle: neither moving, fighting, casting nor resting for over two seconds;
  -- at a merchant or a corpse, where answers take a moment, for over five.
  if obs.moving or obs.in_combat or obs.casting_spell or doing == "rest" or doing == "dead" then
    s.still = 0
  else
    s.still = (s.still or 0) + 1
    if s.still > ((doing == "errand" or doing == "loot") and 20 or 8) then n.idle = n.idle + 1 end
  end
  if doing ~= s.doing then s.doing = doing end
  if obs.tick % 240 == 0 then                    -- A line a minute, for whoever is measuring.
    wb.log(string.format("stat level=%d quests=%d deaths=%d money=%d ticks=%d idle=%d rest=%d fight=%d quest=%d errand=%d loot=%d explore=%d travel=%d stuck=%d log=%d doing=%s at=%d:%.0f,%.0f,%.0f",
      obs.level, memory.quest.done, n.deaths, obs.money, n.ticks, n.idle, n.rest or 0, n.fight or 0, n.quest or 0,
      n.errand or 0, n.loot or 0, n.explore or 0, n.travel or 0, n.stuck, #obs.quests, doing,
      obs.map, obs.x, obs.y, obs.z))
  end
end

return M
