-- Players of the other side who strike one of ours are fought back, by all
-- within reach, on one target. field.lua counts creatures only, so to the
-- party there was nobody: dga (five of level 35) on the road to the Scarlet
-- Monastery, 2026-12-25 23:35:36 to 23:36:33, all dead to three residents,
-- the tank's last words each time "foes: none", and nothing pressed. The
-- owner's rule: one struck defends itself, whatever it was told.
-- Only one who has begun it: in combat (the flag), with one of ours for its
-- target who is in combat too. One riding by, or only looking, is left be.
-- Selected and in combat is not struck: the flag may be
-- theirs or ours for the creatures' sake. (Husdan's five and five of the
-- Alliance at the Deadmines' mine, 2026-12-26 09:37:02: both at the Defias,
-- neither open to the other yet, the first presses on both sides refused as
-- "bad target"; each took the other's selection for an attack, selected in
-- its turn, and ten minutes and two wipes came of it.) It takes a wound: one
-- of ours loses health with no creature on them (struck.lua).
local M = {}
local field = include("field")
local camp = include("camp")
local struck = include("struck")          -- who has struck us: shared with the world

local REACH = 40                -- yards
local VAIN, LEFT = 40, struck.LEFT      -- seconds without harm either way, then so long left alone

local function store()
  local s = memory.fend
  if type(s) ~= "table" or type(s.on) ~= "table" or type(s.left) ~= "table" then s = { on = {}, left = {} } memory.fend = s end
  if type(s.hp) ~= "table" then s.hp = {} end
  return s
end

-- Those players, nearest first.
function M.foes(obs) return (struck.list(obs, store(), field.ours(obs), REACH)) end

-- Players of the other side about, and none attacking us: no spell that strikes
-- all who stand near. One such begins the war by accident with anyone open to
-- it. (Berzin's Arcane Explosion at the Deadmines' mine, 2026-12-26 10:01:38:
-- three Alliance players hit, and the five all dead half a minute later.)
local AREA = { "Arcane Explosion", "Frost Nova", "Blizzard", "Flamestrike", "Cone of Cold", "Rain of Fire", "Hellfire", "Volley", "Multi-Shot",
               "Thunder Clap", "Demoralizing Shout", "Cleave", "Challenging Shout", "Whirlwind", "Consecration", "Holy Nova", "Swipe", "Chain Lightning" }
local function spare(obs)
  for _, u in ipairs(obs.units or {}) do
    if u.is_player and u.hostile and not u.dead then
      if type(memory.shy) ~= "table" then memory.shy = {} end
      for _, name in ipairs(AREA) do
        local id = camp.known(name)
        if id then memory.shy[id] = { at = obs.tick, wait = 8 } end   -- as party.lua's calm() does
      end
      return
    end
  end
end

-- True when it used the tick. `fight(obs, unit)`: the class's own.
function M.step(obs, fight, say)
  if obs.dead or obs.ghost then return false end
  local s, list = store(), M.foes(obs)
  if #list == 0 then s.at = nil spare(obs) return false end
  -- One target for all: the weakest; the one we are on is kept while it lives.
  local best
  for _, u in ipairs(list) do
    if u.guid == s.at then best = u break end
    if not best or u.health < best.health then best = u end
  end
  if s.at ~= best.guid then
    s.at, s.since, s.health, s.mine = best.guid, obs.time, best.health, obs.health
    say(obs, string.format("struck by players, %d of them: at %s (level %s, %.0f yards)", #list, tostring(best.name or best.guid), tostring(best.level or "?"), best.distance))
  elseif type(s.since) == "number" and struck.refused(obs, s.since) then
    say(obs, string.format("%s is no target for us, the server says, nor we for it: left alone for %d s", tostring(best.name or best.guid), LEFT))
    s.left[best.guid], s.on[best.guid], s.at = obs.time + LEFT, nil, nil
    wb.stop_attack()
    return false
  elseif best.health < s.health or obs.health < s.mine then
    s.since, s.health, s.mine = obs.time, best.health, obs.health
  elseif obs.time - s.since > VAIN then
    say(obs, string.format("no harm done either way in %d s: %s left alone for %d s", VAIN, tostring(best.name or best.guid), LEFT))
    s.left[best.guid], s.at = obs.time + LEFT, nil
    wb.stop_attack()
    return false
  else
    s.health, s.mine = best.health, obs.health   -- healed meanwhile: hurt is less than that
  end
  fight(obs, best)
  return true
end

return M
