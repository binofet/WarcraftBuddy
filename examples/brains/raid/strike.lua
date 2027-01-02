-- Nobody takes blows and does nothing (the owner, 2 January 2027: "not getting to your destination isn't an excuse to not
-- defend yourself").
--
--   strike.wrap()     at the end of a policy's file: after its decide has run, M.run
--   strike.run(obs)   swings at whoever strikes us within arm's length, and presses one blow that needs no standing still;
--                     true when it did either. It never walks, stops or turns anybody
--
-- One who walks can strike: 914 of some 7,000 blows of fifteen fighters fell at a walk of more than four yards a second
-- (Blackwing Lair, 2 Jan 2027, 03:20 to 04:05). Neither the client nor the server hinders it. But a rule that orders a walk
-- ends our turn there, and of some hundred such rules none began a blow: Maldan walked on the spot before a wall for 47
-- seconds with a dragon on him, and three tanks stood by at Chromaggus. So it is asked here, once, after all of them: being
-- in one's place is a wish, striking back is not.
--
-- The exceptions, each on purpose:
--   told   a rule has called us off this one (its own threat, a shield that throws blows back, one who gives up): it holds
--          for that one until a rule strikes it again or the fight is over
--   held   asleep, a sheep, in ice: a blow would wake it (class.held)
--   still  a hunter tames: a blow would end it (memory.hands_off, set by the rule that says so)
--   other  we are at another one within our reach already, or our class fought this tick: whom to strike is the rules' choice,
--          and a rogue on a boss does not turn to each of his small ones that claws at him
--   busy   we cast or channel, feign death, or are in no state to strike
local camp = include("camp")
local class = include("class")
local M = {}
local AGAIN = 8       -- ticks between two swings asked for, as in class.lua
local GLOBAL = 6      -- ticks of the global cooldown (Spell.dbc, 1,500 ms)
local ARM = 5         -- yards a blow reaches at least; of a big one his own reach and ours and a third more (the game's rule)
local FRONT = 1.4     -- radians: what lies farther to the side is refused (class.lua)
local BLOWS = {
  [1] = { "Shield Slam", "Revenge", "Mortal Strike", "Bloodthirst", "Devastate", "Sunder Armor" },
  [3] = { "Mongoose Bite", "Raptor Strike" },
  [4] = { "Sinister Strike" },
  [11] = { "Mangle (Bear)", "Lacerate", "Swipe (Bear)", "Maul" },
}

local function near(u)
  local reach = ARM
  if type(u.reach) == "number" and u.reach > 0 then reach = math.max(ARM, u.reach + 1.5 + 4 / 3) end
  return (u.distance or 99) <= reach
end

-- Who strikes us within arm's length: the one we are at already, else the nearest.
function M.striker(obs)
  local best
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and (u.health or 1) > 0 and u.target == obs.guid and near(u) and
       not (memory.called_off and memory.called_off[u.guid]) and not (class.held and class.held(u.guid)) then
      if u.guid == obs.attack_target then return u end
      if not best or u.distance < best.distance then best = u end
    end
  end
  return best
end

local function since(at, tick) return at and tick >= at and tick - at or 1e9 end

local function at_work(obs, fought)
  if fought and (near(fought) or not BLOWS[obs.class or 0] or obs.class == 3) then return true end
  for _, u in ipairs(obs.units or {}) do
    if obs.attacking and u.guid == obs.attack_target and u.target ~= obs.guid and not u.dead and near(u) then return true end
  end
  return false
end

-- fought: whom our class fought this tick, if it did.
function M.run(obs, fought)
  if obs.dead or obs.ghost or (obs.health or 0) <= 1 then return false end
  if obs.casting_spell and obs.casting_spell ~= 0 or rawget(wb, "channeling") and (wb.channeling() or 0) ~= 0 then return false end
  local u = M.striker(obs)
  if not u or at_work(obs, fought) or camp.aura(obs.guid, "Feign Death") then return false end
  local did = false
  if not (obs.attacking and obs.attack_target == u.guid) and since(memory.struck_at, obs.tick) >= AGAIN then
    memory.struck_at = obs.tick
    wb.attack(u.guid)
    did = true
  end
  if math.abs(u.bearing or 0) > FRONT then return did end
  local last = since(memory.pressed_at, obs.tick)
  for _, at in pairs(memory.camp_at or {}) do last = math.min(last, since(at, obs.tick)) end
  if last < GLOBAL then return did end
  if obs.class == 11 and not (camp.aura(obs.guid, "Dire Bear Form") or camp.aura(obs.guid, "Bear Form")) then return did end
  for _, name in ipairs(BLOWS[obs.class or 0] or {}) do
    if camp.known(name) and camp.press(obs, name, u.guid) then return true end
  end
  return did
end

function M.wrap()
  local inner = decide
  function decide(obs)
    local attack, stop, fight, tick = wb.attack, wb.stop_attack, class.fight, obs.tick
    local fought
    if fight then class.fight = function(o, e, ...) local done = fight(o, e, ...) if done then fought = e end return done end end
    if not obs.in_combat then memory.called_off = nil end
    wb.attack = function(guid, ...) if memory.called_off then memory.called_off[guid] = nil end return attack(guid, ...) end
    wb.stop_attack = function(...)
      if obs.attack_target then memory.called_off = memory.called_off or {} memory.called_off[obs.attack_target] = obs.tick end
      return stop(...)
    end
    local ok, err = pcall(inner, obs)
    wb.attack, wb.stop_attack, class.fight = attack, stop, fight
    if not ok then error(err, 0) end
    if memory.hands_off == tick then return end
    if M.run(obs, fought) then
      memory.strikes = (memory.strikes or 0) + 1
      if since(memory.strikes_said, obs.tick) >= 240 then
        memory.strikes_said = obs.tick
        wb.log(string.format("STRIKE: struck back where no rule of the raid did, %d times since the last such line", memory.strikes))
        memory.strikes = 0
      end
    end
  end
end

return M
