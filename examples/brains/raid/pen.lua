-- One who is let out of a pen by a lever, and whose breath strikes all he sees.
--
--   pen.pull(obs, stop, act)     the leader, once all are in their places: to the lever, and pull it; true while at it
--   pen.shy(obs, boss, stop, act)  everyone he does not look at, each tick: out of his sight while he draws a breath
--   pen.sand(obs, act)           Hourglass Sand on oneself when the bronze affliction is on one
--
-- act: go, stand, near, say, holdings() -> what is carried
-- Chromaggus: his breaths take two seconds to draw (Spell.dbc, 23308 to 23316, 23187, 23189) and are not a cone but
-- all he has in sight; the guides have everybody but his tank step behind a wall for each. Two of the five a copy.
local M = {}
local BRONZE, SAND = 23170, 19183      -- stuns by turns for ten minutes, and only the sand takes it off (Spell.dbc, no dispel type)

-- obs.objects leaves out levers and gates (type 0): "no lever here", 23 times, 3 yards from it (30 Dec 23:04 to 23:30).
local function thing(obs, entry)
  for _, o in ipairs(rawget(wb, "objects") and wb.objects(120) or obs.objects or {}) do if o.entry == entry then return o end end
end

-- True as long as the leader is not to go to him. Never through his gate while it is shut: our walking map has no gates
-- in it, and the leader stood in the pen beside him.
function M.pull(obs, stop, act)
  local at = stop.lever
  if not at or obs.in_combat then return false end
  local l = memory.lever
  if type(l) ~= "table" or l.pulling ~= memory.since_pen then l = { pulling = memory.since_pen } memory.lever = l end
  local gate = thing(obs, at.gate)
  local shut = not gate or gate.ready
  if l.used and obs.tick - l.used < 20 then return true end      -- five seconds: does he come, or does the gate only open
  if not shut then
    if not l.told then l.told = true act.say(obs, stop.name .. ": the gate is open and he does not come: to him") end
    return false
  end
  if l.used then
    if not l.told then l.told = true act.say(obs, stop.name .. ": the lever is pulled and the gate stays shut: I wait here") end
    if obs.moving then act.stand(obs) end
    return true
  end
  if not act.near(obs, at, 2.5) then act.go(obs, at) return true end
  if obs.moving then act.stand(obs) return true end
  local lever = thing(obs, at.entry)
  if not lever then
    if not l.none then l.none = true act.say(obs, stop.name .. ": no lever here, I wait") end
    return true
  end
  l.used = obs.tick
  act.say(obs, string.format("%s: %s pulled, %.1f yards", stop.name, lever.name or "lever", lever.distance or 0))
  wb.use_object(lever.guid)
  return true
end

function M.shy(obs, boss, stop, act)
  local h = stop and stop.shy
  if not h or not boss or obs.dead or obs.ghost then
    if memory.shying then memory.shying = nil end
    return false
  end
  local drawing = h.spells[boss.casting_spell or 0]
  if not drawing or boss.target == obs.guid then
    if memory.shying then memory.shying = nil act.stand(obs) end
    return false
  end
  if not memory.shying then
    memory.shying = obs.tick
    wb.log(string.format("BREATH %d drawn: behind the wall, %.0f yards", boss.casting_spell, math.sqrt((obs.x - h.x) ^ 2 + (obs.y - h.y) ^ 2)))
  end
  if not act.near(obs, h, 2) then act.go(obs, h) else act.stand(obs) end
  return true
end

function M.sand(obs, act)
  if obs.dead or obs.ghost or not obs.in_combat or obs.casting_spell and obs.casting_spell ~= 0 then return false end
  local on = false
  for _, a in ipairs(wb.auras(obs.guid) or {}) do on = on or a.spell == BRONZE end
  if not on then memory.sanded = nil return false end
  if memory.sanded and obs.tick >= memory.sanded and obs.tick - memory.sanded < 12 then return false end
  for _, item in ipairs(act.holdings()) do
    if item.entry == SAND then
      memory.sanded = obs.tick
      wb.use_item(item.guid)
      wb.log("SAND on myself: the bronze affliction")
      return true
    end
  end
  return false
end

return M
