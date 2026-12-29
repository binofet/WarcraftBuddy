-- Enemy players met in the world: fight the ones we can beat, run from the
-- ones we cannot. pvp.step(obs, go) is true when it used the tick. The
-- fighting itself is the class engine's. State is in memory.pvp.

local M = {}
local class = include("class")

local REACH = 35
local SAFE = 45          -- Ticks of no harm done after which an enemy is taken to be out of bounds.

local function store()
  memory.pvp = memory.pvp or { avoid = {} }
  return memory.pvp
end

local function strength(level, health, max)
  return (level + 2) ^ 2 * (0.3 + 0.7 * health / math.max(max, 1))
end

-- An enemy we got nowhere with, nor it with us, is left alone though it still
-- has us for its target: that alone hurts nobody. Two that targeted each other,
-- neither able to reach the other, stood six minutes, and would have for ever
-- (Dungor and Lontok, 25 Dec). In combat, or hurt since, it counts again.
local function leave_be(obs, s, guid, ticks)
  s.vain = s.vain or {}
  local n = math.min((s.vain[guid] or 0) + 1, 4)
  s.vain[guid] = n
  s.avoid[guid], s.foe = obs.tick + math.min(ticks * 2 ^ (n - 1), 2400), nil     -- longer each time, to ten minutes
  s.cold = s.cold or {}
  s.cold[guid] = not obs.in_combat and obs.health or nil
end

-- What life.lua runs from once it is on us (flee there, and where its numbers come from): one so
-- many levels over us, or any while we are low. So neither is begun by us.
M.OVER = 4
function M.low(obs)
  local hp = obs.health and obs.max_health and obs.max_health > 0 and obs.health / obs.max_health or 1
  local mana = obs.power_type == 0 and obs.max_power and obs.max_power > 0 and obs.power / obs.max_power or 1
  return mana < 0.3 and string.format("mana %.0f%%", mana * 100) or hp < 0.5 and string.format("health %.0f%%", hp * 100) or nil
end

-- Whether a player has truly struck us (struck.lua): one who only has us selected while we fight a
-- creature has not. Asked while an enemy is near; after a gap the health of before tells nothing.
local function struck_us(obs, s)
  if s.struck_at == obs.tick then return s.struck_by end          -- asked once a tick: the second look would find nothing
  local k = type(s.struck) == "table" and s.struck or { on = {}, left = {}, hp = {} }
  s.struck = k
  if k.tick ~= obs.tick - 1 then k.hp = {} end
  k.tick = obs.tick
  s.struck_at, s.struck_by = obs.tick, #include("struck").list(obs, k, { [obs.guid] = true }, REACH) > 0
  return s.struck_by
end

