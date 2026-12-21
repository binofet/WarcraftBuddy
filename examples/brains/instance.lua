-- Offline Instance paladin policy derived from party.lua. Watch Holy Light
-- on the bar. One attempt per observed injury episode, no assist or pulls.
memory = memory or { attempted = {} }
local holy_light, threshold = 635, 0.7

local function ready(obs)
  for _, b in ipairs(obs.bar) do
    if b.spell == holy_light and b.known and b.cooldown == 0 and b.cost
        and b.power_type == obs.power_type and obs.power >= b.cost
        and b.range_friend and b.range_friend > 0 then
      return math.min(30, b.range_friend)
    end
  end
end

local function settled(obs)
  local p = memory.pending
  if not p then return true end
  for _, r in ipairs(obs.presses) do
    if r.id == p.id and r.spell == holy_light and r.tag == p.tag then
      memory.stage = r.stage
      if r.stage == "launched" or r.stage == "failed" or r.stage == "not_sent" then
        memory.pending = nil
        return true
      end
      return false
    end
  end
  memory.stage = "missing"
  return false
end

local function triage(obs)
  local target, worst = nil, threshold
  local function consider(u, distance)
    if not u.guid or u.dead or not distance or distance < 0 or u.health <= 0
        or u.health > u.max_health then return end
    local fraction = u.health / u.max_health
    if fraction >= threshold then
      memory.attempted[u.guid] = nil
    elseif fraction < worst and not memory.attempted[u.guid] then
      target, worst = { guid = u.guid, distance = distance }, fraction
    end
  end
  consider(obs, 0)
  for _, m in ipairs(obs.party) do
    if m.online and m.in_view then consider(m, m.distance) end
  end
  return target
end

function decide(obs)
  if obs.dead or obs.class ~= 2 or not obs.guid or obs.health == 0
      or obs.health > obs.max_health or obs.casting_spell or not settled(obs) then return end
  for _, r in ipairs(obs.presses) do
    if r.stage == "sent" or r.stage == "started" or r.stage == "unknown" then return end
  end

  local range = ready(obs)
  local target = range and triage(obs)
  local distant = target and target.distance > range and not obs.rooted
  if memory.approach and (not distant or memory.approach ~= target.guid) then
    if wb.stop() then memory.approach = nil end
    return -- Re-evaluate from a stationary observation before casting.
  end
  if not target or obs.moving then return end
  if distant then
    if wb.approach(target.guid, math.min(20, range * 0.8)) then
      memory.approach = target.guid
    end
  elseif target.distance <= range then
    if target.guid ~= obs.guid and not wb.face_unit(target.guid) then return end
    local tag = obs.tick % 4294967296 -- ACT1 tags are uint32.
    local id = wb.cast(holy_light, target.guid, tag)
    memory.attempted[target.guid] = true
    memory.stage = id and "requested" or "refused"
    if id then memory.pending = { id = id, tag = tag } end
  end
end
