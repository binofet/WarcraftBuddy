-- A resident: a grown character (the 100 of the brawl group, level 30 in
-- Hillsbrad) that lives in the world like a player. Its town is the nearest
-- friendly inn when it first wakes, and it makes that inn its home. Its days
-- are life.lua's: quests, errands, enemy players met on the way, death and
-- the corpse run. This file adds only the town, the home and the flag.
--
--   brain = lua:examples/brains/world/resident.lua
--   wb ctl <name> brain input rest | go | why | forget | where
--
-- State is in memory.resident; life.lua's in memory.life, memory.quest,
-- memory.errands, memory.stats.

memory = memory or {}
local life = include("life")
local quest = include("quest")
local travel = include("travel")
local class = include("class")

local INNKEEPER = 0x10000
local TOWN = 1500          -- Yards: the inn a resident first wakes near is its town's.
local BOUND = 60           -- Yards: a home this near the inn is that inn.
local RETRY = 2400         -- Ticks (ten minutes) before a refused or unreached bind is tried again.

local function store()
  memory.resident = memory.resident or {}
  return memory.resident
end

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- The town: the nearest friendly innkeeper on this map, chosen once.
local function town(obs)
  local s = store()
  if s.inn then return s.inn end
  if obs.dead or obs.ghost then return nil end
  local n = (wb.services(INNKEEPER, 0, 1) or {})[1]
  if not n or n.distance > TOWN then return nil end
  s.inn = { entry = n.entry, map = obs.map, x = n.x, y = n.y, z = n.z, name = wb.creature_name(n.entry) or tostring(n.entry) }
  wb.log(string.format("resident: my town's inn is %s at %d %.0f %.0f %.0f", s.inn.name, s.inn.map, s.inn.x, s.inn.y, s.inn.z))
  return s.inn
end

-- Whether the hearthstone already takes us to the inn.
local function at_home(inn)
  local map, x, y = wb.home()
  return map ~= nil and map == inn.map and apart({ x = x, y = y }, inn) < BOUND
end

-- Make the inn our home: walk there, speak to the innkeeper, once. True while it uses the tick.
local function settle(obs, inn)
  local s = store()
  if s.bound then return false end
  if at_home(inn) then
    s.bound = true
    wb.log("resident: home is " .. inn.name)
    return false
  end
  if obs.in_combat or obs.dead or obs.ghost or (s.wait and obs.tick < s.wait) then return false end
  -- What the last bind came to.
  for _, e in ipairs(obs.errands) do
    if e.kind == "bind" and e.id ~= s.seen then
      if e.stage == "sent" then return true end
      s.seen = e.id
      if e.stage == "failed" then
        wb.log("resident: the innkeeper would not bind us, code " .. tostring(e.code))
        s.wait = obs.tick + RETRY
        return false
      end
    end
  end
  if s.asked and obs.tick - s.asked < 40 then return true end      -- The answer takes a moment.
  for _, unit in ipairs(obs.units) do
    if unit.entry == inn.entry and not unit.dead then
      if unit.distance > 4 then
        if not obs.moving then wb.approach(unit.guid, 3) end
      else
        if obs.moving then wb.stop() end
        s.asked = obs.tick
        wb.bind(unit.guid)
      end
      return true
    end
  end
  local state = travel.to(obs, inn, 10)
  if state == "going" then return true end
  wb.log("resident: no way to the inn (" .. tostring(state) .. ")")
  s.wait = obs.tick + RETRY
  return false
end

-- life.lua's map for one resident: its own town, for every level, and home for every race.
local function side(inn)
  local place = { name = inn.name, map = inn.map, x = inn.x, y = inn.y, z = inn.z, from = 1, to = 80 }
  return { hubs = { place }, home = setmetatable({}, { __index = function() return place end }) }
end

function decide(obs)
  if memory.resting then return end
  if class.taming(obs) then return end      -- A step or a press breaks Tame Beast's channel.
  local s = store()
  -- The flag is ours to raise: enemies of the other town can be fought, and fight us.
  if not s.flagged_at or obs.tick - s.flagged_at > 240 or obs.tick < s.flagged_at then
    wb.set_pvp(true)
    s.flagged_at = obs.tick
  end
  memory.shown = obs
  if obs.tick % 8 == 0 then travel.beware(obs, not obs.ghost and quest.shun(obs, memory.life and memory.life.foe) or nil) end
  local inn = town(obs)
  if inn and settle(obs, inn) then return end
  life.decide(obs, inn and side(inn) or { hubs = {}, home = {} })
end

function on_input(text)
  if text == "rest" then
    memory.resting = true
    wb.stop()
    wb.stop_attack()
  elseif text == "go" then
    memory.resting = nil
  elseif text == "why" then
    life.why()
  elseif text == "forget" then
    memory.quest, memory.life = nil, nil
  elseif text == "where" then
    local s, map, x, y, z = store(), wb.home()
    wb.log(string.format("resident: inn %s, bound=%s, home %s %s %s %s", s.inn and s.inn.name or "none", tostring(s.bound),
                         tostring(map), tostring(x), tostring(y), tostring(z)))
  else
    error("unknown input: " .. text)
  end
end

function on_invite(name) include("band").invited(name) end
function on_message(peer, text) include("band").heard(peer, text) end