-- Ground where no player can be attacked, learned from the server: it answers "bad target" to a spell of harm at an
-- enemy player. In Moonglade a druid of 23 began nineteen fights and fled eighteen times in sixteen minutes, among a
-- crowd nobody could touch, and got no hearthstone cast to its end (Fonmir, 26 Dec). From there on no player is begun
-- or run from, until one truly strikes us or we are out of sight of the place: SIGHT, the game's own view of others
-- in the open world (AzerothCore's published Visibility.Distance.Continents).
local BAD_TARGET, AT_ENEMY, SIGHT = 12, 6, 100
local function harms(spell)
  local facts = wb.spell and wb.spell(spell)
  for _, t in ipairs(type(facts) == "table" and facts.targets or {}) do if t == AT_ENEMY then return true end end
  return false
end
local function newest(obs)
  local id = 0
  for _, p in ipairs(obs.presses or {}) do id = math.max(id, p.id or 0) end
  return id
end
local function refused(obs, s)
  if type(s.pressed) ~= "number" then return false end
  for _, p in ipairs(obs.presses or {}) do
    if (p.id or 0) > s.pressed and p.reason == BAD_TARGET and harms(p.spell) then return true end
  end
  return false
end
function M.protected(obs)
  local s = store()
  local g = type(s.ground) == "table" and s.ground or nil
  if not g then return false end
  if g.map ~= obs.map or type(g.x) ~= "number" or type(g.y) ~= "number" or (g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2 > SIGHT ^ 2 or
     struck_us(obs, s) then
    s.ground = nil
    return false
  end
  return true
end

-- By a guard of both sides (neutral_guards.lua, the game's own factions) nobody begins it: Gadgetzan's inn is home to
-- residents of both, and of 61 deaths among twenty in two and a half hours 35 fell by it, the bruisers joining in; ours
-- began 316 fights in that time and were set upon in 6 (26 Dec, Tirion's count and the log). One seen holds for as far as it
-- sees us: only the nearest 24 are in obs.units, and a crowd hides a guard. Struck, we defend ourselves as ever.
local function guarded(obs, s)
  local both = include("neutral_guards")
  for _, u in ipairs(obs.units) do
    if both[u.faction or 0] and not u.is_player and not u.dead and not u.hostile and u.x then
      s.guard = { map = obs.map, x = u.x, y = u.y }
      return true
    end
  end
  local g = type(s.guard) == "table" and s.guard or nil
  if g and g.map == obs.map and type(g.x) == "number" and type(g.y) == "number" and (g.x - obs.x) ^ 2 + (g.y - obs.y) ^ 2 <= SIGHT ^ 2 then return true end
  s.guard = nil
  return false
end

-- Nor on the way to have broken gear mended (errands.lua).
local function mending(obs)
  local errands = include("errands")
  return type(errands) == "table" and errands.mending ~= nil and errands.mending(obs) == true
end

function M.step(obs, go)
  local s = store()
  if M.protected(obs) then s.foe = nil return false end
  local enemy, near, top = nil, 0, 0
  local ours, theirs = strength(obs.level, obs.health, obs.max_health), 0
  local attacked = false
  for _, unit in ipairs(obs.units) do
    if unit.is_player and not unit.dead and unit.health > 1 and unit.distance <= REACH then
      if unit.hostile then
        local skip = s.avoid[unit.guid]
        if unit.targeting_me and obs.in_combat then attacked = true end
        local cold = s.cold and s.cold[unit.guid]
        if cold and (obs.in_combat or obs.health < cold) then s.cold[unit.guid], cold = nil, nil end
        if cold and obs.health > cold then s.cold[unit.guid] = obs.health end      -- healed meanwhile: hurt is less than that
        if not (skip and obs.tick < skip and (cold or not unit.targeting_me)) and not class.avoided(obs, unit.guid) then
          theirs = theirs + strength(unit.level, unit.health, unit.max_health)
          near, top = near + 1, math.max(top, unit.level)
          if not enemy or (unit.targeting_me and not enemy.targeting_me) or
             (unit.targeting_me == enemy.targeting_me and unit.distance < enemy.distance) then enemy = unit end
        end
      elseif unit.distance < 25 then
        ours = ours + strength(unit.level, unit.health, unit.max_health) * 0.7
      end
    end
  end
  if not enemy then
    s.foe = nil
    return false
  end
  -- On the way to a dungeon nobody begins it: five of each side met at the Deadmines' mine, and
  -- a war came of it (26 Dec 09:37). On the hunt one that strikes a mate is company.fight's.
  local struck = struck_us(obs, s)
  -- Nor on the ground of a service while its truce lasts, by one who was told of it (brawl_ground.lua, 27 Dec).
  if not struck and (memory.brawl_ground and include("brawl_ground").truce(obs) or include("company").on() or guarded(obs, s) or mending(obs)) then
    s.foe = nil
    return false
  end
  -- Dunbel (25, mana 22%) took on one of 34 with a friend beside it, and ran from the same one
  -- half a second later (26 Dec 11:27).
  if not struck and s.foe ~= enemy.guid and (top >= obs.level + M.OVER or M.low(obs)) then
    s.foe = nil
    return false
  end
  if ours * (memory.genes and memory.genes.courage or 1.4) >= theirs then      -- an heir's own number (genes.lua)
    -- Protected ground: an enemy we cannot hurt is left alone for a while.
    if s.foe ~= enemy.guid then
      s.foe, s.since, s.health, s.pressed = enemy.guid, obs.tick, enemy.health, newest(obs)
      -- Who began it, to be counted (no log told, 26 Dec). Once for each we take on.
      if s.told ~= enemy.guid then
        s.told = enemy.guid
        wb.log(string.format("a player of level %d, %.0f yd, we are %d: %s", enemy.level, enemy.distance, obs.level,
                             struck and "it is on us" or "we begin"))
      end
    elseif not struck and refused(obs, s) then
      s.foe, s.ground = nil, { map = obs.map, x = obs.x, y = obs.y }
      wb.log(string.format("no player can be attacked here (%.0f %.0f): none begun, none run from", obs.x, obs.y))
      wb.stop_attack()
      return false
    elseif enemy.health < s.health then
      s.since, s.health = obs.tick, enemy.health
      if s.vain then s.vain[enemy.guid] = nil end           -- hurt it: no longer in vain
    elseif enemy.distance < 8 and obs.tick - s.since > SAFE then
      leave_be(obs, s, enemy.guid, 1200)
      wb.stop_attack()
      return false
    elseif enemy.distance >= 8 and obs.tick - s.since > 160 then
      leave_be(obs, s, enemy.guid, 480)
      return false
    end
    return class.fight(obs, enemy)
  end
  if not attacked then return false end         -- Too strong, but not after us: carry on.
  -- Away from it, and keep going; cornered or caught, fight.
  if enemy.distance < 8 or (s.ran and obs.tick - s.ran > 60 and obs.tick - s.ran < 400) then return class.fight(obs, enemy) end
  if not s.ran or obs.tick - s.ran >= 400 then s.ran = obs.tick end
  if not obs.moving then
    local dx, dy = obs.x - enemy.x, obs.y - enemy.y
    local d = math.max(math.sqrt(dx * dx + dy * dy), 1)
    if not wb.move_to(obs.x + dx / d * 40, obs.y + dy / d * 40, obs.z) then return class.fight(obs, enemy) end
  end
  return true
end

return M
