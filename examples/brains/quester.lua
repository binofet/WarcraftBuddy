-- A small wb policy that does quests on its own: it takes what quest givers
-- in view offer, hunts the creatures its quests ask for, loots, and goes back
-- to hand finished quests in. It learns from its class trainer when one is in
-- view after a level, and when it dies it walks back to its body.
--
--   brain = lua:examples/brains/quester.lua
--   bar = 78                     # Heroic Strike, for a warrior
--
--   wb ctl <name> brain input roam -8770 -180 55   # where to look when nothing wanted is in view
--   wb ctl <name> brain input prey 38 103          # also hunt these while a quest wants items
--   wb ctl <name> brain input vendor -8904 -111 82 # where to sell before it has seen a vendor
--   wb ctl <name> brain input rest | go
--
-- It knows no quest by name. Which creatures to hunt comes from the quest
-- log's objectives; who to talk to comes from the marks the server puts over
-- quest givers, and what to pick up comes from the marks it puts on objects.
-- It has to be told where to look, and which creatures carry a quest's items.

memory = memory or { resting = false, kills = 0, givers = {}, skip = {} }
memory.opened = memory.opened or {}
memory.prey = memory.prey or {}
memory.greetings = memory.greetings or {}
-- A reload from the old policy has no operation ID. Keep that giver held.
if memory.greeted then
  memory.greetings[memory.greeted] = {}
  memory.greeted = nil
end

local TAPPED_BY_OTHER = 4

-- An errand the server has not answered yet: wait for it rather than ask twice.
local function waiting_on_errand(obs)
  for _, errand in ipairs(obs.errands) do
    if errand.stage == "sent" then return true end
  end
  return false
end

local function go_near(obs, unit, yards)
  if unit.distance <= yards then return true end
  if not obs.moving then wb.approach(unit.guid, yards - 1) end
  return false
end

local function quest_in_log(obs, id)
  for _, quest in ipairs(obs.quests) do
    if quest.id == id then return quest end
  end
end

-- Creature kinds an unfinished quest still wants killed.
local function wanted(obs)
  local kinds, any = {}, false
  for _, quest in ipairs(obs.quests) do
    if not quest.complete then
      for _, objective in ipairs(quest.objectives) do
        if objective.kind == "creature" and not objective.done then
          kinds[objective.id] = true
          any = true
        elseif objective.kind == "item" and not objective.done then
          -- Who carries a quest's items is not something the server tells us.
          for id in pairs(memory.prey) do kinds[id] = true end
          any = true
        end
      end
    end
  end
  return kinds, any
end

-- Lua gets a boolean from quest_hello. The synchronous errand sink assigns
-- consecutive IDs and observations list newest first. Only a matching row
-- can confirm the request. Never substitute a later hello for a missing one.
local function observe_greetings(obs)
  for _, e in ipairs(obs.errands) do
    if e.kind == "quest_hello" then
      local pending = memory.greetings[e.guid]
      if not pending and (e.stage == "sent" or e.stage == "unknown") then
        -- Also protect unresolved rows still visible to a new VM.
        memory.greetings[e.guid] = { id = e.id }
      elseif pending and pending.id == e.id then
        if e.stage == "done" then
          pending.done = true
        elseif e.stage == "not_sent" or e.stage == "failed" then
          memory.greetings[e.guid] = nil
        end
      end
    end
  end
end

