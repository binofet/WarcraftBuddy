-- The healer out of a far shooter's sight. What shoots from where it stands
-- cannot be brought to the tank: the Alliance 61s' priest (Hellfire Ramparts,
-- 2026-12-25 13:03:30-13:04:44) stood by the tank under two Bleeding Hollow
-- Archers 33 yards off, 23,000 damage in 40 shots, its mana gone on itself.
-- A step to where they do not see it and it sees the tank ends that, and
-- they must come nearer to shoot again: into the tank's reach.
local field = include("field")
local M = {}

local FAR, SURE, STAY, AGAIN = 12, 2, 20, 8   -- yards; seconds

-- The foes shooting at us from afar and standing, and whether one is close.
local function shooters(obs, foes)
  local list, close = {}, false
  for _, u in ipairs(foes or {}) do
    if u.targeting_me and not u.dead and type(u.distance) == "number" then
      if u.distance <= FAR then close = true
      elseif not u.moving and u.distance < 46 and type(u.x) == "number" then list[#list + 1] = u end
    end
  end
  return list, close
end

-- Ground within fourteen yards that none of `list` sees and that sees the
-- tank, thirty yards from the tank at most, none of the others in reach of it.
local function cover(obs, foes, list, lead)
  local fighting, others = {}, {}
  for _, u in ipairs(foes) do fighting[u.guid] = true end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead and not fighting[u.guid] and type(u.x) == "number" then others[#others + 1] = u end
  end
  for _, r in ipairs({ 5, 9, 14 }) do
    for i = 0, 7 do
      local a = i * math.pi / 4
      local p = { x = obs.x + r * math.cos(a), y = obs.y + r * math.sin(a), z = obs.z }
      if field.gap(p, lead) <= 30 and not field.reached(p, others, 25) then
        local hidden = true
        for _, u in ipairs(list) do
          if hidden and wb.sight(p.x, p.y, p.z, u.x, u.y, u.z or p.z) ~= false then hidden = false end
        end
        if hidden and wb.sight(p.x, p.y, p.z, lead.x, lead.y, lead.z or p.z) == true then
          local way = wb.path(p.x, p.y, p.z)
          if way and not way.partial and type(way.length) == "number" and way.length <= 1.5 * r + 3 then return p end
        end
      end
    end
  end
end

-- "go": on our way, the tick is used. "there": out of their sight, heal from
-- here and do not go to the tank for what shoots. Nil: nothing of ours.
function M.step(obs, foes, lead, say, go)
  local h = memory.hide
  if type(h) ~= "table" or type(h.at) ~= "number" or h.at > obs.time then h = nil end
  if not lead or type(lead.x) ~= "number" or not wb.sight or not wb.path then memory.hide = nil return nil end
  local list, close = shooters(obs, foes)
  if close then   -- that one the tank can take: to him with it
    if h and h.spot then memory.hide = { at = obs.time, over = true } end
    return nil
  end
  if h and type(h.spot) == "table" and type(h.spot.x) == "number" and type(h.spot.y) == "number" then
    if obs.time - h.at < STAY then
      if field.gap(obs, h.spot) <= 2 then h.there = true end
      if h.there then return "there" end
      if obs.time - h.at < 5 then go(obs, h.spot, "cover") return "go" end
    end
    memory.hide = { at = obs.time, over = true }
    return nil
  end
  if h and h.over then
    if obs.time - h.at < AGAIN then return nil end
    h = nil
  end
  if #list == 0 then memory.hide = nil return nil end
  if not h or type(h.since) ~= "number" then memory.hide = { at = obs.time, since = obs.time } return nil end
  -- Two seconds of it; and not while the tank himself is about to fall.
  if obs.time - h.since < SURE or lead.health < lead.max_health * 0.4 then return nil end
  local spot = cover(obs, foes, list, lead)
  if not spot then memory.hide = { at = obs.time, over = true } return nil end
  memory.hide = { at = obs.time, spot = spot }
  say(obs, string.format("%d shooting at us from %.0f yards: out of their sight, %.0f yards aside", #list, list[1].distance, field.gap(obs, spot)))
  go(obs, spot, "cover")
  return "go"
end

return M