-- Talk to quest givers in view: hand in what is finished, take what is on
-- offer. Returns true while there is talking to do.
local function talk(obs)
  if obs.in_combat then return false end
  for _, unit in ipairs(obs.units) do
    local pending = memory.greetings[unit.guid]
    local dialog = pending and pending.done and wb.dialog()
    local answered = dialog and dialog.npc == unit.guid
    local skip = memory.skip[unit.guid]
    local marked = unit.quest == "reward" or unit.quest == "offer"
    if marked and (not pending or answered) and not (skip and obs.tick < skip) then
      if not go_near(obs, unit, 4) then return true end
      if waiting_on_errand(obs) then return true end
      if not pending then
        local newest = obs.errands[1]
        if wb.quest_hello(unit.guid) then
          memory.greetings[unit.guid] = { id = newest and newest.id + 1 or 1 }
        end
        return true
      end
      -- Consume this reply once. A later greeting needs its own result.
      memory.greetings[unit.guid] = nil
      if dialog.reward then
        wb.log("handing in quest " .. dialog.reward)
        wb.quest_turn_in(unit.guid, dialog.reward, 0)
        return true
      end
      if dialog.offered and not quest_in_log(obs, dialog.offered) then
        wb.log("taking quest " .. dialog.offered)
        wb.quest_accept(unit.guid, dialog.offered)
        memory.givers[dialog.offered] = { x = obs.x, y = obs.y, z = obs.z }
        return true
      end
      for _, quest in ipairs(dialog.quests) do
        local mine = quest_in_log(obs, quest.id)
        if quest.on_offer and not mine then
          wb.log("taking quest " .. quest.id .. " " .. quest.title)
          wb.quest_accept(unit.guid, quest.id)
          memory.givers[quest.id] = { x = obs.x, y = obs.y, z = obs.z }
          return true
        elseif mine and mine.complete then
          wb.log("handing in quest " .. quest.id .. " " .. quest.title)
          wb.quest_turn_in(unit.guid, quest.id, 0)
          return true
        end
      end
      -- Nothing here for us after all: leave this one alone for a while.
      memory.skip[unit.guid] = obs.tick + 120
    end
  end
  return false
end

-- Between fights, pick up what the dead are carrying.
local function loot_nearby(obs)
  if obs.in_combat then return false end
  if obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking") then return true end
  for _, unit in ipairs(obs.units) do
    local tried = obs.loot and obs.loot.guid == unit.guid and obs.loot.age < 30
    if unit.lootable and unit.distance < 25 and not tried and obs.free_slots > 0 then
      if go_near(obs, unit, 4) and not obs.moving then wb.loot(unit.guid) end
      return true
    end
  end
  return false
end

-- Full bags: walk to the last vendor seen and sell what no quest wants.
local function sell_trip(obs)
  for _, unit in ipairs(obs.units) do
    if unit.vendor and not unit.hostile then memory.vendor = { x = unit.x, y = unit.y, z = unit.z } end
  end
  if obs.free_slots == 0 and not memory.selling and memory.vendor then
    wb.log("bags full; going to sell")
    memory.selling = true
  end
  if not memory.selling or obs.in_combat then return false end
  local keeper
  for _, unit in ipairs(obs.units) do
    if unit.vendor and (not keeper or unit.distance < keeper.distance) then keeper = unit end
  end
  if not keeper then
    if not obs.moving then wb.move_to(memory.vendor.x, memory.vendor.y, memory.vendor.z) end
    return true
  end
  if not go_near(obs, keeper, 4) or waiting_on_errand(obs) then return true end
  local list = wb.vendor_items()
  if not list or list.npc ~= keeper.guid then
    wb.vendor(keeper.guid)
    return true
  end
  local wanted_items = {}
  for _, quest in ipairs(obs.quests) do
    for _, objective in ipairs(quest.objectives) do
      if objective.kind == "item" then wanted_items[objective.id] = true end
    end
  end
  for _, item in ipairs(obs.items) do
    local facts = wb.item(item.entry)
    if not item.worn and (item.sell_price or 0) > 0 and not wanted_items[item.entry]
       and facts and facts.class ~= 0 then
      wb.sell(item.guid)
      return true   -- One at a time; each sale is its own errand.
    end
  end
  memory.selling = false
  return true
end

-- Things lying about that the server marks as usable for one of our quests.
local function gather(obs)
  if obs.in_combat then return false end
  local last = obs.presses[1]
  if last and (last.stage == "sent" or last.stage == "started") then return true end   -- Still opening one.
  for _, object in ipairs(obs.objects) do
    local tried = memory.opened[object.guid]
    if object.marked and object.ready and obs.free_slots > 0 and not (tried and obs.tick < tried) then
      if object.distance > 4 then
        if not obs.moving then wb.approach(object.guid, 3) end
      elseif not obs.moving then
        wb.use_object(object.guid)
        memory.opened[object.guid] = obs.tick + 60
      end
      return true
    end
  end
  return false
end

local function choose(obs, kinds)
  local fallback
  for _, unit in ipairs(obs.units) do          -- Nearest first.
    if not unit.dead then
      if unit.guid == obs.attack_target or unit.targeting_me then return unit end
      if not fallback and kinds[unit.entry]
          and unit.dynamic_flags % (TAPPED_BY_OTHER * 2) < TAPPED_BY_OTHER then
        fallback = unit
      end
    end
  end
  return fallback
end

local function fight(obs, target)
  if target.distance > 4 then
    if not obs.moving then wb.approach(target.guid, 2.5) end
    return
  end
  if math.abs(target.bearing) > 0.3 then wb.face_unit(target.guid) end
  if not obs.attacking or obs.attack_target ~= target.guid then wb.attack(target.guid) end
  local strike = obs.bar[1]
  local last = obs.presses[1]
  local waiting = last and (last.stage == "sent" or last.stage == "started")
  if strike and strike.known and strike.cost and obs.power >= strike.cost and not waiting then
    wb.cast(strike.spell, target.guid, obs.tick)
  end
end

-- Dead: leave the body, walk back to it as a ghost, and take it back.
local function recover(obs)
  if waiting_on_errand(obs) then return end
  if not obs.ghost then
    wb.log("died; releasing")
    wb.release()
    return
  end
  local corpse = obs.corpse
  if not corpse or not corpse.same_map then return end
  if corpse.distance > 30 then
    if not obs.moving then wb.move_to(corpse.x, corpse.y, corpse.z) end
  elseif corpse.wait <= 0 then
    wb.stop()
    wb.reclaim()
  end
end

-- A trainer in view, after gaining a level: learn what can be afforded.
local function train(obs)
  if obs.in_combat or (memory.trained_at or 0) >= obs.level then return false end
  for _, unit in ipairs(obs.units) do
    if unit.trainer then
      if not go_near(obs, unit, 4) then return true end
      if waiting_on_errand(obs) then return true end
      local list = wb.trainer_spells()
      if memory.asked_trainer ~= unit.guid or not list or list.npc ~= unit.guid then
        wb.trainer(unit.guid)
        memory.asked_trainer = unit.guid
        return true
      end
      local money = obs.money
      for _, spell in ipairs(list.spells) do
        if spell.state == "available" and spell.cost <= money then
          wb.log("learning " .. (spell.name or spell.spell))
          wb.learn(spell.spell)
          money = money - spell.cost
        end
      end
      memory.trained_at = obs.level
      memory.asked_trainer = nil
      return true
    end
  end
  return false
end

-- Walk somewhere and say whether we are there yet.
local function travel(obs, place, close)
  local dx, dy = place.x - obs.x, place.y - obs.y
  if dx * dx + dy * dy <= close * close then return true end
  if not obs.moving then wb.move_to(place.x, place.y, place.z) end
  return false
end

function decide(obs)
  observe_greetings(obs)
  if memory.resting then return end
  if obs.dead or obs.ghost then return recover(obs) end
  local kinds, hunting = wanted(obs)
  local target = choose(obs, kinds)
  if target and (obs.in_combat or target.targeting_me) then return fight(obs, target) end
  if loot_nearby(obs) then return end
  if talk(obs) then return end
  if train(obs) then return end
  if sell_trip(obs) then return end
  if gather(obs) then return end
  if target then return fight(obs, target) end

  -- Nothing to do in view. A finished quest goes back to where it was taken.
  for _, quest in ipairs(obs.quests) do
    local giver = memory.givers[quest.id]
    if quest.complete and giver then
      travel(obs, giver, 8)
      return
    end
  end
  if hunting and memory.roam then travel(obs, memory.roam, 10) end
end

function on_input(text)
  local words = {}
  for word in string.gmatch(text, "%S+") do words[#words + 1] = word end
  if words[1] == "rest" then
    memory.resting = true
    wb.stop()
    wb.stop_attack()
  elseif words[1] == "go" then
    memory.resting = false
  elseif words[1] == "roam" and #words == 4 then
    memory.roam = { x = tonumber(words[2]), y = tonumber(words[3]), z = tonumber(words[4]) }
  elseif words[1] == "vendor" and #words == 4 then
    memory.vendor = { x = tonumber(words[2]), y = tonumber(words[3]), z = tonumber(words[4]) }
  elseif words[1] == "prey" then
    memory.prey = {}
    for i = 2, #words do memory.prey[tonumber(words[i])] = true end
  elseif words[1] == "giver" and #words == 5 then   -- giver <quest id> <x> <y> <z>
    memory.givers[tonumber(words[2])] = { x = tonumber(words[3]), y = tonumber(words[4]), z = tonumber(words[5]) }
  else
    error("unknown input: " .. text)
  end
end
